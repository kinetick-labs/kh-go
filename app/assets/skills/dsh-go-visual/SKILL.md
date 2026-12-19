---
# dsh-go:managed — the dsh-go app keeps this skill up to date; delete this line to keep your own edits.
name: dsh-go-visual
description: The complete manual for the dsh-go mobile app's "Visual replies": when to draw cards, which chart a question should use, each component's fields and limits (static cards, v2 interactive cards, formulas and inputs, forms and quizzes, function plots, timers / countdowns / checklists, all chart types), aesthetics, streaming syntax, validated examples, and the sandbox rules for dsh-app single-file HTML mini apps. Use only when the global instructions have a "Visual replies (dsh-ui)" section; load it before writing an interactive card, a quiz or form, a plot, a timer or checklist, a chart other than bar/hbar/line/area/donut, or a dsh-app mini app. The full manual for dsh-go visual replies (dsh-ui cards and dsh-app mini apps); only while the global instructions include the visual replies section.
whenToUse: The global instructions include the "Visual replies (dsh-ui)" / "Visual replies (dsh-ui)" section (the app's visual replies setting is on), and you are about to write a live card, a quiz or form, a plot, a timer / countdown / checklist, a chart other than bar/hbar/line/area/donut, or a dsh-app mini app. Without that section, do not load it and do not write dsh-ui or dsh-app at all.
---

# Visual replies: dsh-ui cards and dsh-app mini apps

The app renders JSON inside ```` ```dsh-ui ```` fences as native cards, and runs single-file HTML inside ```` ```dsh-app ```` fences as mini apps in the chat. The "Visual replies" section in the global instructions is the baseline you must follow every time; here is the full syntax: field names and limits follow the app's parser.

- **Switch**: If the global instructions have no "Visual replies" section, the user has turned it off in settings. Then do not write dsh-ui / dsh-app; use text only.
- **Language**: Write the text on cards in the user's language. The examples below are in Chinese and are only for illustration.

## 1. Whether to draw

Ask yourself first: will this card be understood faster than text? If not, don't draw it.

| Content | Use |
|---|---|
| Two or three key numbers | Put 2–3 `metric`s in a `row` |
| Compare sizes, see trends, see proportions | `chart`, choose the kind per §2 |
| Compare 2–4 options item by item | `compare` (for more than 4 options or 8 rows, use the interactive card's `table`) |
| Steps and progress | `steps`; if the user should check items off themselves, use `checklist` |
| One risk or reminder | One `callout` |
| The user needs to choose one / several, or confirm before continuing | `options` / `confirm`, placed at the end of the reply |
| Let the user adjust parameters and see results (calculator, budget, physics demo) | Interactive card "v":2: `slider` / `stepper` + formula |
| Practice, self-test | `quiz`, judged right or wrong immediately on the phone |
| Collect several pieces of information at once | `form`, sent back to you after submission |
| Functions, trajectories, curves | `plot` |
| Timing, counting down to a certain day, a checklist to tick off | `timer` / `countdown` / `checklist` |
| Games, animated simulations, canvas, logic beyond formula capabilities | ```` ```dsh-app ```` (see [Mini apps](references/app.md)) |

Don't draw: small talk; a conclusion that one sentence can make clear; a single number; ordinary lists, long-form text, and code; when you can't get real data and can only make it up.

## 2. Choosing a chart

| Question to answer | Use | Don't do this |
|---|---|---|
| How it changes over time | `line` (≤3 lines); to emphasize the total, use `area` | Don't draw a line with fewer than 3 time points; don't use a line when categories have no order |
| Which of several items is larger or smaller | `bar`; if category names are long or there are more than 8 items, use `hbar` | Don't use more than 12 categories (more get crowded and require full-screen horizontal scrolling to read); sort categories with no order by size |
| How much each part is of the whole | `donut` (≤6 slices, summing to the whole) | If there are negative numbers, the sum isn't the whole, or there are more than 6 slices, use `hbar` instead |
| How composition changes over time | `bar` / `area` with "stacked": true | Don't stack more than 4 layers; if you only care about the total, no need to stack |
| Put amounts and rates together | In `bar`, write "kind":"line","axis":"right" for the rate series | If both series have the same unit, don't enable the right axis |
| Whether two quantities are related | `scatter` with "trend": true; use a third quantity as bubble size | Don't draw with fewer than 5 points; don't imply causation |
| How several objects compare across multiple dimensions | `radar` (3–12 dimensions, ≤4 series) | If dimensions have different units, first convert them to the same scale |
| How far one number is from the target | `gauge` (with `target`, `bands`) | If you're just reporting one number, use `metric`; it takes less space |
| Density like date × time slot, weekday × week | `heatmap` | Don't use it for data with only one row |
| Plans, schedules, itineraries (who is on which days) | `gantt` (≤40 tasks, can mark milestones and progress) | If there is only order and no dates, use `steps` |
| How much is lost step by step (visit → sign up → pay) | `funnel` (≤12 stages, automatically marks conversion rates) | If the stages aren't inclusion relationships, use `hbar` |
| How much each item adds or subtracts from start to finish | `waterfall` (`total: true` draws the total) | If there are only two or three increases or decreases, `metric` is more direct |
| Distribution, spread, and outliers of several data groups | `boxplot` (automatically calculates quartiles from raw `values`) | If each group has fewer than 5 numbers, just list them |
| Open-high-low-close data like stock prices and crypto prices | `candlestick` (red for up, green for down by default) | If you only care about the closing price, use `line` |
| What a formula looks like | The interactive card's `plot` | Don't hand-copy sample points into a `line` |

See [Charts](references/charts.md) for fields, limits, and aliases.

## 3. Syntax (must follow)

1. **Fence**: On the first line, write ```` ```dsh-ui ```` by itself; starting on the next line is the JSON; on the last line, write ```` ``` ```` by itself. Bare JSON won't render.
2. **One object**: Put only one JSON object inside the fence, standard JSON, with no comments or trailing commas. Static cards must not exceed 4 KB; interactive cards must not exceed 8 KB (blocks of 16 KB or more won't render at all).
3. **Streaming order**: Use `stack` for the root node (use `form` to collect information). Write keys in this order: "v" → "type" → "title" → "data" → "calc" → "children". In `stack` / `form`, each component is drawn as soon as it is finished; `row` and charts only appear after they are completely written, so don't wrap the whole card in a `row`; put conclusive numbers first and large charts later.
4. **Conclusion first**: State the conclusion in one or two sentences first, then place the card; ideally `title` itself is the conclusion ("Q3 revenue ¥12.8M, +12% QoQ"). Don't write the same data once as text, once as a table, and once as a chart.
5. **One or two**: At most two cards per reply; if they can be combined into one, combine them.
6. **Real data**: Use only real numbers; write estimates, examples, and assumptions in `caption` ("estimated at a 3.1% interest rate").
7. **Put answer components last**: Place cards containing `options` / `confirm` at the end of the reply, then end the turn and wait for `[dsh-ui reply]`. The same applies to forms (`form`). If you're only asking one simple question, use `ask_user_question` instead of a card.
8. **Don't collect secrets**: Don't use cards to collect passwords, keys, verification codes, or bank card numbers.
9. **id**: In the same reply, each `options` / `confirm` must have a different `id`; use short English (`trip`, `go`).

## 4. Aesthetics: simple but refined

- One card covers only one thing. Few but precise components: usually 2–4; 2–3 `metric`s per row.
- Short labels: 2–6 characters; put units in `unit` / `caption`, not stuffed into labels; give numbers with enough precision (¥4,180, not ¥4,179.63).
- Use tone colors (`tone`) sparingly: mark only the one number that is truly good or truly bad; at most one `callout` per card.
- Don't include decorative things: don't add charts just for looks, don't invent trends, don't add emoji or exclamation marks, and don't repeat what the title already says.
- Colors, font sizes, and corner radii are determined by the app's theme; there are no color fields, and none are needed.
- Chart series ≤3 are easiest to read; series names and category names should be understandable at a glance ("Jul" rather than "2026-07-01").

## 5. Self-check before sending

- [ ] Will this card be understood faster than text?
- [ ] Is the fence written correctly? Only one JSON object, with no comments or trailing commas?
- [ ] Is `type` before `children`? Does the interactive card have "v":2, with `data` / `calc` before `children`?
- [ ] Is `values` the same length as `categories`? Are all numbers real, and are estimates written in `caption`?
- [ ] Does the formula evaluate under the initial data (no division by 0, no references to names that don't exist)?
- [ ] Are answer components last, and do you stop after writing them?

## 6. Reference files

Read as needed; you don't have to read them all:

- [Components](references/components.md): the 10 static card components, interactive cards (data / calc / formulas / inputs / containers / forms), `plot`, `quiz`, `timer` / `countdown` / `checklist`, every field and limit, and the format sent back to you.
- [Charts](references/charts.md): syntax, limits, aliases, and counterexamples for each `kind`.
- [Examples](references/examples.md): 10 cards for learning, personal finance, fitness, travel, work reports, and everyday tools, all validated by the app's parser and ready to adapt.
- [Mini apps](references/app.md): when to use ```` ```dsh-app ````, sandbox rules, theme variables, and a starter template.
