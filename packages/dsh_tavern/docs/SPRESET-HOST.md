# SPreset and Helper App host wiring contract

Defines the protocol boundary between `package:dsh_tavern` (`lib/src/spreset.dart`, `engine_spreset.dart`, `engine_helper_*.dart`) and the Flutter/WebView host page. Referenced by `packages/dsh_tavern/pubspec.yaml`.

## 1. SPreset host interface and same-page requirement

Existing `TavernScriptHost` additionally implements `TavernSPresetScriptHost` (`evaluateSPreset` / `releaseSPresetSession`) and optional `TavernSPresetRequestObserver` (`observeSPresetRequest`), still injected via `engine.scripts.attachHost(host)`.

- **Same-page persistent Realm**: The App mounts `assets/spreset_page_runtime.js` into the persistent WebView page where user scripts actually run (sharing `localStorage` and `TavernHelper`/`SillyTavern` facades); creating a new blank page or isolated iframe for each evaluation is prohibited.
- **JSON evaluation protocol**: `request.toJson()` carries `requestId` (returned as-is in the response), `chatId`, `generationId`, `sessionScope` (a unique prefix for each generation instance; a reusable `generationId` must not be used instead), `sessionId` (after generation ends, call `releaseSPresetSession` with this key to release state), `stage`, `identifier`, `kind`, `source`, `cacheKey`.

## 2. Helper generation bridge protocol

After the App waits for the `GENERATION_REQUESTED` listener to complete, it constructs `TavernHelperGenerateRequest.fromJson` or `TavernHelperRawRequest.fromJson` with the final config, and calls `bridge.generate` / `bridge.generateRaw` respectively (the entry point deep-copies the config and preserves the Helper subtype marker; it must not degrade to a plain `TavernScriptGenerateRequest`).

| Field | Contract |
|---|---|
| `generation_id` | If non-empty, use as-is; otherwise generate a new ID; reject duplicate active IDs; an old ID that has been cancelled but whose carrier has not been drained may be reused, with finalization verified by record identity |
| `user_input` | Defaults to empty string; single-pass base macro → prompt USER regex (skips writeBack); if empty, falls back to `send_if_empty.trim()` |
| `should_stream` / `should_silence` / `should_return_reasoning` | All default to `false`; `should_return_reasoning` only changes the return shape and does not disable model reasoning |
| `max_chat_history` | `'all'` or a finite integer; controls the actual number of history entries included |
| `custom_api` | Per-request override of routing and provider parameters; does not affect global settings |

## 3. Image stage and failure classification

- The host must distinguish image preprocessing failures, single-image/total budget overruns, and transport errors; it must not conflate them or fake success.
- In `raw` mode, the admission of an explicit `user_input` array and the handling of a top-level array solely via `history` remain strictly separated, to avoid role misalignment or loss of multimodal blocks.

## 4. PromptManager and `separate_chat_history` topology

- Saving and consumption of `separate_chat_history` are strictly bound to the current request topology and isolated from conditional post-processing and the `raw` path; `partial` / `dryRun` do not pollute persistent state or consume real quota.
- For upstream behavior references and the source-byte verification checklist, see [HELPER-GENERATION-SOURCES.json](HELPER-GENERATION-SOURCES.json) and [../tool/st_differential/README.md](../tool/st_differential/README.md).
