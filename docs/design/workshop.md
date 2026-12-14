# Workshop (App Client and Worker State Layer)

Responsibilities: define the browse/install/export/submit state machines for theme packs, pixel pets, and Live2D companions on the App side, as well as the atomic state publication, GitHub identity authentication, review, and public download contract on the Cloudflare Worker side. For production deployment and moderation operations, see [../ops/workshop-deploy.md](../ops/workshop-deploy.md).

## Core entry paths

| Module | Path |
|---|---|
| App state, models, and account | `app/lib/state/workshop_*_state.dart`, `app/lib/workshop/` |
| App workshop pages (Discover/Installed/My submissions/Publish) | `app/lib/ui/workshop/` (`workshop_screen.dart`, `workshop_browse.dart`, `workshop_installed.dart`, `workshop_mine.dart`, `workshop_publish_page.dart`) |
| Worker workshop and review routes | `services/share-worker/src/workshop*.ts`, `services/share-worker/docs/workshop-api.md` |

## 1. Worker state layer and publishing invariants

- **Single authoritative object**: `workshop/state-v1.json` under the private `BUCKET` is the only source of truth. All submission state changes, version publication, and withdrawal must be atomically committed via conditional R2 `PUT` to prevent lost state from concurrent writes; admins can use `POST /api/workshop/v1/admin/submissions/<id>/withdraw` to terminate incomplete abandoned draft/pending/rejected submissions and release reservations, and `POST /api/workshop/v1/admin/submissions/patch-meta` to batch atomically patch controlled `category` (whitelist by `kind`), `tags` (≤8 entries, each ≤32 code points), `description` (≤512 code points), and `title`.
- **Single ZIP, public previews, and interaction stats**: Each published version is written to the public download bucket (`dl.chimneys.ai`) as an immutable single ZIP + separate preview image; clients download via a fixed URL and verify the checksum; the upload size limit is 50 MiB. The `MarketStats` DO aggregates install counts, login-free likes, reputation short notes, and creator Whale Island IDs (linked to `WhaleIslandRegistry /lookup`).
- **Identity and risk control**: Browsing, liking, temporary theme previews, and installation are anonymous and require no login; submitting, viewing "My submissions" (including work data and creator badge), and reporting require GitHub Device Flow login (explicitly disclose to users that only the username and ID are read, and repositories are not touched). Submissions that pass format validation go live directly; reports are handled manually by moderators (reports do not automatically delist), and authors can withdraw their own submissions while admins can review and delist.
- **App visual gallery and desk setup sharing**: "Discover" uses a two-column visual card grid (type/controlled category/tag filters + 4 sort options). Theme packs support temporary previews on the conversation page and across the entire App (without changing the current theme, leaving temporary files, or failing to automatically restore on close); "Installed" supports offline packaged sharing via "Share my desk setup". Historical backfill and image supplementation ops scripts are located at `services/share-worker/scripts/workshop-backfill-*.mjs` (default `--dry-run`).

## 2. App client data layer and recovery invariants

- **Withdrawal/blocking is monotonic and irreversible**: Catalog refresh must retain locally known `withdrawn` and `blockedVersions` records—new responses must not re-mark blocked versions as installable; when offline, the "Installed" page remains available as usual.
- **Pack validation consistency**: Before submission, the App and Worker share the same validation boundaries (for pets see `app/tool/pet-pack.rules.json` and `docs/pets/README.md`; for companions see `docs/live2d/README.md` and `tooling/companion/fixtures/live2d-core-sources-v1.json`; for theme packs see [theme-packs.md](theme-packs.md)). Companion pack replacement enforces completeness and checksum validation.
- **Recovery of pending settlement submission records**:
  - When a local incomplete record is corrupted or cannot be cleared, provide an explicit "drop this record": if the server-side `result` has not yet been obtained, clear pending/prepared back to `idle` and reset `rightsConfirmed=false` (do not automatically resend POST); if a `result` already exists and only persistence to disk failed, keep the original `result` and request number mapping and return to `complete`.
  - Delete only the local record; do not automatically withdraw submissions already received by the workshop.

## Minimal verification commands

```bash
(cd app && flutter test test/workshop/)
(cd services/share-worker && npm test)
```
