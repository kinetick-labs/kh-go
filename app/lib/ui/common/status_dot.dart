// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/material.dart';

import '../../performance/refresh_rate.dart';
import '../theme/motion.dart';
import '../theme/semantic_colors.dart';

/// Status semantics. The business layer maps its own enums (engine status, remote connection status) to here.
enum StatusTone {
  /// Running / connected.
  ok,

  /// Starting / connecting / installing (breathes).
  busy,

  /// Degraded; needs attention.
  warn,

  /// Failed / Crashed.
  error,

  /// Stopped / not connected.
  idle,
}

/// Status dot. Breathes slowly when [StatusTone.busy] (opacity 1 ↔ 0.35).
///
/// Color is **not the only signal**: always pair it with text ("Running"/"Stopped"),
/// Color-blind users and screen readers both rely on text.
class StatusDot extends StatefulWidget {
  const StatusDot({super.key, required this.tone, this.size = 8, this.animateColor = false});

  final StatusTone tone;
  final double size;

  /// Smoothly glides the dot colour on tone changes (used by [AnimatedStatusDot]).
  final bool animateColor;

  static Color colorFor(BuildContext context, StatusTone tone) {
    final colors = DshColors.of(context);
    return switch (tone) {
      StatusTone.ok => colors.success,
      StatusTone.busy => Theme.of(context).colorScheme.primary,
      StatusTone.warn => colors.warning,
      StatusTone.error => colors.danger,
      StatusTone.idle => Theme.of(context).colorScheme.outline,
    };
  }

  @override
  State<StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<StatusDot> with SingleTickerProviderStateMixin {
  AnimationController? _pulse;
  Animation<double>? _opacity;
  final _passive = PassiveMotionHandle();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(StatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final tickersEnabled = TickerMode.valuesOf(context).enabled;
    if (widget.tone == StatusTone.busy && !AppMotion.reduced(context)) {
      final pulse = _pulse ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1200),
      );
      _opacity ??= pulse.drive(Tween(begin: 1.0, end: 0.35).chain(CurveTween(curve: AppMotion.std)));
      if (!pulse.isAnimating) pulse.repeat(reverse: true);
      _passive.setActive(tickersEnabled);
    } else {
      if (_pulse case final pulse?) {
        pulse
          ..stop()
          ..value = 0;
      }
      _passive.setActive(false);
    }
  }

  @override
  void dispose() {
    _passive.dispose();
    _pulse?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = StatusDot.colorFor(context, widget.tone);
    Widget dotFor(Color? c) {
      final circle = DecoratedBox(
        decoration: ShapeDecoration(color: c, shape: const CircleBorder()),
        child: SizedBox.square(dimension: widget.size),
      );
      final opacity = _opacity;
      return opacity == null ? circle : FadeTransition(opacity: opacity, child: circle);
    }

    if (!widget.animateColor) return dotFor(color);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: color),
      duration: AppMotion.of(context, AppMotion.standard),
      curve: AppMotion.std,
      builder: (context, c, _) => dotFor(c),
    );
  }
}
