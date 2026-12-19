# Real npm tarball fixtures

The `.tgz` files in this directory are original files downloaded from the official npm registry; they have not been repackaged, and no code inside them has been executed. The corresponding `.json` files record the source URL, download time, npm SHA-512 integrity, license, exact version metadata, and the raw response from the bulk advisory API at that time. The original author's license is retained inside each package.

- `@liustack/modsearch@5.10.11`, MIT, 170,839 bytes
- `@liustack/modlens@3.27.2`, MIT, 239,567 bytes

Refresh: run `node scripts/capture-fixtures.mjs` from the market root directory. A normal `npm test` does not access the network or run downloaded install scripts. Negative tests separately generate clearly marked modified tarballs in a temporary directory, covering missing license, identity mismatch, install scripts, path traversal, links, and duplicate filenames.

Historical advisory responses are only for reproducing tests; release checks query online every time, and these fixtures must not be treated as current security conclusions.
