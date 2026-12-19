// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Motion tokens. Principles: **quiet, short, responsive**.
///
/// - Feedback (press, icon toggle) ≤ 160 ms, fast enough that it doesn't 'feel like waiting';
/// - Structural (collapse, capsule morph, drawer) 240–340ms, slow enough to "see where it came from";
/// - Environment class (breathing of install progress) 2.4s per cycle, slow enough to "not disturb".
///
/// When the system turns on "Remove animations", using [of] for durations gives 0; looping animations use [reduced]
/// After judging, stop on a still frame.
abstract final class AppMotion {
  /// Press scale, ripple start; the delay before a press highlight appears in a list, and the minimum time it stays visible after appearing.
  static const press = Duration(milliseconds: 90);

  /// Fade in/out, icon crossfade, copy-success checkmark.
  static const quick = Duration(milliseconds: 160);

  /// Small blocks expand/collapse, list items enter/exit.
  static const standard = Duration(milliseconds: 240);

  /// Expand/collapse of thinking blocks / tool rows (large height changes; a slower beat avoids a "snap").
  static const collapse = Duration(milliseconds: 280);

  /// Capsule morph (top bar expansion, model selection), drawer settling.
  static const emphasized = Duration(milliseconds: 340);

  /// Bottom sheet enter / exit (showModalBottomSheet only takes duration).
  static const sheetIn = Duration(milliseconds: 380);
  static const sheetOut = Duration(milliseconds: 260);

  /// After the popover settles, the blur shows through.
  static const glassIn = Duration(milliseconds: 120);

  /// Page-level transitions, install step changes.
  static const slow = Duration(milliseconds: 480);

  /// Ambient breathing (install progress glow, connecting status dot).
  static const breath = Duration(milliseconds: 2400);

  /// Standard easing (M3 standard, same family as KH Go Web's cubic-bezier(.4,0,.2,1)).
  static const std = Easing.standard;

  /// Entrance: fast out, slow stop.
  static const enter = Easing.emphasizedDecelerate;

  /// Exit: slow start, fast finish.
  static const exit = Easing.emphasizedAccelerate;

  /// Collapse/expand.
  static const collapseCurve = Curves.easeInOutCubic;

  /// Glide: motions like drawers and capsule displacement that "settle after following the hand", with a long-tail deceleration.
  static const glide = Cubic(0.32, 0.72, 0.0, 1.0);

  /// Spring: duration + bounce, using the system spring defaults: bounce 0 is the most general, 0.15 is almost imperceptible,
  /// Anything over 0.4 is exaggerated. Press down to settle.
  static final pressSpring = SpringDescription.withDurationAndBounce(duration: const Duration(milliseconds: 150));

  /// Placement for size and position changes.
  static final layoutSpring = SpringDescription.withDurationAndBounce(duration: const Duration(milliseconds: 350));

  /// Settling after finger-following: popover, back gesture.
  static final sheetSpring = SpringDescription.withDurationAndBounce(duration: const Duration(milliseconds: 500));

  /// A drawer flung out: only here is there a bit of "life".
  static final flingSpring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 500),
    bounce: 0.15,
  );

  // ── Springs only used by the fluid mode ([fluid]): all have a bit of bounce, fed only to translation and scale, not opacity ──

  /// Release bounce: overshoot slightly when the press returns to 1.
  static final releaseSpring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 320),
    bounce: 0.45,
  );

  /// Dialog pops up.
  static final popSpring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 380),
    bounce: 0.2,
  );

  /// Slider position for the segmented control.
  static final thumbSpring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 320),
    bounce: 0.15,
  );

  /// The just-sent bubble rises from the input box.
  static final riseSpring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 420),
    bounce: 0.18,
  );

  /// Curve version of the same set of springs: for interfaces that only understand curves and duration.
  ///
  /// [popCurve] only drives a 10% scale segment; a 1% difference is already imperceptible, so the route does not need to wait for the tail.
  static final popCurve = SpringCurve(popSpring, within: 0.01);
  static final thumbCurve = SpringCurve(thumbSpring);
  static final riseCurve = SpringCurve(riseSpring);

  /// The spring falls from [from] with velocity [velocity] to [to], stopping exactly at [to].
  ///
  /// [landing]: the landing point is visible. When rushing toward it too fast, even a spring with bounce 0 overshoots and comes back,
  /// So the speed is capped at the tier that just doesn't overshoot (only applies to springs with bounce 0). The landing point is off-screen
  /// Pass false when a (page exit, sheet dismissal) or the controller boundary would cut it off; then it follows the finger as fast as it moves.
  ///
  /// [extent]: how many units this motion spans in total (1 for proportional controllers; pass pixel count when measured in pixels). 0.1% difference
  /// Even when in position, don't wait for velocity to reach zero: with the default tolerance the eye has long stopped, but the router and gesture are still waiting.
  static SpringSimulation settle(
    SpringDescription spring,
    double from,
    double to,
    double velocity, {
    bool landing = true,
    double extent = 1,
  }) {
    var start = velocity;
    if (landing) {
      final limit = (to - from) * spring.damping / (2 * spring.mass);
      start = limit > 0 ? math.min(velocity, limit) : math.max(velocity, limit);
    }
    return SpringSimulation(
      spring,
      from,
      to,
      start,
      snapToEnd: true,
      tolerance: Tolerance(distance: 0.001 * extent, velocity: double.infinity),
    );
  }

  /// Rubber band when pulled past the end: the finger pulls out [x], the thing only moves that far, gets heavier the more you pull, and never exceeds [limit].
  static double rubberBand(double x, {double limit = 48}) => (1 - 1 / (x * 0.55 / limit + 1)) * limit;

  /// Page-level step transitions (onboarding steps, splash → home).
  static const page = Duration(milliseconds: 300);

  /// Secondary page push / pop (iOS-style horizontal push).
  static const push = Duration(milliseconds: 300);

  /// Second-level pages in dynamic mode: cards expand into pages with a longer travel.
  static const pushFluid = Duration(milliseconds: 360);

  /// On first appearance, list items stagger (≤ 30ms, only the first [staggerLimit] items).
  static const stagger = Duration(milliseconds: 30);
  static const staggerLimit = 8;

  /// Distance to move up on first appearance (logical pixels).
  static const rise = 8.0;

  /// Press scale: shrink to [pressScale] on press, return to 1 on release (without overshooting), all through [pressSpring].
  static const pressScale = 0.97;

  /// Sheet rise: quick out, long-tail deceleration, like a bit of damping; no bounce.
  static const sheetRise = Cubic(0.2, 0.9, 0.25, 1.0);

  /// Sheet collapse (used as reverseCurve: slow then fast when played in reverse).
  static const sheetFall = Curves.easeOutCubic;

  /// Lively mode: Settings → Performance → Lively effects ([AppMotionScope]); must be off when the system removes animations.
  ///
  /// This tier only adds cheap effects like translation, scale, and press glow; it does not add blur or offscreen layers; when turned off, the UI
  /// Exactly the same as when this level is absent.
  static bool fluid(BuildContext context) =>
      !reduced(context) && (context.dependOnInheritedWidgetOfExactType<AppMotionScope>()?.fluid ?? false);

  /// Progressive edge blur (Settings → Performance → Animation details); it is always off when the system removes animations.
  static bool progressiveBlur(BuildContext context) =>
      !reduced(context) && (context.dependOnInheritedWidgetOfExactType<AppMotionScope>()?.progressiveBlur ?? false);

  /// Sweep highlight for thinking and execution status text (Settings → Performance → Animation details); always off when the system removes animations.
  static bool textShimmer(BuildContext context) =>
      !reduced(context) && (context.dependOnInheritedWidgetOfExactType<AppMotionScope>()?.textShimmer ?? false);

  /// Titles and status transitions enter with scrambled text (Settings → Performance → Motion details, off by default); always no when the system removes animations.
  static bool textScramble(BuildContext context) =>
      !reduced(context) && (context.dependOnInheritedWidgetOfExactType<AppMotionScope>()?.textScramble ?? false);

  /// Spring animation for popping out and expanding the toolbar (Settings → Performance → Animation details); always off when the system removes animations.
  static bool dynamicToolbar(BuildContext context) =>
      !reduced(context) && (context.dependOnInheritedWidgetOfExactType<AppMotionScope>()?.dynamicToolbar ?? false);

  /// In the dynamic tier, lists bounce back when pulled past the end; otherwise use the platform default (null). Don't use it on the chat list and the
  /// Scroll area: bouncing does not send OverscrollNotification, so `OverscrollForwarder` stops working.
  static ScrollPhysics? scrollPhysics(BuildContext context) =>
      fluid(context) ? const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()) : null;

  /// Whether the system requires reduced motion.
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Get duration from system settings: return 0 when reduce motion is requested.
  static Duration of(BuildContext context, Duration duration) => reduced(context) ? Duration.zero : duration;
}

/// Tells the subtree the current motion switch ([AppMotion.fluid] and the 4 fine-grained motion effects). Mounted in `MaterialApp.builder`;
/// If it's not in the tree (tests, standalone previews), it's the standard tier with all fine-grained animations off.
class AppMotionScope extends InheritedWidget {
  const AppMotionScope({
    super.key,
    required this.fluid,
    this.progressiveBlur = false,
    this.textShimmer = false,
    this.textScramble = false,
    this.dynamicToolbar = false,
    required super.child,
  });

  final bool fluid;
  final bool progressiveBlur;
  final bool textShimmer;
  final bool textScramble;
  final bool dynamicToolbar;

  @override
  bool updateShouldNotify(AppMotionScope oldWidget) =>
      fluid != oldWidget.fluid ||
      progressiveBlur != oldWidget.progressiveBlur ||
      textShimmer != oldWidget.textShimmer ||
      textScramble != oldWidget.textScramble ||
      dynamicToolbar != oldWidget.dynamicToolbar;
}

/// Convert the spring into a curve, for interfaces that only understand "curve + duration"  ([AnimatedSwitcher],
/// [AnimationStyle], implicit animations). [duration] is how long the spring takes to visually settle; pass it along to the interface.
///
/// With bounce, values exceed 1: use only for translation and scale, never opacity. To catch finger velocity or
/// For changing targets midway, use [AppMotion.settle], not this.
class SpringCurve extends Curve {
  /// [within]: how close to the endpoint counts as stopped.
  SpringCurve(SpringDescription spring, {double within = 0.002}) : this._(SpringSimulation(spring, 0, 1, 0), within);

  SpringCurve._(this._simulation, double within) : _seconds = _settleSeconds(_simulation, within);

  final SpringSimulation _simulation;
  final double _seconds;

  /// Matching animation duration.
  Duration get duration => Duration(microseconds: (_seconds * Duration.microsecondsPerSecond).round());

  /// The moment it enters [within] and no longer leaves.
  static double _settleSeconds(SpringSimulation simulation, double within) {
    const step = 0.004;
    var last = step;
    for (var t = step; t < 4; t += step) {
      if ((simulation.x(t) - 1).abs() > within) last = t + step;
    }
    return last;
  }

  @override
  double transformInternal(double t) => _simulation.x(t * _seconds);
}
