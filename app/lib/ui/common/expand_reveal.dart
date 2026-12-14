import 'package:flutter/widgets.dart';

import '../theme/motion.dart';

/// Expand / collapse: **height grows from top to bottom + content fades in**; when collapsing, content fades out first, then height shrinks.
///
/// Difference from `AnimatedSize` + a conditional subtree: the content remains throughout the collapse, height
/// Retract smoothly, rather than letting the content vanish with a "snap" and leave a blank gap before shrinking. Once fully collapsed, the subtree
/// only then remove it from the tree (takes no layout, runs no animations inside).
///
/// Duration goes through [AppMotion.of]: jump straight into place when system animations are off.
class ExpandReveal extends StatefulWidget {
  const ExpandReveal({
    super.key,
    required this.open,
    required this.child,
    this.duration = AppMotion.collapse,
    this.curve = AppMotion.collapseCurve,
    this.clipWhenOpen = true,
  });

  final bool open;
  final Widget child;
  final Duration duration;

  /// Height easing; replace it when it needs to stay in sync with things moving elsewhere (such as the pill on the input bar).
  final Curve curve;

  /// A control with an outer shadow can be unclipped after fully expanding; always clip during expand/collapse.
  final bool clipWhenOpen;

  @override
  State<ExpandReveal> createState() => _ExpandRevealState();
}

class _ExpandRevealState extends State<ExpandReveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: widget.duration, value: widget.open ? 1 : 0)
        ..addStatusListener((status) {
          if (status == AnimationStatus.dismissed && mounted) setState(() {});
        });

  // Collapsing is also fast-then-slow (not the expansion played backward), on the same rhythm as other things moving at the same time.
  late final Animation<double> _size = CurvedAnimation(
    parent: _controller,
    curve: widget.curve,
    reverseCurve: widget.curve.flipped,
  );

  // When expanding, fade in only in the last 70% (make room first); when collapsing, finish fading in the first 70% (hide content first).
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.3, 1, curve: Curves.easeOut),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = AppMotion.of(context, widget.duration);
  }

  @override
  void didUpdateWidget(ExpandReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = AppMotion.of(context, widget.duration);
    if (widget.open != oldWidget.open) {
      if (widget.open) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.open && _controller.isDismissed) {
      return const SizedBox.shrink();
    }
    // SizeTransition uses Align internally to position its child, so horizontal constraints get relaxed; here we
    // Width is pinned to the parent's width; content will not shrink into a centered lump.
    return LayoutBuilder(
      builder: (context, constraints) {
        Widget child = FadeTransition(opacity: _fade, child: widget.child);
        if (constraints.hasBoundedWidth) {
          child = SizedBox(width: constraints.maxWidth, child: child);
        }
        if (widget.clipWhenOpen) {
          return SizeTransition(sizeFactor: _size, alignment: AlignmentDirectional.topStart, child: child);
        }
        // SizeTransition keeps its rectangular clip even at full height. Keep
        // the child mounted and switch only the clip, not the widget tree.
        return AnimatedBuilder(
          animation: _size,
          builder: (context, child) => ClipRect(
            clipBehavior: _size.isCompleted ? Clip.none : Clip.hardEdge,
            child: Align(alignment: AlignmentDirectional.topStart, heightFactor: _size.value, child: child),
          ),
          child: child,
        );
      },
    );
  }
}
