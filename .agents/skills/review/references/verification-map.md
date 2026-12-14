# dsh-Go verification mapping
First read the current CONTRIBUTING.md's 'Common checks', tooling scripts, and.github/workflows; this table only selects methods; for drift, rely on the repository source of truth and record it in the report.

## No fabrication
Record only commands actually run, exit codes, SHAs, and key output; do not write something that should pass as having passed. When equipment/dependencies/engine are missing, write 'not run' and the reason.

## Minimum general gates
Select based on the change surface; pure documentation/pure workflow changes are triaged per the contribution guide, not mechanically run in full.

## Change surface → verification category
| Change surface | At minimum verify |
|---|---|
| app/lib UI/state/Riverpod | `(cd app && flutter analyze)` + focused `flutter test test/<related>` |
| app UI copy ARB | `python3 app/tool/l10n_merge.py --check` |
| packages/dsh_client protocol/API | `(cd packages/dsh_client && dart analyze && dart test)` |
| packages/dsh_remote transport | `(cd packages/dsh_remote && dart analyze && dart test)` |
| packages/dsh_tavern tavern engine | `(cd packages/dsh_tavern && dart analyze && dart test)` |
| runtime/bridge routing and deletion logic | `node --test runtime/tests/*.test.mjs` |
| runtime/patches | pins (including `targetSets`) sync check, `python3 -I runtime/tests/test_patch_dsh.py`, corresponding node tests |
| sdk/plugin-kit | `(cd sdk/plugin-kit && npm test)` + `node sdk/plugin-kit/scripts/sync-skill.mjs --check` |
| docs/guide user guide | `python3 app/tool/guide_sync.py --check` |
| documentation entry points, design draft registry, and comment links | `python3 tooling/check_docs_hygiene.py` |
| iOS platform channels and project ownership | `python3 -B tooling/ios/test-channel-contract.py` |
| HarmonyOS ArkTS / runtime gates | `tooling/ohos/check-arkts.sh --sdk <SDK> --hms-stubs` / `bash tooling/ohos/run-gates.sh` |
| tooling/ build scripts | `tooling/build-apk.sh` (when the environment allows) or static review |
|.github/workflows, pr-intake | permissions, fork trust, fail-open, path filtering, action versions |
| maintenance skills.agents/skills/ | frontmatter, relative references, script self-test |

Search for specific script names in the current package manifest/contribution guide; do not guess from the table.

## Selection algorithm
In order: enumerate behaviors/owner/public contracts/user-visible surfaces from the diff → for each, find the nearest existing regression → check CI/aggregate invocation or explicitly supplement local evidence → start with the smallest focused run, then expand aggregation based on failures/risk → for real-device/platform-sensitive areas, supplement with actual drills (desktop green is insufficient) → report categorized as static proof/automated regression/manual drill/not executed.

## Untrusted fork execution gate
If external PRs are accepted again in the future: any command at head may execute scripts or build configuration modified by contributors. Default to static; require explicit user permission, isolate the worktree/container, have no repository secrets/production credentials, use only minimal read-only credentials, and limit network/CPU/memory/disk/time.

## Anti-false-green checks
### Bad baseline
A regression must fail against the unfixed implementation; prefer an isolated tree with a reverse patch or minimal fault injection that breaks the protected invariant; do not break the shared tree, and do not use destructive reset rollback.

### Independent oracle
The oracle does not compute expected values with the same helper as the implementation, does not copy the implementation, and does not compare against itself from the same source; it must not be always true/only verify that a symbolic string exists, and must not use localized copy/random content/loose substrings in place of structural assertions; event/exports/features allowlists are compared directly against the official/target full set; field allowlists are compared directly against the real response.

### Real path
As designed by the script, import real source code or clean build artifacts and exercise the real registration/invocation/teardown paths; mocks replace only uncontrollable external boundaries; read/write in an isolated temporary directory and restore env/listener.

### CI wiring
The existence of a script does not prove protection: it must be actually referenced by a workflow/package script, path filtering must not skip it incorrectly, it must fail closed when upstream is failed/cancelled/empty output, and the latest head checks must be non-empty and match the current SHA.

## Report record template
| Command/verification | Type | SHA | Result | Notes |
|---|---|---|---|---|
| `...` | static / regression / manual | `...` | exit / pass / fail / blocked | failure attribution, environment, covered invariants |

Report statically determined blocking mechanisms directly; do not hide them behind 'suggest rerunning tests'; tests are used to prove the impact/fix.
