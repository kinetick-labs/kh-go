---
# dsh-go:managed — the dsh-go app keeps this skill up to date; delete this line to keep your own edits.
name: dsh-go-plugin
description: Write a small local plugin for the dsh-go phone App that shows up in the **phone's native UI**: the capsule above the input box, actions in the reply long-press menu, the status strip, native panels, tool result cards, plus read-aloud, stop-on-speak and subtitles; when done, check it with the built-in checker and install it into the current host. Load this first when the user wants to add something to the dsh-go App that needs logic or data, e.g. "add a button above the input box that translates the clipboard into English", "long-press a message to add 'Save to notes'", "show how much I've used today above the input box", "make a panel for my todos", "render this tool's result as a card", "add a button that reads the reply aloud". Only for the dsh-go phone native UI; if the user wants to change the Harness Web UI / desktop, or explicitly means a web plugin, use the official cordis-plugin-development skill instead — not this skill's directory or install method. Write a small local DSH plugin that shows up natively in the dsh-go phone app; for Harness Web UI / desktop plugins use the official skill instead.
whenToUse: The user wants to add something of their own to the dsh-go phone app (mobile App / native UI) that needs logic or data. For fixed buttons, layout, theme or hiding things use the dsh-go-ui skill (ui.json) instead. For the Harness Web UI / desktop, use the official cordis-plugin-development skill — different directory and install entry.
---

# Writing a small local plugin for dsh-go

A plugin is an npm package directory placed on the host: the `dshGo` manifest in `package.json` declares what appears in the App, and `lib/index.js` handles taps and pushes data in the engine. The App only renders declarations and JSON views; it does not execute plugin code.

## Division of labor with the official skill (decide the UI surface first)

This skill only covers the **native UI of the dsh-go phone App**. Creative mode also loads the official `cordis-plugin-development`, which covers plugins for the **Harness Web UI / desktop**. This skill's template is likewise an npm bundle with `dsh.bundle.patch`; the native UI uses the `dshGo` manifest and `ctx.dshGo`, and does not need the web `dsh.client`. **Decide the UI surface first, then follow the directory and install process of the corresponding skill**:

| What the user wants | Which to use | Directory / install |
|---|---|---|
| Add a capsule, menu item, status strip, native panel, tool result card, read-aloud / subtitles in the phone App | This skill | `$DSH_HOME/dsh-go/plugins/<name>/`, `dsh plugin --profile web add <dir>` |
| Change the dsh-go App's own appearance (top bar buttons, theme, hidden elements) | `dsh-go-ui` (ui.json) | `$DSH_HOME/dsh-go/ui.json` |
| Harness Web UI / desktop plugins, decorations, slots, pages, and engine extensions such as MCP | Official `cordis-plugin-development` | Create package in workspace + `plugin_manager` → `install_bundle` |
| Agent presets, Cordis composition | Official composition skills | Official process |

- When the user doesn't name a UI surface: inside this App the default target is the dsh-go phone native UI (as `AGENTS.md` also says); but if the user explicitly wants the web / desktop version, follow the official skill.
- This skill puts native plugins under `$DSH_HOME/dsh-go/plugins/`, keeps the template's `dsh.bundle.patch` and the package's `cordis.patch.yml`, and installs with `dsh plugin --profile web add`; don't hand-write the profile's package.json / cordis.patch.yml. Web plugins follow the official skill: create the package in the workspace and use `install_bundle`; don't mix the directories and install methods of these two development flows.
- When the same "add a button" could be done on both sides: in dsh-go do the native version first; if the user also wants the web version, have the official skill make a separate one.

## Decide which one first

| What the user wants | How to do it |
|---|---|
| Fixed-text buttons, top bar buttons, hidden elements, theme | Don't write a plugin; change ui.json with the dsh-go-ui skill |
| A button needs to read the clipboard / input box / a reply, or compute something | This skill: `composer.actions` / `message.actions` + `on(id)` |
| A line of numbers always visible | This skill: `composer.strip` + `strip(id)` |
| A whole page of information | This skill: `panels` + `panel(id)` |
| Occasional tools you want handy | This skill: `composer.tools` (plus panel, requires a newer App) |
| Act on the whole conversation: export, archive | This skill: `session.actions` (right sidebar "Info", requires a newer App) |
| A number you see at a glance each turn | This skill: `turn.note` + `turnNote(id)` (turn footnote, requires a newer App) |
| Render a tool's result as a card | This skill: the tool's `output.presentationMeta` returns `{ "dsh-go/view": view }`; no manifest needed |
| Read replies aloud, stop on speak, follow-along subtitles | This skill: `capabilities` + `media` / `micro` / `overlays` (see "Sound and subtitles" below) |

Capsules, menus, status strips and panels require a compatible dsh-go bridge installed on the host, and the App must be able to reach the bridge's HTTP routes; live streaming additionally requires a reachable WebSocket route. The phone's on-device engine ships the bridge with the runtime (if `/etc/dsh-app/runtime.json` exists, it's there); over SSH the remote must already have a compatible bridge. Hosts without the bridge installed or without a bridge channel only get tool cards; Relay currently only shows tool cards inline with the conversation record.

## Host version

The template's `engines.dsh` declares both legacy 0.2.x and `>=0.3.0-alpha.1 <0.4.0-0`. Run `dsh --version` first to confirm the target; using only this skill's native `ctx.dshGo` interface requires no protocol version change. If you also need to control engine Agents / sessions, in 0.3 use the official `ctx.agents` and `SessionData` types, and don't copy the old `agentLoop` factory or projection private state; these capabilities are not simulated by this skill's test host and must be verified against the target host. The web settings `settings.plugins.tab` has been removed; web extensions follow the official skill and use `settings.section`. Don't claim the whole host is compatible just because `--load` passes.

## Steps

1. **Create the directory** (under `$DSH_HOME/dsh-go/plugins/`, preserved when the engine resets; `DSH_HOME` defaults to `~/.dsh`):
   ```sh
   P="${DSH_HOME:-$HOME/.dsh}/dsh-go/plugins/local-quote"
   mkdir -p "$(dirname "$P")" && cp -r "${DSH_HOME:-$HOME/.dsh}/skills/dsh-go-plugin/template" "$P"
   ```
2. **Rename**: the `name` in `package.json`, the `name` in `cordis.patch.yml`, and the `name` in `lib/index.js` must match; start with `local-`, using lowercase letters, digits, and `-`.
3. **Write the manifest** (`package.json` → `dshGo`, see the table below), declaring only what you use; for `wants`, only include what is actually read.
4. **Write the handler** (`lib/index.js`): always inside `ctx.inject(['dshGo'], (ctx) => {... })`.
5. **Self-check** and revise until there are no "errors":
   ```sh
   node "${DSH_HOME:-$HOME/.dsh}/skills/dsh-go-plugin/kit/bin/check.mjs" "$P" --load
   ```
   `--load` loads your code in an isolated environment: checks whether the handler exists, and whether the view App drawn by the view function can draw.
   `--json` for machines; `--lang zh` specifies the language; `--budget toolCard|panel|strip` checks the view budget for a tool card, panel, or status strip; `--app <version>` judges `minApp` against the target App version (when omitted, judges against 999.0.0; `minApp` is not blocked, and you must specify it when checking the target version); newer fields such as panel position are not checked by version.
6. **Install** (takes effect once installed, no restart needed):
   ```sh
   dsh plugin --profile web add "$P"
   ```
   The phone's local engine uses the `web` profile. What is installed is a link pointing to this directory: the directory must not be deleted.
7. **After changing code**: changes to the manifest (`package.json`) are re-read automatically; changes to code in `lib/` take effect only after the user restarts the engine on the app's "Engine" page.
8. **Tell the user** what changed and where to see it: the capsule is above the input box; menu items are in the menu shown by long-pressing an assistant message, grouped by plugin; the status bar is above the input box; the panel is on the "Plugins" tab of the conversation details page or under "All features". The first time a button that reads the clipboard / input box / messages is tapped, the app asks the user once.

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
      { "id": "summarize", "label": "Summarize", "effect": { "type": "insert", "text": "Summarize the conversation above in three bullet points." } },
      { "id": "paste-quote", "label": { "zh": "Quote clipboard", "en": "Quote clip" }, "icon": "document" }
    ],
    "message.actions": [{ "id": "save", "label": "Save to notes", "icon": "note" }],
    "composer.strip":   [{ "id": "today", "icon": "chart", "panel": "stats" }],
"panels":           [{ "id": "stats", "title": "Stats", "icon": "chart", "placement": ["session.tab", "features"] }]
  }
}
```

| 插槽 | 每插件 | 文字上限 | 字段 | 点按 |
|---|---|---|---|---|
| `composer.actions` | 2 | `label` 10 字 | `id` `label` `icon?` `effect?` | 有 `effect`：App 直接执行，不写代码；否则调 `on(id)` |
| `message.actions` | 2 | `label` 12 字 | 同上 | 同上 |
| `composer.strip` | 1 | `text` 24 字 | `id` `icon?` `text?` `panel?` | `panel` → 打开该面板；否则 `on(id)` |
| `panels` | 4 | `title` 16 字 | `id` `title` `icon?` `placement?` `presentation?` `view?` | 视图里的按钮 / 行 / 选项 → `actions` |
| `composer.tools` | 2 | `label` 8 字 | `id` `label` `icon?` `effect?` `panel?` `requires?` | `panel` / `effect` App 直接执行（两者只写一个）；否则 `on(id)` |
| `session.actions` | 2 | `label` 12 字 | `id` `label` `icon?` `effect?` `requires?` | 同胶囊 |
| `turn.note` | 1 | 每段 16 字 | `id` | 不能点；`turnNote(id, (scope, emit) => …)` 里 `emit({ 回合序号: { text, tone? } })` |

App 另有全局上限：输入框上方胶囊合计 8 个、加号面板工具合计 8 个、回合尾注同时 2 个、note feed 8 条；超过的不显示。面板按钮 pending 状态的 label 不超过 16 字。

- `title`、`label`、`text` 写字符串或 `{ "zh": "…", "en": "…" }`；中英文都不能超上限。插件名 `title` ≤ 24 字。
- `id`：字母数字开头，字母数字和 `_ . -`，≤ 40 字；**整个插件内不能重复**（跨插槽也算）。
- `wants`：`clipboard`、`draft`（输入框文字）只给胶囊和 `composer.tools`；`message`（被长按的回复正文）只给菜单项。
- `placement`：`session.tab`（对话详情页，scope 带 sessionId，缺省）、`features`（全部功能）、`chat.panel`（聊天页输入框上方「插件」胶囊打开的弹层，scope 带 sessionId）、`plugin`（插件自己入口里的面板，较新 App）。可写一个字符串或数组；老 App 不认识的值会忽略，只放在 `plugin` 的面板退回 `session.tab`。
- `presentation`：`page`（推整页，缺省）或 `sheet`（弹层）；较新 App 才认，老 App 忽略，仍按页打开。
- 视图函数按 `caps.components` 判断可绘制组件，按 `caps.surfaces` 判断贡献能力（例如 `hasSurface(caps, 'panels')`）。`chat.panel` 是清单中的 `placement` 值，`caps.surfaces` 不用于探测它；`plugin` 位置的协商与回退沿用上文规则。
- 静态 `effect` 只能用 `insert` `command` `open` `link` `toast` `copy`。
- `icon`：bolt star sparkle heart flag bookmark pin bell clock alarm calendar todo note document folder search code terminal globe chart lightbulb book puzzle robot chat mail translate image camera mic link summary wrench bug travel school home play refresh archive team wallet palette coin money speaker read copy quote share edit write save paste add remove delete clear fork regenerate reply select-text qr download downloads external info warning check done success error question pending running tip list table panel sidebar menu more expand collapse file folder-open workspace storage pdf zip slides article text diff gallery audio music video video-file play-video pause stop replay generate-image generate-video diagram plugin bot agent skill model tool workflow goal plan job automation command trajectory web web-search browser history time today timezone schedule repeat reminder user account group chats mention invite announcement reaction poll notification send community forum feedback wechat qq telegram discord phone computer cloud server power restart retry theme color text-size pet featured badge favorite settings

不认识的图标会画成默认图标，不报错。不要用锁、钥匙、盾牌这类图标表达安全/私密：App 不保证这些语义，容易误导。
- `minApp`：可选，最低 App 版本（如 `"1.0.16"`）。App 版本低于它时原生部分不显示，并提示用户更新 App。
- `assets`：可选，包内已有的图片目录，例如 `"assets": "assets"`。把图片放在包内 `assets/icons/a.png`，视图用 `src: "asset:icons/a.png"` 引用；`asset:` 后的路径相对于这个目录。
- `capabilities`：可选能力清单。`files` 表示要用系统选择器选文件/图片（见下文「选择文件与图片」）；旧 App、旧桥不协商时普通面板仍能打开。

## 处理（`ctx.dshGo`）

```js
export const name = 'local-quote'
export function apply(ctx) {
  ctx.inject(['dshGo'], (ctx) => {
    // Taps on capsule / menu item / status bar: (scope, event) → effect
    ctx.dshGo.on('paste-quote', (scope, event) => scope.clipboard? { insert: `> ${scope.clipboard}` }: { toast: 'Clipboard has no text' })

    // Status bar: push { text ≤ 24, icon?, tone? }; returns a cancel function
    ctx.dshGo.strip('today', (scope, emit, caps) => {
      const tick = () => emit({ text: caps.locale.startsWith('en')? `Today ${count()}`: `Today ${count()}` })
      tick()
      const timer = setInterval(tick, 60_000)
      return () => clearInterval(timer)
    })

    // Panel: view (structure) + data (push complete objects, bridge computes deltas) + handling of taps in the view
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

| Parameter | Description |
|---|---|
| `scope` | `{ sessionId?, turnId?, messageId?, callId? }`; on tap, also the declared `clipboard` / `draft` / `message` |
| `event` | `{ surface, id, action?, value?, locale }`; panel taps: `action` is the action id in the view, `value` is the args (`options` → `{ value }`, `confirm` → `{ confirmed }`) |
| `caps` | View functions: `{ protocol, app, locale, surfaces, components }`; data functions: `{ protocol, locale }` |

**Effects returned** (at most 4 per call; only those returned within 3 seconds of the tap are run):

| Form | Effect |
|---|---|
| `{ insert: '...' }` | Puts it into the input box (≤ 2000 chars), **never sends it automatically** |
| `{ toast: '...' }` | A one-line toast (≤ 40 chars) |
| `{ copy: '...' }` | Copy (≤ 8000 chars) |
| `{ link: 'https://...' }` | Opens in the browser after the user confirms; https only |
| `{ open: 'panel:stats' }` / `{ open: 'page id' }` | Opens this plugin's panel or an App page |
| `{ command: 'compact' }` | Runs a slash command in the current conversation |
| `{ refresh: true }` / `{ patch: { today: 0 } }` | Re-fetches the source panel's view / merges data; requires this call to carry the default panel source |
| `{ type: 'refresh', id: 'stats' }` / `{ refresh: 'stats' }` | Re-fetches the view of the `stats` panel declared by this plugin |
| `{ type: 'patch', id: 'stats', data: { today: 0 } }` | Merges data into the `stats` panel declared by this plugin |
| Several keys in one object | All run in order, e.g. `{ copy: md, toast: 'Copied' }` |

Panel `actions` have a default panel source; the capsule / menu `on(id)` does not, so the target must be specified explicitly. The shorthand expands only top-level effect keys: `{ patch: X }` treats the whole of `X` as data and does not treat an `id` inside it as a panel target; to specify a target, use the full `type` form from the table above.

**Slow work (calling models, going online) uses deferred effects**: return `pending` first and the App shows a waiting state; the result must arrive within ≤ 60 seconds and may only be `insert` `copy` `toast` `patch`; at most 2 per plugin at a time; `signal` fires on cancel / timeout / disconnect — stop as soon as you receive it.

```js
ctx.dshGo.on('translate', (scope) => ({
  pending: { label: 'Translating', timeoutMs: 60_000 },
  result: async (signal) => ({ insert: await translate(scope.clipboard, signal) }),
}))
```

## Views (panels, tool cards)

A JSON component tree. Any value can be a binding `{ "$": "data.a.b" }`, taking from pushed data; if unavailable, show "—"; tool cards have no data, so write values directly.

**Choose the view version first**: when the root node has no `v` or has `v: 1`, use v1 components and original styles; when you need new controls, structural components, or bounded styles, write `v: 2` on the root node. The manifest's `dshGo.v` remains `1`, separate from the view version.

The table below lists only v1 basic components. For the full v2 components and fields, see the bundled `kit/schema/view.schema.json`; the App repo's `docs/plugins/components.md`, `styles.md`, and `inputs.md` describe new components, styles, and forms. Do not reject v2 just because a component is not in the table below. When compatible with older Apps, degrade according to `caps.components` / the SDK's `adaptView`, keeping basic fields such as `text`.
```json
{"v":2,"type":"stack","accent":"teal","children":[
  {"type":"text","text":"Example","style":{"size":"title","weight":"bold"}},
  {"type":"emptyState","title":"No content yet"}
]}
```

| Component | Field |
|---|---|
| `stack` / `row` | `children` (row wraps automatically on narrow screens); the root node may have `title` |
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
| `image` | `src`: `asset:icons/a.png` (png / jpg / jpeg / webp / gif inside the manifest `assets` directory) or `data:image/png;base64,...` (also supports jpeg / jpg / webp / gif; full string ≤ 65536 characters); `alt?` `aspect?` |

`action` is an action id string, or `{ "id": "open", "args": {... } }` (args ≤ 1 KiB). Limits: panel 32 KiB / 120 components / 8 levels; tool card 8 KiB / 40 / 6 levels, not clickable in phase 0.

Tool card:

```js
presentationMeta: (args, value) => {
  try {   // Throwing or returning undefined / NaN makes the whole tool call fail
    const text = JSON.stringify({ type: 'stack', title: `${value.city} · Today`, children: [{ type: 'metric', label: 'Temperature', value: `${value.temp}°` }] })
    return text.length < 8000 ? { 'dsh-go/view': JSON.parse(text) } : {}
  } catch { return {} }
},
```

## Selecting files and images (NA v1.3, optional)

After the user taps, the plugin can open the system picker; the selected content is sent to the current host, and the plugin reads bytes through a one-time handle. It does not receive the phone's file path.

- Add `"capabilities": ["files"]` to the manifest; add `"requires": ["files"]` to the button that triggers selection; the select button in the panel is shown only when `caps.features?.includes('files')`; otherwise, show normal explanatory text.
- Effects: `effects.pickFile('selected', { maxFiles: 2 })` or `effects.pickImage(...)`; without the SDK, return `{ type: 'pickFile', action: 'selected', maxFiles: 2 }`. `maxFiles` defaults to 1 and accepts only 1–4.
- The callback is in `actions[action]` of the same panel, or falls back to `ctx.dshGo.on(contribution id, handler)`; `event.value` is `{ status: 'selected', files: [{ handle, name, bytes, mediaType, access }] }`, `cancelled`, or `error`.
- Inside the callback, use `ctx.dshGo.readPickedFile(handle)` to get bytes (an independent copy). The handle is valid only within this one pending callback: after the callback ends, times out, is unloaded, or disconnects, it can no longer be read; do not save the handle, and do not use `name` to build a path.
- When the App already supports native panels and a compatible bridge is reachable, panels that do not depend on file selection can still be shown without negotiating `files`. DSH Remote relay currently has no native bridge channel, so native panels are unavailable. `dshGo.v` is still `1`; do not fill in `1.3`.
- The call that initiates selection must come from a user gesture (`userGesture`) and must not be triggered automatically in the background.

## Sound and subtitles (v1.2, optional)

Add `"capabilities": ["audio", "voice", "micro", "overlay"]` to the manifest (write only the ones you use), and add `media: [{ id }]`, `micro: [{ id }]`, and `overlays: [{ id, channel }]` to `contributes` (each ≤ 2; ids must not duplicate other contributions); add `"requires": ["audio"]` to buttons that use sound.

```js
ctx.dshGo.on('read', (scope) => [   // same instance: the App treats it as one conversation
  { type: 'audio', op: 'play', instance: 'reading', src: 'media:speech', key: 'k1' },
  { type: 'voice', op: 'start', instance: 'reading' },
  { type: 'overlay', op: 'show', instance: 'reading', id: 'subtitle' },
])
ctx.dshGo.media('speech', async (scope, { key, signal }) => ({ body: wavBuffer, contentType: 'audio/wav' })) // whole clip, ≤ 16 MiB, within 30 seconds
ctx.dshGo.micro('caption', { data: (scope, emit) => { emit({ text: 'read up to here', progress: 0.3 }); return () => {} } }) // only { text ≤ 240 chars, progress 0–1 }
ctx.dshGo.onCapability((scope, { event }) => {}) // audio.ended / voice.speechStart /...; the return value is not executed
```

Slow things (TTS) go in `media`, not in `on`. The app is responsible for: stopping playback before speaking and then notifying, asking the user whether they can listen, only in the foreground, and automatically stopping listening and turning off subtitles after the sound ends. If TTS is unavailable, you can synthesize a placeholder sound like `examples/plugins/dsh-go-example-readaloud` does.

## Rules

- v1 keeps the original styles; v2 can use the colors, semantic font sizes, font weights, spans, and container styles listed in the docs. Do not write arbitrary CSS, font files, dimensions, opacity, gradients, or animation parameters; the actual geometry, readable colors, and content boundaries are still decided by the app.
- Keep copy short and use full-width punctuation; make errors sound human ( "There is no text in the clipboard"), and do not write English exception messages.
- Do not put keys or tokens in views, manifests, or code; the clipboard/messages read are used only for this one tap.
- Do not do anything with side effects when there is no tap; `insert` never sends.
- Write fields according to the schema and component catalog of the selected view version, and verify with the built-in checker; do not invent unsupported fields. Full documentation is in the app repository's `docs/plugins/`.
