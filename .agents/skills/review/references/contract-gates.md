# dsh-Go Contract Gates
Source of truth: `runtime/bridge/dsh-go-bridge/` (HTTP routes), the public API of `packages/dsh_client`, the capability status in `app/lib/state`, `runtime/patches/pins.json`, `app/lib/l10n/parts/*_{zh,en}.arb`, `sdk/plugin-kit`, `tooling/ios/CHANNEL_COVERAGE.md`, and `CONTRIBUTING.md`. This file only checks ordering and does not store date-based constants; contract changes lacking a compatibility strategy/migration/verification are blocked by default.

## Gate 1 | Bridge HTTP contract
`/dsh-go/v1/*` routes: path, method, auth (request rejection such as `connection.requestRejection`), status codes, JSON shape and version field, and error codes (e.g. `unavailable`).
Blocking: one side changes a route/shape/error code while the other side is not synchronized; no version migration; tests do not cover rejection, not-connected, and host-rejection paths.

## Gate 2 | Client public API
Signature/semantic changes to the public exports of `packages/dsh_client` (carrier, mux, SessionDeletionApi, etc.) require compatibility or migration; new capabilities must have corresponding tests; must not bypass the carrier and open a new HTTP client directly just because the App side needs it.

## Gate 3 | Three-state capability status
Host capabilities such as session deletion must distinguish unknown / supported / unsupported: not connected and mux not ready are unknown and must not be collapsed into a bool; UI copy must map exhaustively; show "unsupported" only when the host explicitly answers; re-probing must be possible after mux is ready.

## Gate 4 | Runtime patches and pins
Patches in `runtime/patches/` stay in sync with `pins.json` (including `targetSets`); patches must still apply after engine version changes; HarmonyOS patches must not change Android runtime bytes; writes, locks, tombstones, and derived-state cleanup introduced by patches have Node test coverage (do not create new per-patch `docs/maintenance/` contracts).

## Gate 5 | l10n, doc sync, and cross-platform channels
`app/lib/l10n/parts/*_zh.arb` and `*_en.arb` are synchronized, and `l10n_merge.py --check` passes; `docs/guide/` (including `harmony/`) stays in sync with the App's built-in skills (`guide_sync.py --check`); `README`/`CONTRIBUTING`/`SECURITY` are synchronized between Chinese and English; `python3 tooling/check_docs_hygiene.py` passes; new or modified shared Flutter platform channels must be cross-checked against `tooling/ios/CHANNEL_COVERAGE.md` and `tooling/ios/test-channel-contract.py`.

## Gate 6 | Plugin SDK consumption surface
The public API of `sdk/plugin-kit`, skill inputs, and generated artifacts are synchronized (`sync-skill.mjs --check`); when type-check dependencies are missing, do not record a skip as a pass.

## Burden of proof for gate self-modification
If an implementation and its protection gate are changed together, list the old gate's results against the bad implementation and the exact set that the new gate expands/narrows; prove with an independent oracle that no backdoor was opened, and prove that the CI/aggregation chain actually executes; the existence of scripts and green CI are both insufficient.
