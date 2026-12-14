---
# dsh-go:managed — the dsh-go app keeps this skill up to date; delete this line to keep your own edits.
name: dsh-go-ui
description: dsh-go phone App native UI configuration (`$DSH_HOME/dsh-go/ui.json`) — top bar buttons, quick capsules above the input box, new-chat suggestion cards, drawer grouping and sorting, density, hidden elements, theme and accent color, tablet shortcuts, plugin seats. Only change the **dsh-go phone native UI**; when the user wants to change the Harness Web UI / desktop, or make Cordis plugins or web plugins, use the official skills, not this skill. Load it first when the user wants to change how the App itself looks, for example "change XX in the top bar to YY," "add a summarize button above the input box," "put a few common questions on the new chat page," "sort the drawer by creation time," "hide the turn footer," "switch to dark / daiqing," "add ctrl+k to open search." Change how the dsh-go phone app's native screens look and behave by editing ui.json; the Harness Web UI / Cordis plugins are the official skills' business.
whenToUse: The user asks to change the dsh-go app (phone App / native UI) itself. Not for the Harness Web UI, Cordis plugins or KH Go settings; anything that needs logic or data is a plugin (dsh-go-plugin).
---

# dsh-go UI configuration (ui.json)

The dsh-go App reads `$DSH_HOME/dsh-go/ui.json` (`DSH_HOME` defaults to `~/.dsh`) and changes its own native UI according to the declarations inside. After saving, wired keys take effect automatically within a second or two, with no restart needed.

**Currently only some keys are actually wired; see the "Effective status" table below.** Keys that are not wired are still parsed and validated by the App, but the UI will not change—do not promise users that writing them will take effect.

The file can only declare, not execute: no scripts, no network requests, and it cannot install anything. Buttons can do only four kinds of actions (see below), and they all happen only when the user taps them personally.

## Division of labor with official skills

- **This skill**: changes the native UI of the dsh-go phone App (ui.json).
- **dsh-go-plugin**: adds capsules, menus, status bars, native panels, and tool cards to the phone App; use it when logic or data is needed, not ui.json.
- **Official `cordis-plugin-development` etc.**: plugins, decorations, slots, pages, and MCP for the Harness Web UI / desktop; the directory is in the workspace, and installation goes through `plugin_manager → install_bundle`.
- When the user does not specify the UI carrier, the phone defaults to the dsh-go native UI; determine the carrier first, then choose the skill, regardless of load order. Do not mix the two configuration systems (ui.json / Cordis bundle), and do not apply official web plugin practices to the App.

## How to make changes

1. First read the existing file: `cat "$DSH_HOME/dsh-go/ui.json"` (create it if missing; if the directory does not exist, `mkdir -p`).
2. Change only the parts the user asks for; keep all other keys as they are. Do not delete the user's previous configuration.
3. Write back: strict JSON, UTF-8, no comments, no trailing commas, no more than 64 KiB. It is best to write a temporary file first and then `mv` it over.
4. Self-check: `node "$DSH_HOME/skills/dsh-go-ui/scripts/check.mjs"`. The output is the App parser's judgment, **not the number of UI changes that take effect**; only keys already wired in the "Effective status" table will change the UI:
   - `Error /composer/quickActions/2/action/url: only https links are supported`: this item does not take effect; the rest continue as usual;
   - `Ignored`: parts the App does not recognize or that exceed the limit;
   - `Notice`: automatically corrected (for example, text truncated because it is too long), still takes effect;
   - `ui.json did not take effect:...`: the whole file was not read in (syntax error, wrong version), and the App continues to use the last valid configuration.
   Fix errors until there are no `Error`s. Add `--json` to get machine-readable results. The checker's "applied N items" is only the number of declarations the parser accepted; do not rephrase it as "effective."
5. On the local machine (the engine on the phone), there will also be `$DSH_HOME/dsh-go/ui.status.json`, which is the result the App actually read; you can compare against it.
6. Tell the user what was changed. If the user wants to undo an item, delete that key; wired items (`theme.mode`, `plugins.seats`) can also be reset in the App settings by tapping "from ui.json" → "restore defaults," which only makes the App ignore that item and does not modify the file.

The complete field definitions are in `schema.json` in the same directory, and examples are in `examples/`.

## Effective status

| Key | Status |
|---|---|
| `theme.mode` | Wired: light/dark switching takes effect |
| `composer.quickActions` | Wired: capsules above the input box take effect |
| `hide.pluginCapsule` | Wired: hides the App's plugin aggregation entry |
| `plugins.seats` | Wired: plugin seats take effect |
| `header.actions` | Validation only, not yet wired |
| `emptyState.suggestions` | Validation only, not yet wired |
| `drawer.groups` / `drawer.sort` / `drawer.filter` | Validation only, not yet wired |
| `density` | Validation only, not yet wired |
| `theme.accent` / `theme.accentPreset` | Validation only, not yet wired |
| `pet` | Validation only, not yet wired |
| `shortcuts` | Validation only, not yet wired |
| Other `hide` items | Validation only, not yet wired |

For keys that are not wired, honestly tell the user "this item has not yet been applied to the UI"; do not make up that it has taken effect.

## Fields
```json
{
  "version": 1,
  "header": { "actions": ["schedule", "detail", "newChat",
    { "id": "daily", "icon": "bolt", "label": "Daily report", "action": { "type": "send", "text": "Write today's daily report from the template" } }] },
  "composer": { "quickActions": [
    { "label": "Summarize", "action": { "type": "send", "text": "Summarize the conversation above and list three key points" } },
    { "label": "Compress", "action": { "type": "command", "name": "compact" } } ],
  "emptyState": { "suggestions": [
    { "title": "Check today's to-dos", "subtitle": "Read TODO.md in the workspace", "action": { "type": "send", "text": "Read TODO.md and tell me what to do first today" } } ],
  "drawer": { "groups": ["pinned", "folders", "today", "yesterday", "thisWeek", "earlier"], "sort": "activity", "filter": "all" },
  "density": "compact",
  "hide": ["turnFooter", "tokenCount"],
  "theme": { "mode": "system", "accentPreset": "daiqing" },
  "shortcuts": [ { "keys": "ctrl+k", "action": { "type": "open", "page": "search" } } ],
  "plugins": { "seats": { "conversation.input.dock": { "dsh-cost-meter": "hidden" } } }
}
```

| Key | Format |
|---|---|
| `version` | Required, `1` |
| `header.actions` | Buttons on the right side of the chat top bar, displayed in order. Built-in: `newChat` (new chat), `detail` (chat details), `schedule` (scheduled task clock), `agents` (sub-agent pill), `model` (model pill). Built-in buttons not listed are hidden; `[]` hides all. Custom buttons (up to 3): `id` (starts with a lowercase letter; letters, digits, and -), `icon` (see below), `label` (≤ 8 characters), `action` |
| `composer.quickActions` | Pills above the input box, ≤ 8; `label` ≤ 10 characters + `action`. Automatically collapsed while generating a reply |
| `emptyState.suggestions` | Suggestion cards on the new chat page, ≤ 6; `title` ≤ 20 characters, `subtitle` (optional) ≤ 40 characters, `action` |
| `drawer.groups` | Order and visibility of chat list groups: `pinned` pinned, `folders` folders, `today`, `yesterday`, `thisWeek`, `earlier`; groups not listed are hidden |
| `drawer.sort` | `activity` (recent activity) or `created` (creation time) |
| `drawer.filter` | Filter when opening the drawer: `all`, `running`, `pending`, `unread` |
| `density` | `compact` or `comfortable` |
| `hide` | Elements to hide: `turnFooter` (turn footer), `tokenCount` (token count), `reasoningDetails` (reasoning process), `activityStrip` (activity strip while generating), `whaleTail` (whale tail animation), `todoPill` (todo pill), `goalBar` (goal bar), `pluginCapsule` (the Plugins entry drawn by the App above the chat input box) |
| `theme.mode` | `system`, `light`, `dark` |
| `theme.accentPreset` | `mist` mist blue, `daiqing` dark cyan, `dusk` dusk purple, `turquoise` turquoise, `amber` amber, `graphite` graphite |
| `theme.accent` | Custom accent color `#RRGGBB` (the App automatically adjusts it to reach compliant contrast); choose either this or `accentPreset` |
| `pet` | `id`, `position` (`top-left` / `top-right` / `bottom-left` / `bottom-right`), `quiet` (boolean). Currently only validated; does not change the UI |
| `shortcuts` | Tablet external keyboard shortcuts, ≤ 20: `keys` such as `ctrl+k`, `ctrl+shift+n`, `alt+1`, `f5` (must include ctrl or alt, except F keys; cannot use meta/cmd/win; `ctrl+a/c/v/x/y/z`, `ctrl+shift+v/z`, `alt+f4` are reserved) + `action` |
| `plugins.seats` | How plugins appear in the native UI: `{ "<slot>": { "<npm package name>": "native" \| "island" \| "web" \| "hidden" } }` (native rendering / embedded web page / open in web version / hidden). For slot names see `x-dsh-go.slots.known` in `schema.json`; the ones in `unseatable` are the App's own UI and do not host plugins |

Icons (`icon`): bolt star sparkle heart flag bookmark pin bell clock alarm calendar todo note document folder search code terminal globe chart lightbulb book puzzle robot chat mail translate image camera mic link summary wrench bug travel school home play refresh archive team wallet palette

To hide the Plugins entry on the chat page, add `pluginCapsule` to the existing `hide` array, for example `{"version":1,"hide":["pluginCapsule"]}`. It only hides the App's aggregate entry; it does not disable plugins, does not hide plugins' own shortcut pills, and does not change the entry for All features or Chat details. Delete this item or restore defaults on the UI configuration page to show it again. `plugins.seats` configures plugin slots, not this App entry; do not use `chat.panel` / `dsh-go.panel` seat settings as a substitute.

## Actions (action)

| `type` | Field | After the user clicks |
|---|---|---|
| `send` | `text` (≤ 2000 characters) | Put the text into the input box; the user clicks send themselves; never send automatically |
| `open` | `page` | Open an App page: `new-chat`, `settings`, `search`, `files`, `terminal`, `jobs`, `skills`, `schedules`, `models`, `plugins`, `cordis`, `engine`, `web`, `session-detail`, `workspaces`, `account`, `remote`, `phone`, `notifications`, `diagnostics`, etc.; see `$defs.page` in `schema.json` for all |
| `command` | `name` (without `/`), `args` (optional, single line) | Execute `/name args` in the current chat |
| `link` | `url` (only accepts `https://`) | Show a confirmation, then open in the browser |

## Notes

- Each host has its own ui.json; the App uses the one for whichever host it connects to.
- An error in one item only affects that item; if the entire file has a syntax error, the App keeps the last valid configuration.
- Do not put sensitive information such as keys or tokens in the file.
- Do not invent fields or values; the App does not recognize anything not in the table above.
