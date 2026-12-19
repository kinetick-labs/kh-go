# Component reference

The `?` after a field means optional. The number in parentheses is the upper limit: exceeding it does not error, but truncates and marks "Truncated" on the card, so write to the limit. Chart fields are in [charts.md](charts.md).

## 1. Root node and the two kinds of card

```json
{"v":2,"type":"stack","title":"Title","data":{},"calc":{},"children":[]}
```

- `type`: the root node uses `stack`; interactive cards can use `form` when collecting information.
- `title` (80 characters): the card title, which also appears on the first line of the user's reply so you can tell which card was answered.
- **Static card**: uses only the 10 components in §2 below; no `v`, `data`, or `calc`. Limits: 40 components, 6 levels of nesting, 16 child components per container.
- **Interactive card**: write `"v":2` on the root node. Limits: 80 components, 8 levels of nesting, 24 child components per container, 32 inputs, 24 `calc` entries. If `"v":2` is omitted, it is still read as an interactive card if the root has `data` / `calc`, any formula `{"=":...}` appears anywhere, or components outside §2 are used; but please write `"v":2` explicitly.
- Source: static cards are recommended to be ≤ 4 KB, interactive cards ≤ 8 KB; over 16 KB the whole block is displayed as source.
- Lenient but do not rely on it: the parser fixes comments and trailing commas (and records a note on the card), treats numeric strings in static cards as numbers, treats a directly provided component array as `stack`, and ignores unrecognized fields; broken child components are drawn as a one-line gray placeholder with the path written out.

## 2. The 10 static-card components

| type | Field | Description |
|---|---|---|
| `stack` | `children` | Vertical. |
| `row` | `children` | Horizontal; wraps automatically on narrow screens. Charts should be about 260 wide (gauge 150); do not put two charts in one row. In interactive cards, 2–4 `metric`s in one row merge into a single number strip. |
| `text` | `text` (2000 characters), `tone?: "muted"` | Markdown. `muted` is small gray text, suitable for methodology notes. |
| `metric` | `label` (200), `value`, `tone?`, `caption?` (200) | `value` can be text or a number; numbers automatically drop redundant `.0` and add thousands separators above ten thousand. `tone`: `good` / `warn` / `bad`. |
| `chart` | see [charts.md](charts.md) | |
| `compare` | `items: [{title, badge?, rows}]` | 2–4 items; `title` 40 characters, `badge` 12 characters; `rows: [[name, value]]` each item has at most 8 rows (name 40 characters, value 80 characters), and can also be written as `{name: value}`. |
| `steps` | `items: [{label, status?, detail?}]` | At most 12 steps. `status`: `done` / `current` / `todo` (default) / `failed`. Items can also be plain text (treated as `todo`). |
| `callout` | `text` (2000 characters, Markdown), `tone?` | `tone`: `info` (default) / `good` / `warn` / `bad`. |
| `options` | `id`, `options: [{label, description?}]`, `multi?`, `freetext?` | At most 8 items; `label` 80 characters, `description` 200 characters; items with the same name keep only the first. `multi: true` allows multiple selection. `freetext: true` or a prompt string (`"Write your own"`) adds an input box under the options. |
| `confirm` | `id`, `confirmLabel?`, `cancelLabel?` | Button labels are at most 12 characters each; defaults are "Confirm" and "Cancel". |

Aliases (readable, but please use standard names): `tone`'s `success` / `positive` = `good`, `warning` / `caution` = `warn`, `danger` / `error` / `negative` = `bad`; callout's `note` = `info`, `tip` = `good`; `steps`'s `completed` / `complete` / `success` = `done`, `active` / `doing` / `in_progress` / `running` = `current`, `pending` / `waiting` = `todo`, `error` / `blocked` = `failed`; `steps` item's `title` = `label`.

## 3. Interactive cards: data, derived values, and formulas

- `data`: initial values (numbers, text, `true` / `false`, can nest objects). Names start with a letter and contain only letters, digits, and underscores (`unit_price`); when there is a `plot`, do not use `x` (it is the independent variable), and do not use `pi`, `e`, or function names.
- `calc`: `{name: "formula"}`, evaluated in writing order; later entries can use earlier ones; at most 24 entries. **It must be computable under the initial data**: entries that cannot be computed (division by 0, use of a nonexistent name) are removed and a problem is recorded on the card.
- `bind`: which data an input component changes; write the name in `data` (`"price"`; for nesting write `"a.b"`). Two inputs cannot bind to the same name. Inputs without `bind` cannot be read by formulas.
- When an input has no initial value: switches are off, sliders are at `min`, steppers are at 0 (or the end closest to 0).
- Option (`segmented` / `select` / `chips`) values are always compared as text: `30` and `"30"` are the same option; formulas still read `"30"` as 30.
- User edits are recalculated only on the phone and do not send you a message; they still work when you scroll back through history; restarting the App returns to initial values.

**Formula object**: anywhere a number is needed (`metric.value`, chart `values`, `progress.value`, `plot` range, slider `max`...) you can write
```json
{"=": "price*qty*(1-off/100)", "prefix": "¥", "digits": 0, "suffix": ""}
```

- When only `"="` is written, the result is a number; if `prefix` / `suffix` (12 characters each) or `digits` (0–6 decimal places) are included, it is displayed as text with thousands grouping (`¥8,000`).
- Cannot be used on `type`, `bind`, or `id`.

**Formula language** (each formula up to 256 characters, 128 words, and 16 levels of parentheses):

- Write names from `data` and `calc` directly (you can also write `data.a.b`, `data.rows[0]`); numbers; `+ - * / %`; `^` (right-associative, `-x^2` is `-(x^2)`); comparisons `< <= > >= ==!=` (true is 1, false is 0; cannot be chained).
- `if(condition, then, else)` (only evaluates the branch taken); `min` / `max` (2–8 arguments); `abs`, `clamp(x, low, high)`, `round(x)` / `round(x, places)`, `floor`, `ceil`, `sign`, `sqrt`, `pow`, `exp`, `ln`, `log` (base 10), `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `hypot`; constants `pi`, `e`. Trigonometric functions use radians.
- `true` / `false` read as 1 / 0; numeric strings read as numbers. There are no string operations, loops, array functions, or custom functions. When the result is not a finite number (`1/0`, `sqrt(-1)`), displays "—".

## 4. Inputs for interactive cards

All inputs require `label` (200 characters); you can add `required?: true`, `readOnly?: true`.

| type | Field | Description |
|---|---|---|
| `slider` | `bind`, `min` (default 0), `max` (default 100), `step` (default 1), `prefix?`, `unit?`, `range?` | `(max-min)/step` must be an integer from 1–1000, otherwise the slider cannot be drawn. `range: true` is a range, and the value is `[low, high]`. |
| `stepper` | `bind`, `min?`, `max?`, `step?`, `prefix?`, `unit?` | Plus/minus buttons. |
| `number` | `bind`, `min?`, `max?`, `step?`, `prefix?`, `unit?`, `placeholder?` | Numeric input field. |
| `rating` | `bind`, `max?` (1–10, default 5) | Star rating, starting from 0. |
| `toggle` | `bind` | Switch; the value is `true` / `false`. |
| `segmented` | `bind`, `options` | 2–4 short options side by side. |
| `select` | `bind`, `options` | Dropdown; use when there are many options. |
| `chips` | `bind`, `options`, `multi?` | Chips; `multi: true` allows multiple selections, and the value is an array. |
| `textField` | `bind`, `placeholder?`, `maxLength?` (1–2000, default 256), `minLength?`, `multiline?`, `maxLines?` (1–8), `pattern?` | `pattern` only accepts `email` / `integer` / `decimal` / `alphanumeric` / `slug`. Password-type inputs are rejected. |
| `date` | `bind`, `minDate?`, `maxDate?` | The value is `"2026-05-01"` (years 1900–2100). |
| `time` | `bind` | The value is `"08:30"`. |

- `options`: text, or `{label, value?}` (`label` 80 characters, `value` 200 characters, and they must not duplicate each other); up to 24 items.
- `prefix` / `unit` are 8 characters each and are written on either side of the numeric value (`¥5,000`, `20%`, `14 m`; a space is automatically added before textual units).

## 5. Containers for interactive cards

| type | Field | Description |
|---|---|---|
| `form` | `children`, `submitLabel?` (80 characters), `label?` | Form. The items inside are sent back to you only when the user clicks Submit; forms cannot be nested. Can be used as the root node. |
| `tabs` | `items: [{label, children}]` | Tab pages, up to 8 pages. |
| `accordion` | `items: [{label, children}]` | Collapsible sections, up to 8 sections. |
| `collapsible` | `label?`, `children`, `expanded?` | A collapsible section of content (details, derivation). |
| `carousel` | `items: [{label, children}]` | One page at a time, swipe left/right, up to 8 pages. |
| `timeline` | `items: [{label, children?}]` | Numbered timeline, up to 24 items. |
| `grid` | `columns?` (1–4, default 2), `children` | Equal-width grid cells. |

## 6. Display components for interactive cards

| type | Field | Description |
|---|---|---|
| `table` | `columns: [name or {label, align?}]`, `rows: [[cell,...]]` | Up to 8 columns and 50 rows; column names 40 characters, cells 80 characters. Columns containing only numbers are automatically right-aligned; `align`: `start` / `end`. Shows a fullscreen button when there are more than 3 columns or 6 rows. |
| `keyValue` | `items: [[name, value]]` or `[{label, value, tone?}]` or `{name: value}` | "Name... Value", up to 24 rows; name 80 characters, value 200 characters. |
| `list` | `items: [{title, subtitle?, trailing?, tone?}]` | A set of rows, up to 50 rows; `trailing` (40 characters) appears at the end of the row. |
| `progress` | `value`, `max?` (default 100), `label?`, `caption?` (40 characters, replaces the percentage), `tone?`, `shape?` | Progress bar; `shape: "ring"` draws a ring. |
| `badge` / `tag` | `text` (200 characters), `tone?` | Small badge. `tone`: `good` / `warn` / `bad` / `info` / `muted`. |
| `codeBlock` | `code` (8000 characters), `language?` | Code block. |
| `divider` / `spacer` | `size?`: `S` / `M` / `L` | Divider / spacer. |
| `metric` | also has `trend: [number,...]` | In an interactive card, `metric` can include a small trend line of 2–30 numbers (`null` leaves a gap). |

## 7. plot, quiz, timer, countdown, checklist

These exist only in interactive cards (including one automatically makes it an interactive card).

**`plot`**: function plot.

- `x: [min, max]`: x-axis (default -10 to 10); `y: [min, max]` is optional; if omitted, the range is determined automatically from what is drawn.
- `fn`: a formula or an array of formulas, with `x` as the independent variable; can use names from `data` / `calc`; each one can be written as `{fn, name?, x?: [domain]}` (`name` 40 characters; not drawn outside the domain, for example a parabola up to its landing point). Up to 4 curves, each sampled at 161 points; automatically breaks across asymptotes.
- `points: [[x, y]]` (200), `marks: [{x, y, label?}]` (8, `label` 24 characters). `xLabel` / `yLabel` are 12 characters each; `caption?`.
- Range and mark coordinates can both be formulas and move with the sliders.
- Aliases: `domain` = `x`; `yRange` = `y`; `fns` / `functions` = `fn`; `y` / `expr` in a curve = `fn`.

**`quiz`**: self-grading questions.

- `question` (2000 characters), `options` (2–8 text options), `answer`: a zero-based index or the option text; for multiple correct answers, write an array (becomes multi-select; after selecting, click "Check answer"). `explain?` (Markdown) is shown after answering.
- Grading happens only on the phone and does not send messages to you. A card holds 1–5 questions.
- Aliases: `text` / `title` = `question`, `answers` / `correct` = `answer`, `explanation` = `explain`.

**`timer`**: `label?`, `seconds` or `minutes` (1 second to 24 hours): countdown; the user starts / pauses / restarts it themselves; when time is up it vibrates and shows "Time's up". If neither is specified, it is a stopwatch. The duration can be a formula (`"seconds": {"=": "rest*60"}`); if the data changes and it is not timing, it restarts with the new duration. `label` should make clear what is being timed ("one set, 40 seconds", "instant noodles, 3 minutes"). Aliases: `duration` = `seconds`, `title` = `label`.

**`countdown`**: `label?`, `until`: an ISO time with time zone (`"2026-06-07T09:00:00+08:00"`), always shows how many days, hours, and minutes remain; once passed, it shows how much time has elapsed. Aliases: `to` / `date` = `until`.

**`checklist`**: `label?`, `items`: text or `{label, detail?, done?}`, up to 30 items. The user checks items off on the phone; it vibrates when checked; it is not sent back to you (use `form` if you need it returned).

## 8. What you receive after the user clicks

The first line is `[dsh-ui reply]` plus the card title; the second line is the action (in the English UI: `Select:` / `Confirm:` / `Cancel:` / `Submit:` / `Other:`):

```text
[dsh-ui reply] Shanghai → Hangzhou: high-speed rail is the easiest
Select: High-speed rail
Other: preferably a morning train
```

- `options`: `Choice: A` (join multiple choices with ", "); values the user fills in themselves go on a new line as `Other:...`.
- `confirm`: `Confirm` / `Confirm: book tickets`, or `Cancel` / `Cancel: think again`.
- `form`: `Submit: date=2026-12-20; people=8; taste=Sichuan, hot pot`. Write values exactly as shown on the card: keep units, write option labels, write switches as "yes / no".
- Answer widgets can only be tapped in the **latest reply**, and only after this turn's output has finished. So stop once you've written it — don't add a long block after the card.
