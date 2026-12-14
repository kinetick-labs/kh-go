import { lstat, readFile, realpath, symlink } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const prefix = process.argv[2];
if (!prefix) throw new Error('Usage: node link-dsh.mjs <installed and version-locked KH Go prefix>');
const { dshVersion } = JSON.parse(await readFile(new URL('../package/composition.json', import.meta.url), 'utf8'));
const source = await realpath(join(resolve(prefix), 'node_modules/@deepseek-ai'));
for (const name of ['dsh-subprocess', 'dsh-subprocess-local', 'dsh-sandbox']) {
  const pkg = JSON.parse(await readFile(join(source, name, 'package.json'), 'utf8'));
  if (pkg.version !== dshVersion) throw new Error(`${name} version mismatch: ${pkg.version}, expected ${dshVersion}`);
}
const target = join(dirname(fileURLToPath(import.meta.url)), 'node_modules/@deepseek-ai');
const existing = await lstat(target).catch(error => {
  if (error.code !== 'ENOENT') throw error;
});
if (existing) {
  if (!existing.isSymbolicLink() || await realpath(target) !== source) throw new Error('Target already has a different KH Go dependency; not overwriting; use a separate installation directory');
} else await symlink(source, target, 'dir');
console.log('O4 KH Go dependency versions and resolution paths have been verified');
