# Upstream Model Provider Compatibility Patches and Boundaries

Summarizes the long-lived compatibility contracts in the KH Go engine for upstream model services and SDKs (`@earendil-works/pi-ai`, `@deepseek-ai/dsh-llm-deepseek`). Each patch corresponds to the `runtime/patches/` shared chain (registered identically on Android and OHOS) and to a test of the same name; without a real `DSH_TEST_PREFIX` / `DSH_PREFIX`, unit tests are skipped and must not be counted as passing.

## 1. Bedrock Converse cache usage evidence (`piai-bedrock-usage-evidence.diff`)

- **Contract**: AWS Bedrock Converse `metadata.usage.inputTokens` excludes cache reads/writes; total input is `inputTokens + cacheReadInputTokens + cacheWriteInputTokens`.
- **Behavior**: In `observedPiUsage`, pass `metadata.usage`'s `inputTokens`, `outputTokens`, `cacheReadInputTokens`, and `cacheWriteInputTokens` through via `field()` to `reported`; explicit `0` is preserved, missing optional fields remain missing, and there is no double-counting from `totalTokens` or `cacheDetails`.
- **Verification**: `DSH_TEST_PREFIX=<prefix> node --test runtime/tests/piai-bedrock-usage-evidence.test.mjs`.

## 2. Bailian / Qwen Chat system message role (`piai-dashscope-system-role.diff`)

- **Contract**: Bailian and Qwen OpenAI Chat Completions endpoints require the system message role to be `system` (reject `developer`); for models that declare reasoning capability (`reasoningEfforts`), automatic `supportsDeveloperRole` must be disabled.
- **Match scope** (HTTPS default port; case-insensitive, and explicit `:443` is equivalent):
  - `/compatible-mode/v1` (optional trailing `/`): `dashscope.aliyuncs.com`, `dashscope-intl.aliyuncs.com`, `cn-hongkong.dashscope.aliyuncs.com`, `maas.qianwenaiapi.com`, `cn-beijing.maas.qianwenaiapi.com`, `{workspace}.{region}.maas.aliyuncs.com`.
  - `/v1` (optional trailing `/`): `coding.dashscope.aliyuncs.com`, `coding-intl.dashscope.aliyuncs.com` (Coding Plan).
- **Boundary**: An explicit `model.compat.supportsDeveloperRole` always overrides automatic determination; the Responses protocol, non-default ports, HTTP, and other domains/paths are unaffected.
- **Verification**: `DSH_TEST_PREFIX=<prefix> node --test runtime/tests/piai-dashscope-system-role.test.mjs`.

## 3. Gemini OpenAI-compatible endpoint tool-call signatures (`piai-google-tool-signature.diff`)

- **Contract**: When streaming tool calls from Google's OpenAI-compatible endpoint, store the first non-empty string `extra_content.google.thought_signature` as-is in `thoughtSignature` (persisted by KH Go `replayState`).
- **Replay boundary**: When replaying to the same Google endpoint, restore signatures per call; parallel calls without signatures remain unchanged; retain pi-ai's recognition of legacy OpenAI encrypted reasoning details to avoid cross-endpoint misassignment. Old history whose signatures are already lost is not backfilled.
- **Verification**: `DSH_TEST_PREFIX=<prefix> node --test runtime/tests/piai-google-tool-signature.test.mjs`.

## 4. Mistral native endpoint optional `store` field (`piai-mistral-openai-store.diff`)

- **Contract**: Only for custom OpenAI Chat Completions requests to `https://api.mistral.ai/v1` (optional trailing `/`, default port), set automatic `supportsStore` to `false` to prevent the server from rejecting `body.store: false` with 422.
- **Boundary**: An explicit `model.compat.supportsStore` takes precedence; do not extend to `/openai/v1/chat/completions` or other proxies, and do not modify other fields or addresses.
- **Verification**: `DSH_TEST_PREFIX=<prefix> node --test runtime/tests/piai-mistral-openai-store.test.mjs`.

## 5. Filling in missing tool-call IDs (`piai-tool-call-id.diff`)

- **Contract**: When a custom OpenAI-compatible service reaches end of stream without providing a tool-call `id`, supply `call_<epochMs>_<contentIndex>` at the `toolcall_end` exit of the shared pi-ai adapter `toStreamChunks()`, ensuring that `tool/call` and `tool/result` `toolCallId` in JSONL V4 are non-empty and match.
- **Boundary**: Normal IDs subsequently supplied in the stream are unaffected; old logs already written incorrectly are not repaired.
- **Verification**: `DSH_PREFIX=<prefix> node --test runtime/tests/piai-tool-call-id.test.mjs`.

## 6. Request projection for history with empty tool names (`empty-tool-name-replay.diff`)

- **Contract**: When history contains a call whose tool name is exactly `""` and a paired error result, project the empty `name` / `toolName` as `"unknown"` only at two send exits:
  - pi-ai `model.api === "openai-completions"` send context;
  - DeepSeek Messages `assistant -> tool_use` projection.
- **Boundary**: Non-empty names are not trimmed/rewritten; call IDs, arguments, error bodies, persistent logs, and `replayState` remain unchanged, and no new tools are registered or executed.
- **Verification**: `DSH_TEST_PREFIX=<prefix> node --test runtime/tests/empty-tool-name-replay.test.mjs`.

## 7. DeepSeek Messages valid refusals and unnamed error frames

- **`deepseek-refusal.diff`**: Classify `message_delta.stop_reason === "refusal"` as `kind: "error"` + `LlmError(code: "REFUSAL")`; emit final `usage` before `finish`, do not attach a successful `replayState`, do not trigger `auth.onRequestError`, and do not retry by default; other unknown reasons still throw `MALFORMED_RESPONSE`.
  - Verification: `DSH_PREFIX=<prefix> node --test runtime/tests/deepseek-refusal.test.mjs`.
- **`deepseek-unnamed-stream-error.diff`**: For data frames with no SSE `event` name and JSON lacking a top-level `type` but containing an `error.message` string, hand them to `providerError` before `parseSse`'s type validation (default category `SERVER`; `AUTH`/`QUOTA`/`RATE_LIMIT` still take precedence), preserving the server error text.
  - Verification: `DSH_PREFIX=<prefix> node --test runtime/tests/deepseek-unnamed-error.test.mjs`.

## 8. Manual CLI gate for custom OpenAI Responses routes

- **Entry point**: `DSH_PREFIX=<prefix> [DSH_EVIDENCE_DIR=<empty-dir>] node runtime/tests/piai-responses-cli-live.mjs`.
- **Checks**: Synthesize Responses SSE via local loopback, covering fragmented function call arguments → real `todo_write` tool execution → strict `call_id` matching for continuation-round `function_call` / `function_call_output` → normal completion (including 60s watchdog cleanup; not part of default CI).