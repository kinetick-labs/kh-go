# Native Plugin Protocol v1 (Frozen Draft)

> Frozen on 2026-10-25. For seam and seat planning see [plugin-seams.md](plugin-seams.md); for the external developer guide see `docs/plugins/`.
> Implementation: `runtime/bridge/dsh-go-bridge/` (host-side bridge). Machine-readable: `sdk/plugin-kit/schema/{manifest,contributions,stream,invoke}.schema.json`.
> The view itself (component tree) is not covered here: see `docs/design/native-plugins-views.md` and `sdk/plugin-kit/schema/view.schema.json`. This document only specifies how views are delivered, how large they can be, and how they are updated.
> Changing the protocol: write a line 'NA protocol v1 change:...' in the commit message. Within v1 only **adding optional fields** is allowed; removing fields, changing meaning, or tightening limits all count as v2.
> **v1.1** (2026-10-25, bridge 0.3.0): deferred effects (§4.7)—the handler may return `pending`; the result is later pushed back over the stream connection that originated the tap. All are optional additions; v1 Apps and plugins are unaffected.
> **v1.2** (2026-10-26, bridge 0.4.0): optional capabilities (§11)—limited audio, open-mouth detection, small subtitle channel, floating subtitles. They are enabled only for plugins that declare `capabilities` and for capabilities requested by the App in `features`; when not declared or requested, manifest parsing, route responses, stream messages, and effect validation are byte-for-byte identical to v1.1.

## 0. At a Glance

| Item | Direction | Content |
|---|---|---|
| `package.json` → `dshGo` | Plugin → Bridge | Static manifest: protocol version, display name, icon, `wants`, four kinds of contributions |
| `ctx.dshGo` | Plugin ↔ Bridge (in-process) | `panel` / `strip` / `on` / `refresh`: views, data, tap handling |
| `GET /dsh-go/v1/contributions` | App ← Bridge | Contributions, attribution, and issue list for all enabled plugins; includes `ETag` |
| `GET /dsh-go/v1/views/<pkg>/<id>` | App ← Bridge | A panel's view + initial data (by scope) |
| `WS /dsh-go/v1/stream` | App ↔ Bridge | One per host; subscribe to data by `{pkg, id, scope}`, merge patches, heartbeat, reconnect and re-fetch |
| `POST /dsh-go/v1/invoke` | App → Bridge | User tap → plugin handling → allowlisted effects; the 3-second window is enforced by the App |
| Stream `done` / `void` (v1.1) | App ← Bridge | Deferred effects: invoke first returns `pending`; when the plugin finishes, the result is pushed only to the stream connection that originated the tap (§4.7) |
| `GET /dsh-go/v1/assets/<pkg>/<path>` | App ← Bridge | Images under the plugin-declared directory (used by the `image` component), optional |

```
App dsh-go-bridge (host) plugin (host side)
 │ Connected to host / received changed │                                         │
 ├─ GET contributions?v=1&locale=... ─────▶│ reads dshGo of enabled plugins (cached) │
 │◀──────────── plugins[] + rev ─────────┤                                         │
 │ Open panel │                                         │
 ├─ GET views/<pkg>/<id>?sessionId=… ───▶│ view(scope, caps) ─────────────────────▶│
 │                                       │ data(scope, emit) ─────────────────────▶│ emit(d)
 │◀──── view + data + rev ───────────────┤                                         │
 ├─ WS sub {pkg,id,scope,rev} ──────────▶│                                         │ emit(d′)
 │◀──── patch {rev, base, merge} ────────┤ merged at ≤ 4 Hz │
 │ User taps the pill │                                         │
 ├─ POST invoke {pkg,id,surface,scope} ─▶│ on(id) handler ────────────────────────▶│
 │◀──── effects[] (only if within 3 s)───────┤                                         │
```

With no plugins at all: `contributions` returns `plugins: []`, the App UI shows zero change; the bridge starts no subscriptions.

## 1. Plugin manifest: `dshGo` in `package.json`

### 1.1 Top level

```jsonc
"dshGo": {
  "v": 1,
  "minApp": "0.10.0",
  "title": { "zh": "Usage", "en": "Usage" },
  "icon": "chart",
  "wants": ["draft", "clipboard"],
  "assets": "./assets",
  "contributes": {
    "composer.actions": [{ "id": "translate", "label": { "zh": "To English", "en": "To English" }, "icon": "translate" }],
    "message.actions":  [{ "id": "speak", "label": "Read aloud", "icon": "speaker" }],
    "composer.strip":   [{ "id": "cost", "icon": "coin", "panel": "usage" }],
    "panels":           [{ "id": "usage", "title": "Usage", "icon": "chart", "placement": ["session.tab", "features"] }],
  }
}
```

| Field | Type | Required | Rule |
|---|---|---|---|
| `v` | integer | yes | Protocol major version; write `1` for v1. If the bridge or App does not support it → plugin state `unsupported` |
| `minApp` | `"x.y.z"` | no | If the App version is lower than this → state `needs-app`, the native part is not shown, and it falls back to the web island |
| `title` | Text, ≤ 24 characters | no | Plugin display name (attribution frame, menu grouping). Defaults to the package name |
| `icon` | IconName | no | Plugin icon. Defaults to the App's generic plugin icon |
| `wants` | `("draft" \| "clipboard" \| "message")[]` | no | Content to include on tap (§1.4). If not declared, it is never available |
| `assets` | relative path | no | Image directory for `GET /assets` and the `image` component. If not declared, that route returns 404 for this plugin |
| `contributes` | object | yes | Keys are surfaces, values are arrays (§1.2) |

The entire serialized `dshGo` must be ≤ 16 KiB; if it exceeds that, the whole manifest is invalidated (state `invalid`).

**Common types**

| Type | Definition |
|---|---|
| Text | A string, or `{ "<locale>": string }` (e.g. `{"zh": "Usage", "en": "Usage"}`). The bridge selects a value according to the App's `locale`: exact match → language part (`zh-CN` → `zh`) → `en` → `zh` → first value. Control characters and newlines are removed; length is counted by Unicode code points; overlong values are truncated and recorded as `too-long` |
| IconName | `^[a-z][a-z0-9-]{0,31}$`. The name table is defined by the App (`app/lib/ui/theme/app_icons.dart`, plugin section); unrecognized names are rendered as a generic icon without error |
| Id | `^[A-Za-z0-9][A-Za-z0-9_.-]{0,39}$`. **All contribution ids within the same plugin must be unique** (including across surfaces), so `{pkg, id}` uniquely identifies a contribution |
| Package name pkg | npm package name, `^(@[a-z0-9][a-z0-9._~-]*/)?[a-z0-9][a-z0-9._~-]*$` |

### 1.2 surface (four in v1)

| surface | Native location | Entry fields | Per-plugin limit | Text limit |
|---|---|---|---|---|
| `composer.actions` | Pill row above the input box (merged with `quickActions` in ui.json; ui.json ordering and hiding take precedence; the App manages showing ≤ 8 total) | `id`, `label` (required), `icon`, `effect` | 2 | `label` ≤ 10 |
| `message.actions` | Assistant message long-press menu, grouped by plugin; group name = plugin `title` | `id`, `label` (required), `icon`, `effect` | 2 | `label` ≤ 12 |
| `composer.strip` | One line above the input box (mutually exclusive with the activity bar; yields during generation; multiple plugins take turns, 1 at a time, managed by the App) | `id`, `icon`, `text` (static fallback), `panel` | 1 | `text` ≤ 24 |
| `panels` | Conversation details page "Plugins" tab, All Features, chat page panel | `id`, `title` (required), `icon`, `placement`, `view` | 4 | `title` ≤ 16 |

Entry field descriptions:

| Field | Used for | Rule |
|---|---|---|
| `effect` | both kinds of actions | Static effect: one effect object or an array of ≤ 4, and only `insert` `command` `open` `link` `copy` `toast` may be used (§5). **Entries with `effect` are executed directly by the App and never invoke**; entries without `effect` go through invoke when tapped and require the host side to have `on(id)` |
| `panel` | strip | Which panel of this plugin to open when the status bar is tapped (must be an id in this plugin's `panels`). If omitted, tapping goes through invoke (when `on(id)` exists); if neither exists, it is not tappable |
| `text` | strip | Static text shown before the host side has pushed data; it can also be omitted and wait for data |
| `placement` | panels | `"session.tab"` (conversation details page tab, scope includes `sessionId`), `"features"` (All Features, scope is empty), `"chat.panel"` (chat page panel, scope includes `sessionId`). Defaults to `["session.tab"]`. Duplicate values are deduplicated; unrecognized values are dropped and recorded as `invalid-field` |
| `view` | panels | Static view file, a `.json` path relative to the package directory, ≤ 32 KiB. If the host side registered a view with `panel(id)`, the registered one takes precedence |

### 1.2.1 Newer surfaces and placements

Added within v1; see [../plugins/stability.md](../plugins/stability.md) and [../plugins/slots.md](../plugins/slots.md) for stability and slot rules.

| surface | Native location | Entry fields | Per-plugin limit | Text limit |
|---|---|---|---|---|
| `composer.tools` | Plus panel | `id`, `label` (required), `icon`, `effect`, `panel`, `requires`. `panel` is shorthand for opening this plugin's panel and is mutually exclusive with `effect` | 2 | `label` 8 |
| `session.actions` | Right sidebar "Info" | `id`, `label` (required), `icon`, `effect`, `requires` | 2 | `label` 12 |
| `turn.note` | Turn footnote | `id` | 1 | 16 per segment |

Panels also have `placement: "plugin"` (negotiation: when the App's `surfaces` does not list it, a panel placed only here falls back to `session.tab`) and `presentation: "page" | "sheet"`.

`turn.note` data goes over the stream in §4.3; `scope` must include `sessionId`, otherwise `end(not-found)`. The data is `{ <turn number>: { text, tone? } }`; the bridge sanitizes each entry and keeps at most the latest `turnNotesPerFeed` (64). Host registration uses `ctx.dshGo.turnNote(id, dataFn)`. In a conversation, the App subscribes to turn notes from at most 8 plugins, leaving stream budget for panels and the status bar (32 subscriptions per connection).

### 1.3 Validation rules

- **Per-item validation**: Each entry is judged independently; entries with errors are dropped and the rest proceed as usual; issues are recorded in the plugin's `issues` (§3.3).
- `severity: "error"` = the entry or field is dropped; `"warn"` = kept (possibly truncated).
- Unknown top-level keys and unknown entry fields: ignore and record `unknown-field` (warn).
- Unknown surface (such as `pets` in phase 2): ignore and record `unknown-surface` (warn).
- Exceeding the per-plugin limit: keep the first N and record `too-many` (warn).
- `panel` points to a nonexistent panel: remove the field and record `invalid-field` (error).
- Actions without `effect` and without a registered handler on the host side, and panels with neither registration nor a static view: keep them, but with `ready: false`, and record `no-handler` (warn). The App greys out or hides entries with `ready: false` (at its discretion).
- The host side registers an id that is not in the manifest: the registration is ignored and `undeclared` is recorded (warn). The manifest is the sole source of contributions.

### 1.4 `wants` and content included with taps

| want | Included field | Included only on which surface | Limit |
|---|---|---|---|
| `draft` | `context.draft`: current text in the input box | `composer.actions`, `composer.tools` | 16 KiB (UTF-8) |
| `clipboard` | `context.clipboard`: clipboard text | `composer.actions`, `composer.tools` | 16 KiB |
| `message` | `context.message`: body of the assistant message that was long-pressed | `message.actions` | 16 KiB |

- The App prompts once before the plugin is first tapped; if the user declines, nothing is included.
- The bridge adds another layer: `context` fields that were not declared or are on the wrong surface are dropped directly by the bridge and do not reach the plugin.
- Plugins on the host can already read the conversation (same rights as web plugins); `message` merely saves the plugin the trouble of looking up a message by id and does not add new exposure.

## 2. Host service `ctx.dshGo`

### 2.1 Getting the service

```js
export function apply(ctx) {
  // Only hosts with dsh-go-bridge installed enter this callback; on hosts without the App nothing happens.
  ctx.inject(['dshGo'], (ctx) => {
    ctx.dshGo.panel('usage', { view, data })
    ctx.dshGo.on('translate', async (scope) => ({ insert: await translate(scope.clipboard) }))
  })
}
```

**Note: write `['dshGo']`, not `['dshGo?']`.** cordis 4.0.5 in KH Go 0.2.1-rc.2 has no optional dependency syntax; `'dshGo?'` is treated as a service name that never exists, and the callback never runs (the draft syntax in §3.2 of the overall design is obsolete). `ctx.inject` itself means 'run if present, suspend if not' and does not error. Also do not put `dshGo` in the plugin's top-level `inject` declaration; on hosts without the bridge, the entire plugin would fail to start.

Registrations are bound to the lifecycle of the calling plugin: when the plugin is unloaded, disabled, or hot-reloaded, all its registrations are automatically revoked and the bridge pushes `changed`.

### 2.2 API

| Method | Signature | Description |
|---|---|---|
| `panel` | `panel(id, { view, data?, actions? }) → dispose` | `view`: a view object, or `(scope, caps) => view \| Promise<view>`. `data`: `(scope, emit, caps) => cancel function \| void \| Promise<...>`. `actions`: `{ <action>: handler }`, handling taps on buttons / options / confirm in the view |
| `strip` | `strip(id, { data })` or `strip(id, dataFn) → dispose` | `dataFn` same as panel's `data`: `(scope, emit, caps)`. The data shape is fixed as `{ text, icon?, tone? }` (§4.5) |
| `on` | `on(id, handler) → dispose` | Handles taps on `composer.actions` / `message.actions` / `composer.tools` / `session.actions` / strip; when a panel does not provide an `actions` table, taps in that panel also go here (distinguished by `event.action`) |
| `refresh` | `refresh(id, scope?)` | Declares that the view has changed: the bridge sends `stale` to connections subscribed to that panel (and matching the scope), and the App re-GETs the view |
| `v` / `bridge` | Read-only property | Protocol major version `1`; bridge version string |

**Callback parameters**

| Name | Content |
|---|---|
| `scope` | `{ sessionId?, turnId?, messageId?, callId? }`. On invoke, additionally merged with `draft?` / `clipboard?` / `message?` (present only when the corresponding want was declared and the user consented) |
| `caps` | For view functions: `{ protocol: 1, app: "0.10.0", locale: "zh-CN", surfaces: [...], components: [...] }`, from the App's request parameters (§3.1), for views to degrade by capability. For data functions: `{ protocol: 1, locale }` (from query parameters for GET view, from `hello.locale` in the stream), for plugins to emit text in the App's language |
| `event` | `{ surface, id, action?, value?, locale, signal }`. `signal` is an AbortSignal: it fires when the handler times out, a deferred result expires / is cancelled / the connection drops; plugins can use it to stop network requests |
| `emit(data)` | Pushes a **complete** data model (JSON object or `null`). The bridge handles diffing, rate limiting, and size limiting. Calls after cancellation have no effect |

**handler return value**: `undefined` (no effect), a single effect object `{type:...}`, an array of effects, or a shorthand object:

| Shorthand | Equivalent |
|---|---|
| `{ insert: "..." }` | `{ type: "insert", text: "..." }` |
| `{ toast: "..." }` / `{ copy: "..." }` | Likewise, with field name `text` |
| `{ link: "https://..." }` | `{ type: "link", url }` |
| `{ open: "panel:usage" }` | `{ type: "open", page }` |
| `{ command: "compact" }` / `{ command: { name, args } }` | `{ type: "command", name, args? }` |
| `{ refresh: true }` / `{ refresh: "usage" }` | `{ type: "refresh", id? }` |
| `{ patch: {...} }` | `{ type: "patch", data }` |

Writing multiple keys in one shorthand object expands them into multiple effects in key order.

**Deferred results** (v1.1, §4.7): for things that cannot complete within 3 seconds, such as calling a large model or accessing the network, the handler immediately returns
```js
ctx.dshGo.on('translate', (scope, event) => ({
  pending: { label: event.locale.startsWith('zh')? 'Translating': 'Translating', timeoutMs: 30000 },   // or pending: true
  result: (signal) => translate(scope.clipboard, { signal }).then((text) => ({ insert: text })),  // or just return a Promise
}))
```

`result`'s value is written the same way as a normal return value (effect, array, or shorthand), but only `insert` `copy` `toast` `patch` may be used. Other keys alongside `pending` are ignored (an issue is recorded).

### 2.3 Isolation

Synchronous exceptions, rejected Promises, and timeouts in plugin callbacks are all caught by the bridge: the corresponding request returns an error (§3.2), a violation is counted (§6), and the bridge and other plugins are unaffected. Passing non-serializable values to `emit` (circular references, BigInt) is likewise treated as a violation.

## 3. Common Conventions

### 3.1 Authentication, capability parameters, scope

| Item | Rule |
|---|---|
| Authentication | All `/dsh-go/*` routes and WebSocket upgrades go through the route guard (`Connection.requestRejection`): no credentials **401**, cross-site Origin / Host mismatch **403**, Connection not ready **503**. These responses are emitted by the guard with a plain-text body; the App only looks at the status code. The bridge checks again inside the route (safe even on unpatched hosts) |
| Capability parameters | Query parameters for `contributions` and `views`: `v` (protocol major versions supported by the App, comma-separated, e.g. `1`), `app` (App version `x.y.z`), `locale` (BCP 47, e.g. `zh-CN`), `surfaces` (comma-separated), `components` (comma-separated). Missing `v` defaults to `1`; missing `app` defaults to `0.0.0` (plugins that declare `minApp` will become `needs-app`) |
| scope fields | `sessionId`, `turnId`, `messageId`, `callId`; each is a string of 1–256 characters containing no control characters. In HTTP they are query parameters with the same names; in the stream and invoke they are a `scope` object. Unknown keys are dropped |
| scope normalization | Remove empty values, then sort by key name; two scopes are equal if and only if they are equal after normalization. Subscriptions share the same data source by `{pkg, id, normalized scope}` |
| Encoding | Requests and responses are UTF-8 JSON; `POST` must carry `content-type: application/json` (otherwise 415), which also blocks cross-site forms |
| Caching | Everything except `assets` uses `cache-control: no-store` |

### 3.2 Error format

Body of HTTP errors (except the guard's 401/403/503):

```json
{ "v": 1, "error": { "code": "not-found", "message": "unknown panel usage" } }
```

`message` is English for developers; the App does not display it directly and maps `code` to its own copy.

| HTTP | code | When |
|---|---|---|
| 400 | `bad-request` | Parameter missing or malformed |
| 400 | `unsupported-version` | The requested `v` contains no version supported by the bridge |
| 404 | `not-found` | Package, contribution id, or resource does not exist (including disabled plugins) |
| 405 | `method-not-allowed` | Wrong method |
| 409 | `no-handler` | The invoked entry has no host-side handler (entries with a static `effect` should not be invoked) |
| 409 | `degraded` | The plugin has been degraded for this run (§6) |
| 409 | `not-native` | The plugin status is `unsupported` / `needs-app` / `invalid` |
| 413 | `too-large` | Request body or a field exceeds the limit |
| 415 | `unsupported-media-type` | Not JSON |
| 429 | `rate-limited` | Invoke rate limit exceeded; includes `retry-after` (seconds) |
| 409 | `no-stream` | v1.1: the handler wants to defer, but the request did not include `stream` or that stream connection has dropped; this result is discarded |
| 429 | `too-many-pending` | v1.1: the plugin already has 2 outstanding deferred results; includes `retry-after: 1` |
| 500 | `plugin-error` | The plugin callback threw, or returned an invalid view / data |
| 500 | `invalid-view` | The view is not an object, is not serializable, or exceeds 32 KiB |
| 504 | `timeout` | The plugin callback produced no result within 3 seconds |

### 3.3 Issue format

```json
{ "path": "/dshGo/contributes/composer.actions/2/label", "code": "too-long", "severity": "warn", "message": "label exceeds 10 characters; truncated" }
```

`path` is a JSON Pointer relative to the `package.json` root (for runtime issues use `/runtime/<id>`). The App quietly shows a line 'Native UI · N issues' on the plugin details page; tapping it shows the paths and descriptions localized by `code`.

| code | severity | Meaning |
|---|---|---|
| `invalid-manifest` | error | `dshGo` is not an object, exceeds 16 KiB, or `contributes` is missing |
| `unsupported-version` | error | `v` is not supported |
| `needs-app` | error | App version is lower than `minApp` |
| `missing-field` / `invalid-field` | error | Required field missing / wrong type or format |
| `duplicate-id` | error | Duplicate id within the plugin; later occurrences are dropped |
| `unknown-field` / `unknown-surface` | warn | Ignored |
| `too-many` / `too-long` | warn | Truncated |
| `no-handler` | warn | Entry temporarily unavailable (`ready: false`) |
| `undeclared` | warn | The host side registered an id not present in the manifest |
| `view-file` | error | Static view file cannot be read, is not JSON, escapes the package directory, or exceeds 32 KiB |
| `bad-effect` / `unknown-effect` | warn | Effects dropped from the invoke response: wrong structure or over the limit / unrecognized `type` |
| `violation` | warn | Description of the most recent violation (§6), with `count` |
| `degraded` | error | Degraded |

## 4. Routes

**NA protocol v1 change (#656, capability default compatibility):** The `surfaces` and `components` query parameters are handled independently. When a parameter is not provided, the bridge omits the corresponding optional fields in the plugin's view callback, so the SDK keeps the existing v1 surface / component defaults; an explicit empty parameter (e.g. `surfaces=`) still passes an empty array, meaning no capabilities of that kind are declared, and does not fall back automatically. An explicitly provided list is normalized by the parsing rules before being passed: split by commas, trim whitespace from each item, drop empty items and items longer than 64 UTF-16 code units, and keep at most 64 items (e.g. `surfaces=panels,,plugin` yields `["panels", "plugin"]`). This rule does not change the version admission for `v`; `placement: "plugin"` must still be explicitly listed in `surfaces` to be kept, otherwise it falls back to `session.tab`. The manifest's `contributes` categories and placement are different sets; `plugin` is not a new manifest category.

### 4.1 `GET /dsh-go/v1/contributions`

Request: `GET /dsh-go/v1/contributions?v=1&app=0.10.0&locale=zh-CN&surfaces=composer.actions,message.actions,composer.strip,panels&components=stack,row,text,...`, optionally with `If-None-Match`.

Response 200 (`ETag: "<rev>"`; an `If-None-Match` match returns an empty 304 body):

```jsonc
{
  "v": 1,
  "bridge": "0.2.0",
  "rev": "3f9a1c0be27d",          // hash of this response's content (stays the same while the content under the same caps is unchanged)
  "bootRev": "k3x9...",              // official launch image rev, for reference only
  "limits": {... },                 // machine-readable version of the limits table in §7
  "plugins": [
    {
      "pkg": "dsh-go-example-usage",
      "version": "1.0.0",
      "title": "Usage",               // already resolved by locale
      "icon": "chart",
      "wants": [],
      "state": "ok",                // ok | degraded | unsupported | needs-app | invalid
      "native": true,               // state == "ok"; false → App falls back to the web island / "Open in web version"
      "contributes": {
        "composer.actions": [],
        "message.actions": [],
        "composer.strip": [{ "id": "cost", "icon": "coin", "text": null, "panel": "usage", "ready": true }],
        "panels": [{ "id": "usage", "title": "Usage", "icon": "chart", "placement": ["session.tab", "features"], "ready": true, "live": true }]
      },
      "issues": []
    }
  ]
}
```

| Field | Description |
|---|---|
| `plugins` | Only includes **enabled** packages with `dshGo` in `package.json`, sorted by package name. If none, it's `[]` |
| `contributes` | Always has four keys (may be empty arrays); all are empty arrays when `state` is not `ok` |
| Entry `ready` | actions: has `effect` or `on(id)`; strip: has `panel`, `strip(id)`, `on(id)`, or static `text`; panel: has `panel(id)` or static `view` |
| Panel `live` | Registered `data`: App should subscribe to the stream after opening the panel |
| Entry `effect` | Static effects (validated, unified into an array) are sent, executed locally by the App |
| Strip `tappable` / `live` | `tappable`: has `panel` or `on(id)`, responds to taps; `live`: has `strip(id)`, App should subscribe to the stream |

**Caching and Invalidation**: The bridge caches parsed manifests based on 
```jsonc
{
  "v": 1,
  "pkg": "dsh-go-example-usage",
  "id": "usage",
  "title": "Usage",
  "view": { "type": "stack", "children": [... ] },   // see view.schema.json
  "data": { "session": "¥0.42",... },               // initial data; null if there is no data or it isn't pushed within 1 second
  "rev": "a7.3",                                    // version of this data; null when data is null and not ready
  "live": true,                                     // has a data source: should subscribe to the stream to receive subsequent patches
  "stats": { "bytes": 2140, "nodes": 18, "depth": 4 },
  "issues": []
}
```

- View source priority: `panel(id).view` > static `view` file in the manifest. Neither → 409 `no-handler`.
- View function 3-second timeout → 504; throws → 500 `plugin-error`; is not an object, not serializable, or > 32 KiB → 500 `invalid-view`. All three count as violations.
- The bridge only enforces **bytes** (32 KiB). Node count (≤ 120) and depth (≤ 8) are truncated and annotated by the App renderer; the bridge puts the counted values in `stats`, and also records a separate `too-many` (warn) when exceeded. Node = a JSON object with a string `type` field; depth = the nesting depth of such objects (independent of the view schema, so adding components does not require changing the bridge).
- Initial data: the bridge starts (or reuses) the data source for `{pkg, id, scope, locale}` and waits up to 1 second for the first `emit`. Data sources are separated by locale (case-insensitive, with `_` treated as `-`), so the App's GET view and the stream `hello` must carry the same locale for a subscription to attach to the one started during the GET. The data source is cancelled only 30 seconds after the last subscriber leaves, so 'GET view → immediately subscribe to stream' does not restart the plugin's data function.
- Status is not `ok` → 409 (`degraded` / `not-native`); package or panel does not exist → 404.

### 4.3 `WS /dsh-go/v1/stream`

One connection per host; the App closes it 60 seconds after entering the background (code 1000), and reconnects and re-fetches when returning to the foreground. All messages are JSON text frames, with `t` as the type; both sides ignore unknown `t` values and fields.

**App → Bridge** (each frame ≤ 4 KiB; exceeding closes the connection with 1009)

| t | Fields | Description |
|---|---|---|
| `hello` | `v: [1]`, `locale?` | Must be the first frame; the bridge replies with `welcome`. No common version → `error {code:"unsupported-version"}` and close with 1008. `locale` (BCP 47, optional) applies to all subscriptions on this connection, is passed to data functions, and participates in data source grouping |
| `sub` | `sub, pkg, id, scope?, rev?` | Subscribe to panel or status strip data. `sub` is a name chosen by the App (1–32 characters), unique within the connection; sending it again for an existing `sub` = replace (used for re-fetch). `rev` is the version of the data the App currently holds |
| `unsub` | `sub` | Unsubscribe; no reply |
| `ping` | `at?` | Application-level heartbeat; replies `pong {at}` |
| `cancel` | `pending` | v1.1: the user cancels a deferred result. Only recognized on the connection that initiated it; replies `void {reason: "cancelled"}` |

**Bridge → App** (each frame ≤ 48 KiB)

| t | Fields | Description |
|---|---|---|
| `welcome` | `v, bridge, hb, conn` | `hb` = heartbeat interval in seconds (25). `conn` (v1.1) = the id of this connection; put it in the `stream` field on invoke so deferred results know where to be pushed; it is a new id after reconnect |
| `data` | `sub, rev, data` | Full replacement (`data` may be `null`: no data yet) |
| `patch` | `sub, rev, base, merge` | Apply a JSON Merge Patch (RFC 7386) to version `base` to obtain `rev`. If the App does not have `base` → resend `sub` (with its own `rev`) to re-fetch the full data |
| `sync` | `sub, rev` | The `rev` sent by the App when subscribing is already current; no full data needed |
| `stale` | `sub` | The view has changed (plugin `refresh`); re-GET the view; the subscription remains |
| `end` | `sub, reason, code?` | Subscription ended by the bridge: `not-found` (package / contribution does not exist or plugin disabled), `degraded`, `not-native`, `limit` (subscription count exceeded), `error` |
| `changed` | — | Plugin started/stopped or registrations changed; the App re-fetches `contributions` with `If-None-Match` (debounced 300 ms) |
| `error` | `code, message` | Connection-level error; `bad-request` does not close the connection, others close it afterwards |
| `pong` | `at?` | — |
| `done` | `pending, effects, issues?` | v1.1: deferred result fulfilled. `effects` have been validated per §4.7, and the App executes them as usual (not subject to the 3-second window, but subject to the 'expiry' restriction below) |
| `void` | `pending, reason` | v1.1: the deferred result is void; no result will follow. `reason`: `timeout` (expired), `error` (plugin error), `cancelled` (user cancelled, or the plugin has been disabled / degraded) |

**Data and patches**

- Each plugin `emit` provides the full data; the bridge compares it with the last sent data and computes a Merge Patch. If the patch is ≤ 16 KiB, send `patch`; otherwise send the full `data` (≤ 32 KiB). If the full data is also over the limit → discard this `emit`, count a violation, and the App keeps the old data.
- In Merge Patch, `null` means delete, so **`null` in data is equivalent to missing** (in the view, missing values are drawn as '—', so the result is the same). Arrays are replaced as a whole.
- Each data source ≤ 4 Hz: multiple `emit`s within 250 ms send only the last one.
- `rev` is an opaque string and is only compared for equality. After a data source is rebuilt (plugin reload, or reopened after idle cancellation), the version sequence is renewed, so old `rev`s will never be equal, and the App receives the full data.

**Heartbeat and disconnection**

| Item | Value |
|---|---|
| Bridge sends WebSocket ping frames | Every `hb` = 25 seconds |
| Bridge considers the App disconnected | No frame received (including pong) within 60 seconds → close 1001 |
| App considers the bridge disconnected | No frame received within 60 seconds → reconnect |
| Reconnect backoff | 1, 2, 4, 8, 16, 30, 30... seconds; after success, resend `hello` and all `sub`s (with their respective `rev`) = re-fetch |
| Send backlog | Pending data on the connection > 1 MiB → close 1013 (the App treats it as disconnected) |

**Close codes**: 1000 normal, 1001 timeout, 1002 frame format error, 1008 protocol violation (first frame is not `hello`, or not a JSON object), 1009 frame too large, 1011 bridge internal error, 1013 backlog / connection limit reached.

### 4.4 `POST /dsh-go/v1/invoke`

Request (≤ 64 KiB):

```jsonc
{
  "v": 1,
  "pkg": "dsh-go-example-quick",
  "id": "translate",                  // contribution id (panel id when a panel is tapped)
  "surface": "composer.actions",      // composer.actions | message.actions | composer.tools | session.actions | composer.strip | panel
  "action": "refresh",                // panel only: action name for buttons / options / confirm in the view (1–64 chars)
  "value": "b",                       // panel only: selected value of options etc., any JSON, ≤ 4 KiB
  "scope": { "sessionId": "…" },
  "context": { "draft": "...", "clipboard": "..." },   // valid only for the combinations allowed in §1.4
  "locale": "zh-CN",
  "stream": "Yc1..."                    // v1.1: welcome.conn; required to receive deferred results
}
```

Response 200 (v1.1: when the handler defers, `effects` is empty and `pending` is included):

```json
{ "v": 1, "effects": [ { "type": "insert", "text": "Hello" } ], "issues": [] }
```

**Taps in views** (`native-plugins-views.md` §4): `surface: "panel"`, `id` = panel id, `action` = the element's `action.id`, `value` = the element's `args` (button / list row: `action.args`, default `{}`; single select `{value}`; multi-select `{values}`; confirm `{confirmed}`). The plugin receives them in `panel(id, { actions: { <action.id>: handler } })` or `on(<panel id>)`, and `event.action` / `event.value` are the two items above.

Processing order: version → package and status (404 / 409) → `id` must be an entry declared in that surface (404) → the entry has a static `effect` or has no handler (409 `no-handler`) → rate limit (429) → remove disallowed `context` fields → call the handler (3-second timeout) → normalize and validate effects (§5) → return.

| Rule | Value |
|---|---|
| Rate limit | Per-plugin token bucket: capacity 8, refill 4 per second; concurrent in-flight invokes per plugin ≤ 4. Exceeding → 429 `rate-limited` (not counted as a plugin violation) |
| Handler timeout | 3 seconds → 504 `timeout` (counts as a violation). The bridge does not cancel work still running in the plugin; it only discards the result |
| **3-second window (App execution)** | The App counts from the user tap; only responses received within 3 seconds have their effects executed; late ones are silently discarded (a light 'plugin not responding' hint may be shown). The bridge never pushes effects proactively; data patches are not subject to the window |
| Invalid effects | Discarded one by one and recorded in the response `issues`; wrong structure or over the limit counts as a violation; unknown `type` only records an issue and is not counted as a violation (forward compatibility) |
| Effect count | ≤ 4; extra ones are dropped (recorded as `too-many`) |
| Reserved | `surface: "tool.card"` is reserved for phase two; the v1 bridge returns 400 |

### 4.5 Status strip data

`strip`'s data source `emit` shape:

```json
{ "text": "This conversation ¥0.42 · Today ¥3.1", "icon": "coin", "tone": "muted" }
```

| Field | Rule |
|---|---|
| `text` | ≤ 24 characters, truncated if longer; empty string or `null` = do not show this item for now |
| `icon` | IconName, overrides the `icon` in the manifest |
| `tone` | `good` \| `warn` \| `bad` \| `info` \| `muted`, default `muted` |

The bridge truncates `text` and drops other fields before sending. Subscription is the same as for panels (`sub {pkg, id: <strip id>, scope: {sessionId}}`); there is no view and no GET is needed: the App directly renders `icon` + `text` (v1 status strips do not use the component tree; the view schema's `strip` budget tier is reserved for later).

### 4.6 `GET /dsh-go/v1/assets/<pkg>/<path>` (Optional)

- Serves only files inside the `dshGo.assets` directory; paths that escape the directory (including symlinks) → 404.
- Extension allowlist: `png`, `jpg`, `jpeg`, `webp`, `gif`; each ≤ 1 MiB.
- `cache-control: private, max-age=300`, `ETag` = size + mtime; supports `If-None-Match`.
- How to reference in views (recommended `"src": "asset:icons/a.png"`; the App composes this route and includes cookies) is defined by the view schema.

### 4.7 Deferred effects (v1.1)

The handler returns `{ pending, result }` within 3 seconds (§2.2), and the bridge immediately replies:
```json
{ "v": 1, "effects": [], "pending": { "id": "p3f9a1c0be27d4411", "label": "Translating", "timeoutMs": 30000 }, "issues": [] }
```

Then, on the connection specified by `stream` in the request, **exactly one** of: `{t: "done", pending, effects}` or `{t: "void", pending, reason}`.

| Rule | Value |
|---|---|
| Allowed effects | `insert`, `copy`, `toast`, `patch`. `command` / `open` / `link` / `refresh` are not allowed (the response must still be returned directly within the 3-second window); anything mixed in is dropped and recorded as `bad-effect`, and counts as a violation |
| `label` | Optional, ≤ 16 characters; longer values are truncated. The App shows "In progress" + label on the tapped element |
| `timeoutMs` | Default 30000; the value is clamped to 1000–60000. On expiry → `void timeout`, triggered by `signal` |
| Delivery target | Pushed only to the connection specified by `stream`; other connections (including other App instances on the same host) do not receive it |
| Fulfilled only once | Each `pending.id` gets only one `done` or `void`; results arriving after expiry, cancellation, or disconnection are dropped directly |
| Cancel | App sends `cancel {pending}` → `void cancelled`; the plugin's `signal` is triggered |
| Disconnect | If the connection drops, all unfulfilled pending entries under it are invalidated immediately (`signal` is triggered), and **no resend occurs**. After reconnecting, the App marks these taps as "Not completed" and shows a one-time prompt |
| Quota | At most 2 unfulfilled per plugin at a time; the 3rd → 429 `too-many-pending`. The token bucket and concurrency for normal invoke still count as usual |
| No stream | If the request has no `stream` or the connection is already closed → 409 `no-stream`, and the result is discarded. Therefore, when native plugins are present, the App should establish the stream first |
| Plugin disabled / degraded | If the plugin is no longer present or has degraded when the result arrives → `void cancelled` |
| Out of order | `done` / `void` go over the stream while the invoke response goes over HTTP, so `done` may arrive first. For an unrecognized `pending` id, the App buffers it for ≤ 5 seconds waiting for the invoke response |
| Violation | Missing `result` or malformed `pending`, or disallowed or invalid effects in the result → counts as a violation. **Expiry and `result` errors do not count** (slow networks and upstream errors are normal and should not degrade the plugin) |
| `patch` | The target panel is the same as for a normal `patch` (default = the panel where the tap originated), and it is merged into the data source |
| Compatibility | Supported only when `welcome` has a `conn` field (bridge ≥ 0.3.0); on older bridges, a plugin returning `pending` is treated as an invalid return value (empty effects + issue) |

## 5. Effect allowlist

| type | Field | Constraint | App behavior |
|---|---|---|---|
| `insert` | `text` | 1–2000 characters | Insert at the input cursor, **without sending** (overall design §7.1 decision 2: v1 has no "send directly") |
| `command` | `name`, `args?` | `name` matches `^[A-Za-z0-9][A-Za-z0-9._:-]{0,63}$` (without `/`); `args` ≤ 500 characters | Execute the slash command in the current conversation (`commands/execute`); ignore if there is no current conversation |
| `open` | `page` | `panel:<id>` (must be a panel declared by this plugin) or an App page id `^[a-z][a-z0-9-]{0,31}$` (id from `feature_catalog.dart`, validated by the App; ignore if unrecognized) | Open a page / this plugin's panel |
| `link` | `url` | Only accepts `https://`, ≤ 2048 characters, and must not include a username or password | Prompt for confirmation each time (showing the domain) and open in an external browser |
| `toast` | `text` | ≤ 40 characters; longer values are truncated (warn) | One-line prompt, throttled by the App |
| `copy` | `text` | 1–8000 characters | Copy to clipboard |
| `refresh` | `id?` | This plugin's panel id; default = the panel where the tap originated | Re-GET the view |
| `patch` | `data`, `id?` | Merge Patch object, ≤ 16 KiB; `id` as above | The App immediately merges it into that panel's data; the bridge also merges it into the data source for that `{pkg, id, scope}` (if running), and other subscribers receive it via the stream |

- Static `effect` entries in the manifest can use only the first six types (no `refresh` / `patch`).
- Deferred results (§4.7) can use only `insert`, `copy`, `toast`, `patch`.
- **Never exposed**: approving tool calls, changing permission mode, phone control, installing/uninstalling plugins, switching hosts, reading App settings or credentials, automatic triggering without a tap (overall design §3.5).
- Phase 2: `attach {asset}`, `play {asset}` (only same-origin resources from this route are recognized).

## 6. Violations and degradation

| Counts as a violation | Does not count |
|---|---|
| View function throws / times out / returns an invalid view or one exceeding 32 KiB; data function throws; `emit` is not an object, is not serializable, or exceeds 32 KiB; handler throws / times out / returns a malformed effect or one exceeding the limit; deferred request has the wrong shape, or deferred result contains disallowed or invalid effects | Text truncation due to excessive length, truncation due to too many entries, unknown effect type, App-side 429, plugin actively returning empty effects, deferred result expiry or error, `no-stream`, `too-many-pending` |

- **5 consecutive** violations (any successful view / data / invoke in between resets the count) → the plugin is **degraded** for this run: `state: "degraded"`, `native: false`, all its data sources are cancelled, `end {reason: "degraded"}` is sent to subscribers in the stream, subsequent views and invokes return 409 `degraded`, and `changed` is pushed. The App replaces its native slots with a web island or "Open in web version".
- Degradation lasts until the plugin is reloaded (disabled and re-enabled, or hot-reloaded) or the engine restarts.
- Each violation leaves a `violation` entry in the plugin's `issues` (only the most recent one is kept, with the cumulative count).

## 7. Summary of limits

| Item | Limit | Enforced by | When exceeded |
|---|---|---|---|
| `dshGo` manifest | 16 KiB | Bridge | Entire manifest invalidated (`invalid`) |
| Entry count (per plugin) | actions 2 + 2, strip 1, panels 4 | Bridge | Truncated (warn) |
| Text | Plugin name 24, pill 10, menu item 12, panel title 16, status bar 24, toast 40 | Bridge | Truncated (warn) |
| View | 32 KiB | Bridge | 500 `invalid-view`, violation |
| View nodes / depth | 120 / 8 | App (bridge only reports `stats`) | App truncates and annotates |
| Tool card view (Phase 0) | 8 KiB, 40 nodes | App | Degraded to a generic tool row |
| Data full / patch | 32 KiB / 16 KiB | Bridge | Patch exceeds → send full; full exceeds → drop this `emit`, violation |
| Data frequency | 4 Hz per data source | Bridge | Coalesce, send only the latest |
| invoke request / `value` / each `context` field | 64 KiB / 4 KiB / 16 KiB | Bridge | 413 |
| invoke frequency | per-plugin bucket 8, 4 per second; concurrency 4 | Bridge | 429 |
| Effects | 4 per invocation; `insert` 2000 characters, `copy` 8000 characters, `args` 500 characters, `url` 2048, `patch` 16 KiB | Bridge (App validates again) | Drop that effect |
| Plugin callback timeout | view 3 s, handler 3 s; wait 1 s for first data | Bridge | 504 / `data: null` |
| Effect execution window | 3 s after tap | App | Drop |
| Stream | 8 connections per host, 32 subscriptions per connection, upstream frame 4 KiB, downstream frame 48 KiB, backlog 1 MiB | Bridge | 1013 / `end limit` / 1009 / 1013 |
| Data source | Cancelled 30 s after the last subscriber leaves; 64 globally, reclaim idle ones first when full | Bridge | `end limit` |
| Image asset | 1 MiB each | Bridge | 404 |
| Deferred results (v1.1) | 2 per plugin at a time; `timeoutMs` default 30 s, 1–60 s; `label` 16 characters; the App buffers early results for 5 s | Bridge (buffering by App) | 429 `too-many-pending` / clamped to bounds / truncated |

`contributions.limits` gives the same table as JSON (key names in `contributions.schema.json`); the SDK's `check` and the App both take their numbers from here, avoiding three separate copies. What is delivered is the **effective value for this host**: the six timings (`handlerTimeoutMs`, `viewTimeoutMs`, `firstDataWaitMs`, `heartbeatSeconds`, `idleTimeoutSeconds`, `feedLingerMs`) can be adjusted via the bridge config `native: {...}` (used by tests to shorten them), so the schema only constrains them to positive numbers; the numbers in the table are protocol defaults; the other items are protocol constants. The App always uses the delivered values (same for `welcome.hb`).

## 8. Version compatibility

| Case | Handling |
|---|---|
| Plugin `dshGo.v` is not in the App's `v` list or the bridge does not support it | `state: "unsupported"`, `native: false`, the App falls back to the web island |
| `minApp` is higher than the App | `state: "needs-app"`, the App may show "Please update the App" |
| Unknown surface / component / effect / field / stream message type | Ignore (record one entry in the issue list); everything else proceeds as usual |
| Evolution within v1 | Only add optional fields, new surfaces, new effects, and new components; old Apps ignore them. The App tells the plugin what it understands via `caps.surfaces` / `caps.components` |
| Bridge older than the App | The App checks the `bridge` version to decide whether to use new fields; when the `contributions` route is clearly missing, native contributions are not shown; an ambiguous 404 queries `capabilities`, and a host resource that has declared `native-ui` must not be mistaken for a missing bridge. For deferred effects, check whether `welcome.conn` exists |
| Incompatible change | Bump `v` to 2, with old and new coexisting: the bridge serves the highest common version requested by the App |
| Tool card (`meta["dsh-go/view"]`) | Written into the conversation record; fields are only added, never removed; the App remains permanently compatible with old formats |

## 9. Typical sequences

1. **Cold start**: The App connects to the host → `GET contributions` (if there are no plugins, stop here; zero changes) → when `composer.strip` exists, opening the chat page establishes the stream `hello` → `sub {pkg, id: cost, scope: {sessionId}}` → `data`.
2. **Open panel**: `GET views/<pkg>/usage?sessionId=...` → render the view and initial data → `sub {..., rev}` → `sync` (or `data`) → then continuous `patch`. Leave the page → `unsub`.
3. **Tap pill**: If there is a static `effect` → the App executes it directly. Otherwise `POST invoke` → obtain `effects` within 3 seconds → execute; timeout → drop.
4. **Plugin disabled**: The bridge pushes `changed`, pushes `end {reason: "not-found"}` to its subscriptions → the App re-fetches `contributions` (rev changed) → pills and panels disappear.
5. **Return to foreground**: Reconnect → `hello` → `sub` one by one with the old `rev` → unchanged ones get `sync`, changed ones get full `data`.
6. **Deferred effect** (v1.1): tap pill → `POST invoke {..., stream: welcome.conn}` → `{effects: [], pending: {id, label}}`, the element shows "In progress" → after a few seconds, `done {pending: id, effects}` in the stream → the App executes it; or `void` → the element is restored, and `timeout` / `error` shows a light prompt "Not completed". The user can send `cancel`. Disconnect → the App marks any still in-progress items as "Not completed".

## 10. What each component uses from this document

| Component | What it uses from this document |
|---|---|
| App view renderer | The `view` field in §4.2 carries `view.schema.json`; node / depth truncation rules (§7); `asset:` reference conventions (§4.6); merge semantics for `patch` effects and stream patches (§4.3) |
| App slots and `dsh_client` | All routes, error codes, `ready` / `live` / `native` semantics, the 3-second window, first-time `wants` prompt, reconnection and re-fetch; v1.1: invoke with `stream`, show "In progress", execute `done`, handle `void` and disconnect invalidation, `cancel`, out-of-order buffering |
| SDK (`sdk/plugin-kit/`) and example plugins | §1 manifest, §2 service API and shorthands, §3.3 issue codes, §7 limits; `check` output uses the same format as §3.3. The SDK copies the bridge's `lib/native/{manifest,effects,util,limits}.js` verbatim (importing only each other and `node:` built-ins): `checkManifest(pkgJson, pkgDir, opts) → {state, plugin, issues}`, `checkEffects(result, {panels, source}) → {effects, issues, violation}` |

## 11. Optional capabilities (v1.2)

Four things for plugins such as read-aloud: play an audio clip, stop when the user speaks, high-frequency small captions, and a floating one-line caption. All are optional, and the protocol major version is still `v: 1`. Implementation: bridge `lib/native/{capabilities,capability-runtime}.js`; App `lib/plugins/native/native_capabilities.dart`, `android/.../nativemedia/`; tests `runtime/tests/native-capabilities*.mjs`, `app/test/plugins/native/native_capabilities_test.dart`. Example: `examples/plugins/dsh-go-example-readaloud/`.

| Capability | What the plugin gets | Who does it |
|---|---|---|
| `audio` | A finite audio clip (≤ 16 MiB), play / pause / resume / stop, with an event when playback finishes | The plugin generates the bytes on the host (for example, by requesting them from a host TTS engine), and the App fetches them from the same-origin media route and plays locally |
| `voice` | Events for when the user starts / stops speaking | The App detects them on the phone; upon detecting speech, it **first stops the sound of the same instance locally**, then notifies the plugin |
| `micro` | A small channel carrying only `{text, progress}`, at most 10 Hz | The plugin pushes, the App renders (a caption line below the panel, or a floating caption) |
| `overlay` | A one-line floating caption whose content comes from the `micro` channel or static text | The App draws it on its own UI (not over other Apps); the × is drawn by the App |

### 11.1 Declaration and negotiation

```jsonc
"dshGo": {
  "v": 1,
  "capabilities": ["audio", "voice", "micro", "overlay"],
  "contributes": {
    "message.actions": [{ "id": "read", "label": "Read aloud", "requires": ["audio"] }],
    "media":    [{ "id": "speech" }],
    "micro":    [{ "id": "caption" }],
    "overlays": [{ "id": "subtitle", "channel": "caption", "text": "Reading aloud" }],
    "panels":   [{ "id": "now", "title": "Now reading", "micro": "caption" }]
  }
}
```

| Field | Rule |
|---|---|
| `capabilities` | A subset of `audio` `voice` `micro` `overlay`; unrecognized values are ignored and logged as `invalid-field` (warn). **When this field is omitted**, the following items are all handled according to v1.1: `media` / `micro` / `overlays` are unknown surfaces (`unknown-surface` warn), and `requires` / panel `micro` are unknown fields |
| `media` / `micro` / `overlays` | Each ≤ 2; `id` follows the Id rules in §1.1 and is unique within the plugin together with other contributions. They require the `audio` / `micro` / `overlay` capability respectively |
| `overlays[].channel` / `text` | `channel` must be a `micro` id of this plugin (declared before it); `text` ≤ 240 chars, displayed when the channel has no data yet. At least one of the two |
| `requires` of actions | List of capabilities, must have been declared by the plugin. When the App has not offered any one of them, the entry is `ready: false` (the App does not display it), and invoke returns 409 `unsupported`. If written incorrectly, treat it as "never available" |
| Panel `micro` | A `micro` id of this plugin: adds one line of subtitles under the panel view |

App-side negotiation: the `contributions` query parameter `features=audio,voice,micro,overlay` (the cache key includes it); the stream's `hello` carries `features: [...]`, and `welcome` returns the shared `features`. The App only asks the system what it supports and includes `features` in requests after **seeing that a plugin declared a capability**; when there is no such plugin, the requests sent by the App are the same as v1.1. `contributions` always returns the plugin's declarations unchanged (`capabilities` and the three resources), regardless of whether the App supports them.

### 11.2 Host services

| Method | Signature | Description |
|---|---|---|
| `media` | `media(id, (scope, { key, locale, signal }) => { body, contentType })` | Generates or fetches a **complete** audio clip: `body` is a `Buffer` / `Uint8Array` (1 byte – 16 MiB), `contentType` can only be `audio/mpeg` `audio/wav` `audio/ogg` `audio/mp4` `audio/aac`. Generation and sending share 30 seconds; `signal` is triggered on playback stop, disconnect, or timeout |
| `micro` | `micro(id, { data: (scope, emit, caps) => cancel })` | Data function same as `strip`; the value of `emit` must be the small model (§11.5) |
| `onCapability` | `onCapability((scope, { instance, event, reason?, seq, signal }) => void)` | Capability events (§11.4). The return value is **never** executed as an effect; `signal` follows the lease and is aborted after the last role ends |

### 11.3 Effects and leases

Only valid in the **direct return of a normal invoke** (a static `effect` or an effect appearing in a deferred result counts as a `bad-effect` violation), and only executed when the App for this tap has offered that capability and included `stream`:

| Effect | Field |
|---|---|
| `{ type: "audio", op: "play", instance, src: "media:<id>", key? }` | `key` optional, `^[A-Za-z0-9_-]{1,128}$`, passed to the `media` handler as-is (used to indicate which segment to read) |
| `{ type: "audio", op: "pause" \| "resume" \| "stop", instance }` | No `src` / `key` |
| `{ type: "voice", op: "start" \| "stop", instance }` | Only detects speech start; uploads no audio or text |
| `{ type: "overlay", op: "show" \| "hide", instance, id }` | `id` is an overlay of this plugin |

- `instance` follows the Id rules. Several effects for the same `instance` in the same return bind to **the same lease** (the bridge adds a `lease` field; one written by the plugin itself is ignored); the App treats them as one "audio session" (owner).
- A lease binds the connection, plugin, `instance`, scope, and media id; ≤ 8 per connection, ≤ 2 per plugin per connection. A `play` on an `instance` that has already played replaces it with a new lease (the old one becomes invalid). Pause / resume / stop / hide only affect existing leases on this connection.
- If the plugin **did not declare** such a capability but returns such an effect: handle it as v1.1 (`unknown-effect`, no violation counted). If declared but this App did not offer it: discard, log `unknown-effect`, no violation counted. If declared and offered but the format is wrong: `bad-effect`, violation counted.
- When all roles end, the connection disconnects, or the plugin is disabled / downgraded / reloaded, the lease is revoked and `media`'s `signal` is triggered.
- The lease records the registration generation of the referenced `media`; after that registration is revoked or replaced, the entire old lease becomes invalid. Check this synchronously when binding subsequent effects and delivering events, without waiting for the deferred cleanup of the registration hook: the old lease does not receive late terminal states, and subsequent `voice.start` / `overlay.show` for the same `instance` may obtain a new lease. Replacing only `onCapability` or changing unrelated resources does not retire a still-valid lease.

### 11.4 Media routing and events

`GET /dsh-go/v1/media/<pkg>/<id>?lease=...&key=...`: authentication is the same as other routes (guard 401 / 403); only these two query parameters are recognized; `lease` must be a live lease with an audio role and the same media id, and `key` must match the one at `play` time, otherwise 404. Across the whole bridge, 2 at the same time, 1 per plugin (429). Response `cache-control: no-store`, `nosniff`, no redirects, no response headers supplied by the plugin; timeout 504, cancellation 410, ineligible 502 / 413, and partial audio is never treated as success. The App downloads the entire clip (following no redirects, with a byte limit and one overall time limit) into a private cache before playing. The phone never directly accesses addresses supplied by the plugin; `127.0.0.1` is a matter on the host and is fetched by the plugin itself in `media`.

App → bridge: `{ t: "cap.event", lease, seq, event, reason? }`, `seq` increments within the lease.

| event | Role | Meaning |
|---|---|---|
| `audio.ended` / `audio.stopped` / `audio.error` | audio | Played to completion / stopped (by plugin, user, interruption other than speech start, backgrounding,...) / error |
| `voice.speechStart` | voice | User starts speaking. **The sound of the same instance has already been stopped inside the App**, so this also ends the audio role, and `audio.stopped` will not follow |
| `voice.speechEnd` | voice | Finished speaking (about 0.7 seconds of silence) |
| `voice.stopped` / `voice.error` | voice | No longer detecting (plugin stopped, auto-stop after speech ends, user tapped "Stop" on the indicator,...) / error (including the user not agreeing: `reason: "declined"` / `"permission"`) |
| `overlay.closed` | overlay | Subtitles closed (plugin, user tapping ×, auto-close after speech ends,...) |

Terminal states once per role; edges such as speech start / speech end at most 10 times per second per lease (burst 4); unknown leases, other connections, and old `seq` are all discarded.

### 11.5 `micro` channel

App → bridge: `micro.sub { sub, pkg, id, scope? }`, `micro.unsub { sub }`; bridge → App: `micro.data { sub, rev, data }`, `micro.end { sub, reason }`. Independent of `sub` / `data` / `patch`; does not change the panel's 4 Hz, 32 KiB, or 16 KiB.

- `data` is the complete small model: `{ text?: string, progress?: number | null }`, at least one item; `text` ≤ 240 chars (code points), `progress` 0–1 or `null`; serialized ≤ 1 KiB; no other fields. An invalid `emit` is discarded and counts as a violation.
- Each data source is at most 10 Hz (within 100 ms only the latest copy is sent, and if it is the same as last time it is not sent); the data function starts on the first subscription and is cancelled immediately on the last unsubscribe, with no 30-second retention. ≤ 8 subscriptions per connection, ≤ 2 per plugin.
- `rev` is `<16 lowercase hex digits>.<integer incrementing from 1>`; a subscription accepts only the same epoch with a larger sequence number.

### 11.6 Rules in the App (plugins cannot change them)

| Item | Rule |
|---|---|
| One session | The whole App has only one audio session at a time; a new tap replaces the old one (the old one is stopped locally first, then the plugin is notified with the terminal state) |
| Foreground | Only while the App is on screen: backgrounding, screen lock, switching conversations, switching hosts, and stream disconnection all stop locally immediately and do not auto-resume |
| Microphone | The first time each plugin wants to listen, the App first asks "Allow \"plugin name\" to listen to you speak?" (remembered per host + plugin; the plugin settings have a "Listen to you speak" toggle that can change it), then goes through the system recording permission. While listening, there is an App-owned indicator bar at the top of the UI (below the conversation top bar), labeled with the plugin's name; tapping "Stop" immediately ends listening and playback. Voice input in the input box has priority: as soon as voice input is pressed, plugin listening and reading aloud stop first |
| Follow the audio | When a session has audio, after the audio ends (finished playing, stopped, interrupted by speech start), the App automatically stops listening (waits for the user to finish speaking) and closes subtitles |
| Echo | The App uses the system call-recording channel and echo cancellation (if available); during reading aloud it raises the speech-start threshold and ignores the first 0.4 seconds. With very loud speaker output and no echo cancellation on the device, the reading voice may still be treated as speech start (reading aloud will stop itself); quiet speech may also fail to be detected |
| Subtitles | One line of plain text, in the App's font and color, with no links and no input; text is just text |
| Host | The local engine is available; SSH hosts require a compatible bridge to be installed and the corresponding HTTP / WebSocket routes to be reachable through the tunnel; relay hosts have no `/dsh-go/*`, so these capabilities are unavailable |

### 11.7 Limits

| Item | Limit |
|---|---|
| Each resource type (media / micro / overlays) | 2 per plugin |
| Audio | 16 MiB; generation + sending 30 s; bridge-wide concurrency 2, 1 per plugin |
| Leases | 8 per connection, 2 per plugin per connection |
| Capability events | Edges 10 times / second (burst 4); terminal state once per role |
| micro | 10 Hz; `text` 240 chars; data 1 KiB; subscriptions 8 per connection, 2 per plugin |
| Subtitle text | 240 chars / 1 KiB |

---

## 12. NA v1.3: User file selection

`files` is an independent optional capability; it only adds its own bridge protocol and does not change the KH Go engine interface. The manifest declares `capabilities: ["files"]`, and `hello.features` / `welcome.features` are intersected; if missing, it is unavailable. The protocol major version, routes, and `v` in frames remain `1`. Normal v1 views can also use the pick effect; view v2 is negotiated separately.

### 12.1 Tap authorization and effects

Normal invoke gains an optional boolean field `userGesture`. Only a tap made by the App at that moment writes `true`; throttled `onChange` writes `false`, and by default file-selection permission is not granted. The plugin returns `{ type: "pickFile" | "pickImage", action, maxFiles? }`, where `action` is a normal action id and `maxFiles` is an integer from `1–4`, default `1`. Static effects, deferred effects, data pushes, and selection callbacks cannot initiate a selection. New effects share the existing budget of at most four items each time with old effects.

Before the bridge calls the actual panel action or falls back to the handler, it captures the plugin uid/stamp, the token that initiated registration, and the candidate panel/handler callback and function snapshot with the same id. After the initial invoke returns, the callback may only be chosen from this snapshot; both the initiating registration and the actual callback registration must still be the original token. If either is replaced during the wait, or the callback is registered only after the call, the file effect is rejected, and no request or selection slot is allocated.

After the bridge verifies the declaration, negotiation, active stream, current plugin generation, and the above two registrations, it adds its own generated `request` (unpadded base64url of 24 random bytes, 32 characters), `maxBytes: 8388608`, and `maxTotalBytes: 16777216`. Authorization fields supplied by the plugin are discarded. The request binds `pkg`, plugin uid/stamp, stream, original scope, surface/id, locale, the token that initiated registration, and the token of the callback registration; it cannot be reused across connections/plugins/hot reloads, and after issuance, revocation of either side also immediately invalidates the request. One request per connection, at most eight across the bridge, expiring after five minutes.

The App still starts within the existing three-second tap window, verifies the current host/stream/plugin, and then acquires the single App-wide selection slot. While the picker is waiting, the original tap right is not extended to other effects; after the system returns, only this request can be completed.

### 12.2 Bounded transfer

Authentication and Origin checks for the same routes precede the following endpoints; the App uses the existing host HTTP carrier (including SSH tunnels) and does not follow redirects:

| Endpoint | Request | Response |
|---|---|---|
| `POST /dsh-go/v1/files/<request>/upload?stream=...&name=...&mediaType=...` | `application/octet-stream` raw bytes; name required, mediaType may be omitted | `{ v: 1, file: { handle, name, bytes, mediaType, access: "read" } }` |
| `POST /dsh-go/v1/files/<request>/complete?stream=...` | `application/json`, `{ status: "selected" | "cancelled" | "error" }`, ≤ 1 KiB | `{ v: 1, effects, issues }`, returns after executing the awaited selection callback once |

Before upload, check the count and known length, then independently count the bytes actually read. Single file ≤ 8 MiB, single request ≤ 16 MiB; for unknown length, reserve the smaller of the remaining capacity and the single-file limit first. The bridge's retained content buffers share 64 MiB; the budget includes reservations for unknown lengths, and it does not use a growing array of chunks. Each upload is 30 seconds, and simultaneous upload and complete are not allowed. An error clears the entire batch of uploaded content and blocks subsequent uploads; only complete error/cancelled is allowed; no partial success. The receipt body returned by the bridge to the App is limited to 4 KiB, and the complete response is limited to 96 KiB.

`handle` is generated independently at random; name is only a display name of at most 128 characters, with directory/control characters sanitized; there is no phone path, URI, or arbitrary host write path. The request does not accept client-specified file handles, completed file lists, or target directories. Invalid request/other connection 404, expired 410, concurrency conflict 409, content over limit 413, host cache/invocation rate limit 429, upload timeout 408.

### 12.3 Callbacks and read-only handles

The callback selects `actions[action]` of the same panel, otherwise falls back to `on(id)` of the original contribution id. The event keeps the original position, locale, and action; `value` is `{ status, files }`; for cancellation or error, files is empty. `signal` is revoked with the request. It is still subject to the existing handler three-second budget and invoke rate limiting.

New `ctx.dshGo.readPickedFile(handle): Uint8Array`, readable only by the plugin that owns this awaited callback. Returns an independent copy of the content; async await continuations remain valid; it throws after the callback settles, on timeout, disconnect, plugin generation or registration change. `AsyncLocalStorage` associates the callback, and the runtime re-checks the active request, so leftover async continuations cannot continue reading. Handlers that need long-term processing should copy in the callback or await persisting to their own location; the budget and cleanup after copying are the plugin's responsibility.

Callback effects are only `patch`, `refresh`, `toast`; they cannot be deferred or initiate another selection/command/clipboard operation. The App likewise checks the whitelist once more. The callback's finally on completion, request expiration, stream disconnection, and plugin unload all revoke the handle and release the retained buffer. `selected` must have at least one complete file; duplicate complete fails.

This ensures the delivery chain does not modify the user's original file and prevents misattribution/late reads by the service; Node plugins still share the host process and this is not an isolation mechanism against malicious host plugins.

### 12.4 Android and connection capabilities

Android files use `ACTION_OPEN_DOCUMENT` / `CATEGORY_OPENABLE`; images use `MediaStore.ACTION_PICK_IMAGES` from API 33, with multi-select count not exceeding `getPickImagesMaxLimit()`; older versions / no corresponding Activity fall back to the file picker's `image/*`. Only read authorization is requested, and persistable permission is not retained. Natively only the content URI is retained; Dart receives only a local read handle; reading is done in the background via a query with CancellationSignal and `openAssetFileDescriptor(..., "r",...)`. Cursor is closed with use, and InputStream is closed on end, cancellation, or destruction. Each channel transfer is ≤ 64 KiB; unknown/incorrectly reported metadata is also counted; the first byte read beyond the budget is rejected. On cancellation, late results no longer produce uploads; concurrent chooser is a single instance across the whole App.

If native reading has no new bytes for ten consecutive seconds, the App's independent timer first sends a native cancel to the original owner, then cancels the source subscription and settles with error; it does not wait for the async generator paused at MethodChannel read to clean up before sending cancel. Cancellation, over-limit, source error, and expiration all settle only once; partial bytes are not treated as selected, and late returns no longer upload or cancel a new owner. The App gate and background hold can be released; a native worker that has not yet returned is still subject to ioBusy/closing and cannot be bypassed by repeatedly starting workers. The background phase of the system chooser allows the original stream-disconnect grace period to be extended to the five-minute deadline of that request; on release, the original background deadline is restored, and it cannot be continually renewed.

Currently only Android implements this adapter; without a native channel it is not negotiated. `canReachDshGo` of the KH Go Remote relay is false, so files are not enabled. The existing `fileUploads/upload` returns a conversation attachment receipt and does not provide a plugin-readable location, so this capability uses the above bridge routes; SSH reuses the original authenticated HTTP tunnel and does not add SFTP or engine protocol. Upstream support for relay requires providing a relay bridge route first.

Author conventions, rationale, and official API basis are in [files.md](../plugins/files.md). Automated tests cover real HTTP/WebSocket, the Dart carrier, the App tap runner, and native budgets; system picker UI, vendor providers, and real-device process recreation are tracked separately as device regressions, and compiling against the API is not equated with device measurement.
