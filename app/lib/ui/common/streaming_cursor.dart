// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/material.dart';

import '../../performance/refresh_rate.dart';
import '../theme/motion.dart';

/// The breathing vertical-bar cursor at the end of streaming output.
///
/// Embedded as a `WidgetSpan` (`PlaceholderAlignment.middle`) at the end of the body: it follows line wraps,
/// Doesn't break the selectability of `SelectableText`; fixed width doesn't jitter with font metrics;
/// Opacity 1.0 ↔ 0.25, period 1s, softer than a hard blink, and doesn't fight the token refresh rhythm.
class StreamingCursor extends StatefulWidget {
  const StreamingCursor({super.key, this.color, this.width = 2.5, this.height = 18});

  /// Defaults to `colorScheme.primary`.
  final Color? color;
  final double width;

  /// Suggested to take ~72% of the body line height.
  final double height;

  @override
  State<StreamingCursor> createState() => _StreamingCursorState();
}

class _StreamingCursorState extends State<StreamingCursor> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  late final Animation<double> _opacity = _controller.drive(
    Tween(begin: 1.0, end: 0.25).chain(CurveTween(curve: AppMotion.std)),
  );
  final _passive = PassiveMotionHandle();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _controller
        ..stop()
        ..value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
    _passive.setActive(_controller.isAnimating && TickerMode.valuesOf(context).enabled);
  }

  @override
  void dispose() {
    _passive.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return FadeTransition(
      opacity: _opacity,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.all(Radius.circular(1.5))),
      ),
    );
  }
}
