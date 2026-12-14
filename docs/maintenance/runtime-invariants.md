# Engine and Runtime Cross-Layer Invariants

Summarizes persistent runtime invariants that span the App, Bridge, engine patches, or container layers; before changing the corresponding modules, check the contracts on both sides.

## 1. Turn Boundary for Companion Screen-Viewing Lines Entering the Host Session

Corresponding patches: `companion-screen-lines.diff`, `companion-screen-lines-rpc.diff`; shared bridge service: `dshGoCompanionScreenLines` (shared by HTTP and Relay RPC).

- **Purpose and protocol entry points**:
  - Used only in full mode to record already-spoken screen-viewing lines into the bound Session's formal assistant history; it is not treated as user input, does not execute tools, and does not trigger a new model request; lightweight mode does not use this path.
  - HTTP/SSH goes through the bridge HTTP route; Relay goes through the new branch `kind: "companion-screen-line"` of the `SessionPromptRequest` discriminated union (carrying only `sessionId/id/text/saidAtUtc/source`), and the Gateway enforces that the actual `Peer` is the owner (must not substitute `principalOf(...) === undefined`).
- **App send order and deduplication**:
  - Within the same visit generation / host / client / bound Session, append serially after the previous send Future; each line is first written to the phone's local record, exceptions are swallowed and not retried, and after switching host/role/binding, unsent old lines are discarded directly.
  - Before the first full binding, only snapshot at most 8 consecutive unbound `screen::UUID` lines within at most 30 minutes immediately before the first real user input; `preparePhone` must first be completed by `beforeDeliver` of the real request, then append the lines one by one, and finally release the user message (appending first causes `memory-context-stale` 409).
  - The "Restart" action and creating a new Session attempt `POST /dsh-go/v1/companion/phone-memory/bind` (`sessionId/archiveId/controlRevision/historyAfterSeq`) before publishing, and save the phone-source cutoff sequence number in the binding to prevent unbound `screen::` lines from the old room from leaking into the new room; restart first creates and saves a new binding, then archives the old Session.
- **Engine write boundaries and return states**:
  - `dshGoAppendScreenLine(line)` returns `{ok: true, status}`: `appended` (idle, synchronously persisted via `runMaintenance`), `queued` (while running, put into an in-process Map; not a persistence receipt), `duplicate` (deduplicated by `screen:` id), `dropped` (preset/ownership/lifecycle/write conditions invalid or failed; no retry).
  - `dshGoDrainScreenLines()` must synchronously complete the log append and start `sessions.flush()` (the driver boundary hook does not await flush, to avoid interleaving between draining and the next inbox claim); it can write only when `turnBoundaryOf(session).openTurnStartSeq === null`, `inbox.claimed` is empty, and the preset is still `dsh-go-companion-full`.
  - Each line is written as a complete JSONL envelope in ascending `saidAtUtc` order: `turn/start` → `step/start(1)` → (add `createSystemMessage('')` when surface is empty) → `assistant/message(surfaceOp: 'append')` → `step/end` → `turn/end`.
- **Verification**: `DSH_PREFIX=<prefix> node --test runtime/tests/companion-screen-lines.test.mjs runtime/tests/companion-prompt-context.test.mjs`, `packages/dsh_remote/test/remote_client_test.dart`, `app/test/companion/companion_agent_visit_test.dart`.

## 2. Scheduled Task Confirmation Boundary (Assistant Tool vs UI Remote)

- **Rules** (consistent with official KH Go `0.2.2-rc.1`):
  - **With `actor` (assistant tool `schedule_create` / modification)**: the complete task must first be confirmed by the user before entering serial submission (the write queue is not held while waiting for confirmation); rejection, cancellation, timeout, service stop, or no confirmation UI means it is not saved; approval covers only this change; subagents are rejected in `runForCaller`.
  - **Without `actor` (UI via Remote `schedule.create` / `edit` / `run`)**: no confirmation is shown and it is submitted directly; it shares deletion admission, target, future-time, and `expectedUpdatedAt` conflict validation with the assistant path.
- **Rationale**: Web credentials are in plaintext at `~/.dsh/.credentials.yaml`; a local process that can directly call Remote can likewise answer the confirmation via `$events/result`. Adding confirmation to the no-actor path cannot stop credential holders and would also break direct saving from the official page.
- **Verification**: `DSH_PREFIX=<prefix> node --test runtime/tests/schedule-authorization.test.mjs`, `runtime/tests/schedule-remote-origin-live.mjs`, `runtime/tests/schedule-tool-web-live.mjs`.

## 3. tawcroot Phone Storage Binding Boundary (`runtime/tawcroot/bind-aware-oracle.diff`)

- **Trigger condition**: when authorized phone storage is bound to `/sdcard`, `/root/phone-storage` is a symlink pointing to it, and the same-named `/sdcard` inside the rootfs has a leftover non-searchable placeholder directory (such as a mode `000` glue directory left by an abnormal PRoot exit), the original `prod_readlink` pre-resolution returns `EACCES`.
- **Invariant**: when `prod_readlink` encounters an activated binding target or a subpath thereof, it stops querying the rootfs shadow, retains the suffix along the existing ENOENT stop branch, and lets the final binding route select the fd and perform the read-only check; it does not add bindings and does not change `NOFOLLOW/lstat/readlink` or permission semantics.
- **Build and verification**: when updating the upstream tawc pin, recheck the uniqueness of all old blocks; the manifest `sourcePatches` records the local diff paths and SHA256 in order.
  - `python3 -m unittest discover -s runtime/tests -p test_tawcroot_build.py`
  - `python3 runtime/tawcroot/build.py --archive <pinned-tawc.zip> --offline --ndk <ndk-path>`
