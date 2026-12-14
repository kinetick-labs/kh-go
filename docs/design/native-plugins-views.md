# Native plugin view format v1 / v2

> 2026-10-25. Implementation spec for `native-plugins.md` §3.3, §3.4, §3.7, §3.8: what the UI a plugin hands to the App looks like, how the App renders it, and what happens when it cannot render it.
> Machine-readable source of truth: `sdk/plugin-kit/schema/view.schema.json` (kept in sync with this document; if they conflict, the schema wins).
> For transport, manifest, and invoke request bodies, see the native plugin protocol (NA protocol, `native-plugins-protocol.md`). This document only covers the "view" layer.

## 0. Key points

| Item | Rule |
|---|---|
| What it is | A JSON component tree. A superset of the 10 components in `dsh-ui` phase 1, plus `list`, `keyValue`, `progress`, `table`, `actions`, and `image`, for 16 total |
| Who renders it | The App's `dsh_ui` renderer. Model output ```` ```dsh-ui ```` cards and plugin views go through the same parser; only the "profile" differs (§6) |
| Where it is used | Tool card `tool.card` (phase 0), panel `panel`, status strip `composer.strip` (phase 1) |
| Data | View and data are separate. Any value position can contain a binding `{ "$": "data.a.b" }`; if it cannot be resolved, "—" is displayed |
| Look and feel | v1 preserves the original components and semantic tones; v2 explicitly exposes bounded styling (§7). Actual geometry, readable colors, and attribution are decided by the App |
| Taps | Only ever become one invoke back to the plugin itself; no direct capabilities such as authorization, sending, or navigation |
| Errors | Render as much as possible: unknown components draw as gray placeholders, over-limit content is truncated and marked, and a broken root node degrades the whole thing to a single line: "Plugin UI error" |

## 1. Structure

```jsonc
{
  "type": "stack",                // root node: any component, usually stack
  "title": "Tokyo · Next 3 days",      // optional, only recognized on the root node; it is the summary of the tool card's collapsed row
  "v": 1,                         // optional; currently only 1
  "children": [
    { "type": "row", "children": [
      { "type": "metric", "label": "High", "value": "21°" },
      { "type": "metric", "label": "Low", "value": { "$": "data.low" } } ],
    { "type": "chart", "kind": "line", "categories": ["Sat", "Sun", "Mon"],
      "series": [{ "name": "Temperature", "values": [21, 19, 17] }], "unit": "°C" }
  ]
}
```

- Each node is `{ "type": componentName,...properties }`. Property names are case-sensitive.
- **Unrecognized properties are always ignored** (no error), so plugins can be compatible with both old and new versions of the App.
- Text properties accept strings; if written as a number or boolean, display as text (`3` → "3", `true` → "Yes"). Numbers ten thousand and above automatically get thousands separators.
- Lenient handling matches `dsh-ui`: arrays wrapped as `{ "item": [...] }` are unwrapped; numeric fields (`value`, `max`, `values`,...) also accept numeric strings; comments and trailing commas in JSON are tolerated only in model cards; plugin views must be strict JSON.

## 2. Component catalog

"Text" = string (or number, boolean). All properties can be bindings (§3), except `type`.

### 2.1 Phase 1: 10 types (same as `dsh-ui`)

| Component | Properties | Description |
|---|---|---|
| `stack` | `children`: 1 or more components | Vertical |
| `row` | `children` | Horizontal; calculates how many fit per row based on the widest child, wraps automatically on narrow screens, columns always aligned |
| `text` | `text`: text; `tone?`: `muted` | Paragraph. In plugin views only paragraphs, line breaks, `**bold**`, `` `inline code` `` are recognized; links show text only, images show alt text only, HTML, tables, formulas are shown as raw text (§7) |
| `metric` | `label`, `value`; `tone?`: good · warn · bad · info; `caption?` | One key number. Unit one size smaller, secondary color, tabular numbers |
| `chart` | `kind`: bar · hbar · line · donut; `categories`; `series: [{name?, values}]`; `unit?`; `caption?` | Chart. Donut only draws the first series |
| `compare` | `items: [{title, badge?, rows: [[name, value]]}]` | 2–4 comparison cards |
| `steps` | `items: [{label, status, detail?}]`, `status`: done · current · todo · failed | Steps and progress |
| `callout` | `text`; `tone?`: info · good · warn · bad | Callout. Text rules same as `text` |
| `options` | `id`; `options: [{label, description?, value?}]`; `multi?`; `selected?` | Options. Tap goes through invoke (§4), does not send message |
| `confirm` | `id`; `confirmLabel?`, `cancelLabel?` (≤ 12 chars) | A pair of confirm / cancel buttons. Tap goes through invoke |

Properties in plugin views beyond model cards: `metric.tone` can be `info`; `options`' `value` (value returned on tap, defaults to `label`) and `selected` (currently selected `value` or `label`, single or array, maintained by the plugin).

### 2.2 Six new types

| Component | Properties | Description |
|---|---|---|
| `list` | `items: [{title, subtitle?, trailing?, icon?, tone?, action?}]` | A group of rows, placed in a shallow-background well, no lines between rows. Single-line 52, two-line 64. `trailing` is the value or state at row end (tabular numbers); `tone` colors trailing text and icon; rows with `action` are tappable and have a trailing chevron |
| `keyValue` | `items`: `[[name, value],...]`, `[{label, value, tone?},...]`, or `{name: value}` | "Name...... value" two columns, values right-aligned, tabular numbers |
| `progress` | `value`; `max?` (default 100); `label?`; `caption?`; `tone?`: good · warn · bad · info | A progress bar. `caption` displays percentage by default; values outside 0–`max` are drawn at the boundary |
| `table` | `columns: [text \| {label, align?: start \| end}]`; `rows: [[cell,...],...]` | Table. Auto right-align when the whole column is numeric; horizontal scroll when it doesn't fit. Cells accept text or numbers |
| `actions` | `items: [{label, icon?, style?: primary \| plain, action}]` | Button group. 1–2 side-by-side equal width, 3–4 vertical. At most one `primary` per view; extras drawn as `plain` |
| `image` | `src`; `alt?`; `aspect?` (width / height, 0.25–4); `caption?` | Image. `src` accepts only two forms: the plugin's own resources `asset:<path>` (png / jpg / webp / gif in the `dshGo.assets` directory; the App resolves to `/dsh-go/v1/assets/<packageName>/<path>` from NA protocol §4.6 and fetches with credentials), and ≤ 64 KiB `data:image/{png,jpeg,webp,gif};base64,...`. If `aspect` is set, reserve space by ratio first to avoid jumping |

`icon` accepts only icon names from ui.json (same as the `icon` enum in `app/assets/skills/dsh-go-ui/schema.json`, 43 total). Unrecognized names draw the default icon.

### 2.3 Tone allowlist

| Tone | Meaning | Used in |
|---|---|---|
| `good` | Success, positive | metric, callout, list, keyValue, progress |
| `warn` | Attention | Same as above |
| `bad` | Failure, risk | Same as above |
| `info` | Neutral notice | metric, callout, list, keyValue, progress |
| `muted` | Secondary | text, list, keyValue |

Aliases accepted as-is: `success` / `positive` → good, `warning` / `caution` → warn, `danger` / `error` / `negative` → bad, `note` → info, `secondary` → muted. Other values are ignored and drawn without tone. Colors change with the App's light/dark mode; plugins cannot get specific colors.

## 3. Data binding

```json
{ "type": "metric", "label": "This conversation", "value": { "$": "data.session.cost" } }
```

| Rule | Description |
|---|---|
| Syntax | An object with exactly one key, `$`, whose value is a path string. One extra key makes it a normal object |
| Path | Starts with `data`, followed by `.key` or `[index]`: `data.rows[0].name` and `data.rows.0.name` are equivalent. At most 16 segments |
| Position | Any property value, array element, or even an entire child node or the entire `children` array. `type` cannot be bound (a bound `type` is treated as missing) |
| Evaluation | Evaluate first, then validate: bound values and literal values are subject to the same type checks and limits |
| Not found | Text displays "—"; points in charts are left blank; for components that need an array (list, table, chart, etc.), when they receive an empty array or the value cannot be resolved, a single line "No data" is shown in place, and this is not an error; button groups (`actions`) draw nothing when they have no buttons. Writing the literal `[]` directly behaves the same way (the schema does not require at least one item; only `table.columns` cannot be empty) |
| Tool card | There is no data model, so all bindings resolve to nothing. For tool cards, write values directly |
| Phase 2 | Formulas `{ "=": "..." }`, done together with input controls (behavior-compatible with DS Bot `formula.js`; see THIRD_PARTY_NOTICES.md for the source) |

Data is pushed by the plugin; for patch merge rules, see the NA protocol. Each time the App receives new data, it re-evaluates the entire tree (views are bounded, so the cost is very small).

## 4. Tap → invoke

Clickable elements in a plugin view only produce one "action"; the App sends an invoke back to **this plugin itself**, and the effect (insert into input box, toast, copy, etc.) is determined by the plugin's return value, through the whitelist in `native-plugins.md` §3.5.

Action reference syntax:

```jsonc
"action": "refresh"                                  // shorthand: only id
"action": { "id": "open", "args": { "row": 3 } }     // with arguments
```

- `id`: `^[A-Za-z0-9][A-Za-z0-9._:-]{0,63}$`.
- `args`: JSON object, ≤ 1 KiB after evaluation; if exceeded, this action is invalidated (element not tappable, record one issue).

| Element | invoke `id` | invoke `args` |
|---|---|---|
| `actions` button | button's `action.id` | button's `action.args` (default `{}`) |
| `list` row | row's `action.id` | row's `action.args` |
| `options` (single-select) | `options.id` | `{ "value": option's value?? label }` |
| `options` (`multi: true`) | `options.id` | `{ "values": [values of all selected items after tap] }`, sent once per tap |
| `confirm` | `confirm.id` | `{ "confirmed": true \| false }` |

The App sends it after attaching the plugin package name and scope, corresponding to NA protocol §4.4: `surface: "panel"`, `id` = panel id, `action` = invoke id from the table above, `value` = args from the table above. Tool cards have no invoke in v1 (bridge returns 400 for `surface: "tool.card"`), see "Places that cannot be tapped" in the table below.

| Behavior | Rule |
|---|---|
| Feedback | After tap, this element shows a small ring until invoke returns. While waiting for a result, the same element is not triggered repeatedly (`options`, `confirm` wait as a whole group); other elements in the view remain tappable as usual |
| Selected state | `options` are drawn as selected first on tap; revert if invoke fails. Afterwards, the `selected` pushed by the plugin is authoritative |
| Failure | Element becomes tappable again; the error message is provided uniformly by the App, no error text appears in the plugin view |
| Places that cannot be tapped | Phase 0 tool cards have no invoke channel: `actions`, `confirm` are not displayed; `options` are displayed as a read-only list (`selected` checked); `list` rows have no chevron |
| No message sent | `options` / `confirm` in plugin views never send `[dsh-ui reply]` messages like model cards do |

## 5. Limits

| Item | Tool card `toolCard` | Panel `panel` | Strip `strip` | Model card (unchanged) |
|---|---|---|---|---|
| View size (UTF-8 JSON, excluding data) | 8 KiB | 32 KiB | 2 KiB | 16 KiB |
| JSON nesting depth (raw structure) | 64 | 64 | 64 | 64 |
| Component nodes | 40 | 120 | 8 | 40 |
| Component depth | 6 | 8 | 3 | 6 |
| Children per `stack` / `row` | 16 | 32 | 4 | 16 |
| `list` rows · `table` rows | 50 · 50 | 50 · 50 | — | — |
| `table` columns | 8 | 8 | — | — |
| `keyValue` entries | 24 | 24 | — | — |
| `actions` buttons | 4 | 4 | — | — |
| `options` choices · `steps` steps | 8 · 12 | 8 · 12 | — | 8 · 12 |
| `chart` points · series | 60 · 6 | 60 · 6 | — | 60 · 6 |
| `compare` items · rows | 4 · 8 | 4 · 8 | — | 4 · 8 |
| Text · labels | 2000 · 200 chars | 2000 · 200 chars | 200 chars | 2000 · 200 chars |
| `image` `data:` | 64 KiB, and subject to the 8 KiB total budget | 64 KiB | — | Not accepted |
| Image pixels | Each side ≤ 4096, total ≤ 4 million | Same | — | — |
| Action `args` | 1 KiB | 1 KiB | — | — |

- View size or JSON nesting over limit: whole block falls back (§6). All other over-limit cases are truncated, with a small line below the truncated component ("Truncated: 3 more items not shown").
- Under the strip budget, draw only one line: `text` text, `metric` "name value", `progress` label and percentage, joined by " · "; other components are skipped. v1's `composer.strip` does not use the component tree (NA protocol §4.5: the plugin pushes `{text, icon, tone}`, the App draws directly); this slot is reserved for later.

### 5.1 View v2 input and structure budgets

Full field conventions and state order see [`docs/plugins/inputs.md`](../plugins/inputs.md) ([English](../plugins/inputs.md)). These limits stack on the table above and do not replace the original total budgets. New nodes are recognized only under root `v: 2`. When a model card writes `v: 2`, it is read with the interactive card profile; components and limits see [`dsh-ui-live-cards.md`](dsh-ui-live-cards.md).

| Item | Panel | Tool card | Strip |
|---|---|---|---|
| Inputs / forms | Editable; max 32 inputs per view | Read-only, no submit; still limited to 32 and the total node budget | Not available |
| tabs / collapsible groups / pagination / grid / timeline / display components | Available | Available, local toggles do not invoke | Not available |
| Direct children per new container | 32 | 16 | — |
| options | 24 per field, unique values | Same | — |
| tabs / accordion / carousel group count | 8 | 8, additionally constrained by total nodes | — |
| timeline items | 24 | 24, additionally constrained by total nodes | — |
| grid columns | 1–4 | 1–4 | — |
| textField length / rows | 2000 Unicode scalars / 8 rows | Same | — |
| slider equal steps / rating max | 1–1000 / 1–10 | Same | — |
| codeBlock | 8000 UTF-16 code units | Same, additionally constrained by 8 KiB | — |
| avatar | Follows image source / pixel budget, 48dp square | Same | — |
| form / onChange dynamic invoke.value | 4 KiB UTF-8 JSON, including static args | Not sent | — |
| formulas | 256 UTF-16 code units / 128 tokens / 16 levels of parse recursion | Same | Not used for new components |

Hidden descendants still count toward the budget; group titles also occupy a node. Fields beyond the input count become placeholders; collections over limit are truncated and diagnosed. Invalid values and oversized submissions in forms keep drafts, report errors inline, and are not truncated then sent. Writable paths max 16 segments / 256 chars; array indices, prototype names, and parent-child overlapping bindings are forbidden. Fixed pattern names are email / integer / decimal / alphanumeric / slug.

Each panel has at most one in-flight invoke and 120 pending requests; changes to the same field are coalesced, the change send window is 250ms, and submit uses a value snapshot. The 250ms is a scheduling choice inherited from the existing 4Hz channel policy, not real-device latency data. On failure keep the draft; offline stops pending requests and does not auto-replay. Full concurrency boundaries, finite formula language, and cross-panel restrictions see the author docs.

## 6. Error tolerance

| Case | Display |
|---|---|
| View is not an object, over size, nested too deep, root node `type` missing or unrecognized | Whole block falls back to one line "Plugin UI error" (tool card still shows result text below this line) |
| Child node `type` unrecognized, missing required property | This child is replaced with one gray placeholder line, the rest drawn normally |
| Root node is a container, but all children are placeholders | Treat as root node broken |
| Unknown properties, unknown tone, unknown icon | Ignore (icon draws the default icon) |
| Binding cannot be resolved | See §3 |
| Image address invalid, dimensions over limit, no image resolver | In-place one-line shallow placeholder "Image cannot be displayed" (height 48) |
| Image fails to load | Show "Image cannot be displayed" in the already reserved image space, no jumping |
| Data contains NaN, infinity, overlong string | Numeric value left blank, text truncated |

The same parser is split by "profile" into two:

| | Model card (```` ```dsh-ui ````) | Plugin view |
|---|---|---|
| Components | Phase 1: 10 types | 16 types |
| Bindings | Not recognized | Recognized |
| `text` | Full Markdown | Restricted text (§7) |
| `options` / `confirm` | Sends `[dsh-ui reply]` message | invoke |
| Limits | Phase 1 limits (unchanged) | Per budget (§5) |

All issues are collected in the parse result with paths (`view.children[2].items[0].action`); the plugin detail page's "Native UI" line displays accordingly, with no popup.

## 7. v2 styles and boundaries

Root node explicitly `v: 2` enables the new styles; omitted or `v: 1` keeps the original render path. Detailed author syntax, colors, and examples see [Styles](../plugins/styles.md); the only machine spec remains `sdk/plugin-kit/schema/view.schema.json`. NA main protocol's `v: 1` does not change with the view version.

### 7.1 Available

| Scope | Bounded syntax |
|---|---|
| Text | 28 / 24 / 20 / 16 / 13 / 14 dp correspond to display / title / subtitle / body / caption / mono; four weights, italic, underline, strikethrough; start / center / end; ellipsis after 1–20 lines; system TextScaler continues to apply |
| spans | per-span text / color / weight / mono / background; each text ≤ 32, tool card / panel / strip whole tree ≤ 64 / 256 / 16; shares the node text budget, required text retained as v1 fallback |
| Colors | root accent, ten named colors, #RRGGBB; evaluated separately against the actual opaque backgrounds in light/dark; all new text ≥ 4.5:1, large text also uses this stronger lower bound |
| Containers | plain / surface / tinted / outlined; gap, equal padding on all sides S / M / L (8 / 12 / 16); alignment, equal division or integer weights for 1–8 columns (1–12), dividers; corner radius follows the App |
| Actions | v2 actions / confirm are plugin outlined buttons, at least 48 dp, 12 dp padding on all sides; equal height in the same row, long labels can wrap |

Color correction is checked after 8-bit quantization, not by rounding contrast. Search 16 steps toward black and white respectively; every retained candidate already meets the lower bound; at least one of black or white reaches `sqrt(21) > 4.5` against any opaque sRGB background, so a feasible result always exists. This construction proves the lower bound of the returned value, not that it is the minimum color difference in all color spaces. Original colors, corrected colors, and lower bounds for both themes are written into parse diagnostics; the SDK validator reproduces the same algorithm. Background tint is fixed at 10% light, 16% dark, computed each time from the fixed base color, with no alpha stacking.

All size budgets are still governed by §5. styles do not add arbitrary dimensions, pixel coordinates, or execution capability; tool cards remain read-only, the strip remains one line of plain text. Columns automatically reduce when width is insufficient; tests cover 320 / 390 dp, 0.85× / 1× / 1.3× / 2× text; button padding and same-row height are actually measured by component tests.

Layout sets `M = 136 × clamp(font scale, 1, 2)`: when the container's current width is W and requested padding is P, the actual value on all sides is `min(P, max(0, (W−M)/2))`. Narrow hosts no longer consume extra whitespace; multi-level nesting cannot repeatedly erode M. row, after subtracting gap, checks each column by weight; if insufficient, reduce columns; actions/confirm stack vertically when each button lacks M, and only actual same-row items have equal height. Layout-time reduction can be inspected via `plugin-v2-padding:<path>`; do not fabricate parse errors or add layout-time notifications. Seven-level L, weighted row, 1/2/4 actions and confirm at 160/320/960 dp, 1×/2× regression cover real target boundaries, not just local minWidth.

Chart selection state is also subject to contrast constraints after final composition: v2 Canvas and donut chart legend keep unselected categories opaque; names, values, units, percentages continue ≥4.5:1, color keys continue ≥3:1. v1 still retains the original faded pixel behavior.

### 7.2 Mechanically checkable anti-impersonation rules

1. Panel and tool card v2 content is always within the App-controlled opaque outer boundary; the fixed "Plugin content" marker is outside the author tree; content is clipped within the boundary; the strip retains fixed icon attribution. View style cannot override or hide these markers.
2. The component allowlist has no approval card, native authorization button, or system dialog. Nodes with `role` system / approval / authorization / dialog / permission are invalid; other roles do not map to native roles. `actions.items[].style: primary` in v2 is downgraded to a plugin outlined button and diagnosed.
3. Read-only allowlist of style fields. position / left / right / top / bottom / width / height / radius / borderRadius / elevation / shadow / fontFamily / fontSize / lineHeight / opacity / gradient / transform / zIndex etc. cannot execute; unknown styles are also diagnosed then ignored.
4. spans have no event or link recognizer; actions remain invoke of the owning plugin; approval semantics and authorization effects are not gained through new styles.

**Guaranteed scope** is the host ownership boundary, component and action permissions, executable styles, contrast of actual foreground/background, and resource budgets. It cannot prove that the visual semantics of arbitrary content cannot impersonate the system: existing legitimate PNG / JPEG etc. can contain system screenshots, and ordinary text can also mislead. While retaining image capability, this residual risk must be stated truthfully; the structural allowlist cannot be called semantic recognition of arbitrary bitmaps.

### 7.3 Still not available

| Not available | Reason / alternative |
|---|---|
| Font files, arbitrary font sizes, line heights, corner radii, width/height, positioning, stacking, shadows | The App manages fonts, geometry, and attribution boundary; use semantic scale and container composition instead |
| Author opacity, gradients, animation parameters | Background changes increase contrast verification complexity; use fixed light background and existing App motion |
| `http(s)` external images, bridging other routes, SVG | Images only from the plugin resource directory or inline bitmaps; keep existing path, byte, and pixel validation |
| Tappable links, HTML in text | Use invoke's link effect, keep existing domain confirmation |
| Approval, authorization, system dialogs, password capabilities | Not part of the plugin view language; new ordinary inputs also cannot gain password type |
| Custom components, external code, arbitrary expressions | The App interprets restricted JSON; formulas only allow the separately defined bounded evaluator |

Design tradeoffs: maintaining only semantic colors gives insufficient expressiveness; arbitrary CSS / RGBA / gradients would expand the geometry and color proof surface. Use an opaque host boundary, fixed light background, and bounded semantic styles, retain arbitrary six-digit requested colors, and separately state structural guarantees and residual semantic risk.

## 8. Tool card (Phase 0)

### 8.1 How authors write

```ts
defineTool({
  name: 'weather',
  // …
  output: {
    schema, render,
    presentationMeta: (args, value) => ({
      'dsh-go/view': {
        type: 'stack', title: `${value.city} · Next 3 days`,
        children: [/* metric / chart … */],
      },
    }),
  },
})
```

- The return value of `presentationMeta` is an object; dsh-go only reads the `"dsh-go/view"` key from it. Other keys in the same object (metadata for the official web version) are independent.
- It must be a pure function and must not throw: KH Go calls it after the tool succeeds, and **throwing will make this tool call fail**.
- It exists only when the tool succeeds; failed calls display errors as usual.
- The view is ≤ 8 KiB (it is written into the conversation log). Tool cards have no data model, so write values directly; phase 0 is not clickable.
- Images can only use `data:`: the conversation log only has the tool name, so the App does not know which plugin package it belongs to, and `asset:` cannot be resolved.

### 8.2 Flow (source verified, KH Go 0.2.1-rc.2)

```
defineTool output.presentationMeta(args, value)
  → ToolRegistry.createSuccessResult: called after success, snapshots into lossless JSON as result.meta
      @deepseek-ai/dsh-tools lib/types/schema.d.ts:192, lib/index.js:3637-3667
  → appendToolResult: session.append("tool/result", { turn, step, message, error?, meta })
      @deepseek-ai/dsh-agent-loop  lib/index.js:691-707
  → conversation log (jsonl, persisted; carried when re-entering the conversation, replaying, and exporting)
  → App: SessionLogEvent.fromJson → ToolResultEvent.meta = data["meta"]
      packages/dsh_client/lib/src/models.dart:1264、1523
  → ChatTranscript: ToolChatItem.meta = result.meta
      packages/dsh_client/lib/src/transcript.dart:525
  → ToolView.pluginView = parsePluginView(meta["dsh-go/view"], budget: toolCard)
      app/lib/ui/chat/tool_view.dart
```

- Field name: `data.meta` of the `tool/result` event is exactly the return value of `presentationMeta`, with no extra wrapper. So the App reads `meta["dsh-go/view"]`.
- KH Go does not limit the size of meta; 8 KiB is our rule, and the App degrades when it is exceeded.
- The official web version (`dsh-client-ui-tool`) only reads meta for built-in tools; plugin tools render generic cards, and extra keys do not affect it.
- Relay host: meta travels with the conversation log and does not go through the bridge; theoretically usable, pending real-world testing.
- Real-world test (10-25): used KH Go 0.2.1-rc.2 in `runtime/.work/x86_64/dsh-prefix` to run `dsh headless` (throwaway HOME, fake model, one test tool with `presentationMeta`), and in the persisted `tool/result` event, `data.meta` was exactly `{"dsh-go/view": {...}, "other": "kept"}`. After removing the system prompt and paths, this log was saved as `app/test/plugins/view/fixtures/live_tool_card.jsonl`; `plugin_tool_card_test.dart` uses it to go through `ChatTranscript` → `ToolRow` to verify that the card renders.

### 8.3 How the App displays it

| Position | Has `dsh-go/view` and can render | Has it but cannot render | Does not have it |
|---|---|---|---|
| Tool row | **Expanded by default**: native card (same card set as model cards); arguments and raw result are tucked into "Details" under the card and collapsed by default. The row still shows the argument summary as usual; when the row is collapsed, the summary is replaced by the view `title` (if `title` is not set, it stays as before) | Collapsed by default; expanding shows a single line "Plugin UI error", and arguments and result are still shown below as usual | As before |
| Tool group | Calls with cards do not join groups: they split consecutive calls, and the segments before and after behave as usual (≥ 3 calls form a group) | As before | As before |
| After a turn ends and is folded | Tool rows are collected into "Completed · N tool calls"; **the card itself stays in the message stream**, after the collapsed row and before the final answer (like artifact cards, it stays outside the fold); expanding the fold shows tool rows without cards inside, and no second card appears | Folded as before | Folded as before |

- When a result arrives late (running → success), the card expands accordingly; cards the user has manually collapsed no longer auto-expand.
- The card exposed after folding uses the same row primary key as this call (`t<callId>`); changing from "tool row + card" to "card only" is the same element, so no entrance animation is played; the fold key rules (`tp<start>`, interjection slice `tp<start>@<interjection seq>`) are unchanged.
- Implementation: `ToolCallRow.card` (`ToolCardPlacement.inline` / `cardOnly` / `rowOnly`, `app/lib/ui/chat/tool_view.dart`), `deriveRows`' `flushTools` and `fold` (`app/lib/ui/chat/chat_rows.dart`).

Parse results are cached by the `meta` object, so list scrolling does not re-parse; a bad card only affects its own row.

## 9. App-side API

```dart
import 'package:dsh_app/ui/plugins/view/plugin_view.dart';
```

| Name | Signature | Description |
|---|---|---|
| `PluginView` | `PluginView({required Object? view, Object? data, PluginActionHandler? onAction, PluginViewBudget budget = PluginViewBudget.panel, PluginImageResolver? imageResolver, bool showTitle = true, bool animate = false})` | Draws content only (title + components), with no outer frame. `view` / `data` are decoded JSON. When `onAction` is null, it is read-only (§4 "places that cannot be clicked"). If the root node is broken, draws a single line "Plugin UI error" |
| `PluginFrame` | `PluginFrame({required String pluginName, String? icon, Widget? trailing, bool surface = true, required Widget child})` | Attribution frame: glass card (corner radius 20, padding 16), with a top row of plugin icon + plugin name (secondary color); `trailing` is placed at the end of this row (e.g., refresh button). `icon` is a ui.json icon name; if omitted, draws the first character of the plugin name. `surface: false` draws only the attribution row, for places already inside a card or overlay |
| `PluginViewBudget` | `toolCard` · `panel` · `strip` | §5's three budget tiers |
| `PluginActionHandler` | `Future<bool> Function(PluginAction action)` | Sends invoke and applies the effect; returning false means failure (element reverted). Do not throw inside it |
| `PluginAction` | `{String id, Map<String, Object?> args, PluginActionSource source, String path}` | `source`: button · row · option · confirm; `path` is the element's path in the view, for debugging |
| `PluginImageResolver` | `ImageProvider? Function(String src)` | Receives `asset:<path>`, builds `/dsh-go/v1/assets/<package name>/<path>`, and fetches the image with credentials; returns null to draw a placeholder (`data:` images are decoded by the App itself and do not go through it). You can also place `PluginImages(resolver:, child:)` at a higher level |
| `parsePluginView` | `DshUiParse parsePluginView(Object? view, {Object? data, PluginViewBudget budget = PluginViewBudget.panel})` | Parses + evaluates + validates, cached by object identity. `DshUiParsed.view.issues` is a list of issues with paths (used by the plugin details page) |
| `resolvePluginBinding` | `Object? resolvePluginBinding(Object? value, Object? data)` | Pure function: if `value` is a binding, returns the resolved value (null if not found); otherwise returns it unchanged |
| `pluginBindingText` | `String pluginBindingText(Object? value, Object? data, {int max = 200})` | Pure function: after evaluation, converts to display text; if not found, "—"; if too long, truncates and appends "...". Used by the status strip |
| `resolvePluginBindings` | `Object? resolvePluginBindings(Object? value, Object? data)` | Pure function: deep-evaluates the entire JSON tree (null if not found) |
| `toolCardViewKey` | `'dsh-go/view'` | Key in tool meta |
| `PluginViewBody` · `PluginViewError` · `PluginToolCard` · `PluginMark` | — | Parsed view body, a single line "Plugin UI error", tool row expanded area, small attribution mark (20 × 20), for places that need them split out |

- **Cached by object identity**: `parsePluginView` / `PluginView` use the object identity of `view` and `data` as keys (strings by content). When data changes (after merging patches), pass a **new** Map; do not mutate the old one in place, or it will render old data.
- `PluginView`'s v1 has no frame; v2 additionally preserves a non-overridable content attribution boundary, and neither has a loading state; before the panel receives data, just pass null for `data` (bindings display "—", arrays display "No data"), or let the slot draw a skeleton.

## 10. Compatibility

- Plugin views are additive only: new components and new properties are drawn as placeholders and ignored respectively on old Apps; old formats can always be rendered (tool cards are written into the conversation log).
- `components` in the App capability declaration is the actual supported component catalog; plugins can degrade accordingly (NA protocol `caps`). When v2 styles encounter an old App, they are ignored as unknown properties; `text` is still required, and existing nodes can continue to render.
- In the future, when official `@dsh-std/ui` finalizes the Panel surface, coordinates will change; the renderer will stay unchanged.
