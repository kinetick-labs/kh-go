# Theme pack theme.json field reference

> 2026-11-23. A field reference for theme authors, schema 1. Parsing rules are defined by `app/lib/themes/theme_pack.dart`.
> Workshop submissions use the same fields and ranges (`services/share-worker/src/workshop-pack.ts`).

## 0. Read these first

- **Only `schema`, `id`, and `name` are required.** All other sections and fields are optional; if omitted, the app default appearance applies.
- **A mistake rejects the whole pack.** Unknown fields, out-of-range values, and misspelled enum values are not silently ignored.
- **Colors** are written as `#RRGGBB` or `#AARRGGBB` (with alpha).
- **Length units** are dp; **multipliers** are multiples of the default value.
- **Bilingual short text** is written as `{"zh": "...", "en": "..."}`; provide at least one of the two. English UI prefers `en`; other languages prefer `zh`; if one is missing, use the other.
- To change a few things on a built-in theme, use `extends` (§8); there is no need to copy the whole file.

## 1. Pack structure

A zip with `theme.json` at the top level or in a single-level folder. Referenced images and fonts sit flat in the same level.

| Asset | Format | Per-file limit | Notes |
|---|---|---|---|
| Images | `.png` `.webp` `.gif` | 8 MB | File content must match the extension; each side must not exceed 4096 pixels, and width × height must not exceed about 4.19 million pixels (for example, 1440×2900 is OK, 1440×3200 is not); GIFs and animated WebPs loop |
| Fonts | `.ttf` `.otf` | 16 MB | At most 4 (one per font role) |

- All assets together must not exceed 32 MB, and `theme.json` must not exceed 128 KB.
- Filenames may contain only letters, digits, `.`, `_`, and `-`; must start with a letter or digit; must not exceed 80 characters; and must not include paths.
- Include only files referenced by `theme.json`. When submitting to the Workshop, extra files are rejected.

## 2. Top-level fields

| Key | Type | Description |
|---|---|---|
| `schema` | `1` | Required |
| `id` | string | Required. Lowercase letters, digits, and `-`; at most 40 characters, e.g. `ink-scroll` |
| `name` | string, ≤ 120 characters | Required. Theme name |
| `title` | bilingual short text, each ≤ 120 characters | Name shown according to UI language; falls back to `name` |
| `description` | string, ≤ 512 characters | Brief description |
| `tags` | string array, at most 8, each ≤ 32 characters | Must not contain duplicates |
| `author` | string, ≤ 256 characters | Required for submission |
| `license` | string, ≤ 100 characters | Required for submission; must be a license supported by the Workshop (such as `CC0-1.0` or `MIT`) |
| `source` | https URL | Required for submission |
| `extends` | built-in theme id | See §8 |
| `palette` `surfaces` `typography` `shapes` `components` `emptyState` | object | See §3–§7 |

## 3. palette: colors

| Key | Type / range | Default | Description |
|---|---|---|---|
| `seed` | color | `#4B67B4` | Primary color. Accent levels in light mode are derived from it |
| `seedDark` | color | derived from `seed` | Primary color in dark mode |
| `tintHue` | 0–360 | follows `seed` | Hue that neutral colors (background, text, dividers) lean toward |
| `tintChroma` | 0–2 | 1.0 | Chroma multiplier for neutral colors; 0 is pure gray |
| `glowOpacity` | 0–1 | 1.0 | Strength of the background glow; 0 means no glow |
| `light` | color tokens | — | Override individual tokens in light mode |
| `dark` | color tokens | — | Override individual tokens in dark mode |

`light` and `dark` may contain the following tokens. Tokens not specified are determined by `seed` and the material preset.

| Token | Used for |
|---|---|
| `backdropTop` `backdropBottom` | Top and bottom of the page background gradient |
| `glowPrimary` `glowSecondary` | The two background glows |
| `patternInk` | Ink color of procedural patterns; defaults to `onSurface` |
| `surface` `onSurface` `onSurfaceVariant` | Page background, body text, secondary text |
| `textTertiary` | Tertiary text (small text such as timestamps and tags) |
| `outline` `outlineVariant` | Strokes and dividers |
| `primary` `onPrimary` | Primary color and text on primary |
| `primaryContainer` `onPrimaryContainer` | Light container for primary and text on it |
| `cardFill` `chromeFill` `sheetFill` | Fill colors for the card layer, top bar and input layer, and bottom sheet; may include alpha |
| `hairline` | Stroke color for the three layers above and small pills |
| `userBubble` `onUserBubble` | User bubble fill and text color |
| `userBubbleBorder` | User bubble stroke (`outlined` style); defaults to `outlineVariant` |
| `assistantBubble` `onAssistantBubble` | Assistant card fill and text color |
| `assistantBorder` | Assistant `card` / `quote` stroke; `card` defaults to `outlineVariant`, `quote` draws no outer frame if unset |
| `rule` | Accent rules: vertical lines for assistant `leftRule` / `quote`, vertical line for user `minimal` bubble, small vertical bar for heading `marker`; defaults to `primary` |
| `link` | Links in replies; defaults to `primary` |
| `heading` | Headings in replies; defaults to body text color |
| `inlineCodeBg` `inlineCodeFg` | Inline code fill and text color |
| `codeWellBg` `codeWellHeader` `codeWellFg` `codeWellBorder` | Code block fill, header bar, text color, and stroke |
| `syntaxKeyword` | Code highlighting: keywords and built-in literals (`if` `return` `async` `true` `null`). If these six are not set, the default colors remain |
| `syntaxString` | Code highlighting: strings, regexes, template strings |
| `syntaxNumber` | Code highlighting: numbers |
| `syntaxComment` | Code highlighting: comments (still italic) |
| `syntaxFunction` | Code highlighting: function names, method names |
| `syntaxType` | Code highlighting: type names, class names, built-in types |
| `composerFill` `composerBorder` | Input field fill and stroke |
| `sendButton` `onSendButton` | Fill and icon color when the send button is enabled |
| `success` `warning` `danger` `info` | Status colors |

## 4. surfaces: materials and background

| Key | Type / range | Default | Description |
|---|---|---|---|
| `preset` | `glass` `paper` `flat` `outlined` | `glass` | Overall material: frosted glass, solid paper, solid flat, outlined |
| `chromeBlur` | 0–40 | preset value | Blur strength for the top bar and input layer |
| `sheetBlur` | 0–40 | preset value | Blur strength for the bottom sheet |
| `cardOpacity` | 0–1 | preset value | Opacity of card fill |
| `pillOpacity` | 0–1 | preset value | Opacity of small pill fill |
| `hairlineWidth` | 0–3 | preset value | Thickness of strokes on each layer |
| `rimOpacity` | 0–1 | preset value | Strength multiplier for the glass highlight edge |
| `shadowOpacity` | 0–1 | preset value | Strength multiplier for shadows; 0 means no shadow |
| `backdropImage` | image filename inside the pack | none | Background image |
| `backdropOpacity` | 0–1 | 0.18 | Opacity of the background image |
| `backdropRepeat` | boolean | `false` | When `true`, tile it: tile with image pixels = dp, starting from the top-left (one tile is the same size on every screen); otherwise fill |
| `backdropAlign` | `center` `top` `bottom` | `center` | Which edge to crop when filling |
| `backdropBlur` | 0–40 | 0 | Blur strength for the background image |
| `backdropAnimate` | boolean | `true` | When `false`, animated images show only the first frame |
| `pattern` | `none` `dots` `grid` `lines` `diagonal` `grain` | `none` | Procedural pattern drawn above gradients and glows and below content; no image needed |
| `patternOpacity` | 0–1 | 0.06 | Opacity of the pattern |
| `patternScale` | 0.5–3 | 1.0 | Pattern spacing multiplier (baseline: dots and grid 24, horizontal lines 28, diagonal lines 16) |
| `glowLayout` | `corners` `top` `bottom` `center` | `corners` | Position of the two glows; `corners` is top-right plus bottom-left |

## 5. typography: fonts

Values for font roles: `system` (system font), `serif` (serif), `mono` / `JetBrainsMono` / `monospace` (monospace),
or a font filename inside the pack.

| Key | Type / range | Default | Description |
|---|---|---|---|
| `uiFont` | font role | `system` | UI text |
| `readingFont` | font role | `system` | Reading font; only used together with `useReadingFontForReply` / `useReadingFontForGreeting` |
| `headingFont` | font role | `system` | Large headings |
| `codeFont` | font role | `JetBrainsMono` | Code |
| `readingScale` | 0.85–1.25 | 1.0 | Reading font size multiplier |
| `readingLineHeight` | 1.2–2.0 | 1.55 | Reading line height |
| `readingLetterSpacing` | -0.5–2.0 | 0 | Reading letter spacing |
| `headingScale` | 0.85–1.35 | 1.0 | Heading font size multiplier |
| `headingLetterSpacing` | -1.0–4.0 | 0 | Heading letter spacing |
| `headingWeight` | integer multiple of 100 from 300–900 | unchanged | Heading font weight |
| `codeScale` | 0.85–1.2 | 1.0 | Code font size multiplier |

## 6. shapes: shapes and spacing

| Key | Type / range | Default | Description |
|---|---|---|---|
| `cornerScale` | 0–1.6 | 1.0 | Global corner radius multiplier; 0 means square corners |
| `cornerStyle` | `squircle` `round` `bevel` | `squircle` | Corner style: squircle, regular rounded, beveled. Used for bubbles, cards, suggestion cards, code blocks, and empty-state badges |
| `bubbleCorners` | `uniform` `tail` `leaf` | `uniform` | User bubble corners: all the same; bottom-right smaller; top-left and bottom-right large, the other two small |
| `bubbleRadius` | 0–36 | according to `cornerScale` | Bubble corner radius |
| `cardRadius` | 0–36 | according to `cornerScale` | Corner radius for assistant cards, suggestion cards, and general cards |
| `codeRadius` | 0–36 | according to `cornerScale` | Code block corner radius |
| `composerRadius` | 0–36 | according to `cornerScale` | Corner radius of the collapsed input field |
| `bubblePadH` | 10–24 | 16 | Horizontal padding of the user bubble |
| `bubblePadV` | 6–16 | 8 | Vertical padding of the user bubble |
| `borderWidth` | 0–2.5 | 0.5 | Stroke width for bubbles and cards |
| `turnGap` | 12–40 | 24 | Spacing between conversation turns |
| `inTurnGap` | 4–20 | 8 | Spacing between blocks within the same turn |
| `gutter` | 10–28 | 16 | Left and right page margins |

## 7. components and emptyState

### 7.1 components: chat page parts

| Key | Values | Default | Description |
|---|---|---|---|
| `headerStyle` | `glass` `ghost` `outlined` `minimal` | `glass` | Top bar: glass pill, no background, outlined, minimal |
| `headerTitleFont` | `ui` `heading` `code` | `ui` | Which font role the top bar title uses |
| `composerStyle` | `floatingGlass` `solidPaper` `outlined` | `floatingGlass` | Input field: floating glass, solid, outlined |
| `composerHint` | bilingual short text, each ≤ 30 characters | none | Placeholder hint for the input field |
| `sendButtonStyle` | `primary` `ink` `tonal` `outlined` | `primary` | Send button: primary, dark ink with inverted text, soft container color, transparent background with primary stroke |
| `sendButtonShape` | `circle` `squircle` `square` | `circle` | Send button shape; `square` is a small rounded square |
| `userBubbleStyle` | `soft` `outlined` `accent` `minimal` | `soft` | User bubble: soft fill, outlined, solid primary, no fill with a vertical line |
| `userLabel` | bilingual short text, each ≤ 16 characters | none | Small label above the user bubble |
| `userAvatar` | image filename inside the pack | none | Small avatar above the user bubble, to the right of the label |
| `assistantStyle` | `plain` `card` `leftRule` `quote` | `plain` | Assistant reply: frameless, card, left rule, rule plus a very faint primary background |
| `assistantLabel` | bilingual short text, each ≤ 16 characters | none | Small label above the assistant reply |
| `assistantAvatar` | image filename inside the pack | none | Small avatar above the assistant reply, to the left of the label; shown by itself if there is no label |
| `useReadingFontForReply` | boolean | `false` | Use the reading font for reply body text |
| `headingStyle` | `plain` `accent` `underline` `marker` | `plain` | Headings in replies: unchanged, use `heading` color (or primary if unset), underline first- and second-level headings, add a small vertical bar in `rule` color on the left |
| `bulletStyle` | `dot` `dash` `diamond` `arrow` `square` | `dot` | Bullet marker for unordered lists |
| `turnDivider` | `none` `hairline` `dashed` `dots` | `none` | Divider between conversation turns; drawn within existing spacing and takes no height |
| `suggestionCardStyle` | `glass` `paper` `outlined` `minimal` | `glass` | Appearance of suggestion cards in the empty state |
| `codeBlockStyle` | `well` `outlined` `card` | `well` | Code block: well, outlined, card |
| `codeHeaderStyle` | `bar` `plain` | `bar` | Code block header bar: filled, or show only the language name and copy button |

### 7.2 emptyState: new conversation home

| Key | Values | Default | Description |
|---|---|---|---|
| `layout` | `centered` `editorial` `compact` | `centered` | Layout: centered, left-aligned editorial, compact |
| `heroStyle` | `whale` `badge` `customImage` `hidden` `glyph` `seal` | `whale` | Hero visual: whale tail, badge, custom image, hidden, glyph, seal |
| `heroImage` | image filename inside the pack | none | Required when `customImage` |
| `heroGlyph` | 1–4 characters | none | Required for `glyph` / `seal`. `glyph` draws the characters directly with the heading font and primary color; `seal` is inverted text in a solid primary square, slightly tilted |
| `heroScale` | 0.6–2.0 | 1.0 | Hero size multiplier |
| `greeting` | bilingual short text, each ≤ 40 characters | none | Replaces the time-based greeting |
| `subtitle` | bilingual short text, each ≤ 60 characters | none | Replaces the subtitle when connected; connection status is still shown when disconnected |
| `useReadingFontForGreeting` | boolean | `false` | Use the reading font for the greeting |
| `showConnectedSubtitle` | boolean | `true` | When `false`, the subtitle is not shown when connected |
| `suggestionsDisplay` | `expanded` `collapsible` `grid` | `expanded` | Suggestion cards: expanded list, collapsible, two-column grid |

## 8. extends: modify a built-in theme

`"extends"` takes the id of a built-in theme: `paper` (Paper & Ink Scroll), `bamboo-celadon` (Bamboo & Celadon), `terminal-noir` (Polar Night Terminal),
`sakura-card` (Fallen Sakura Journal), `amber-cafe` (Amber Café).

- It inherits the six sections §3–§7; `id`, `name`, description, author, etc. are still your own.
- Fields you write override the built-in theme; objects merge layer by layer, and unspecified values keep the built-in theme's values.
- Set a key to `null` to remove the built-in theme's setting and return to the app default. An entire section can also be `null`.
- When saving and submitting, it is expanded into a complete `theme.json` with no `extends`, so installing it on another phone does not depend on that phone having the built-in theme.
- You can inherit only from built-in themes; any other id is rejected.

```json
{
  "schema": 1,
  "id": "paper-night-rain",
  "name": "Night Rain Scroll",
  "extends": "paper",
  "palette": {
    "light": { "link": "#1A5FB4", "userBubble": null }
  },
  "surfaces": { "backdropImage": "rain.gif", "backdropOpacity": 0.12 },
  "components": {
    "assistantStyle": "quote",
    "sendButtonStyle": null,
    "assistantLabel": { "zh": "Reply", "en": "Reply" }
  },
  "emptyState": { "heroStyle": "seal", "heroGlyph": "Rain" }
}
```

This theme inherits the colors, fonts, and layout of Paper & Ink Scroll, changes only the link color, removes the custom fill color of the user bubble, swaps in an animated background, changes assistant replies to the rule style and adds a label, returns the send button to the default primary color, and changes the home hero to a seal with the character "Rain".

## 9. Minimal example

The smallest pack has only one file:

```json
{
  "schema": 1,
  "id": "plain-teal",
  "name": "Cyan",
  "palette": { "seed": "#2B6A58" }
}
```

A slightly more complete example with no assets:

```json
{
  "schema": 1,
  "id": "grid-notebook",
  "name": "Grid Notebook",
  "title": { "zh": "Grid Notebook", "en": "Grid Notebook" },
  "description": "Grid paper pattern, beveled cards, and dashed dividers.",
  "tags": ["Paper", "Minimal"],
  "palette": {
    "seed": "#3A5BA0",
    "glowOpacity": 0,
    "light": { "backdropTop": "#F6F7F9", "backdropBottom": "#F1F3F6", "rule": "#3A5BA0" }
  },
  "surfaces": { "preset": "flat", "pattern": "grid", "patternOpacity": 0.08 },
  "typography": { "headingWeight": 700, "headingLetterSpacing": 0.5 },
  "shapes": { "cornerStyle": "bevel", "cardRadius": 10, "bubbleCorners": "tail" },
  "components": {
    "assistantStyle": "card",
    "headingStyle": "marker",
    "bulletStyle": "dash",
    "turnDivider": "dashed",
    "composerHint": { "zh": "Write something", "en": "Write something" }
  },
  "emptyState": {
    "layout": "editorial",
    "heroStyle": "glyph",
    "heroGlyph": "Grid",
    "greeting": { "zh": "A fresh page", "en": "A fresh page" }
  }
}
```
