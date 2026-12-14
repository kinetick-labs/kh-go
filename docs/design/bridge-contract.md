# Bridge HTTP contract: errors and capability negotiation

The bridge continues to use `/dsh-go/v1`. After authentication, `GET /dsh-go/v1/capabilities` returns the protocol major version, bridge implementation version, and implemented route families; `HEAD` returns the same response metadata without a body. Clients compare parseable protocol by `v`; `bridge` is for diagnostics only and must not be used to infer permissions or whether a resource exists.

## Response

```json
{
  "v": 1,
  "bridge": "0.4.0",
  "capabilities": [
    "inventory", "occupancy", "native-ui", "native-stream",
    "native-media", "native-files", "plugin-config", "session-deletion",
    "companion", "companion-prompt-context", "companion-recall", "companion-signals",
    "speech", "exec-hosts"
  ]
}
```

`bridge` is provided by the bridge's package.json; the example value is not a compatibility threshold. The capability list is a fixed declaration of the current implementation; new names can be ignored by old clients, and existing names do not change meaning. A missing protocol response differs from `capabilities: []`: the former is an old bridge or failed negotiation, while the latter explicitly declares no capabilities.

| Capability | Implemented route families |
|---|---|
| `inventory` | GET/HEAD `/inventory` |
| `occupancy` | POST `/occupancy` |
| `native-ui` | `/contributions`, `/views/...`, `/invoke`, `/assets/...` |
| `native-stream` | WS `/stream`; still requires hello/welcome negotiation on the current connection |
| `native-media` | `/media/...`; still requires a valid media lease |
| `native-files` | `/files/{request}/upload`, `/complete`; still requires the current file-selection request |
| `plugin-config` | `/plugin-config`, `/plugin-config/{entryId}` |
| `session-deletion` | `/sessions/deletion`, `/sessions/delete` |
| `companion` | companion status, events, memories, context, export, screen-lines |
| `companion-prompt-context` | `/companion/prompt-context` |
| `companion-recall` | `/companion/recall` and bind/revoke/bindings |
| `companion-signals` | `/companion/signals`, `/companion/signals/stream` |
| `speech` | `/speech`, `/speech/tts`, `/speech/asr` |
| `exec-hosts` | GET/HEAD `/exec-hosts`; WS `/exec-hosts/channel` also requires the local App channel to be enabled |

Capabilities only indicate that protocol code exists. Before deletion, you must re-read `/sessions/deletion` and obtain `supported: true`; recall, signals, media, and files continue to check their existing runtime state, user consent, ownership, and current generation. The fixed list neither authorizes deletion nor indicates that any plugin is already enabled. Both GET and HEAD go through the existing Connection authentication and Host/Origin guard, responding with `Cache-Control: no-store`; other methods are 405 `method-not-allowed`.

## App exec-host channel

Only when the local profile enables the upstream `@deepseek-ai/dsh-client-ui-exec-host` suite and sets the bridge config `appExecHosts` to `true` will the SSH computers saved by the App be registered into the upstream `execHosts`. The bridge does not enable this channel by default; remote KH Go still uses the upstream SSH config provider. The App uses the HTTP carrier of `localConnectionProvider`, and the target must be loopback; the phone host list is not sent along with the currently selected remote KH Go connection. Android and OHOS automatically subscribe to the channel via `app/lib/app.dart` from `app/lib/state/exec_host_bridge_state.dart`; iOS does not enable it automatically. The channel follows the foreground lifecycle: entering hidden/paused/detached closes the WS and winds down SSH jobs held by the App, and returning to the foreground re-handshakes, syncs the host list, and does not replay old commands. OHOS's existing remote-connection background service does not keep this channel alive; closing the SSH channel does not prove that the remote process has exited.

`GET /dsh-go/v1/exec-hosts` returns `{v:1,enabled,available,connected,hosts}`. `enabled` is the local channel configuration, `available` means the local channel is enabled and the upstream registry service exists, and `connected` means the App channel is online; none of the three means a particular computer is connected. Each host contains only `id,name,host,port,user,hostKeyType,hostKeyFingerprint,handle`, plus the existing `phase,error`. The exec-host handle is `app-ssh-<saved-id>`. The existing `execHostOption/*` interfaces handle computer selection, directory browsing, and writing the session working directory; no second business RPC set is added.

WS `/dsh-go/v1/exec-hosts/channel` requires both a Host owner and a loopback TCP source, uses the current carrier authentication, and does not accept query tokens. When the owner is revoked, the bridge is uninstalled, or the channel changes generation, old connections are closed. The server first sends `{v:1,type:"ready"}`; the App then sends the seven saved fields above as `{v:1,type:"hosts",hosts:[...]}`, and does not send passwords, private keys, passphrases, or attach tokens. Hosts missing a confirmed fingerprint can appear in the list, but must be confirmed back in the App before connecting; if the fingerprint changes during handshake, the connection is rejected and the new fingerprint is not automatically accepted.

| Message | Direction | Fields and semantics |
|---|---|---|
| `open` / `opened` | bridge→App / App→bridge | `id,hostId,command` / `id`; one id corresponds to one SSH exec channel |
| `stdin` / `stdout` / `stderr` | stdin bridge→App, the rest in reverse | `id,seq,data`; data is base64, at most 32 KiB of raw bytes per frame, and seq increments from 0 per stream |
| `ack` | receiver→sender | `id,stream,seq`; each stream has only one unacknowledged frame; data is acknowledged after entering the backpressure-constrained consumption pipeline |
| `eof` / `cancel` | bridge→App | `id`; after draining received input, close stdin / cancel the current channel; do not replay commands |
| `exit` | App→bridge | `id,code,signal`; reported after stdout and stderr are drained and the SSH session completes; unknown exit code is null |
| `error` | App→bridge | `id,code,message`; returns only stable codes and neutral text; raw credential exceptions are not passed through |
| `status` | bridge→App | `hostId,phase,error?`; distinguishes connecting from preparing; an open SSH exec does not mean the daemon is ready |

stdin ACKs may arrive before the entire frame has been sent; the sender waits for an ACK frame by frame, keeping SSH uploads and pending input bounded. An ACK does not mean the remote process has read the data. SSH EOF is sent after all input is drained and does not consume data-window credit. The App reports the SSH raw exit signal name; at the official subprocess seam, the bridge normalizes standard signals to Node names such as `SIGTERM`, while unknown extended signals remain null.

Old channels are reclaimed when the saved address, user, port, fingerprint, or host deletion changes; disconnection, the app going to the background, and owner revocation also reclaim them. Reconnecting only syncs the host list and does not replay open. Cancellation only promises to reclaim the App-managed SSH channel; it does not promise termination of descendant processes that have detached on the remote side. If no observable completion result is received, the call fails; it must not fabricate exit 0. The upstream SSH provider's managed Node, daemon, protocol, and hash verification continue to use the official implementation; the bridge provides App byte transport only within that provider's public subprocess service scope.

Merely changing the display name does not cancel a running command. The rc.1 registry has no public in-place rename interface, so the name of an existing registration is refreshed the next time the App channel or registry service is remounted; the saved list still uses the new name immediately. Updating a password or private key follows the App's existing SSH semantics: the next authentication reads the new credential, and authenticated connections are not interrupted by changes to global account or model settings.

The transport error codes are `EXEC_HOST_APP_OFFLINE`, `EXEC_HOST_SSH_CONNECT_FAILED`, `EXEC_HOST_SSH_AUTH_FAILED`, `EXEC_HOST_SSH_HOST_KEY_UNTRUSTED`, `EXEC_HOST_SSH_HOST_KEY_CHANGED`, `EXEC_HOST_SSH_CHANNEL_CLOSED`, `EXEC_HOST_SSH_HOST_REMOVED`. Upstream bootstrap phases keep their own error codes. The App's `execHostBridgeStatusProvider` provides the phase by saved SSH id; whether final selection or browsing succeeds is still determined by the upstream RPC result.

## Screen lines

`POST /dsh-go/v1/companion/screen-lines` accepts only a Host owner, and the target must be a session with the full companion preset. The request is `{sessionId,id,text,saidAtUtc,source:{provider,model}}`; `id` uses the `screen:<sessionId>:<uuid>` from when the phone actually displayed it, the time is UTC milliseconds of when the line was originally spoken, and the model source comes from the actual request that generated that line.

The engine deduplicates by line id and appends a normal assistant record after the current turn ends and before the next turn reads history. The session format requires a complete turn/step envelope; therefore each line occupies one turn and step in a record, but does not start a model request or construct a user message. The original speaking time is stored in `data.saidAtUtc`, while the log's own `event.time` remains the actual submission time. Compression and history windows use the existing message rules.

The success response is `{ok:true,status}`, where status is `appended`, `queued`, `duplicate`, or `dropped`. The queue exists only within the current engine process; the App delivers once, and disconnections or failures of the old interface end silently without replay. A new bridge encountering an engine without the append interface installed returns 503 `companion/screen-lines-unavailable`. The App does not send a separate capability or version probe for this. Full mode no longer sends temporary `screen` context events, and the original `screenEvents` declaration is removed; lightweight mode's local event behavior is retained.

This HTTP route follows the existing carrier scope: local and SSH reachable. Non-HTTP carriers use the existing independent type branch of `session/prompt`, with wire args `{request:{kind:"companion-screen-line",sessionId,id,text,saidAtUtc,source:{provider,model}}}`, without a normal prompt's `requestId`, `mode`, or `content`. The actual codec of an old engine rejects it before dispatch because these three required fields are missing; you cannot simply attach a screen marker to a valid normal prompt, because the old codec discards unknown fields and continues to accept user input.

The new branch accepts only a real `ctx.invocation.peer.principal.kind === "owner"`; provenance in the request does not grant permission, and direct internal calls without an invocation are not treated as owner either. HTTP and RPC share the `dshGoCompanionScreenLines` service, full companion preset validation, and the original Agent queue. Normal queue/steer prompts keep their original path. RPC success returns only the existing `{accepted:true}` as acknowledgment that this request was processed; it does not promise that the line has been persisted. Rejections from old endpoints or disconnections are ended silently by the App's existing line-delivery branch; they do not fall back to a user prompt or command and are not replayed across reconnects.

The Relay carrier in this repository already sends these args through the original `harness.remote.call` envelope and does not add a whitelist endpoint. Local verification covers the real codec, Gateway, SessionController, Agent, and Dart tunnel; end-to-end verification with an external Relay Host is **NOT_RUN**. It still requires the external Host to pass the request unchanged into a new engine and provide a real owner Peer; the behavior of this repository's fake Host cannot prove that an external plugin already supports it.

## Error shape

Bridge business errors use `{error:{code,message}}`. The existing `v` is retained; the safe field path for plugin-config is `error.path`. Existing stable error codes, HTTP statuses, and the session and companion namespaces are unchanged. The bridge's overall fallback for unknown routes is 404 `route-not-found`; missing resources within a route continue to use the original codes such as `not-found` and `entry-unavailable`.

Clients read the nested `error` first, then fall back to the old flat `{code,message}`. Text or HTML still maps to `dsh-go/http-<status>`; HTML is not directly treated as a display message.

Generic authentication rejections retain their original transport shape. The bridge's own HTTP and stream upgrade accept only a Host owner; a new host uses the authenticated Peer passed in by WebServer, and companion nested routes reuse the same identity while continuing to check revocation and connection close, without re-entering another plugin's authentication service. Hosts that use the public `connection.admit()` and have removed the old `requestRejection()` have route authentication performed by WebServer, and inventory's `routeGuardMode` is `native`; old hosts continue to use the patch or the bridge's route guard. `routeGuard` is still measured by an unauthenticated probe. The upstream webserver may reject before the bridge, and `zzzz-plugin-config-readability.diff` can still answer the old flat `host-unavailable` 503; the bridge's own unavailable response is nested. "Business error unification" must not be interpreted to mean that every response from a reverse proxy or upstream guard must have an `error`.

## Client entry points and 404

`DshGoApi.readDshGoBridgeCapabilities()` returns `DshGoBridgeCapabilities?`. Only a 404 with no machine code or `route-not-found` returns null (old bridge / not negotiated). Non-404s, other machine codes, malformed JSON/fields, and unknown protocol major versions all throw and are not cached as "unsupported". An unknown integer major version produces `dsh-go/unsupported-version`; a missing or invalid `v` is a protocol error. Unknown capability names are allowed to remain, and callers only recognize the names they use.

A successful 200 from `readDshGoContributions` validates an explicit `v:1`; `previous` should come from a previous successful read from the same bridge with the same set of caps, and a 304 returns that object directly without rechecking an already-parsed major version. Success does not first send a capability query, and a higher or lower bridge implementation version does not change v1 parsing.

| contributions result | Behavior |
|---|---|
| 200, `v:1` | Normal return, no extra negotiation |
| 304, with a previously successful read's previous | Returns the same previous object, no extra negotiation |
| 404, nested or flat resource code | Throws the original code, no extra negotiation |
| 404, `route-not-found` | Returns null, no extra negotiation |
| 404, no code; capability response v1 includes native-ui | Throws the original HTTP 404, does not hide an implementation inconsistency |
| 404, no code; capability response v1 does not include native-ui | Returns null, explicitly not declared |
| 404, no code; negotiation endpoint also has no route | Returns null, preserving old-bridge degradation; the meaning is still not negotiated |
| 401/403/5xx during negotiation, other structured 404s, network exceptions, unknown major version | Actual errors propagate upward |

`ClientInventoryApi.readBridgeInventory()` uses the same order for 404, checking the capability name `inventory`: read the nested error first, then fall back to the flat error; resource codes are thrown as `client-inventory/<code>`, preserving message, path, and status; `route-not-found` returns null directly; only a 404 with no code calls the negotiation entry point above. If negotiation explicitly has inventory, it throws `client-inventory/http-404`; only when the capability is absent or an old bridge did not negotiate does it return null. Errors from negotiation itself remain `dsh-go/...` or protocol/transport exceptions and are not rewritten as inventory unsupported.

A successful inventory still sends only one request, and the success model keeps the original read behavior; its non-404 HTTP errors are still `client-inventory/http-<status>`. `readClientInventory()` is a best-effort aggregation interface; when either optional part, boot or bridge, fails, it still lowers the tier; it does not store the failure as "bridge unsupported". Callers that need to distinguish resource errors use `readBridgeInventory()`.

The placeholder table's `bootRev` is the graph of the reporting page, and `currentRev` is the graph when the bridge reads inventory. A legitimate plugin change or an old page that is still open can make the two differ; the bridge keeps the old table and returns `occupancy.stale: true` at the same time. Dart's `BridgeInventory.occupancyStale` preserves that signal; during aggregation, even if the independent `GET /` fails, has not completed, or still obtained an old graph, it must not be reclassified as a fresh table. `stale: false` does not override the client's existing determination of a missing table, missing `bootRev`, or a version different from the page; when an old bridge omits this field, those old criteria continue to apply. This flag describes only the snapshot of this bridge response; it does not guarantee that two HTTP reads are atomically consistent, nor does it add negotiation or retry requests.

Read again each time probing is needed; there is no process-level cache or second connection state machine. `timeout` is the timeout for each HTTP request, not a shared budget for the whole method; on a 404 with no code, at most one additional capability request is made, so the worst-case network wait is close to twice `timeout` (about 16 seconds by default). Success, resource errors, and explicit route absence add no requests. An explicit `route-not-found` is direct evidence that the current request's route is missing, and the current API does not accept a caller-cached negotiation object. Callers holding declarations from another generation should not use old declarations to override current results.

## Bidirectional compatibility between old and new

| Combination | Behavior |
|---|---|
| Old client that supports nested and flat errors + new bridge | Success bodies and existing routes remain compatible; the new negotiation endpoint does not affect old calls |
| New client + v1 bridge without the negotiation endpoint | contributions v1 success works as usual; the negotiation endpoint's old-style 404 returns null; old flat errors can still be read |
| New App + new bridge | `v` determines parseability, and the list determines whether the implementation declares something; resource 404s are no longer generalized as an old bridge |
| New App + Host without a bridge | Can still degrade when both business and negotiation endpoints return old-style 404s; authentication/server errors are not misreported as no bridge |
| New App + unsupported major version | Throws `dsh-go/unsupported-version`; does not apply v1 defaults |
| Non-HTTP carrier | Native API continues to use `dsh-go/unsupported`, inventory continues to use `client-inventory/unsupported`; no bypass connection is created |

The HTTP success body for contributions must explicitly carry `v`; a missing or invalid value is a protocol error. `DshGoContributions.fromJson` is a lenient model reader; default values do not change the HTTP contract. The plugin-config client reads the nested `error` first, then falls back to flat fields; the server does not need to output flat aliases again.

## Caching and contract verification

The negotiation entry point does not cache results. If callers cache the negotiation object, they must manage invalidation by the current Host/mux generation; they must not cache null permanently, nor use declarations from an old generation for a new connection.

`bridge-http-errors.test.mjs` uses loopback HTTP and mocked Cordis/Connection to verify the capability list, consistent GET/HEAD metadata, HEAD with no body, independent dynamic permission interfaces, and the 401/403/503 entry points. `route-guard.mjs` and `native-bridge.mjs` cover the actual Host routing contract. The Dart fake Host covers old bridges, empty capability lists, unknown capabilities, resource 404s, negotiation failures, major-version checks, and the request count for successful reads.
