import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdir, mkdtemp, readFile, realpath, rm, stat, symlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import test from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';

if (!process.env.KH_PREFIX && !process.env.DSH_PREFIX) throw Error('Set KH_PREFIX to the prepared runtime');
const prefix = await realpath(resolve(process.env.KH_PREFIX ?? process.env.DSH_PREFIX));
const runtime = fileURLToPath(new URL('..', import.meta.url));
const bundle = '@kinetick-labs/kh-client-ui-exec-host';
const { PROFILE_TEMPLATES } = await import(pathToFileURL(join(prefix,
  'node_modules/@kinetick-labs/kh-official-bundles/lib/index.js')));
const { readProfilePatches, composeEntries } = await import(pathToFileURL(join(prefix,
  'node_modules/@kinetick-labs/kh-app-boot/lib/index.js')));
const files = JSON.parse(execFileSync('python3', ['-I', '-c', `
import importlib.util, json, pathlib, sys
spec = importlib.util.spec_from_file_location('rtbuild', pathlib.Path(sys.argv[1]) / 'lib/rtbuild.py')
rt = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rt)
entries = rt.overlay_entries({}, with_bridge=True)
print(json.dumps({p: e.read().decode() for p, e in entries.items()
                 if e.kind == 'file' and (p.startswith('opt/kh-go/') or p in
                    ('usr/local/bin/kh', 'etc/resolv.conf', 'etc/hosts', 'etc/kh-app/kh-web.patch.yml'))}))
`, runtime], { encoding: 'utf8' }));

async function fixture(t, mode, manifest) {
  const root = await mkdtemp(join(tmpdir(), 'local-web-profile-'));
  t.after(() => rm(root, { recursive: true, force: true }));
  for (const [path, content] of Object.entries(files)) {
    await mkdir(dirname(join(root, path)), { recursive: true });
    await writeFile(join(root, path), content);
  }
  await symlink(prefix, join(root, 'opt/kh'), 'dir');
  const profile = mode === 'safe' ? 'kh-app-safe' : 'web';
  const home = join(root, mode === 'safe' ? 'var/lib/kh-app/safe-mode/home' : 'root/.kh');
  const manifestPath = join(home, 'profiles', profile, 'package.json');
  await mkdir(dirname(manifestPath), { recursive: true });
  if (manifest !== undefined) await writeFile(manifestPath, JSON.stringify(manifest), { mode: 0o640 });
  const probe = join(root, 'probe.mjs');
  // Use the real CLI profile initializer, then stop before constructing a Host.
  await writeFile(probe, `
import { initProfile, readProfileManifest, resolveProfileDir } from './opt/kh/node_modules/@kinetick-labs/kh-app-boot/lib/index.js';
import { PROFILE_TEMPLATES } from './opt/kh/node_modules/@kinetick-labs/kh-official-bundles/lib/index.js';
import { writeFileSync } from 'node:fs';
const name = process.argv[2] === '--profile' ? process.argv[3] : 'web';
if (process.argv[4] === '--from-default-profile') {
  const { initializeProfileFromDefault } = await import('./opt/kh/lib/profile-boot.js');
  initializeProfileFromDefault(name, process.argv[5]);
} else initProfile(resolveProfileDir(name), PROFILE_TEMPLATES.web.bundles);
readProfileManifest('kh', resolveProfileDir(name));
writeFileSync(new URL('./observed.json', import.meta.url), JSON.stringify(process.argv.slice(2)));
console.log('profile ready');
`);
  let command;
  if (mode !== 'direct') {
    const shim = files['usr/local/bin/kh']
      .replaceAll('/opt/node/bin/node', process.execPath)
      .replaceAll('/opt/kh/lib/bin.js', probe)
      .replaceAll('--import=/opt/', `--import=${root}/opt/`);
    const path = join(root, 'shim');
    await writeFile(path, shim);
    const args = mode === 'safe'
      ? ['--profile', 'kh-app-safe', '--from-default-profile', 'web', '--patch', '/safe.patch.yml', '--no-open']
      : ['web'];
    command = ['/bin/sh', [path, ...args]];
  } else {
    const dir = join(root, 'opt/kh-app/direct');
    await mkdir(dir, { recursive: true });
    await mkdir(join(root, 'tmp'));
    // Declare only the exact read-only package prefix as a mounted execution
    // path. The real Direct resolver/identity hooks remain installed.
    await writeFile(join(dir, 'config.json'), JSON.stringify({
      schema: 2, rootfs: root, bin: dir, node: process.execPath,
      hostShell: '/bin/sh', mounts: [{ host: prefix, guest: prefix }],
    }));
    await writeFile(join(root, 'opt/kh-go/direct/native-addons.json'), JSON.stringify({ schema: 1, files: {} }));
    command = [process.execPath, [`--import=${root}/opt/kh-go/direct/preload.mjs`, probe, 'web']];
  }
  return {
    root,
    manifestPath,
    start(cache = '1') {
      return spawnSync(...command, { encoding: 'utf8', timeout: 15000, env: {
        ...process.env, KH_HOME: home, KH_GO_BOOT_CACHE: cache,
        DSH_GO_DIRECT_MAIN: mode === 'direct' ? '1' : '0',
      } });
    },
    read: async () => JSON.parse(await readFile(manifestPath, 'utf8')),
    args: async () => JSON.parse(await readFile(join(root, 'observed.json'), 'utf8')),
  };
}

function started(result) {
  assert.equal(result.status, 0, result.stderr || String(result.error));
  assert.equal(result.stdout.trim(), 'profile ready');
}

test('the generated local overlay enables bridge app execution hosts', async t => {
  const dir = await mkdtemp(join(tmpdir(), 'local-web-overlay-'));
  t.after(() => rm(dir, { recursive: true, force: true }));
  const overlay = join(dir, 'local.patch.yml');
  await writeFile(overlay, files['etc/kh-app/kh-web.patch.yml']);
  const context = { dir, home: dir, patchPath: join(dir, 'cordis.patch.yml'),
    overlayPaths: [overlay] };
  const profile = { dir, layers: [], patches: [] };
  const rows = composeEntries([readProfilePatches('kh', context, profile)]);
  assert.equal(rows.find(row => row.id === 'dsh-go-bridge').config.appExecHosts, true);
});

test('safe startup keeps the official reset, then adds the bundle in the isolated rescue profile', async t => {
  const f = await fixture(t, 'safe', { dependencies: { custom: '1.0.0' },
    kh: { profile: { bundles: ['custom-bundle'] } } });
  const original = join(f.root, 'root/.kh/profiles/web/package.json');
  const originalBytes = JSON.stringify({ kh: { profile: { bundles: ['normal-profile'] } } });
  await mkdir(dirname(original), { recursive: true });
  await writeFile(original, originalBytes);
  started(f.start('0'));
  assert.deepEqual(await f.read(), { name: 'kh-profile-kh-app-safe', private: true, dependencies: {},
    kh: { profile: { bundles: [...PROFILE_TEMPLATES.web.bundles, bundle] } } });
  assert.deepEqual(await f.args(), ['--profile', 'kh-app-safe', '--patch', '/safe.patch.yml', '--no-open']);
  const once = await readFile(f.manifestPath);
  started(f.start());
  assert.deepEqual(await readFile(f.manifestPath), once);
  assert.equal(await readFile(original, 'utf8'), originalBytes);
});

for (const mode of ['shim', 'direct']) {
  test(`${mode}: an old profile gains the bundle once, including with the cache disabled`, async t => {
    const old = { name: 'old-web', kh: { profile: { bundles: ['@kinetick-labs/kh-base', '@kinetick-labs/kh-web-app'] } } };
    const f = await fixture(t, mode, old);
    started(f.start('0'));
    assert.deepEqual(await f.read(), { ...old, kh: { profile: { bundles: [...old.kh.profile.bundles, bundle] } } });
    assert.equal((await stat(f.manifestPath)).mode & 0o777, 0o640);
    const once = await readFile(f.manifestPath);
    started(f.start());
    assert.deepEqual(await readFile(f.manifestPath), once);
  });

  test(`${mode}: custom bundles, order and other manifest fields survive`, async t => {
    const old = { name: 'custom-web', private: true, dependencies: { custom: '1.0.0' }, extra: { keep: [1, false] },
      kh: { custom: true, profile: { custom: 'kept', bundles: ['custom-first', '@kinetick-labs/kh-web-app', 'custom-last'] } } };
    const f = await fixture(t, mode, old);
    started(f.start());
    assert.deepEqual(await f.read(), { ...old, kh: { ...old.kh,
      profile: { ...old.kh.profile, bundles: [...old.kh.profile.bundles, bundle] } } });
  });

  test(`${mode}: an existing bundle is neither moved nor rewritten`, async t => {
    const old = { kh: { profile: { bundles: ['custom-first', bundle, 'custom-last'] } } };
    const f = await fixture(t, mode, old);
    const before = await readFile(f.manifestPath);
    started(f.start());
    assert.deepEqual(await readFile(f.manifestPath), before);
  });

  test(`${mode}: a fresh profile uses the official template and the same additive preparation`, async t => {
    const f = await fixture(t, mode);
    started(f.start());
    assert.deepEqual((await f.read()).kh.profile.bundles, [...PROFILE_TEMPLATES.web.bundles, bundle]);
  });

  test(`${mode}: a malformed manifest remains intact and prevents CLI startup`, async t => {
    const f = await fixture(t, mode, {});
    await writeFile(f.manifestPath, '{broken');
    const result = f.start();
    assert.notEqual(result.status, 0);
    assert.equal(result.stdout, '');
    assert.match(result.stderr, /SyntaxError/);
    assert.equal(await readFile(f.manifestPath, 'utf8'), '{broken');
  });

  test(`${mode}: strips removed 0.2.x z.never config keys while keeping user settings and !!js tags`, async t => {
    const f = await fixture(t, mode, { kh: { profile: { bundles: [...PROFILE_TEMPLATES.web.bundles, bundle] } } });
    const webPatch = join(dirname(f.manifestPath), 'cordis.patch.yml');
    const homePatch = join(dirname(dirname(dirname(f.manifestPath))), 'cordis.patch.yml');
    await writeFile(webPatch, [
      '# keep user comment',
      '- id: sandbox-policy',
      '  config:',
      '    mode: !!js process.env.KH_PERMISSION_MODE ?? "workspace-write"',
      '- id: agent-loop',
      '  name: "@kinetick-labs/kh-agent-loop"',
      '  config:',
      '    agents: []',
      '    maxParallelToolCalls: 20',
      '- id: tools',
      '  config:',
      '    mode: native',
      '',
    ].join('\n'), { mode: 0o640 });
    await writeFile(homePatch, '- id: api-session-controller\n  config:\n    nativeOpen: true\n', { mode: 0o600 });

    started(f.start());
    const afterWeb = await readFile(webPatch, 'utf8');
    assert.match(afterWeb, /# keep user comment/);
    assert.match(afterWeb, /!!js/);
    assert.match(afterWeb, /maxParallelToolCalls: 20/);
    assert.doesNotMatch(afterWeb, /\bagents:/);
    assert.doesNotMatch(afterWeb, /\bmode: native/);
    assert.equal((await stat(webPatch)).mode & 0o777, 0o640);
    const afterHome = await readFile(homePatch, 'utf8');
    assert.doesNotMatch(afterHome, /nativeOpen/);
    assert.equal((await stat(homePatch)).mode & 0o777, 0o600);

    // Idempotent on second start.
    started(f.start());
    assert.equal(await readFile(webPatch, 'utf8'), afterWeb);
    assert.equal(await readFile(homePatch, 'utf8'), afterHome);
  });
}
