import assert from 'node:assert/strict';
import { mkdtemp, open, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { loadInternals } from './load-internals.mjs';

test('"The pinned Node instance close binding, Promise, and lock-release contract must be reviewed together"', async () => {
  assert.equal(process.version, 'v24.22.1', '"The Node version has changed: re-verify the FileHandle.close contract first; do not directly update the locked version"');
  const session = await loadInternals('@deepseek-ai/dsh-session-persistence-jsonl', ['tryLockOhos', 'ohosWriteLocks']);
  const directory = await mkdtemp(join(tmpdir(), 'ohos-close-contract-'));
  const handles = [];
  try {
    for (let i = 0; i < 3; i++) handles.push(await open(join(directory, 'lock'), 'a+'));
    const [first, owner, next] = handles;
    for (const handle of handles) {
      const descriptor = Object.getOwnPropertyDescriptor(handle, 'close');
      assert.equal(typeof descriptor?.value, 'function', '"close must be a method owned by the instance"');
      assert.equal(descriptor.writable, true, '"The instance’s close must be wrappable by the lock"');
    }
    assert.notEqual(first.close, owner.close, '"Different instances must have their own bindings"');
    const detachedNativeClose = first.close;
    const nativeClosing = detachedNativeClose();
    assert(nativeClosing instanceof Promise, '"The native close must return a Promise"');
    await nativeClosing;
    assert.equal(first.fd, -1);
    assert(owner.fd >= 0, '"Calling the extracted close must not close another instance"');

    const originalClose = owner.close;
    await session.tryLockOhos(owner);
    await assert.rejects(session.tryLockOhos(next), { code: 'EAGAIN' });
    const detachedWrappedClose = owner.close;
    assert.notEqual(detachedWrappedClose, originalClose);
    const closing = detachedWrappedClose();
    assert(closing instanceof Promise);
    assert.equal(session.ohosWriteLocks.size, 1, '"The lock must not be dropped before the close Promise’s finally"');
    await closing;
    assert.equal(owner.fd, -1);
    assert.equal(owner.close, originalClose, '"Restore the instance’s original binding after close completes"');
    assert.equal(session.ohosWriteLocks.size, 0);
    await session.tryLockOhos(next);
    await next[Symbol.asyncDispose]();
    assert.equal(next.fd, -1);
    assert.equal(session.ohosWriteLocks.size, 0, '"Asynchronous release of FileHandle must also go through the instance close"');
  } finally {
    await Promise.allSettled(handles.map(handle => handle.close()));
    await rm(directory, { recursive: true, force: true });
  }
});
