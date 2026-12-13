# AGENTS.md

dsh-Go: Flutter UI + Dart client + patched DSH engine; Android (PRoot/Kotlin) · iOS (NodeMobile/Swift) · HarmonyOS (Node/ArkTS).
**Entry points**: Architecture [`docs/architecture.md`](docs/architecture.md) · Contributing [`CONTRIBUTING.md`](CONTRIBUTING.md) · Platforms [`app/ios/README.md`](app/ios/README.md) / [`app/ohos/README.md`](app/ohos/README.md).

## Agent Workflow

1. **Check the map before reading code**: See the vertical slice table in `docs/architecture.md` §3 to go directly to UI/State/Client/Bridge/native entry points; read only the target source and tests; **source and tests are the source of truth**; do not consult old drafts.
2. **Define non-goals**: minimal changes; do not refactor unrelated code, manually edit generated artifacts, or add guards without a triggering condition.
3. **Validate linked changes**: run vertical-slice validation; if changing directories, channels, protocols, or generation chains, sync `docs/architecture.md` and run `python3 tooling/check_docs_hygiene.py`.

## Frequent Validation (CI checks `.github/workflows/ci.yml` `CI OK`; does not replace real devices)

| Change area | Command |
|---|---|
| Flutter | `(cd app && flutter analyze && flutter test)` |
| Dart packages | `(cd packages/<dsh_client\|dsh_remote\|dsh_tavern> && dart analyze && dart test)` |
| Bridge/Patch | `node --test runtime/tests/*.test.mjs` · `python3 -I runtime/tests/test_patch_dsh.py` |
| Plugin SDK | `(cd sdk/plugin-kit && npm test)` |
| Generation/Gates | `python3 app/tool/l10n_merge.py --check && python3 app/tool/guide_sync.py --check && python3 app/tool/make_replay_viewer.py --check && node sdk/plugin-kit/scripts/sync-skill.mjs --check && python3 tooling/check_docs_hygiene.py` |
| iOS channel | `python3 -B tooling/ios/test-channel-contract.py` |
| HarmonyOS | `tooling/ohos/check-arkts.sh --sdk <SDK> --hms-stubs` · `bash tooling/ohos/run-gates.sh --config <in.json> --out <dir>` |

## Hard Red Lines

- **No external PRs (highest priority)**: Do not accept/merge external PRs; close them and direct people to open an Issue (`.github/workflows/pr-gate.yml`); do not open a PR unless requested.
- **Source and generated artifacts**: Do not manually edit `app/build/`, `.dart_tool/`, `app/lib/l10n/gen/`, `app/assets/skills/*`, `sdk/plugin-kit/types/`, or `replay_viewer.g.dart`; for changes to `app/lib/l10n/parts/*_zh.arb` and `*_en.arb`, `docs/guide/` (including `harmony/`), and `sdk/plugin-kit/skill/`, run the generators; `runtime/patches/` must keep `pins.json` in sync (including `targetSets`); keep `README`/`CONTRIBUTING`/`SECURITY` in sync between English and Chinese.
- **Protocols and dangerous operations**: When changing the client/bridge/plugin, check counterpart compatibility; deleting sessions/permissions/credentials follows the Host; on failure, return stable error codes and do not swallow errors.
- **Three platforms and real devices**: Android control/PRoot/direct launch/update require a real device; if the engine is missing, write "Not running"; for the iOS channel, check `tooling/ios/CHANNEL_COVERAGE.md`; for HarmonyOS, prefer shared UI, use `operatingSystemProvider == 'ohos'` for platform-specific checks (not `androidSystemFeaturesProvider`), do not change Android bytes, write strict ArkTS, and test HMS/background/voice/cards on a real device.
- **Credential privacy**: Do not log/display/store secrets/tokens/cookies/`DSH_OHOS_SIGN`; manually review diagnostic bundles before sending them externally.
- **Git safety**: Fast-forward `origin/main` and create an isolated branch; do not touch others' changes; stage only explicit paths (no `git add.`/`-A`); unless requested, do not commit/push/tag/release or force push `main`; after merging, clean the worktree/branch and fast-forward the main tree.

## Engineering Taste and Preventing Rot

- **Strictly prohibit over-defense and pseudo-rigor**: Trust internal paths already guaranteed by types or upper layers directly; do not add layer-by-layer null fallbacks, fake fallbacks, retries, or redundant state machines; **do not invent strict condition validation, hard range truncation, or 'just in case' robustness guards beyond the requirements**; only do minimal explicit handling at real external boundaries (user input/network/native channel/I/O/security boundary); for state flags, clearly write set/clear.
- **Strictly prevent file bloat; write short, direct code**: Do not cram new logic into existing giant files; split naturally by responsibility (also do not create meaningless hollow abstractions); first take the shortest direct path that works; do not add switches beyond requirements, create ledgers/checklists/reports, or create parallel directories; read real output to determine the root cause (conflicts follow the red lines).
- **Documentation admission**: Abolish the contract of creating `docs/maintenance/` for a single patch (write test header comments + Commit/PR); do not submit process reports/diaries/wave notes (put drafts in `.harness-tmp/` or delete them before merging); register long-term docs under `docs/design/` in `docs/architecture.md` (HarmonyOS in `docs/design/harmonyos/README.md`).
- **Comments**: Write only Why/invariants/pitfalls; no What restatement, wave numbers (`Pro`/`W17`/`STAGE*`/`Phase`/`CR-*`), or dead links.

## Skills

[pr](.agents/skills/pr/SKILL.md) · [review](.agents/skills/review/SKILL.md) · [flutter-motion](.agents/skills/flutter-motion/SKILL.md) · [bug](.agents/skills/bug/SKILL.md) · [audit](.agents/skills/audit/SKILL.md) · [vuln-check](.agents/skills/vuln-check/SKILL.md) (`CLAUDE.md` is a symlink to this file)