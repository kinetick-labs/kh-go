# go.chimneys.ai Homepage

The showcase website for `https://go.chimneys.ai/`. The page was built by community developer **ClayGao233 / Caiyunshi Shaobing** ([GitHub](https://github.com/ClayGao233), [Bilibili](https://space.bilibili.com/28879571)) and delivered by the author for use on go.chimneys.ai; the delivery package did not include a license statement, so this part is not covered by this repository's AGPL-3.0 license—see [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md). The "Web development" credit at the bottom of the page is retained.

Plain HTML, CSS, and JavaScript, with no third-party dependencies and nothing loaded from other websites.

## How to deploy

`services/share-worker/scripts/build-site.mjs` copies `dist/` into the root of the Worker's static assets `public/`; `/` returns `index.html` (accessing `/index.html` directly is a 404), and relative paths in the page (`/app.js`, `/assets/...`) are served at their original paths, all without going through the Worker; each file's security headers are written to the generated `public/_headers`. Deployment is unchanged: `CF_TOKEN_FILE=... services/share-worker/scripts/provision.sh deploy`. See [docs/design/sharing.md](../../docs/design/sharing.md) for routing, security headers, and caching.

- **CSP**: Defined in a `<meta>` tag in `dist/index.html`; during the Worker build it is extracted and used as a response header (with `frame-ancestors 'none'` added). Scripts may only be same-origin files; there are no inline scripts or event attributes. Stylesheets may only be same-origin files, but inline `style` attributes are allowed (the opening animation uses CSS variables such as `style="--order:..."`). Images may only be same-origin. `connect-src` is limited to same-origin (Star count). Therefore, the avatar and QR code must be placed in `dist/assets/author/` and cannot be external links.
- **Star count**: The page requests the count from this site's `GET /api/github/stars` (`services/share-worker/src/github.ts`); the Worker asks GitHub and caches the result for 10 minutes, so visitors' browsers do not connect to GitHub. If the count cannot be retrieved, the bubble still appears, just without a number. The Worker always queries `ccch1mneyyy/dsh-go`.
- **Search engines**: The homepage and its files can be indexed (`robots.txt` only allows these; all other pages remain `noindex`).
- **Caching**: HTML is `no-cache`; all other files are cached for one hour. When changing an image, use a new filename (for example, `download-qr-v3.png`) rather than overwriting the same name.

## Editing content

1. All configurable fields are in `dist/site-config.js`: author avatar / ID / bio, download entry points (QR code, download page, GitHub Releases), platform description, repository, contributors, and sharing metadata.
2. After changing `metadata`, run `npm run prepare:publish` to write the title, description, canonical URL, and Open Graph tags into `dist/index.html`.
3. Run `npm run check` (syntax), `npm run check:content` (required fields, links, local images), and `npm test` (regression tests for the publishing tool), then run `npm test` in `services/share-worker`.

All of the above commands use only Node, do not access the network, and do not require `npm install`. `npm run dev` provides a local preview at http://127.0.0.1:4173/ (without the Star count).

The download QR code `dist/assets/author/download-qr-chimneys.png` has the same content as `download.url`, with error correction level M, 10 pixels per module, and a 4-module quiet zone (`qrencode -t PNG -l M -s 10 -m 4` or an equivalent tool). If `download.url` changes, regenerate the QR code and verify it by scanning.

The share cover image `dist/assets/author/share.png` is a copy of `docs/assets/social-preview.png`.

## Still needs author confirmation

The current content is provisional: the author ID `ccch1mneyyy`, the brand icon as the avatar, and the repository's social preview image as the share cover. After confirming or replacing them, re-run the checks described above.
