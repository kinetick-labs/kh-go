# dsh-go Polish Spec (2026-10)

Goal: from "usable" to "refined." Vibe reference: Apple system apps and Claude App: **restrained, generous whitespace, clear hierarchy, smooth motion that doesn't steal the show, copy that reads like a real product**. Layout and components may change substantially, but functionality and data flow must not.

## 1. Visual

| Rule | How to do it |
|---|---|
| Symmetry and equal spacing (hard requirement) | Round keys inside a pill are equidistant on all sides and concentric with the pill ends; left/right corresponding elements mirror each other; adjacent overlay controls have the same height (top bar 44); overlays in the same layer are equidistant from both screen edges (top bar / input area / floating pill are all 12); the pill has equal left and right padding, with optical compensation only when an icon on one side has built-in whitespace. **Measure it, don't eyeball it**: write geometry tests for key layouts (see `app/test/chat/composer_geometry_test.dart`) |
| Hierarchy | One visual focal point per screen. Titles at weight 600, everything else 400–500. Secondary information uses `DshColors.textTertiary`; don't build hierarchy by shrinking font sizes |
| Font sizes | Only use the theme's `textTheme` steps; avoid inventing custom sizes. Use `AppType.tabular` for numbers |
| Color | The primary color is only for "tappable primary actions" and brand moments (thinking pill, whale tail use official blue `#4D6BFE`). Status colors only indicate status. Use neutral colors for large areas. UI code must always take colors from the theme (`colorScheme`, `DshSurfaces`, `DshColors`, `NeutralTones.current`); never write hex literals or reference `DshPalette` constants, see §1.1 |
| Surfaces | Use the existing `GlassSurface` levels and `SheetGroup` card groups; don't nest boxes inside boxes; if spacing can group things, skip dividers |
| Icons | **Phosphor Regular** (1.5 stroke, rounded caps); selected / lit / enabled states use **Fill** from the same skeleton; stop in solid round keys and play / pause for replay also use Fill; actions in rows and pills always use stroke. Only use via `AppIcons.<role>` (`app/lib/ui/theme/app_icons.dart`), named by role; **directly writing `Icons.*` is forbidden** (`test/icons/app_icons_test.dart` will catch it). If a role is missing, add a line to `AppIcons`, then run `tool/make_icon_font.py`; if Phosphor lacks it, draw it following its grid and `*-slash` style. Settings rows: 32 circle background, 18 icon; overlay round buttons 44 / icon 22; reply action bar 20 / `textTertiary`; icons in the same column use the same size |
| Empty state / loading / error | All need a designed appearance: one graphic + one sentence + at most one button. For loading, prefer skeletons or a quiet small ring, not a full-screen spinner |
| Narrow screens and large text | At 360dp width and system font size 1.3, text must not wrap into vertical columns or overflow (if a control like `SegmentedPill` doesn't fit, move it below the title) |

### 1.1 Color system (Settings › Theme)

A color scheme = light and dark scales for the accent + which hue the neutrals are tinted toward + the neighboring color of the bottom-left glow (`AppAccent`, `app/lib/ui/theme/accent.dart`). Everything is derived in OKLCH: the same lightness is equally bright at any hue, so only hue and chroma change and contrast lands in the same band.

**Presets** (order matches the settings page; values light / dark)

| Preset | Hue · accent chroma | Primary | Neutral | Character |
|---|---|---|---|---|
| Mist Blue (default) | 267° · 0.125 | `#4B67B4` / `#97B1F0` | 266° · ×1 | DeepSeek hue desaturated once, kept as-is |
| Slate Cyan | 238° · 0.085 | `#236185` / `#8CB9D7` | 238° · ×0.9 | Ink blue leaning cyan, one notch deeper than Mist Blue (L 0.47) |
| Twilight Purple | 300° · 0.075 | `#726291` / `#B8ABD2` | 295° · ×0.85 | Grayed lavender; the glow pairs with gray rose |
| Turquoise | 186° · 0.068 | `#34766F` / `#8DBEB7` | 190° · ×0.7 | Low-saturation teal-green; neutrals carry only 30% cyan so they don't turn green |
| Amber | 70° · 0.082 | `#8D6636` / `#CCAC87` | 75° · ×0.75 | Restrained golden brown; pages become off-white paper and dark mode becomes warm charcoal |
| Graphite | 262° · 0.008 | `#2C2E32` / `#E5E8ED` | 262° · ×0.25 | Neutral gray; primary is near-black in light and near-white in dark |

**Derivation rules** (one ruler for every hue; reverse-deriving the Mist Blue primary with it gives per-channel error < 4/255)

| Role | Lightness L | Chroma (× accent chroma) |
|---|---|---|
| seed / pressed | 0.53 / 0.47 | 1 / 0.95 |
| container / onContainer | 0.93 / 0.33 | 0.26 / 0.70 |
| bubble / glow | 0.918 / 0.819 | 0.29 / 0.68 |
| seedDark / pressedDark | 0.764 / 0.704 | 0.76 |
| onSeedDark | 0.231 | 0.39 |
| containerDark / onContainerDark | 0.361 / 0.909 | 0.51 / 0.24 |
| bubbleDark / glowDark | 0.314 / 0.52 | 0.29 / 0.72 |

- White text on the light primary; deep-ink text of the same hue on the dark primary.
- **Neutrals** (page gradients, surface ladder, text levels, hairlines, shadows, code wells, terminal cards, smoke gray of dark glass): the Mist Blue track is rotated as-is to the scheme's hue and its chroma multiplied; **lightness does not move**, so text hierarchy and glass levels are the same in every scheme (`NeutralTones`). Light glass itself is white, its highlight is white, and it is not tinted.
- Accent chroma caps at 0.13; page neutral chroma < 0.025: whatever the scheme, it's "quiet gray + a touch of color."
- **Does not change with the scheme**: brand graphics (whale tail, official blue of the thinking pill), semantic colors (success / warning / error / info), Twilight Purple tertiary (planning), identity colors, tool category colors, ANSI, role hues in code highlighting, chart category colors. For these colors, the hue itself is the meaning.

**Custom and follow wallpaper**

- Custom: hue slider + 6 recommended colors (coral, carmine, ochre, moss green, lake blue, indigo purple). The picked color supplies hue, chroma (capped at 0.13), and lightness (limited to 0.30–0.60; dark mode raises it by another 0.234); derive the whole set using the table above, then run the guard.
- Follow wallpaper: Android 12+ reads the system `system_accent1_500` (`DynamicColorPlugin.kt`, channel `dsh/dynamic_color`), using the same derivation and the same guard as custom; on lower versions the entire row is hidden. Re-read when the app returns to the foreground.
- Neutrals follow the same hue, with chroma scaled by the accent chroma (a near-gray color gets a near-gray page).

**Contrast guard** (`AppAccent.guard`)

- Requirements: accent against the background ≥ 3:1 (against the worst side: `surfaceContainerHighest` for light and dark respectively); text on the accent ≥ 4.5:1 (white text in light, deep-ink text in dark).
- Method: keep hue and chroma fixed and move only along OKLCH lightness—light mode toward darker, dark mode toward lighter, binary-searching 24 steps, stopping at the passing lightness nearest the original; if already passing, use it as-is. When outside the sRGB gamut, reduce chroma only.
- The UI draws the guarded color directly (swatches, hue slider, and recommended colors alike), with no toast.
- `test/theme/palette_contrast_test.dart` validates the requirements above and text hierarchy for the six presets, one custom color every 15°, and extreme picks such as pure white / pure black / pure gray / highly saturated primaries.

**Switching**: takes effect immediately; the whole app cross-fades (`AppMotion.standard`; switches instantly when system animations are off); the scheme read at launch does not transition. Persisted in `state/appearance_state.dart` (`appearance.*`); appearance mode remains `theme_mode`.

## 2. Motion

- Duration 150–300ms; curves use `AppMotion` (`std` / `enter` / `exit` / `collapseCurve`). Always get durations via `AppMotion.of(context,...)`: they automatically become 0 when system animations are off.
- Use for: press feedback (scale to 0.97), expand/collapse (size + fade-in), first appearance in lists (fade-in + 8dp upward move, staggered per item ≤ 30ms, only on first appearance), numeric changes (`AnimatedSwitcher` cross-fade), page and sheet transitions.
- Don't use: bounce / spring curves, continuously looping decorative animation (except progress indicators), parallax, large-area flashes.
- No animation may cause layout jitter; animations that move other elements (insert, expand) must either transition smoothly or move the displaced content smoothly along with them.

### Fluid mode

Settings → Performance → **Fluid motion** (`AppMotion.fluid`). On by default; off by default on low-end devices and when the device is hot; always off when UI motion is disabled; when off, the UI is exactly as if this mode never existed. The "no bounce" rule above applies to the standard mode; Fluid mode allows a little bounce, under these rules:

- **Only add cheap effects**: translation, scaling, press glow. No blur, no persistent offscreen layers, no looping animations.
- **Bounce only for translation and scale**; opacity never goes past 1; bounce amounts use the springs in `AppMotion`, don't hand-write them. After drag-follow, use `AppMotion.settle` to catch the finger velocity.
- **Both modes must hold**: new effects first check `AppMotion.fluid(context)`; standard mode takes the original path; the tree structure stays consistent across both modes, and subtree state is not lost when switching.
- **Every effect has a corresponding power-saving measure**: the dropped-frame-resistant clock (`FrameClock`) lets animations continue after a stutter instead of jumping partway; covered pages draw a snapshot while moving (`_Recede`), so glass doesn't resample every frame.
- The chat list does not bounce: bounce does not emit `OverscrollNotification`, and `OverscrollForwarder` depends on it.

Existing effects: press glow (`AppInkGlow`, `rowSplash`), release bounce (`Pressable`), dialog pop-in (`showAppDialog`; all new dialogs go through it), card expanding into a page (`CardOrigin`; `FeatureCard` / `OverviewCard` already wired), light/dark reveal from the finger (`ThemeRevealHost`), bubble rising from the input box (`StreamFadeIn.rise`), list bounce (`AppMotion.scrollPhysics`), segmented slider bounce, long-press lift (`HoldLift`), checkmark drawn in one stroke (`DrawnCheck`), rolling numbers (`RollingCount`), send key flying out, elastic list entrance (`FadeSlideIn`), drawer parallax (translation only, no scaling).

Streaming output: body text uses gpt_markdown's built-in reveal (`MarkdownBody.reveal`: constant speed, new characters fade in, only the tail rebuilds; no cursor, a breathing dot appears below during pauses); list following glides instead of jumping (`_ChatListState._startGlide`; scrolling up or pressing immediately hands control back); the thinking window continuously slides up (`_FluidTicker`); a running tool shows a thin arc (`QuietArc`); on success it draws a checkmark and then goes quiet. No per-character bounce, blur, sweep light, or celebration animation.

Research notes on interaction and visuals are in [Mochi Compose](https://github.com/feice11/mochi-compose); this project's implementation and motion parameters are written independently and do not reuse its code or assets.

## 3. Copy

| Rule | Example |
|---|---|
| Short, definite, product-like | ✗ "Tap here to view detailed trace information for this turn" → ✓ "This turn's trace" |
| Delete explanatory long sentences | Subtitles should be ≤ 16 characters where possible; put explanations in a "Learn more" sheet or delete them. Settings item subtitles say only "what this is," not "why." |
| Avoid "you can / please / will / proceed" | ✗ "Please tap the button below to log in" → ✓ "Log in" |
| No internal jargon | Don't write RPC, projection, flavor, rootfs, carrier; required technical names (KH Go, SSH, API Key) are written as-is |
| Errors | One sentence: what happened + what to do. ✗ Stack traces / error codes go under "Details" |
| Punctuation | Use full-width punctuation in Chinese; single-line labels and subtitles have no trailing period; use "..." for ellipsis; do not manually add symbols other than spaces between Chinese and English |
| Buttons | Start with a verb, two to four characters: "Start" "Retry" "Go to Settings" |

Terminology consistency (UI text):

| Use | Don't use |
|---|---|
| Chat | Session ("Session details" becomes "Chat details") |
| Local / remote host | Local engine instance, Host |
| Engine | KH Go process, runtime |
| Thinking depth | Reasoning intensity, effort |
| Plugin / skill | Extension |
| Web version | Web UI |

## 4. Reusable components

`SegmentedPill`, `SettingsSegmentTile` (segmented selection) · `GlassSurface`, `GlassIconButton` · `SheetGroup`, `SettingsTile`, `SettingsSwitchTile` · `AppPage`, `showAppSheet`, `SheetHeader` · `TopFade` (16dp feather after a solid background), `BackdropVeil` (default scrim for page top bars) · `ThinkGlyph`, `WhaleTail`. Put new shared components in **new files** under `app/lib/ui/common/`, and don't collide with existing names.

## 5. Acceptance

- Regenerate light + dark goldens for every changed page and **look at them**; key symmetric layouts have geometry tests.
- All existing behavior tests continue to pass (if copy changes, update the assertions in tests accordingly).
- Don't change functionality, don't change data flow, don't remove accessibility labels (`Semantics`).