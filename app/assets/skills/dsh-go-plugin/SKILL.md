---
# dsh-go:managed — the dsh-go app keeps this skill up to date; delete this line to keep your own edits.
name: dsh-go-plugin
description: Write a small local plugin for the dsh-go phone app, appearing in the **phone's native UI**: pills above the input box, actions in the reply long-press menu, status strip, native panels, tool result cards, plus read-aloud, tap-to-stop, and subtitles; when done, check it with the bundled checker and install it into the current host. Load it first when the user wants to add something to the dsh-go app that needs logic or data, e.g. 'add a button above the input box to translate the clipboard into English', 'add a long-press message action "Save to notes"', 'show how much I used today above the input box', 'make a panel to see my todos', 'render this tool's result as a card', 'add a button to read the reply aloud'. Use only for the dsh-go phone native UI; when the user wants to modify Harness Web UI / desktop, or explicitly says web plugin, use the official cordis-plugin-development skill, not this skill's directory and installation method. Write a small local KH Go plugin that shows up natively in the dsh-go phone app; for Harness Web UI / desktop plugins use the official skill instead.
whenToUse: The user wants to add something of their own to the dsh-go phone app (phone app / native UI) that needs logic or data. For fixed buttons, layout, theme or hiding things use the dsh-go-ui skill (ui.json) instead. For the Harness Web UI / desktop, use the official cordis-plugin-development skill — different directory and install entry.
---

# Write a small local plugin for dsh-go

A plugin is an npm package directory placed on the host: the `dshGo` manifest in `package.json` declares what appears in the app, and `lib/index.js` handles taps and pushes data in the engine. The app only renders declarations and JSON views; it does not execute plugin code.

## Division of labor with the official skill (determine the UI carrier first)

This skill is only responsible for the **native UI of the dsh-go phone app**. Creation mode also loads the official `cordis-plugin-development`, which handles plugins for the **Harness Web UI / desktop**. This skill's template is also an npm bundle with `dsh.bundle.patch`; the native UI uses the `dshGo` manifest and `ctx.dshGo`, and does not need the web `dsh.client`. **Determine the UI carrier first, then follow the corresponding skill's directory and installation process**:

| What the user wants | Which to use | Directory / installation |
|---|---|---|
| Add pills, menu items, status strip, native panels, tool result cards, read-aloud / subtitles in the phone app | This skill | `$DSH_HOME/dsh-go/plugins/<name>/`, `dsh plugin --profile web add <directory>` |
| Change the dsh-go app's own appearance (top bar buttons, theme, hidden elements) | `dsh-go-ui` (ui.json) | `$DSH_HOME/dsh-go/ui.json` |
| Harness Web UI / desktop plugins, decorations, slots, pages, and engine extensions such as MCP | Official `cordis-plugin-development` | Create a package in the workspace + `plugin_manager` → `install_bundle` |
| Agent presets, Cordis composition | Official composition skills | Official process |

- When the user does not name a UI carrier: in this app the default target is the dsh-go phone native UI (`AGENTS.md` says the same); but if the user explicitly asks for web / desktop, follow the official skill.
- This skill puts native plugins under `$DSH_HOME/dsh-go/plugins/`, keeps the template's `dsh.bundle.patch` and the package's `cordis.patch.yml`, and installs with `dsh plugin --profile web add`; do not hand-write the profile's package.json / cordis.patch.yml. For web plugins, create the package in the workspace per the official skill and use `install_bundle`; do not mix the directories and installation methods of these two development flows.
- When the same 'add a button' can be done on both sides: first make the native version in dsh-go; if the user also wants the web version, have the official skill make a separate one.

## First decide which to use

| What the user wants | How to do it |
|---|---|
| Fixed-text buttons, top bar buttons, hidden elements, theme | Do not write a plugin; use the dsh-go-ui skill to edit ui.json |
| Button needs to read clipboard / input box / a reply, or compute something | This skill: `composer.actions` / `message.actions` + `on(id)` |
| A line of numbers always visible | This skill: `composer.strip` + `strip(id)` |
| A whole page of information | This skill: `panels` + `panel(id)` |
| Infrequently used but handy tools | This skill: `composer.tools` (plus panel, requires a newer app) |
| Do things to the whole conversation: export, archive | This skill: `session.actions` (right sidebar 'Info', requires a newer app) |
| Numbers seen at a glance each turn | This skill: `turn.note` + `turnNote(id)` (turn footnote, requires a newer app) |
| Render a tool's result as a card | This skill: the tool's `output.presentationMeta` returns `{ "dsh-go/view": view }`; no manifest needed |
| Read replies aloud, stop on speech, follow-along subtitles | This skill: `capabilities` + `media` / `micro` / `overlays` (see 'Sound and subtitles' below) |

Pills, menus, status strip, and panels require a compatible dsh-go bridge installed on the host, and the app must be able to reach the bridge's HTTP routes; real-time streams additionally require a reachable WebSocket route. The phone's on-device engine provides the bridge with the runtime (if `/etc/dsh-app/runtime.json` exists, it is available); SSH requires a compatible bridge already on the remote end. Hosts without the bridge installed or without a bridge channel only have tool cards; Relay currently only has tool cards displayed with the conversation record.

## Host version

The template's `engines.dsh` declares both the old 0.2.x and `>=0.3.0-alpha.1 <0.4.0-0`. Run `dsh --version` first to confirm the target; using only this skill's native `ctx.dshGo` interface does not require changing the protocol version. If you also need to control the engine Agent / session, for 0.3 use the official `ctx.agents` and `SessionData` types; do not copy the old `agentLoop` factory or projection private state; these capabilities are not simulated by this skill's test host and must be verified against the target host. The web settings `settings.plugins.tab` has been removed; web extensions should use `settings.section` per the official skill. Do not claim the whole host is compatible just because `--load` passes.

## Steps

1. **Create the directory** (under `$DSH_HOME/dsh-go/plugins/`; it is preserved when the engine resets; `DSH_HOME` defaults to `~/.dsh`):   ```sh
   P="${DSH_HOME:-$HOME/.dsh}/dsh-go/plugins/local-quote"
   mkdir -p "$(dirname "$P")" && cp -r "${DSH_HOME:-$HOME/.dsh}/skills/dsh-go-plugin/template" "$P"
   ```
2. **Rename**: the `name` in `package.json`, the `name` in `cordis.patch.yml`, and the `name` in `lib/index.js` must match in all three places; start with `local-`, using lowercase letters, digits, and `-`.
3. **Write the manifest** (`package.json` → `dshGo`, see the table below), declaring only what you use; `wants` should include only what is actually read.
4. **Write handling** (`lib/index.js`): always write it inside `ctx.inject(['dshGo'], (ctx) => {... })`.
5. **Self-check**, and revise until there are no 'errors':
   ```sh
   node "${DSH_HOME:-$HOME/.dsh}/skills/dsh-go-plugin/kit/bin/check.mjs" "$P" --load
   ```
   `--load` loads your code in an isolated environment: checks whether handlers exist and whether the views drawn by view functions can be rendered by the App.
   `--json` for machine reading; `--lang zh` specifies the language; `--budget toolCard|panel|strip` checks view budgets for the tool card, panel, or status strip; `--app <version>` determines `minApp` against the target App version (when omitted, it uses 999.0.0; `minApp` is not blocked, so you must specify it when checking a target version); newer fields such as panel placement are not version-checked.
6. **Install** (takes effect once installed, no restart needed):
   ```sh
   dsh plugin --profile web add "$P"
   ```
   The profile used by the phone's on-device engine is `web`. The installation is a link pointing to this directory: do not delete the directory.
7. **After changing code**: changes to the manifest (`package.json`) are re-read automatically; changes to code in `lib/` require the user to restart the engine on the app's 'Engine' page to take effect.
8. **Tell the user** what changed and where to see it: pills are above the input box; menu items are in the long-press assistant message menu, grouped by plugin; the status strip is above the input box; panels are in the 'Plugins' tab or 'All features' on the conversation detail page. The first time a button that reads clipboard / input box / messages is tapped, the app asks the user once.

Uninstall: `dsh plugin --profile web remove local-quote`, then delete the directory.

## Manifest (`package.json` → `dshGo`)

```json
{
  "v": 1,
  "title": { "zh": "Quote", "en": "Quote" },
  "icon": "bolt",
  "wants": ["clipboard"],
  "contributes": {
    "composer.actions": [
      { "id": "summarize", "label": "Summarize", "effect": { "type": "insert", "text": "Summarize the above conversation and list three key points." } },
      { "id": "paste-quote", "label": { "zh": "Quote clipboard", "en": "Quote clip" }, "icon": "document" },
    ],
    "message.actions": [{ "id": "save", "label": "Save to notes", "icon": "note" }],
    "composer.strip":   [{ "id": "today", "icon": "chart", "panel": "stats" }],
    "panels":           [{ "id": "stats", "title": "Stats", "icon": "chart", "placement": ["session.tab", "features"] }],
  }
}
```

| Surface | Per plugin | Text limit | Fields | Tap |
|---|---|---|---|---|
| `composer.actions` | 2 | `label` 10 chars | `id` `label` `icon?` `effect?` | With `effect`: the app executes directly, no code; otherwise calls `on(id)` |
| `message.actions` | 2 | `label` 12 chars | Same as above | Same as above |
| `composer.strip` | 1 | `text` 24 chars | `id` `icon?` `text?` `panel?` | `panel` → open that panel; otherwise `on(id)` |
| `panels` | 4 | `title` 16 chars | `id` `title` `icon?` `placement?` `presentation?` `view?` | Buttons / rows / options in the view → `actions` |
| `composer.tools` | 2 | `label` 8 chars | `id` `label` `icon?` `effect?` `panel?` `requires?` | `panel` / `effect` is executed directly by the app (write only one of the two); otherwise `on(id)` |
| `session.actions` | 2 | `label` 12 chars | `id` `label` `icon?` `effect?` `requires?` | Same as pills |
| `turn.note` | 1 | 16 chars per segment | `id` | Not tappable; in `turnNote(id, (scope, emit) =>...)`, `emit({ turnIndex: { text, tone? } })` |

The app also has global limits: at most 8 pills above the input box in total, at most 8 plus-panel tools in total, at most 2 turn footnotes at the same time, and 8 note feed items; extras are not shown. A panel button's pending state label must not exceed 16 chars.

- `title`, `label`, and `text` can be a string or `{ "zh": "...", "en": "..." }`; neither Chinese nor English may exceed the limit. Plugin name `title` ≤ 24 chars.
- `id`: starts with a letter or digit, letters/digits and `_. -`, ≤ 40 chars; **must be unique within the entire plugin** (including across surfaces).
- `wants`: `clipboard` and `draft` (input box text) are only for pills and `composer.tools`; `message` (the body of the long-pressed reply) is only for menu items.
- `placement`: `session.tab` (conversation detail page, scope includes sessionId, default), `features` (all features), `chat.panel` (the sheet opened by the 'Plugins' pill above the chat page input box, scope includes sessionId), `plugin` (panels in the plugin's own entry, newer apps). Can be a string or array; values unknown to older apps are ignored, and panels placed only in `plugin` fall back to `session.tab`.
- `presentation`: `page` (push a whole page, default) or `sheet` (sheet); only newer apps recognize it, older apps ignore it and still open as a page.
- View functions use `caps.components` to determine drawable components and `caps.surfaces` to determine contributed capabilities (e.g. `hasSurface(caps, 'panels')`). `chat.panel` is a `placement` value in the manifest; `caps.surfaces` is not used to detect it; negotiation and fallback for the `plugin` placement follow the rules above.
- Static `effect` can only use `insert` `command` `open` `link` `toast` `copy`.
- `icon`: bolt star sparkle heart flag bookmark pin bell clock alarm calendar todo note document folder search code terminal globe chart lightbulb book puzzle robot chat mail translate image camera mic link summary wrench bug travel school home play refresh archive team wallet palette coin money speaker read copy quote share edit write save paste add remove delete clear fork regenerate reply select-text qr download downloads external info warning check done success error question pending running tip list table panel sidebar menu more expand collapse file folder-open workspace storage pdf zip slides article text diff gallery audio music video video-file play-video pause stop replay generate-image generate-video diagram plugin bot agent skill model tool workflow goal plan job automation command trajectory web web-search browser history time today timezone schedule repeat reminder user account group chats mention invite announcement reaction poll notification send community forum feedback wechat qq telegram discord phone computer cloud server power restart retry theme color text-size pet featured badge favorite settings

Unknown icons are drawn as the default icon, with no error. Do not use lock, key, shield, or similar icons to convey security/privacy: the app does not guarantee those semantics, and it can be misleading.
- `minApp`: optional, minimum app version (e.g. `"1.0.16"`). If the app version is lower, the native part is not shown and the user is prompted to update the app.
- `assets`: optional, an image directory already in the package, e.g. `"assets": "assets"`. Put images in the package under `assets/icons/a.png`, and reference them in views with `src: "asset:icons/a.png"`; the path after `asset:` is relative to this directory.
- `capabilities`: optional capability list. `files` means using the system picker to select files/images (see 'Selecting files and images' below); if an older app or bridge does not negotiate it, ordinary panels can still open.

## Handling (`ctx.dshGo`)

```js
export const name = 'local-quote'
export function apply(ctx) {
  ctx.inject(['dshGo'], (ctx) => {
    // tap on pill / menu item / status strip: (scope, event) → effect
    ctx.dshGo.on('paste-quote', (scope, event) => scope.clipboard? { insert: `> ${scope.clipboard}` }: { toast: 'No text in clipboard' })

    // status strip: push { text ≤ 24, icon?, tone? }; returns a cancel function
    ctx.dshGo.strip('today', (scope, emit, caps) => {
      const tick = () => emit({ text: caps.locale.startsWith('en')? `Today ${count()}`: `Today ${count()}` })
      tick()
      const timer = setInterval(tick, 60_000)
      return () => clearInterval(timer)
    })

    // panel: view (structure) + data (push the full object; the bridge computes the diff) + handling of taps in the view
    ctx.dshGo.panel('stats', {
      view: (scope, caps) => ({ type: 'stack', children: [
        { type: 'metric', label: 'Today', value: { $: 'data.today' } },
        { type: 'actions', items: [{ label: 'Reset', action: 'reset' }] },
      ] }),
      data: (scope, emit, caps) => { emit({ today: count() }); return () => {} },
      actions: { reset: (scope, event) => ({ toast: 'Reset to zero', patch: { today: 0 } }) },
    })
  })
}
```

| Parameter | Content |
|---|---|
| `scope` | `{ sessionId?, turnId?, messageId?, callId? }`; on tap, also includes declared `clipboard` / `draft` / `message` |
| `event` | `{ surface, id, action?, value?, locale }`; panel tap: `action` is the action id in the view, `value` is args (`options` → `{ value }`, `confirm` → `{ confirmed }`) |
| `caps` | View functions: `{ protocol, app, locale, surfaces, components }`; data functions: `{ protocol, locale }` |

**Returned effects** (≤ 4 at a time; only effects returned within 3 seconds after the tap are executed):

| Form | Effect |
|---|---|
| `{ insert: '...' }` | Put into the input box (≤ 2000 chars), **never sends automatically** |
| `{ toast: '...' }` | One-line message (≤ 40 chars) |
| `{ copy: '...' }` | Copy (≤ 8000 chars) |
| `{ link: 'https://...' }` | Opens in the browser after user confirmation; only accepts https |
| `{ open: 'panel:stats' }` / `{ open: 'page id' }` | Open this plugin's panel or an app page |
| `{ command: 'compact' }` | Run a slash command in the current conversation |
| `{ refresh: true }` / `{ patch: { today: 0 } }` | Refetch the source panel's view / merge data; requires this call to have a default panel source |
| `{ type: 'refresh', id: 'stats' }` / `{ refresh: 'stats' }` | Refetch the view of this plugin's declared `stats` panel |
| `{ type: 'patch', id: 'stats', data: { today: 0 } }` | Merge data into this plugin's declared `stats` panel |
| Multiple keys in one object | All execute in order, e.g. `{ copy: md, toast: 'Copied' }` |

Panel `actions` have a default panel source; pills / menu `on(id)` do not, so the target must be specified explicitly. Shorthand only expands top-level effect keys: `{ patch: X }` treats the whole `X` as data and does not treat an `id` inside it as the panel target; when specifying a target, use the full `type` form in the table above.

**Use deferred effects for slow work (calling a model, network access)**: return `pending` first and the app shows a waiting state; results must arrive within ≤ 60 seconds and can only be `insert` `copy` `toast` `patch`; at most 2 per plugin at the same time; `signal` is triggered on cancel / timeout / disconnect; stop when received.

```js
ctx.dshGo.on('translate', (scope) => ({
  pending: { label: 'Translating', timeoutMs: 60_000 },
  result: async (signal) => ({ insert: await translate(scope.clipboard, signal) }),
}))
```

## Views (panels, tool cards)

A JSON component tree. Any value can be a binding `{ "$": "data.a.b" }`, read from pushed data; if unavailable, show '—'; tool cards have no data, so write values directly.

**Choose the view version first**: if the root node omits `v` or has `v: 1`, use v1 components and original styles; when you need new controls, structural components, or bounded styles, write `v: 2` on the root node. The manifest's `dshGo.v` is still `1`, separate from the view version.

The table below lists only the basic v1 components. For the complete v2 components and fields, see the bundled `kit/schema/view.schema.json`; the app repository's `docs/plugins/components.md`, `styles.md`, and `inputs.md` describe the new components, styles, and forms. Do not reject v2 just because a component is not in the table below. When supporting older apps, degrade according to `caps.components` / the SDK's `adaptView`, keeping basic fields such as `text`.

```json
{"v":2,"type":"stack","accent":"teal","children":[
  {"type":"text","text":"Example","style":{"size":"title","weight":"bold"}},
  {"type":"emptyState","title":"No content yet"}
]}
```

| Component | Fields |
|---|---|
| `stack` / `row` | `children` (row wraps automatically on narrow screens); the root node can have `title` |
| `text` | `text`, `tone?: muted` |
| `metric` | `label` `value` `tone?: good\|warn\|bad\|info` `caption?` |
| `chart` | `kind: bar\|hbar\|line\|donut` `categories` `series: [{ name?, values }]` `unit?` `caption?` |
| `compare` | `items: [{ title, badge?, rows: [[name, value]] }]` (2–4 items) |
| `steps` | `items: [{ label, status: done\|current\|todo\|failed, detail? }]` |
| `callout` | `text` `tone?: info\|good\|warn\|bad` |
| `list` | `items: [{ title, subtitle?, trailing?, icon?, tone?, action? }]` (≤ 50) |
| `keyValue` | `items: [[name, value],...]` or `[{ label, value, tone? }]` or `{ name: value }` (≤ 24) |
| `progress` | `value` `max?` (default 100) `label?` `caption?` `tone?` |
| `table` | `columns: [text \| { label, align? }]` (≤ 8) `rows: [[...]]` (≤ 50) |
| `actions` | `items: [{ label, action, icon?, style?: primary\|plain }]` (≤ 4, at most one primary) |
| `options` | `id` `options: [{ label, value? }]` `multi?` `selected?` |
| `confirm` | `id` `confirmLabel?` `cancelLabel?` |
| `image` | `src`: `asset:icons/a.png` (png / jpg / jpeg / webp / gif inside the manifest `assets` directory) or `data:image/png;base64,...` (jpeg / jpg / webp / gif also supported; full string ≤ 65536 chars); `alt?` `aspect?` |

`action` is an action id string, or `{ "id": "open", "args": {... } }` (args ≤ 1 KiB). Limits: panel 32 KiB / 120 components / 8 levels; tool card 8 KiB / 40 / 6 levels; phase 0 tool cards are not tappable.

Tool cards:

```js
presentationMeta: (args, value) => {
  try {   // throwing an error or returning undefined / NaN will fail the entire tool call
    const text = JSON.stringify({ type: 'stack', title: `${value.city} · Today`, children: [{ type: 'metric', label: 'Temperature', value: `${value.temp}°` }] })
    return text.length < 8000 ? { 'dsh-go/view': JSON.parse(text) } : {}
  } catch { return {} }
},
```

## Selecting files and images (NA v1.3, optional)

A plugin can open the system picker after the user taps; the selected content is sent to the current host, and the plugin reads bytes through a one-time handle; it never gets the phone's file path.

- Add `"capabilities": ["files"]` to the manifest; add `"requires": ["files"]` to the button that triggers selection; a selection button in a panel is shown only when `caps.features?.includes('files')`, otherwise show ordinary explanatory text.
- Effect: `effects.pickFile('selected', { maxFiles: 2 })` or `effects.pickImage(...)`; without the SDK, return `{ type: 'pickFile', action: 'selected', maxFiles: 2 }`. `maxFiles` defaults to 1 and accepts only 1–4.
- The callback is in the same panel's `actions[action]`, or falls back to `ctx.dshGo.on(contribution id, handler)`; `event.value` is `{ status: 'selected', files: [{ handle, name, bytes, mediaType, access }] }`, `cancelled`, or `error`.
- Inside the callback, use `ctx.dshGo.readPickedFile(handle)` to get the bytes (an independent copy). The handle is valid only within this one pending callback: after the callback ends, times out, the plugin uninstalls, or the connection drops, it can no longer be read; do not save the handle, and do not build a path from `name`.
- When the app already supports native panels and a compatible bridge is reachable, panels that do not depend on file selection can still be shown even if `files` was not negotiated. The DSH Remote relay currently has no native bridge channel, so native panels are unavailable. `dshGo.v` is still `1`; do not put `1.3`.
- The call that initiates selection must come from a user gesture (`userGesture`) and must not be triggered by the plugin in the background.

```js
ctx.dshGo.on('read', (scope) => [   // same instance: the App treats it as one session
  { type: 'audio', op: 'play', instance: 'reading', src: 'media:speech', key: 'k1' },
  { type: 'voice', op: 'start', instance: 'reading' },
  { type: 'overlay', op: 'show', instance: 'reading', id: 'subtitle' },
])
ctx.dshGo.media('speech', async (scope, { key, signal }) => ({ body: wavBuffer, contentType: 'audio/wav' })) // whole segment, ≤ 16 MiB, within 30 seconds
ctx.dshGo.micro('caption', { data: (scope, emit) => { emit({ text: 'Read so far', progress: 0.3 }); return () => {} } }) // only { text ≤ 240 chars, progress 0–1 }
ctx.dshGo.onCapability((scope, { event }) => {}) // audio.ended / voice.speechStart /...; return value is not executed
```

## Sound and subtitles (v1.2, optional)

Add `"capabilities": ["audio", "voice", "micro", "overlay"]` to the manifest (write only the ones you use), and add `media: [{ id }]`, `micro: [{ id }]`, and `overlays: [{ id, channel }]` to `contributes` (≤ 2 each; ids must not duplicate other contributions); add `"requires": ["audio"]` to buttons that use sound.

Slow work (TTS) goes in `media`, not in `on`. The app handles: stopping playback before notifying when speech starts, asking the user whether they can listen, foreground-only behavior, and automatically stopping listening and closing subtitles when the sound ends. Without TTS, you can synthesize placeholder audio like `examples/plugins/dsh-go-example-readaloud`.

## Rules

- v1 keeps the original styles; v2 can use the colors, semantic type sizes, font weights, spans, and container styles listed in the docs. Do not write arbitrary CSS, font files, dimensions, opacity, gradients, or animation parameters; actual geometry, readable colors, and content bounds are still decided by the app.
- Keep copy short and use full-width punctuation; error messages should sound human ('There is no text in the clipboard'), not English exceptions.
- Do not put keys or tokens in views, manifests, or code; clipboard / messages read are used only for this one tap.
- Do not do anything with side effects when there is no tap; `insert` never sends.
- Write fields according to the selected view version's schema and component catalog, and validate with the bundled checker; do not invent unsupported fields. Full documentation is in the app repository's `docs/plugins/`.
