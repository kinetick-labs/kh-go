---
name: flutter-motion
description: "Design, implement, and review Flutter animations and micro-interactions in dsh-Go. Use when adding or tuning transitions, springs, gesture feedback, streaming motion, blur/shimmer/scramble/toolbar primitives, or auditing UI motion for restraint, interruptibility, accessibility, and performance."
---

# dsh-Go Flutter Motion Design and Review Guidelines

Goal: **restrained, quiet, brief, responsive, unobtrusive**. Motion is only used to clarify spatial relationships and state feedback, not motion for motion's sake. These guidelines integrate `docs/design/polish-guide.md` §2, `docs/design/libraries-fx.md`, and the `app/lib/ui/theme/motion.dart` contract, and serve as the unified standard for writing and reviewing Flutter motion in this repository.

## 1. Frequency decision (first ask how many times per day it triggers)

| Frequency | Typical scenarios | Motion strategy |
|---|---|---|
| High-frequency repeated (100+ times/day) | shortcuts, command palette, typing in an input, high-frequency toggles | zero animation or immediate switching; never make people wait for the animation to finish |
| Regular high-frequency operations | press feedback, icon switching, copy-success checkmark, subtle badge changes | ≤ 160ms (`AppMotion.press` 90ms / `quick` 160ms) |
| Occasional structural changes | collapse/expand, first list appearance, dropdown/popup toolbar, theme color scheme switching | standard tier 240–280ms (regular UI cap 300ms) |
| Rare / page-level transitions | bottom sheet, secondary page push, onboarding steps, card expanding into a page | exception cap (see §2); add slight spring accents only in the fluid tier and at rare key moments |

- **Exit faster than enter**: for entrance use `AppMotion.enter` (`emphasizedDecelerate`, fast out, slow stop); for exit use `AppMotion.exit` (`emphasizedAccelerate`, slow start, fast finish, one tier shorter); for long-tail glide after finger-following use `AppMotion.glide` (`Cubic(0.32, 0.72, 0.0, 1.0)`); for collapse/expand use `AppMotion.collapseCurve` (`Curves.easeInOutCubic`).

## 2. Duration budget and token quick reference (`app/lib/ui/theme/motion.dart`)

Always obtain durations via `AppMotion.of(context, duration)`; automatically zero when animations are disabled by the system or in the app.

| Token | Duration | Purpose |
|---|---|---|
| `AppMotion.press` | 90ms | Press scale (`pressScale = 0.97`), ripple start and minimum dwell |
| `AppMotion.glassIn` | 120ms | Blur reveal after a sheet settles |
| `AppMotion.quick` | 160ms | Fade in/out, icon crossfade, toolbar exit, copy-checkmark toggle |
| `AppMotion.standard` | 240ms | Small block expand/collapse, list item enter/exit, numeric/short text switch, color scheme crossfade |
| `AppMotion.collapse` | 280ms | Large-height collapse/expand for thinking blocks / tool rows |
| `AppMotion.page` / `push` | 300ms | Page-level step switching, standard secondary page horizontal push in/out |
| `AppMotion.emphasized` | 340ms | Capsule morph (top bar expansion, model selection), drawer settling (exception cap) |
| `AppMotion.pushFluid` | 360ms | Fluid-tier card expanding into a page (travels farther) |
| `AppMotion.sheetIn` / `sheetOut` | 380ms / 260ms | Bottom sheet enter (`sheetRise`) and exit (`sheetFall`) |
| `AppMotion.slow` | 480ms | Low-frequency large transitions such as installation steps |
| `AppMotion.breath` | 2400ms | Ambient breathing (progress glow, connection status dot), slow enough not to disturb |
| `AppMotion.stagger` | 30ms × ≤ 8 items | Stagger only on **first appearance** of a list (`staggerLimit = 8`, `rise = 8.0dp`); does not block clicks |

## 3. Spring physics and toggle gating

### Standard tier vs fluid tier (`AppMotion.fluid(context)`)

- **Standard tier (zero bounce)**: use critically damped springs `pressSpring` (150ms), `layoutSpring` (350ms), `sheetSpring` (500ms); only the flung drawer `flingSpring` (500ms, bounce 0.15) keeps a bit of inertial liveliness.
- **Fluid tier (`AppMotion.fluid`)**:
  - Only add cheap effects (translation, scale, press glow); do not add real-time blur, persistent offscreen layers, or looping decorative animations.
  - Bounce springs (`releaseSpring` 0.45 / `popSpring` 0.2 / `thumbSpring` 0.15 / `riseSpring` 0.18) **may only be fed to translation and scale**.
  - Curve-based `SpringCurve` (`popCurve` / `thumbCurve` / `riseCurve`) overshoots above `1.0` during rebound; **never feed it to opacity (`Opacity` / `FadeTransition`)**; opacity must use a separate monotonic easing (such as `AppMotion.enter` / `std`).
  - After a finger-following gesture is released, settling into place must use `AppMotion.settle(spring, from, to, velocity, landing:...)` to catch the finger velocity; when the landing point is visible, pass `landing: true` to cap the initial velocity and prevent zero-bounce springs from overshooting.

### Fine motion gating (Settings → Performance → Motion details)

All sub-switches are automatically gated by `AppMotion.reduced(context)` (always `false` when the system 'Remove animations' setting is on or in-app motion is disabled):

- `AppMotion.progressiveBlur(context)`: progressive edge blur (also gated by `DshSurfaces.blurEnabled` and `MediaQuery.highContrast`; defaults to following `!light`).
- `AppMotion.textShimmer(context)`: shimmer sweep for thinking and execution status text (defaults to following `!light`).
- `AppMotion.textScramble(context)`: character-decode entrance for short titles/status switches (**default off**; keep the existing `FluidTextSwap` / static title; never touch long body streaming output).
- `AppMotion.dynamicToolbar(context)`: spring transition for popup toolbars and anchor expand bars (defaults to following `!light`).

## 4. Interruptibility and layout stability

- **Interruptible throughout**: gestures and high-frequency switches use `AnimationController` + `SpringSimulation` (`AppMotion.settle`) or implicit transitions (`AnimatedScale`, `AnimatedPositioned`, `AnimatedSwitcher`, `SmoothSize`); uninterruptible fixed keyframe sequences that block the user's next action are prohibited.
- **Multi-touch protection and velocity takeover**: while dragging a control, ignore secondary pointers; on release, immediately hand the current position and pointer velocity to the spring simulation.
- **Zero layout jitter**:
  - Use `ExpandReveal` or `SmoothSize` for height/width changes (automatically avoids the `AnimatedSize` assertion at `Duration.zero`);
  - Character decoding (`TextScramble`) uses a bottom `Opacity(0)` layer to lock the target bounding box plus a top `Positioned.fill` layer for drawing, with zero container width/height jitter during the animation.

## 5. Common motion primitives and FX constraints

Prefer reusing existing primitives under `app/lib/ui/common/`; do not reinvent the wheel:

- Edges and materials: `ProgressiveBlur`, `BackdropVeil`, `TopFade`, `HorizontalEdgeFade`, `ScrollEdgeFade`.
- Text and status: `TextShimmer` (for long-lived status, prefer `exclusive: true` to ensure only one shimmer on screen), `TextScramble`, `FluidTextSwap`, `RollingCount`, `DrawnCheck`, `QuietArc`.
- Toolbars and expansion: `DynamicToolbar`, `ExpandableToolbar`, `ExpandReveal`, `SmoothSize`, `RowExpandArrow`, `Pressable`, `HoldLift`.
- **FX restraint rules (`docs/design/libraries-fx.md`)**:
  - Waits under 2 seconds get no effects; at ≥ 2 seconds show a thinking orb with text; only after > 3 seconds add a border shimmer to working elements.
  - At most 1 effect per area; do not stack two effects on the same element or on adjacent elements.
  - Liquid metal appears at most once per page; default to the theme color (hardcoding raw hex color values is strictly prohibited).

## 6. Hard prohibitions

1. **No `scale(0)` entrance**: scale entrance start must not be below `0.90–0.97`; pair it with an opacity fade-in.
2. **No `easeIn` for UI entrance**: a sluggish entrance feels laggy; use a deceleration curve or spring.
3. **No bounce on the standard tier or on opacity**: a `SpringCurve` outside `[0, 1]` triggers an assertion or a white flash.
4. **No per-frame-driven relayout**: for high-frequency frame animations, prefer `Transform`, `Opacity`, `CustomPaint`, and use `RepaintBoundary` to isolate repaints.
5. **No hardcoded icons or raw colors**: icons must always go through `AppIcons.<role>` (do not write `Icons.*` directly); colors must always be taken from `Theme` / `DshSurfaces` / `DshColors`.
6. **No looping animations without a resting state**: when `AppMotion.reduced(context)` is true, `Ticker` and `Timer` must stop, resting on a readable static frame; frames must not continue to be scheduled.
7. **Do not use `AppMotion.scrollPhysics` in the chat list or its internal scroll areas**: `BouncingScrollPhysics` swallows `OverscrollNotification`, causing `OverscrollForwarder` to fail.
8. **Do not overlay fancy effects on the streaming body or thinking window**: the body keeps `MarkdownBody.reveal`, and the thinking window keeps `ThinkingTicker`; do not add per-character bounce, blur, shuffling, or celebration animations.

## 7. Verification checklist

After changing motion, verify each item using the following checklist:

- [ ] **Accessibility and degradation**: when `MediaQuery.disableAnimations = true` or the corresponding `AppMotion.*` switch is off, all durations are zero, looping animations rest on a static frame, `ProgressiveBlur` has zero `BackdropFilter`, `TextShimmer` degrades to plain `Text`, and no `Timer` or scheduled frames remain.
- [ ] **Stable tree structure**: the standard and fluid tiers have identical or reasonably isolated widget tree structures; switching tiers does not lose subtree state; `SmoothSize` has no `RenderAnimatedSize` assertion at `Duration.zero`.
- [ ] **Render isolation**: continuous animations are wrapped in `RepaintBoundary` and `AnimatedBuilder(child:...)`, and static subtrees are not rebuilt every frame.
- [ ] **Visuals and geometry**: add geometry tests for key symmetric layouts, and check light/dark goldens for changed pages; for changes involving shaders, blur, haptics, or high refresh, record real-device verification status (Impeller / GLES / OHOS).
