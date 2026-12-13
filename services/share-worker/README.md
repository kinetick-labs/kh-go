# services/share-worker

Cloudflare Worker service accompanying DSH Go: hosts encrypted conversation share links, static hosting for the official homepage, the Creative Workshop (Workshop) API, and the pet/adapter market publication catalog.

- Workshop v1 data contract: [docs/workshop-api.md](docs/workshop-api.md) (`app/lib/workshop/workshop_models.dart` aligns with this contract)
- Sharing and deployment design: [docs/design/sharing.md](../../docs/design/sharing.md), [docs/design/workshop.md](../../docs/design/workshop.md), [docs/ops/workshop-deploy.md](../../docs/ops/workshop-deploy.md)
- Bundled Unicode 15.0 license: [third_party/Unicode-15.0-LICENSE.txt](third_party/Unicode-15.0-LICENSE.txt) (must not be deleted)

## Pet and Adapter Market Routes (Schema 1)

| Path | Response |
|---|---|
| `/market/pets.json` | Current pet schema 1 catalog |
| `/market/adapters.json` | Current adapter schema 1 catalog |
| `/market/adapters/<moc>.json` | Catalog entry for a single model fingerprint |
| `/market/pets/<id>/<version>/<sha>.zip` (and `<sha>.png`/`.gif` at the same path) | Normalized pet package and preview images |
| `/market/adapters/<moc>/<sha>.json` | Immutable market-v1 adapter table |

- **Single publication source**: The client treats the Worker route as the authoritative catalog, backed by the single R2 CAS publication point `market/_publication-v1/{pets,adapters}.json` (falling back to reading raw R2 directories is prohibited); URLs in the index may only be root-relative paths, and the upstream source is specified by `MARKET_SOURCE_URL` and rejects redirects.
- Supports `GET`/`HEAD`/`OPTIONS` (others 405); the index supports `ETag`/`If-None-Match`, and artifacts support `Range`/conditional reads; legacy state migration uses batched resumable processing and JSON validation, without affecting the existing plugin market KV and static catalog.

## Validation and Workshop Local HTTP Integration

```sh
# Worker unit tests
(cd services/share-worker && npm test)

# Full local integration (self-signed 127.0.0.1 TLS GitHub API stub + local Worker + real Dart client install/uninstall)
# Requires Node 22.19–25 (with stripTypeScriptTypes transform support), and a prepared site/build/share and Flutter environment
node services/share-worker/scripts/workshop-e2e.mjs

# Run only the Node/Worker portion (returns PARTIAL, exit code 2)
node services/share-worker/scripts/workshop-e2e.mjs --skip-dart
```
