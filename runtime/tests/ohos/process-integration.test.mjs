import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import OhSubprocessRuntime from '../../ohos/process/index.mjs';
import { createSession, installMemorySessions } from './session-fixture.mjs';

assert.ok(process.env.OHOS_TEST_PROCESS_PREFIX, '"Must specify a standalone prefix with the current OHOS platform patch applied"');
const require = createRequire(join(resolve(process.env.OHOS_TEST_PROCESS_PREFIX), 'package.json'));
const load = name => import(pathToFileURL(require.resolve(name)));
const { Context } = await load('@deepseek-ai/cordis');
const { LocalBashExecutor } = await load('@deepseek-ai/dsh-bash-local');
const search = await load('@deepseek-ai/dsh-tool-fs-search');
const [{ SystemPrompt }, { ToolRuntime }, nativeRegistry, { SessionProjectionRegistry },
  { LocalFileSystem }, { WorkingDirectoryService }] = await Promise.all([
  'dsh-system-prompt', 'dsh-tools', 'dsh-tool-registry-native', 'dsh-session-projection',
  'dsh-fs-local', 'dsh-working-directory',
].map(name => load('@deepseek-ai/' + name)));
let root, work, temp, ctx;
let searchSequence = 0;
async function searchAgent() {
  const id = `ohos-search-fixture-${++searchSequence}`;
  const session = await createSession(ctx, id, { cwd: work });
  session.append('turn/start', { turn: 1 });
  return { id, ctx, session, inject() {} };
}
async function grepResult(args, directory = work) {
  const agent = await searchAgent();
  await ctx.workingDirectory.set(agent, directory);
  const batch = await ctx.tools.execute({
    calls: [{ id: agent.id + '-grep', name: 'grep', arguments: JSON.stringify(args) }],
    agent, signal: new AbortController().signal,
  });
  return batch.results[0].result;
}
before(async () => {
  root = await mkdtemp(join(tmpdir(), 'ohos-service-test-'));
  work = join(root, '"Workspace"'); temp = join(root, 'temp');
  await Promise.all([mkdir(work), mkdir(temp)]);
  ctx = new Context();
  await installMemorySessions(ctx, name => load('@deepseek-ai/' + name));
  await ctx.plugin(SystemPrompt, {});
  await ctx.plugin(ToolRuntime, {});
  await ctx.plugin(nativeRegistry);
  await ctx.plugin(SessionProjectionRegistry);
  await ctx.plugin(LocalFileSystem, { cwd: work });
  await ctx.plugin(WorkingDirectoryService, { defaultDirectory: work });
  await ctx.plugin(OhSubprocessRuntime, { workspaceRoots: [work], temporaryRoot: temp });
  await ctx.plugin(LocalBashExecutor, { cwd: work, timeoutMs: 15000, maxTimeoutMs: 30000, maxOutputBytes: 65536, maxSpillBytes: 1048576, graceMs: 200 });
  await ctx.plugin(search, { sampleOverCapGlobResults: false });
});
after(async () => {
  await ctx?.fiber.dispose();
  await rm(root, { recursive: true, force: true });
});

test('"Real Cordis registers ctx.subprocess; original LocalBashExecutor executes and preserves state and output"', async () => {
  assert.equal(ctx.subprocess.capabilities.kind, 'virtual');
  const execution = await ctx.shell.execute(ctx.shell.resolve({ command: 'echo hello > 文件.txt; cat 文件.txt; exit 4' }));
  const result = await execution.result();
  assert.equal(result.exitCode, 4);
  assert.equal(result.stdout.text, 'hello\n');
  assert.equal(result.aborted, false);
  assert.equal(result.timedOut, false);
  assert.equal(execution.status, 'completed');
  assert.equal(await readFile(join(work, '文件.txt'), 'utf8'), 'hello\n');
});

test('"Original bash deadline handles timeout classification; worker has exited on return"', async () => {
  const execution = await ctx.shell.execute(ctx.shell.resolve({ command: 'sleep 30; echo late > forbidden', timeoutMs: 120 }));
  const result = await execution.result();
  assert.equal(result.timedOut, true);
  assert.equal(result.aborted, false);
  assert.equal(result.exitCode, null);
  assert.equal(execution.status, 'killed');
  assert.equal(ctx.subprocess.backend.live.size, 0);
});

test('"Original bash caller cancellation differs from timeout classification"', async () => {
  const controller = new AbortController();
  const execution = await ctx.shell.execute(ctx.shell.resolve({ command: 'sleep 30', signal: controller.signal }));
  controller.abort(new Error('cancel fixture'));
  const result = await execution.result();
  assert.equal(result.timedOut, false);
  assert.equal(result.aborted, true);
  assert.equal(result.exitCode, null);
});

test('"Locked KH Go real buildGrepCommand/runRipgrep/parseGrepMatches passes via virtual rg"', async () => {
  await writeFile(join(work, '搜索.txt'), 'ABC\nabc\n中文abc\n');
  const exec = { agent: await searchAgent(), signal: new AbortController().signal };
  const context = { subprocess: ctx.subprocess, workingDirectory: { ensure: async () => work } };
  const result = await search.runRipgrep(context, exec, 'grep', search.buildGrepCommand({ pattern: 'abc', path: '搜索.txt' }), 10000, 200, 1000);
  assert.deepEqual(search.parseGrepMatches(result.stdout), [
    { path: '搜索.txt', lineNumber: 2, line: 'abc' },
    { path: '搜索.txt', lineNumber: 3, line: '中文abc' },
  ]);
  assert.equal(result.exitCode, 0);
});

test('"Locked KH Go real glob template preserves literal paths starting with a hyphen"', async () => {
  await mkdir(join(work, '-leading'));
  await writeFile(join(work, '-leading', 'a.txt'), 'text');
  const context = { subprocess: ctx.subprocess, workingDirectory: { ensure: async () => work } };
  const result = await search.runRipgrep(context, { agent: await searchAgent(), signal: new AbortController().signal }, 'glob', search.buildGlobCommand({ pattern: '*.txt', path: '-leading' }), 10000, 200, 1000);
  assert.equal(result.exitCode, 0);
  const paths = result.stdout.trim().split('\n').map(path => search.toWorkdirRelative(path, work));
  assert.deepEqual(paths, ['-leading/a.txt']);
});

test('"Invalid regex is classified by original KH Go error as SEARCH_INVALID_PATTERN"', async () => {
  const result = await grepResult({ pattern: '[' });
  assert.equal(result.isError, true);
  assert.equal(result.error.info.code, 'SEARCH_INVALID_PATTERN');
});

test('"Real KH Go treats a missing search path as SEARCH_FAILED and cannot disguise it as noMatches"', async () => {
  for (const path of ['missing.txt', 'missing/']) {
    const result = await grepResult({ pattern: 'abc', path });
    assert.equal(result.isError, true);
    assert.equal(result.error.info.code, 'SEARCH_FAILED');
    assert.match(JSON.stringify(result), /ENOENT|No such file/);
  }
});

test('"Real KH Go’s valid zero-width regex preserves non-empty lines and empty lines"', async () => {
  await writeFile(join(work, 'zero-width.txt'), '😀中abc\n\nabc');
  const context = { subprocess: ctx.subprocess, workingDirectory: { ensure: async () => work } };
  for (const pattern of ['^', '$', '']) {
    const result = await search.runRipgrep(context, { agent: await searchAgent(), signal: new AbortController().signal }, 'grep', search.buildGrepCommand({ pattern, path: 'zero-width.txt' }), 10000, 200, 1000);
    assert.equal(result.exitCode, 0);
    assert.deepEqual(search.parseGrepMatches(result.stdout).map(match => [match.lineNumber, match.line]), [[1, '😀中abc'], [2, ''], [3, 'abc']]);
  }
});

test('"Real KH Go explicit file searches are not disguised as zero matches by gitignore, hidden files, or negative globs"', async () => {
  const directory = join(work, 'explicit-ignored');
  await mkdir(join(directory, '.git'), { recursive: true });
  await writeFile(join(directory, '.gitignore'), '*.txt\n');
  const context = { subprocess: ctx.subprocess, workingDirectory: { ensure: async () => directory } };
  for (const path of ['ignored.txt', '.hidden.txt']) {
    await writeFile(join(directory, path), 'abc\n');
    for (const include of [undefined, '!*.txt']) {
      const result = await search.runRipgrep(context, { agent: await searchAgent(), signal: new AbortController().signal }, 'grep', search.buildGrepCommand({ pattern: 'abc', path, include }), 10000, 200, 1000);
      assert.equal(result.exitCode, 0);
      assert.deepEqual(search.parseGrepMatches(result.stdout), [{ path, lineNumber: 1, line: 'abc' }]);
    }
  }
});

test('"KH Go’s original rawOutputMaxBytes limit does not parse a truncated half JSON record"', async () => {
  const context = { subprocess: ctx.subprocess, workingDirectory: { ensure: async () => work } };
  await assert.rejects(search.runRipgrep(context, { agent: await searchAgent(), signal: new AbortController().signal }, 'grep', search.buildGrepCommand({ pattern: 'abc' }), 32, 200, 1000), { code: 'SEARCH_RAW_OUTPUT_OVERFLOW' });
});

test('"PTY is explicitly unavailable; git resolves to a restricted Worker rather than a system executable"', async () => {
  await assert.rejects(ctx.subprocess.spawnTerminal({}), { code: 'ERR_OHOS_PTY_UNAVAILABLE' });
  assert.equal(await ctx.subprocess.resolveExecutable('git'), '/dsh-go/ohos/bin/git');
  assert.equal(await ctx.subprocess.resolveExecutable('bash'), '/dsh-go/ohos/bin/bash');
  assert.equal(ctx.subprocess.temporaryRoot, temp);
  assert.throws(() => { ctx.subprocess.temporaryRoot = '/tmp'; }, TypeError);
  const { getEventListeners } = await import('node:events');
  const prepared = ctx.subprocess.backend.prepared;
  const initialTickets = [...prepared.keys()];
  const terminal = new AbortController(), ordinary = new AbortController();
  try {
    const policy = { mode: 'workspace-write', workspaceRoot: work };
    const argv = ctx.subprocess.prepare(['/dsh-go/ohos/bin/bash'], policy, terminal.signal);
    const otherArgv = ctx.subprocess.prepare(['git', 'status'], policy, ordinary.signal);
    const otherTicket = prepared.get(otherArgv[1]);
    const otherListener = getEventListeners(ordinary.signal, 'abort')[0];
    assert.equal(prepared.size, initialTickets.length + 2);
    assert.equal(getEventListeners(terminal.signal, 'abort').length, 1);
    assert.equal(getEventListeners(ordinary.signal, 'abort').length, 1);
    await assert.rejects(ctx.subprocess.spawnTerminal({
      argv, cwd: work, rows: 24, cols: 80, terminalType: 'xterm-256color', graceMs: 200,
      signal: terminal.signal,
    }), { code: 'ERR_OHOS_PTY_UNAVAILABLE' });
    assert.equal(prepared.has(argv[1]), false, 'refused PTY must retire its prepared ticket');
    assert.equal(getEventListeners(terminal.signal, 'abort').length, 0);
    assert.equal(terminal.signal.aborted, false);
    assert.equal(prepared.size, initialTickets.length + 1);
    assert.equal(prepared.get(otherArgv[1]), otherTicket);
    assert.deepEqual(getEventListeners(ordinary.signal, 'abort'), [otherListener]);
    assert.equal(ordinary.signal.aborted, false);
    assert.equal(ctx.subprocess.backend.live.size, 0);
  } finally {
    terminal.abort(new Error('terminal ticket fixture cleanup'));
    ordinary.abort(new Error('ordinary ticket fixture cleanup'));
  }
  assert.deepEqual([...prepared.keys()], initialTickets);
  assert.equal(getEventListeners(terminal.signal, 'abort').length, 0);
  assert.equal(getEventListeners(ordinary.signal, 'abort').length, 0);
});

test('"M4-1 real KH Go include covers ignored and hidden files and preserves pruned directories"', async () => {
  const directory = join(work, 'm4-include');
  await mkdir(join(directory, '.git'), { recursive: true });
  await mkdir(join(directory, 'sub')); await mkdir(join(directory, 'ignored'));
  await writeFile(join(directory, '.gitignore'), '*.txt\nignored/\n');
  for (const path of ['a.txt', '.hidden.txt', 'sub/b.txt', 'ignored/c.txt', 'other.js']) await writeFile(join(directory, path), '中文 foo\n');
  const context = { subprocess: ctx.subprocess, workingDirectory: { ensure: async () => directory } };
  const result = await search.runRipgrep(context, { agent: await searchAgent(), signal: new AbortController().signal }, 'grep', search.buildGrepCommand({ pattern: '\\b(?:中文|foo)\\b', include: '**/*.txt' }), 10000, 200, 1000);
  assert.equal(result.exitCode, 0);
  assert.deepEqual(search.parseGrepMatches(result.stdout).map(match => match.path).sort(), ['.hidden.txt', 'a.txt', 'sub/b.txt']);
});

test('"M4-1 real KH Go explicit files take precedence over include; no files after filtering cannot be disguised as zero matches"', async () => {
  const directory = join(work, 'm4-explicit'); await mkdir(directory);
  await writeFile(join(directory, 'a.txt'), '中文 ١٢\n');
  const context = { subprocess: ctx.subprocess, workingDirectory: { ensure: async () => directory } };
  const exec = { agent: await searchAgent(), signal: new AbortController().signal };
  const result = await search.runRipgrep(context, exec, 'grep', search.buildGrepCommand({ pattern: '\\w+\\s\\d+', path: 'a.txt', include: '*.js' }), 10000, 200, 1000);
  assert.deepEqual(search.parseGrepMatches(result.stdout), [{ path: 'a.txt', lineNumber: 1, line: '中文 ١٢' }]);
  const absent = await grepResult({ pattern: 'x', include: '*.absent' }, directory);
  assert.equal(absent.isError, true);
  assert.equal(absent.error.info.code, 'SEARCH_FAILED');
  assert.match(JSON.stringify(absent), /No files were searched/);
});

for (const [index, include, expected] of [
  [0, 'dir/?.txt', ['dir/a.txt', 'dir/z.txt']],
  [1, 'dir/???.txt', ['dir/abc.txt', 'dir/中.txt']],
  [2, 'dir/????.txt', ['dir/abcd.txt', 'dir/😀.txt']],
  [3, 'dir/[!a].txt', ['dir/z.txt']],
]) test(`M4-1真实KH Go include按UTF-8字节匹配 ${include}`, async () => {
  const directory = join(work, 'm4-byte-' + index); await mkdir(join(directory, 'dir'), { recursive: true });
  for (const name of ['a', 'z', 'abc', 'abcd', '中', '😀']) await writeFile(join(directory, 'dir', name + '.txt'), 'needle\n');
  const context = { subprocess: ctx.subprocess, workingDirectory: { ensure: async () => directory } };
  const args = search.parseGrepArgs({ pattern: 'needle', include });
  const result = await search.runRipgrep(context, { agent: await searchAgent(), signal: new AbortController().signal }, 'grep', search.buildGrepCommand(args), 65536, 100, 10000);
  assert.equal(result.exitCode, 0);
  assert.deepEqual(search.parseGrepMatches(result.stdout).map(match => match.path).sort(), expected);
});
