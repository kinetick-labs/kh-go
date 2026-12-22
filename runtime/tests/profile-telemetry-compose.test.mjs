import assert from 'node:assert/strict';
import { mkdtemp, mkdir, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';

if (!process.env.KH_PREFIX) throw Error('Set KH_PREFIX to the prepared KH runtime');
const { readProfilePatches, composeEntries } = await import(pathToFileURL(join(
  resolve(process.env.KH_PREFIX), 'node_modules/@kinetick-labs/kh-app-boot/lib/index.js',
)));
async function fixture(t, rows) {
  const home = await mkdtemp(join(tmpdir(), 'profile-compose-'));
  t.after(() => rm(home, { recursive: true, force: true }));
  const dir = join(home, 'profiles/web');
  await mkdir(dir, { recursive: true });
  const context = {
    dir, home, patchPath: join(dir, 'cordis.patch.yml'), overlayPaths: [],
  };
  const profile = { dir, layers: [], patches: [{ insert: rows }] };
  return { home, dir, context, profile };
}

test('an unreadable or malformed explicit overlay still fails', async t => {
  const f = await fixture(t, []);
  const overlay = join(f.home, 'cli.patch.json');
  f.context.overlayPaths = [overlay];
  assert.throws(() => readProfilePatches('kh', f.context, f.profile));
  await writeFile(overlay, '{');
  assert.throws(() => readProfilePatches('kh', f.context, f.profile));
});

test('a malformed group is refused before a replacement can use its patch snapshot', async t => {
  const f = await fixture(t, [{ id: 'group', name: 'cordis:group', group: true, config: [] }]);
  const overlay = join(f.home, 'cli.patch.json');
  await writeFile(overlay, JSON.stringify([{ id: 'group', config: [null] }]));
  f.context.overlayPaths = [overlay];
  assert.throws(() => readProfilePatches('kh', f.context, f.profile));
});
