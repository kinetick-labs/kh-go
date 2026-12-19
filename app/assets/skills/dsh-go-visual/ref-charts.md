# Chart reference (`"type": "chart"`)

Both static and interactive cards can use it. For how to choose a type based on the question, see SKILL.md §2; here is how to write each type. A snippet is just one component; put it in the card's `children`.

## 1. Shared fields

| Field | Description |
|---|---|
| `kind` | Type, see the sections below. If omitted, it is `bar`; unrecognized ones are drawn as `bar` and one issue is recorded. |
| `categories` | Categories / horizontal axis (up to 60, 40 characters each). |
| `series` | `[{name?, values}]`: `name` is 40 characters; `values` is **the same length as `categories` and corresponds one-to-one**; use `null` for gaps. Up to 6 series. |
| `unit` | Vertical axis unit (12 characters), such as `"yuan"`, `"%"`, `"10k yuan"`. |
| `caption` | A line of small text below the chart (200 characters): methodology, source, estimation notes. |

- Values can be numbers or strings such as `"1,280"` and `"12%"` (commas and trailing % are removed); other forms count as bad values, are drawn as gaps, and record one issue.
- Except for donut and gauge, charts have a full-screen button; in full screen, more than 12 categories can be scrolled horizontally and pinch-zoomed.
- In interactive cards, numbers such as `values` can also be formulas `{"=": "..."}`, and the chart changes smoothly with the data.

## 2. bar / hbar / line / area

```json
{"type":"chart","kind":"line","categories":["Jul","Aug","Sep","Oct"],"series":[{"name":"Weight","values":[68.2,67.5,66.9,66.1]}],"unit":"kg"}
```

- `bar` for vertical bars, `hbar` for horizontal bars (when category names are long or there are many categories), `line` for lines, `area` for areas.
- Multiple groups are multiple `series`, each with its own `name` (shown in the legend).

**Stacking**: add `"stacked": true` to `bar` / `hbar` / `area`; the tooltip then shows each layer and the total. At least 2 series are needed to stack; setting it on `line` has no effect.

```json
{"type":"chart","kind":"bar","stacked":true,"categories":["Q1","Q2","Q3"],"series":[{"name":"Online","values":[120,150,170]},{"name":"In-store","values":[90,85,80]}],"unit":"10k CNY"}
```

**Bar-line combination and right axis**: only valid in `bar`. A series with `"kind":"line"` is drawn as a line; add `"axis":"right"` to use the right axis; the right-axis unit is set with `unitRight` (12 chars).

```json
{"type":"chart","kind":"bar","categories":["Jul","Aug","Sep"],"series":[{"name":"Revenue","values":[392,418,470]},{"name":"Gross margin","kind":"line","axis":"right","values":[42.3,41.8,40.6]}],"unit":"10k yuan","unitRight":"%"}
```

## 3. donut (ring)

```json
{"type":"chart","kind":"donut","categories":["Rent","Dining","Transport","Other"],"series":[{"values":[2800,1650,420,1370]}],"unit":"CNY"}
```

- Put only one group (extra ones are dropped); 4–6 blocks is best; together the blocks should form one whole, with no negatives.

## 4. scatter (scatter / bubble)

```json
{"type":"chart","kind":"scatter","series":[{"name":"Student","points":[[2,61],[3.5,70],[5,78],[6,74],[8,88]]}],"xLabel":"Weekly study","xUnit":"hours","yLabel":"Score","unit":"points","trend":true}
```

- `series: [{name?, points}]`; a point is `[x, y]`, `[x, y, size]`, `[x, y, size, name]`, or `{x, y, size?, label?}`. Having a size makes it a bubble chart (by area).
- At most 6 series and 300 points total; up to 16 named points are labeled directly.
- `xLabel` / `yLabel` (40 chars), `xUnit` / `unit` (12 chars); `trend: true` draws a least-squares dashed line for each series.
- Scatter plots do not use `categories`.

## 5. radar

```json
{"type":"chart","kind":"radar","categories":["Endurance","Strength","Flexibility","Speed","Core"],"series":[{"name":"Sep","values":[62,55,40,58,50]},{"name":"Dec","values":[74,63,46,60,68]}],"max":100}
```

- `categories` is 3–12 dimensions (outside this range, draw as a bar chart); at most 4 groups; `min` / `max` set the ring's range.

## 6. gauge (meter)

```json
{"type":"chart","kind":"gauge","label":"Annual goal","value":78,"max":100,"unit":"%","target":85,"bands":[{"to":60,"tone":"bad"},{"to":85,"tone":"warn"},{"to":100,"tone":"good"}]}
```

- `value` (required), `min` (default 0), `max` (default 100; when the value exceeds 100 and no `max` is given, use a neat upper limit), `label` (40 characters), `target` draws a target tick.
- `bands: [{to, tone}]`: a background band from the previous segment (or `min`) to `to`; `tone` is `good` / `warn` / `bad` / `info`; at most 6 bands.
- Do not use `categories` and `series`. Gauges are very narrow; two can sit side by side in one row.

## 7. heatmap (heat map)

```json
{"type":"chart","kind":"heatmap","x":["Week 1","Week 2","Week 3"],"y":["Mon","Tue","Wed","Thu","Fri","Sat","Sun"],"values":[[30,45,0],[20,0,35],[40,50,45],[0,30,20],[25,40,60],[0,0,90],[60,0,30]],"unit":"minutes"}
```

- `x` is the column name, `y` is the row name, and `values` is one array per row (`values[row][column]`); `null` is an empty cell.
- At most 60 columns, 31 rows, and 400 cells: a year's check-in calendar (7 rows × 53 columns) fits. `min` / `max` can set the color scale range; when spanning positive and negative, it is centered at 0.
- Row names and column names are 24 characters each and can be an empty string.

## 8. Aliases

The parser accepts these forms, but please use the standard names:

| Standard | Also accepted |
|---|---|
| `bar` | `column`, `columns`, `combo`, `mixed` (bar-line combo) |
| `hbar` | `barh`, `horizontal`, `horizontalBar` |
| `line` | `spline` |
| `donut` | `pie`, `doughnut`, `ring` |
| `scatter` | `bubble`, `points` |
| `radar` | `spider` |
| `gauge` | `meter`, `dial` |
| `heatmap` | `heat`, `calendar`, `matrix` |
| `gantt` | `timeline`, `schedule`, `roadmap` |
| `waterfall` | `bridge` |
| `boxplot` | `box`, `boxPlot`, `whisker` |
| `candlestick` | `candle`, `kline`, `ohlc` |
| `"stacked": true` | `kind`: `stacked` / `stackedBar` / `stackedColumn`, `stackedHbar` / `stackedHorizontal`, `stackedArea` |
| `"kind":"line"` in a group | `"type":"line"`, `spline`, `area` |
| `"axis":"right"` | `y2`, `secondary`; `unitRight` can also be written as `rightUnit` |
| Scatter `points` | `data`, `values`; a point's `size` can also be written as `r` / `z`, and `label` as `name` |
| Gauge `bands` / `target` / `label` | `ranges` / `goal` / `name`; a band's `to` can also be written as `max`, and `tone` as `color` (`green` / `yellow` / `orange` / `red` / `blue`) |
| Heatmap `values` / `x` / `y` | `data` or `matrix` / `columns` or `categories` / `rows` |

## 9. Don't do this

- Draw a single number as a chart: use `metric`.
- `values` has fewer or more entries than `categories`: unmatched positions are left blank and a problem is logged.
- Put two series with different units in the same chart without enabling the right axis.
- Donuts with more than 6 slices, or donuts with negative numbers.
- Stacking more than 4 layers, or stacking with only 1 series.
- Redraw the same data for looks, or make up a "trend".
- A root node that is directly `chart` and also has a `data` field: it will be treated as another format. For heatmap data, write `values`.

## 10. More chart types (Gantt / funnel / waterfall / box plot / candlestick)

Only available in model cards: plugin views don't recognize these types and will draw them as `bar`.

### 10.1 gantt (Gantt chart / scheduling)

```json
{"type":"chart","kind":"gantt","tasks":[{"name":"Requirements review","start":"2026-12-01","end":"2026-12-03","progress":1,"group":"Design"},{"name":"Development","start":"2026-12-04","days":10,"progress":0.4,"group":"Development"},{"name":"Release","start":"2026-12-20","milestone":true}]}
```

- `tasks: [{name, start, end?, days?, progress?, group?, milestone?}]`, maximum 40; if there are more, only draw the first 40.
- Dates are written as `"2026-12-01"`; for a specific time write `"2026-12-01 14:30"`. An `end` with only a date includes that day.
- When there is no `end`, you can write `days` (number of days, decimals allowed). If there is neither `end` nor `days`, or if `milestone: true` is written, draw it as a milestone (diamond).
- `progress` is written as a decimal from 0–1 or `"40%"`; `group` determines the color and displays the legend.
- When `today` is written as a date, draw a "Today"  line on that day. If omitted, and the current date is within the plan range, automatically draw it at the current date. Write `false` to not draw it.
- When there are many tasks, only about 10 rows are shown in the card, and the rest scroll up and down; in full screen, if the time span is long, swipe left and right, with task names fixed on the left.

### 10.2 funnel (funnel)

```json
{"type":"chart","kind":"funnel","stages":[{"label":"Visits","value":12800},{"label":"Sign-ups","value":4620},{"label":"Paid","value":538}],"unit":"people"}
```

- `stages: [{label, value}]` (can also be written as `["Visits",12800]`), at most 12 stages, sorted largest to smallest.
- Conversion rates between adjacent stages are labeled automatically; tap a stage to see its share of the first stage. Don't use negative numbers.

### 10.3 waterfall (breakdown)

```json
{"type":"chart","kind":"waterfall","steps":[{"label":"Revenue","value":860},{"label":"Cost","value":-380},{"label":"Gross profit","total":true},{"label":"Expenses","value":-160},{"label":"Net profit","total":true}],"unit":"10k yuan"}
```

- `steps: [{label, value?, total?}]`, up to 40 steps. `value` is the change at this step (positive increases, negative decreases).
- A step with `total: true` is drawn as a total bar (grey): without `value` it shows the running total up to here; with `value` the running total restarts from that number.
- Increases are green, decreases red, and adjacent bars are joined by a dashed line.

### 10.4 boxplot

```json
{"type":"chart","kind":"boxplot","boxes":[{"label":"Class 1","values":[62,71,75,78,80,83,88,95,43]},{"label":"Class 2","min":55,"q1":68,"median":76,"q3":84,"max":97}],"unit":"points"}
```

- `boxes: [{label, values}]`: give raw data (up to 2000 per box) and the quartiles are computed automatically; points beyond 1.5 times the interquartile range are drawn as outliers.
- You can also give the five numbers directly `{label, min, q1, median, q3, max, outliers?}`.
- Up to 20 boxes. Write `"horizontal": true` to draw it sideways, handy when names are long or there are many boxes.

### 10.5 candlestick (K-line)

```json
{"type":"chart","kind":"candlestick","candles":[{"t":"2026-12-01","o":20.1,"h":20.9,"l":19.8,"c":20.6,"v":12000},["2026-12-02",20.6,21.2,20.3,20.4,9800]],"unit":"CNY"}
```

- `candles: [{t, o, h, l, c, v?}]`, or as arrays `[t, o, h, l, c, v?]`, or omit time and write `[o, h, l, c]`.
- At most 250 candles; when exceeded, keep the newest 250. If any candle has `v`, draw a volume bar chart below.
- Default is red up, green down; for the Western convention of green up, red down, write `"rise": "green"`.
- Above 60 candles, full screen supports horizontal swipe and pinch zoom, with the price scale fixed on the left.

**Long charts in full screen**: when bars, lines, areas, or waterfalls have more than 12 categories (K-line more than 60 candles), full screen supports horizontal swipe. While swiping, the legend, units, and vertical-axis scale stay fixed.
