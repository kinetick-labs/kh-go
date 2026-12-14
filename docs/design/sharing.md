# Share Codes and Hosted Conversation Links

Responsibilities: define the formats, encryption boundaries, Worker API, rate limits and expiry, and Cloudflare resource topology for plugin/config share codes (`dshgo://share/*`, `.dshgo` files) and end-to-end encrypted hosted conversation links (`https://go.chimneys.ai/c/<id>#k=<key>`).

## Key Entry Paths

| Module | Path |
|---|---|
| Share code encoding/decoding and import/export | `app/lib/share_code/` (`share_codec.dart`, `share_models.dart`, `share_link.dart`, `conversation_share.dart`, `replay_viewer.g.dart`), `app/lib/ui/share_code/`, `app/lib/ui/share/` |
| Hosted conversation client and end-to-end encryption | `app/lib/share_hosted/` (`hosted_client.dart`, `hosted_config.dart`, `hosted_crypto.dart`) |
| Deep links and landing pages | `app/lib/links/app_links.dart`, `app/tool/make_replay_viewer.py`, `site/share/{index.html,share.js,viewer.js}` |
| Cloudflare Worker server side | `services/share-worker/src/` (`index.ts`, `routes.ts`, `api.ts`, `download-page.ts`, `stats.ts`, `github.ts`), `services/share-worker/wrangler.jsonc` |

## 1. Share Codes and `.dshgo` Files

| Carrier | Format | Purpose |
|---|---|---|
| App deep link | `dshgo://share/<kind>?p=<code>` / `dshgo://share/profile?gist=<id>&c=<sum>` | Directly launch import between apps (`kind`: `plugin` / `profile`) |
| Web landing page | `https://go.chimneys.ai/share/#p=<code>` (compatible with legacy `go.dshtui.com/share/` and GitHub Pages) | Forwarded in chat apps for preview and to launch the app |
| Local file | `*.dshgo` (`application/vnd.dshgo+json`) | Saved as a file from the share panel, forwarded via WeChat and other tools |

- **Security invariants**: config export must go through `settings_sanitizer.dart` to strip all API Keys / tokens / credentials; conversation share export must go through the redactor; before import overwrites local config, create a restore point via `restore_point.dart`.

## 2. Hosted Conversation Links (End-to-End Encrypted)

- **End-to-end encryption iron rule**: plaintext is compressed and encrypted locally in the app before ciphertext is uploaded; the decryption key is placed only in the URL fragment (`#k=<key>`) and is never sent to the server; the web viewer fetches ciphertext and decrypts locally in the browser; clicking "Open with dsh-go" navigates to `dshgo://go.chimneys.ai/c/<id>#k=<key>`.
- **Worker HTTP API** (`https://go.chimneys.ai`):

| Route | Request / Auth | Response and limits |
|---|---|---|
| `POST /api/v1/c?ttl=7d\|30d\|forever` | `application/octet-stream` ciphertext (≤20 MB, default `30d`) | `201 {id, deleteToken,...}` |
| `GET /api/v1/c/<id>` | Public | `200` raw ciphertext, or `404` (not found/deleted/expired) |
| `DELETE /api/v1/c/<id>` | `Authorization: Bearer <deleteToken>` or `X-Admin-Key` | `204` (`401`/`403`/`404`) |
| `GET /api/github/stars` | Public proxy | `200 {stars}` (Worker queries GitHub API so visitors don't connect directly) |

- **TTL routing and R2 lifecycle** (bucket prefix by first character of ID): `7d/` (`0-9 A-J`, expires in 7 days), `30d/` (`K-Z a-d`, expires in 30 days by default), `keep/` (`e-z`, permanent).
- **Rate limits (per IPv4 / IPv6 `/64`)**: upload short-term `5 requests/minute` (`UPLOAD_BURST 42001`) + `20 requests/hour` (KV `QUOTA`, only successful ones counted); read/delete `120 requests/minute` (`READ_LIMIT 42002`); anonymous stats see `42003`; admin deletes are unlimited.

## 3. Cloudflare Resource Topology

| Resource | Identifier and responsibility |
|---|---|
| Worker & domain | `dshgo-share` → `go.chimneys.ai` (public download bucket domain `dl.chimneys.ai`) |
| R2 buckets | `dshgo-share` (private: hosted ciphertext, workshop state); `dshgo-dl` (public read: release artifacts, workshop public packages, `market/` index) |
| KV / Durable Object | `dshgo-share-quota` (quotas); `BetaGuard` (beta channel); `StatsSalt` (daily-rotated anonymous salt) |
| Analytics Engine | `dshgo_downloads`, `dshgo_checks`, `dshgo_usage` (no IPs stored; for metric dimensions see [usage-metrics.md](usage-metrics.md) and [../release.md](../release.md)) |
| Secrets (outside the repo only) | `ADMIN_KEY`, `BETA_SECRET`, `USAGE_SECRET` |

## Minimal Verification Commands

```bash
(cd app && flutter test test/share_code/ test/share_hosted/ test/share/)
(cd services/share-worker && npm test)
```
