import { lstat, mkdir, readFile, realpath, symlink } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const prefix = process.argv[2];
if (!prefix) throw new Error('usage: node link-dsh.mjs <installed locked DSH prefix>');
const { dshVersion } = JSON.parse(await readFile(new URL('../package/composition.json', import.meta.url), 'utf8'));
const source = await realpath(join(resolve(prefix), 'node_modules/@deepseek-ai'));
for (const name of ['dsh-subprocess', 'dsh-subprocess-local', 'dsh-sandbox']) {
  const pkg = JSON.parse(await readFile(join(source, name, 'package.json'), 'utf8'));
  if (pkg.version !== dshVersion) throw new Error(`${name} version mismatch: ${pkg.version}, expected ${dshVersion}`);
}
const processRoot = dirname(fileURLToPath(import.meta.url));
const target = join(processRoot, 'node_modules/@deepseek-ai');
const existing = await lstat(target).catch(error => {
  if (error.code !== 'ENOENT') throw error;
});
if (existing) {
  if (!existing.isSymbolicLink() || await realpath(target) !== source) throw new Error('A different DSH dependency is already linked; use a separate install directory');
} else await symlink(source, target, 'dir');
const aliasRoot = join(processRoot, 'node_modules/@kinetick-labs');
await mkdir(aliasRoot, { recursive: true });
for (const name of ['dsh-subprocess', 'dsh-subprocess-local', 'dsh-sandbox']) {
  const alias = 'kh-' + name.slice(4);
  const destination = join(aliasRoot, alias);
  const present = await lstat(destination).catch(error => {
    if (error.code !== 'ENOENT') throw error;
  });
  if (!present) await symlink(join(source, name), destination, 'dir');
}
console.log('O4 DSH dependency versions and resolution paths checked');
