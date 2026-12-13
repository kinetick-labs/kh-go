# Model interactive cards (dsh-ui v2)

The ```` ```dsh-ui ```` cards that the model writes in replies were originally read-only (the ten v1 components; only clicking `options` / `confirm` sent a message). Interactive cards let the model hand over a **small tool that can calculate on its own**: calculators, function plots, physics demos, practice questions, forms. The user drags and taps on the phone, and the card recalculates on the spot, without going through the model or spending tokens. The only things that send messages are the form's "Submit", plus the v1 `options` / `confirm` that can still be placed in the card (a tap replies, same rules as v1).

The renderer is shared with plugin views ([`native-plugins-views.md`](native-plugins-views.md)); interactive cards are one of its "profiles", `DshUiProfile.liveCard`. The code is in `app/lib/ui/chat/dsh_ui/`: `dsh_ui_live_model.dart` (reading source), `dsh_ui_live.dart` (host and memory), `dsh_ui_live_controls.dart` (in-card controls), `dsh_ui_plot*.dart`, `dsh_ui_quiz.dart`, `dsh_ui_rolling.dart`, `dsh_ui_plugin_formula.dart` (formulas). How the model writes them: the three-platform system prompt (`GuestSetup.kt`, `EngineChannel.swift`, `RuntimeController.ets`, identical text in all three) keeps only what every reply needs; the details for interactive cards, questions, forms, function plots, timers, and checklists are in the on-demand `dsh-go-visual` skill (see [`dsh-ui-rich-replies.md`](dsh-ui-rich-replies.md) §5).

## 1. What counts as an interactive card

If any of the following is true, it is read as an interactive card; otherwise it remains a v1 card as before (including the genui dialect):

- root node `"v": 2`;
- root node has `data` or `calc`;
- a formula object `{"=":...}` appears anywhere;
- uses a component that v1 does not have (inputs, forms, `plot`, `quiz`, etc., see §3).

## 2. Structure

```json
{"v":2,"title":"Shopping budget",
 "data":{"price":5000,"qty":2,"off":20},
 "calc":{"total":"price*qty*(1-off/100)"},
 "type":"stack","children":[
   {"type":"row","children":[
     {"type":"metric","label":"Total paid","value":{"=":"total","prefix":"¥","digits":0}},
     {"type":"metric","label":"Saved","value":{"=":"price*qty-total","prefix":"¥","digits":0},"tone":"good"}]},
   {"type":"slider","label":"Unit price","bind":"price","min":500,"max":10000,"step":100,"prefix":"¥"},
   {"type":"stepper","label":"Quantity","bind":"qty","min":1,"max":10}]}
```- `data`: initial values. `calc`: derived values, computed in written order; later ones can use earlier ones; at most 24. Items that cannot be computed (division by zero, missing field) are removed from the data, and a note is recorded in the card issues.
- `bind`: which data field an input changes. Write `price` or `data.price`; if omitted, automatically assign `data._input0...`. If `data` has no initial value, use the input's own `value`. Numeric values of options are always compared as text (`1` and `"1"` are the same option).
- Each edit: draft overlaid on `data` → run `calc` → evaluate formulas → resolve bindings → validate against the profile and render. Source is parsed only once; editing does not re-parse JSON.
- Interactive cards only accept strict structures: they do not do the loose v1 model-card handling of "numeric strings become numbers" (`textField`'s `"007"` keeps leading zeros).

## 3. Components

Besides the ten v1 components, most plugin v2 components are available: `list`, `keyValue`, `progress`, `table`; inputs `textField`, `number`, `stepper`, `toggle`, `slider`, `select`, `segmented`, `chips`, `date`, `time`, `rating`; containers `form`, `tabs`, `collapsible`, `accordion`, `carousel`, `timeline`, `grid`; display `badge`, `tag`, `codeBlock`, `divider`, `spacer`. Interactive cards have two unique components:

**`plot`** — function plot. `fn` is a formula or array of formulas, independent variable `x`; each curve can be written as `{fn, name?, x?: [domain]}`. `x: [min, max]` is the horizontal-axis range; `y` can be omitted (fit by dropping the first and last 1% of sampled values and adding 8% margin). Also `points: [[x, y]]`, `marks: [{x, y, label}]`, `xLabel`, `yLabel`. Each curve samples 161 points; at most 4 curves, 200 points, 8 marks. If the span between adjacent points exceeds 4 times the vertical axis, break the line (asymptotes do not get vertical connecting lines).

**`quiz`** — self-grading questions. `question`, `options`, `answer` (0-based index or original option text; for multiple selection write an array), `explain?` (Markdown). Single-select judges immediately on tap; for multi-select, select then tap "Check answer". If wrong, "Try again". Judging happens only on the phone and sends no message.

`chart` adds `kind: "area"` (area chart). Charts and function plots morph between data changes instead of redrawing.

## 4. Formulas

Any numeric place can be written as `{"=": "..."}`, optionally with `digits` (0–6 decimal places), `prefix`, `suffix` (each ≤ 12 characters); if present, display as text (`¥8,000`, thousands grouping).

Interactive-card formulas are a superset of plugin formulas ([`docs/plugins/inputs.md`](../plugins/inputs.md) §bounded formulas):

| | Plugin view | Interactive card |
|---|---|---|
| Read data | `data.a.b`, `data.rows[0]` | can also write `a` directly |
| Operators | `+ - * / %`, parentheses, unary plus/minus | also `^` (right-associative, `-x^2` is `-(x^2)`), comparisons `< <= > >= ==!=` (true 1 false 0, cannot be chained) |
| Functions | `abs`, `min`/`max` (two args), `clamp` | also `if(condition, then, else)` (evaluates only the taken branch), `min`/`max` (2–8 args), `round(x[, digits])`, `floor`, `ceil`, `sign`, `sqrt`, `pow`, `exp`, `ln`, `log` (base 10), `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `hypot`; constants `pi`, `e` |
| Boolean data | not recognized | true 1 false 0 |
| Format result | not recognized | `digits` / `prefix` / `suffix` |

The plugin column corresponds one-to-one with the SDK's `sdk/plugin-kit/lib/formula.js`; changing the plugin language requires changing both sides. Length, token, and recursion-depth limits are the same on both sides (256 / 128 / 16). Formulas compile to closures and are cached by source text (most recent 256); each sample point of a function plot reuses the same one. Results accept only finite numbers.

## 5. State

| Turn | Calculator, questions | Form |
|---|---|---|
| This turn is still running | available | can fill in; the submit button shows "You can submit after the reply ends" |
| Latest reply | available | can submit; after submission shows "Submitted" and locks |
| Already answered / expired | still available (local calculation does not expire) | read-only (submitted ones show "Submitted", the rest show "Expired") |

- A card sends only one form at a time; while sending, its form fields cannot be changed, and what is shown after locking is the value that was sent.
- The submitted text is `[dsh-ui reply] title\nSubmit: name=value; name=value`, with values written as they appear on the card (with units, options as labels, toggles as yes/no).
- Edits are kept in memory, with the most recent 64 cards per "conversation/message/source": they remain when scrolled off-screen or when navigating back through history; restarting the app returns to initial values.
- Interactive-card edits do not send invoke, do not write to disk, and do not touch plugin permissions.

## 6. Limits

| Item | Interactive card | v1 model card |
|---|---|---|
| Source | 16 KiB (system prompt suggests ≤ 8 KB) | 16 KiB |
| Component nodes · depth · children per level | 80 · 8 · 24 | 40 · 6 · 16 |
| `calc` | 24 entries | — |
| `plot` | 4 curves · 200 points · 8 marks · 161 samples | — |

The rest (number of inputs, options, table rows/columns, etc.) follows plugin v2's panel limits. If source exceeds 16 KiB or the whole block cannot be read, show the source; other over-limit cases truncate per v1 rules and record a note in the card issues.

## 7. Look and motion

Controls inside the card are custom-drawn and do not use plugin panel styling: soft sliders (value pill tinted while held), pill steppers, sliding-highlight segmented selection, checkmark chips, solid submit button; when a row is all metrics, merge them into a numeric strip (large thin type). When numbers change, digits roll one by one (during continuous dragging they jump directly, no queue); charts and function plots morph smoothly; function plots draw their line when first appearing; wrong answers give a slight shake. All use `AppMotion` levels; when the system "Reduce Motion" is on, everything completes instantly. Haptics are throttled by drag tick.

## 8. Tests

- `app/test/chat/dsh_ui/dsh_ui_live_test.dart`: formulas (including unchanged plugin language), reading source, bindings, function plot sampling, question answers, form reply text, recalculation after edits, memory, still usable after expiration, form locking, judging and retry.
- `app/test/chat/dsh_ui/dsh_ui_live_golden_test.dart`: three samples—tools / more components / questions—one light and one dark each (baselines rendered by CI on Linux).

## 9. Timers and checklists

`timer` (interactive-card component): `seconds` or `minutes` is a countdown (start / pause / resume / restart; when time is up it vibrates once and shows "Time's up"); if neither is written, it is a stopwatch (shown to tenths of a second); `label` is optional. `countdown`: `until` is an ISO time (with time zone), showing how many days, hours, minutes, and seconds remain; after it passes, shows how long ago it was.

- Timer state is kept in memory by "conversation/message/card source/path" (most recent 64; two cards in the same message count separately): scrolling off-screen or rebuilding the card does not stop the timer; restarting the app resets it. If it reaches zero while not on screen, when scrolled back it directly shows "Time's up" and does not vibrate retroactively.
- The ring sweeps smoothly every frame (only the ring is redrawn); the numbers rebuild once per second (tenths of a second for the stopwatch); no ticker runs when not timing. `countdown` uses no ticker and wakes only at the moment the number needs to change.
- The duration can be a formula (`{"=": "minutes*60"}`); if data changes and it is not timing, restart from the new duration.
- As soon as a countdown starts, hand the deadline to the system (`lib/notify/timer_alarms.dart` → `dsh/notify`'s `scheduleTimer`; Android AlarmManager exact alarm + "Timer" notification channel, iOS UNUserNotificationCenter, HarmonyOS agent reminder; if the store build lacks agent-reminder permission, remind only inside the app): it rings even when the app is in the background or the process is killed; tapping the notification returns to this conversation (HarmonyOS only opens the app). Pause, restart, changed card source, or being pushed out of the most recent 64 withdraws it; if the system refuses (iOS / HarmonyOS notifications off), it does not count as set, and it can be set again after notifications are allowed or the app returns to foreground. When the card is truly visible (app in foreground, page on top, at least half the timer in the viewport—merely being prebuilt in a list does not count), 2 seconds before the deadline withdraw the reminder and vibrate on its own, only once; if you switch away from the app or the card scrolls out of the viewport during those 2 seconds, hand it back to the system. Reminders are lost after a phone restart (the timer itself also resets).
- If notifications are off when starting a countdown for the first time, ask once: iOS / HarmonyOS show a system dialog, Android shows a prompt with "Open settings"; if declined, timing continues as usual and it does not ask again.
- `countdown` days are counted by calendar days in the phone's time zone (a DST day also counts as one day); hours/minutes/seconds are the real remaining time; when two columns side by side (about 128 px wide) cannot fit on one line, the time moves below the days.

`checklist` (interactive-card component): `items` are text or `{label, detail?, done?}`, at most 30 items. Tap a row to check it (drawn check, text struck through); above is "completed/total" and a thin progress bar; when all are checked it vibrates once and the count turns green; "Clear checks" restores all at once. Check state is kept in memory by "conversation/message/card source/path" (most recent 64; older ones return to initial checks), and remains when scrolled away and back; restarting the app returns to initial checks; it is not sent back to the model (use form if you need to send it back).

## 10. Not done yet

MCP Apps. Streaming cards, new charts, fullscreen, long-press save/share, and HTML mini-apps are in [`dsh-ui-rich-replies.md`](dsh-ui-rich-replies.md).
