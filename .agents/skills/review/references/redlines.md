# dsh-Go Repository Red Lines
The source of truth is the full text of AGENTS.md and CONTRIBUTING.md on the current target branch; this table is not exhaustive. Severity levels are defined by this skill's policy; the repository text only defines obligations.

## 1. Separate Source and Generated Artifacts｜❌
Only modify the source of truth; do not hand-edit generated artifacts: `app/build/`, `.dart_tool/`, l10n generated output, guide sync results, `replay_viewer.g.dart`. After modifying `app/lib/l10n/parts/*_zh.arb` / `*_en.arb`, run `python3 app/tool/l10n_merge.py`; after modifying `docs/guide/`, run `python3 app/tool/guide_sync.py`; after modifying plugin skill inputs, run `node sdk/plugin-kit/scripts/sync-skill.mjs`. Any mismatch between generated artifacts and inputs is blocking.

## 2. Keep Engine Patches and Pins in Sync｜❌
Patch files in `runtime/patches/` and `pins.json` (including `targetSets`) must stay in sync; do not hand-edit vendor artifacts covered by patches; HarmonyOS changes must not alter Android runtime bytes; when upgrading the engine version, patches must still apply. Check pins, patch contents, and the runtime startup path.

## 3. The Bridge Protocol Has Only One Source of Truth｜❌
The request/response shapes and error codes (such as `unavailable`) for `/dsh-go/v1/*` routes are defined by `runtime/bridge/dsh-go-bridge/`; the app side (`packages/dsh_client`, `app/lib/state`) only consumes them and must not create parallel definitions. Changing one side requires syncing the other side and the tests.

## 4. Dangerous Operations Must Follow the Host's Response｜❌
For operations such as deleting sessions, permissions, and credentials: capability/failure must be based on the actual response from the host/engine, not impersonated by local inference; failures must return stable error codes and must not be silently swallowed. Unknown capability must not be treated as "unsupported".

## 5. Single State Owner｜⚠️/❌
The autoDispose lifecycle of Riverpod providers, mux generation, and ownership of connection objects must be clear; asynchronous callbacks must not revive destroyed state; when switching hosts/connections, old objects must be retired.

## 6. Keep Bilingual Copy in Sync｜⚠️
`app/lib/l10n/parts/*_zh.arb` and `*_en.arb` must stay in sync; the Chinese and English versions of `README`, `CONTRIBUTING`, `SECURITY`, and `docs/guide/` must stay in sync; aim for semantic equivalence, not word-for-word translation.

## 7. Credentials and Privacy｜❌
Do not log/echo/persist complete API keys, tokens, cookies, or login state; manually review diagnostic bundles and logs before sending them out; automatic redaction is not a guarantee.

## 8. Git Safety｜❌
Stage only explicit paths; do not use `git add.`/`-A`; do not use stash to hide others' changes; do not force push main or rewrite shared history unless the user explicitly requests it; after rewriting, affected branches and PRs must be rebuilt; do not commit/push/tag/release unless requested.

## 9. Build and Real-Device Contract｜⚠️/❌
APK builds must go through `tooling/build-apk.sh`; Flutter widget tests require an engine for the corresponding architecture; changes to phone control/PRoot/direct launch/update installation must be verified on a real device; desktop results cannot substitute. Claiming to have run a command that does not exist is blocking.

## 10. Scope and Documentation Discipline｜⚠️/❌
One PR, one topic; do not include unrelated formatting, dependency upgrades, upstream sync trees, or local configuration; strictly prohibit committing ownerless process `.md` files (single-patch `docs/maintenance/` contracts, progress diaries, wave notes, `docs/_wip/`) or breaking the `tooling/check_docs_hygiene.py` gate. Crossing into changes that cannot be reliably reviewed/rolled back, or violating CI documentation gates, is marked ❌; a small amount of independently removable churn is marked ⚠️.