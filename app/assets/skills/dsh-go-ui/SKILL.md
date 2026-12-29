---
# dsh-go:managed — the dsh-go app keeps this skill up to date; delete this line to keep your own edits.
name: dsh-go-ui
description: Configure the dsh-go phone app's native interface through `$KH_HOME/dsh-go/ui.json` — header buttons, composer quick actions, new-chat suggestions, drawer groups and sorting, density, hidden elements, theme and accent color, tablet shortcuts, and plugin seats. Change only the dsh-go phone app's native interface; for Harness Web UI or desktop changes, Cordis plugins, or web plugins use the official skills instead. Load this skill when the user asks to change the app's appearance, such as replacing a header button, adding a summary button above the composer, adding new-chat suggestions, sorting the drawer by creation time, hiding turn footnotes, switching to dark or Daiqing, or adding ctrl+k to open search. Change how the dsh-go phone app's native screens look and behave by editing ui.json; Harness Web UI and Cordis plugins are handled by the official skills.
whenToUse: The user asks to change the dsh-go app itself or its native interface. Not for the Harness Web UI, Cordis plugins or DSH settings; anything that needs logic or data is a plugin (dsh-go-plugin).
---

# dsh-go interface configuration (ui.json)

dsh-go reads `$KH_HOME/dsh-go/ui.json` (`KH_HOME` defaults to `~/.kh`) and changes its native interface according to the declarations inside. Save the file; wired keys take effect within one or two seconds without a restart.

**Only some keys are wired; see the "Wired state" table below.** Unwired keys are still parsed and validated, but do not change the interface — do not promise that writing them will take effect.

Files can only declare settings; they cannot execute code, make network requests, or install anything. Buttons support only the four actions below, and each requires the user to tap it.

## How this skill differs from the official skills

- **This skill**: change the dsh-go phone app's native interface (ui.json).
- **dsh-go-plugin**: add capsules, menus, status bars, native panels, tool cards, or other logic and data to the phone app; use it instead of ui.json when logic or data is needed.
- **Official `cordis-plugin-development` and similar skills**: Harness Web UI / desktop plugins, decorations, slots, pages, and MCP; they live in the workspace and install through `plugin_manager → install_bundle`.
- When the user does not name an interface, the phone defaults to the dsh-go native interface; determine the target before choosing a skill, regardless of load order. Do not mix ui.json and Cordis bundle configuration or apply official web-plugin practices to the app.

## How to change it

1. Read the existing file first: `cat "$KH_HOME/dsh-go/ui.json"` (create it if missing, and `mkdir -p` if the directory does not exist).
2. Change only the part the user requested; preserve every other key exactly. Do not delete the user's existing configuration.
3. Write strict JSON in UTF-8 with no comments or trailing commas, no larger than 64 KiB. Prefer writing a temporary file and then `mv` it into place.
4. Check it: `node "$KH_HOME/skills/dsh-go-ui/scripts/check.mjs"`. The output is the app parser's judgment, **not a count of wired settings**; only keys marked wired in the table below change the interface:
   - `Error /composer/quickActions/2/action/url: Only HTTPS links are supported`: this item does not apply; the others continue normally;
   - `Ignored`: the app does not recognize this part or it exceeds a limit;
   - `Note`: the app corrected it automatically (for example, truncated long text), and it still applies;
   - `ui.json does not apply: …`: the whole file could not be read (syntax error or wrong version), so the app keeps using its last valid configuration.
   Fix errors until there are no `Error` entries. Add `--json` for machine-readable output. The checker's "N item(s) applied" is the number of declarations the parser accepted, not a count of wired settings; do not describe it as "wired".
5. The local engine (on the phone) also writes `$KH_HOME/dsh-go/ui.status.json` with the result the app actually read; you can compare it.
6. Tell the user what you changed. To undo an item, delete that key; wired items (`theme.mode`, `plugins.seats`) can also be reset in app settings through "From ui.json" → "Reset to default", which only makes the app ignore that item and does not edit the file.

The complete field definitions are in `schema.json` beside this file, with examples in `examples/`.

## Wired state

| Key | State |
|---|---|
| `theme.mode` | Wired: light/dark switching takes effect |
| `composer.quickActions` | Wired: composer quick actions take effect |
| `hide.pluginCapsule` | Wired: hides the app's plugin aggregate entry |
| `plugins.seats` | Wired: plugin seats take effect |
| `header.actions` | Validated only; not wired |
| `emptyState.suggestions` | Validated only; not wired |
| `drawer.groups` / `drawer.sort` / `drawer.filter` | Validated only; not wired |
| `density` | Validated only; not wired |
| `theme.accent` / `theme.accentPreset` | Validated only; not wired |
| `pet` | Validated only; not wired |
| `shortcuts` | Validated only; not wired |
| Other `hide` items | Validated only; not wired |

For unwired keys, tell the user honestly that the setting is not currently applied to the interface; do not claim that it works.

## Fields

```json
{
  "version": 1,
  "header": { "actions": ["schedule", "detail", "newChat",
    { "id": "daily", "icon": "bolt", "label": "Daily report", "action": { "type": "send", "text": "Write today's report from the template" } }] },
  "composer": { "quickActions": [
    { "label": "Summarize", "action": { "type": "send", "text": "Summarize the conversation above and list three key points" } },
    { "label": "Compact", "action": { "type": "command", "name": "compact" } } ] },
  "emptyState": { "suggestions": [
    { "title": "See today's to-dos", "subtitle": "Read TODO.md in the workspace", "action": { "type": "send", "text": "Read TODO.md and tell me what to do first today" } } ] },
  "drawer": { "groups": ["pinned", "folders", "today", "yesterday", "thisWeek", "earlier"], "sort": "activity", "filter": "all" },
  "density": "compact",
  "hide": ["turnFooter", "tokenCount"],
  "theme": { "mode": "system", "accentPreset": "daiqing" },
  "shortcuts": [ { "keys": "ctrl+k", "action": { "type": "open", "page": "search" } } ],
  "plugins": { "seats": { "conversation.input.dock": { "dsh-cost-meter": "hidden" } } }
}
```

| Key | Syntax |
|---|---|
| `version` | Required; `1` |
| `header.actions` | Buttons on the right side of the chat header, shown in order. Built-ins: `newChat` (new chat), `detail` (chat details), `schedule` (scheduled tasks clock), `agents` (subagent capsule), `model` (model capsule). Unlisted built-in buttons are hidden; `[]` hides all. Custom buttons: at most 3, with `id` (starts with a lowercase letter; letters, numbers, and -), `icon` (see below), `label` (≤ 8 characters), `action` |
| `composer.quickActions` | Capsules above the composer, at most 8; `label` ≤ 10 characters plus `action`. Automatically collapse while a reply is generating |
| `emptyState.suggestions` | Suggestion cards on the new-chat page, at most 6; `title` ≤ 20 characters, optional `subtitle` ≤ 40 characters, `action` |
| `drawer.groups` | Order and visibility of chat-list groups: `pinned` (top), `folders` (folder), `today`, `yesterday`, `thisWeek`, `earlier`; unlisted groups are hidden |
| `drawer.sort` | `activity` (recent activity) or `created` (creation time) |
| `drawer.filter` | Filter when the drawer opens: `all`, `running`, `pending`, `unread` |
| `density` | `compact` or `comfortable` |
| `hide` | Elements to hide: `turnFooter` (turn footnotes), `tokenCount` (token count), `reasoningDetails` (thinking process), `activityStrip` (activity bar while generating), `whaleTail` (whale tail animation), `todoPill` (to-do bar), `goalBar` (goal bar), `pluginCapsule` (the app's "Plugins" entry above the chat composer) |
| `theme.mode` | `system`, `light`, `dark` |
| `theme.accentPreset` | `mist` (mist blue), `daiqing`, `dusk` (dusk purple), `turquoise`, `amber`, `graphite` |
| `theme.accent` | Custom accent color `#RRGGBB` (the app automatically adjusts it to meet contrast); choose either this or `accentPreset` |
| `pet` | `id`, `position` (`top-left` / `top-right` / `bottom-left` / `bottom-right`), `quiet` (boolean). Currently validated only; does not change the interface |
| `shortcuts` | External keyboard shortcuts for tablets, at most 20: `keys` such as `ctrl+k`, `ctrl+shift+n`, `alt+1`, `f5` (must include ctrl or alt except for F keys; cannot use meta/cmd/win; `ctrl+a/c/v/x/y/z`, `ctrl+shift+v/z`, `alt+f4` are reserved) plus `action` |
| `plugins.seats` | How plugins appear in the native interface: `{ "<slot>": { "<npm package name>": "native" \| "island" \| "web" \| "hidden" } }` (native drawn / embedded web / open in web version / hidden). Slot names are in `schema.json` under `x-dsh-go.slots.known`; entries in `unseatable` are the app's own interface and do not accept plugins |

Icons (`icon`): bolt star sparkle heart flag bookmark pin bell clock alarm calendar todo note document folder search code terminal globe chart lightbulb book puzzle robot chat mail translate image camera mic link summary wrench bug travel school home play refresh archive team wallet palette

To hide the "Plugins" entry on the chat page, add `pluginCapsule` to the existing `hide` array, for example `{"version":1,"hide":["pluginCapsule"]}`. It only hides the app's aggregate entry; it does not disable plugins, hide the plugins' own quick capsules, or change the "All features" or "Chat details" entries. Removing the item or restoring the default in the interface configuration page makes it visible again. `plugins.seats` configures plugin slots, not this app entry; do not use `chat.panel` / `dsh-go.panel` seat settings instead.

## Actions (action)

| `type` | Fields | After the user taps |
|---|---|---|
| `send` | `text` (≤ 2000 characters) | Puts the text in the composer; the user taps send themselves; never sends automatically |
| `open` | `page` | Opens an app page: `new-chat`, `settings`, `search`, `files`, `terminal`, `jobs`, `skills`, `schedules`, `models`, `plugins`, `cordis`, `engine`, `web`, `session-detail`, `workspaces`, `account`, `remote`, `phone`, `notifications`, `diagnostics`, and others; see all in `schema.json` under `$defs.page` |
| `command` | `name` (without `/`), optional single-line `args` | Executes `/name args` in the current chat |
| `link` | `url` (only `https://`) | Asks for confirmation, then opens it in a browser |

## Notes

- Each host has its own ui.json; the app uses the one for the host it connects to.
- One incorrect item affects only that item; if the whole file has a syntax error, the app keeps its previous valid configuration.
- Do not put secrets, tokens, or other sensitive information in the file.
- Do not invent fields or values; the app does not recognize anything not listed in the table above.
