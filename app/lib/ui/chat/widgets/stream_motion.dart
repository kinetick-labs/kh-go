import 'package:flutter/widgets.dart';

import '../../theme/motion.dart';

/// First appearance: fade in + move up 8, height grows from 0 to full, plays once; [index] each item is delayed
/// 30ms (up to 8 items). When [enabled] is false, it goes straight to the final state.
///
/// height grows too: when following the bottom, the content above moves up smoothly instead of a new row appearing
/// The whole column "jumps" up a notch (especially noticeable for cards and full replies).
///
/// [rise]: a just-sent bubble. In the dynamic tier it springs up from the input field direction, while height keeps the original rhythm.
class StreamFadeIn extends StatefulWidget {
  const StreamFadeIn({super.key, required this.child, this.enabled = true, this.index = 0, this.rise = false});

  final Widget child;
  final bool enabled;
  final int index;
  final bool rise;

  @override
  State<StreamFadeIn> createState() => _StreamFadeInState();
}

class _StreamFadeInState extends State<StreamFadeIn> with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _t;

  /// the rise progress, which can exceed 1; when not rising it's null, and this layer isn't added to the tree at all.
  Animation<double>? _lift;

  /// Distance the bubble rises, roughly from the input box to the bottom of the list.
  static const _riseBy = 36.0;
  static const _riseScale = 0.94;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null || !widget.enabled || AppMotion.reduced(context)) {
      return;
    }
    final delay = Duration(milliseconds: 30 * widget.index.clamp(0, 7));
    final rise = widget.rise && AppMotion.fluid(context);
    final total = delay + (rise ? AppMotion.riseCurve.duration : AppMotion.standard);
    final controller = AnimationController(vsync: this, duration: total);
    _controller = controller;
    final start = delay.inMicroseconds / total.inMicroseconds;
    if (rise) {
      _lift = CurvedAnimation(
        parent: controller,
        curve: Interval(start, 1, curve: AppMotion.riseCurve),
      );
    }
    _t = CurvedAnimation(
      parent: controller,
      curve: Interval(
        start,
        // Height and opacity still take as long as before; only the rise spring runs its full course.
        rise ? (delay + AppMotion.standard).inMicroseconds / total.inMicroseconds : 1,
        // Same curve as the capsule rising/falling on the input bar: when a new line grows taller and the capsule retracts at the same time
        // Content moves in only one direction; it won't first push up and then fall back.
        curve: AppMotion.std,
      ),
    );
    controller.forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    if (t == null) return widget.child;
    return AnimatedBuilder(
      animation: t,
      child: widget.child,
      builder: (context, child) {
        // Same wrappers before and after the end: swapping them for the bare
        // child would rebuild the row and lose its state (an open tool row,
        // a bubble easing out of "Sending"). At rest they paint nothing extra.
        final v = t.value.clamp(0.0, 1.0);
        final lift = _lift?.value;
        return ClipRect(
          // The rising bubble reveals from the bottom and must not be clipped by its own growing row.
          clipBehavior: v < 1 && lift == null ? Clip.hardEdge : Clip.none,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: v,
            // Align loosens the row's full width; give it back, or a narrow
            // row (the user bubble) drifts to the middle.
            child: SizedBox(
              width: double.infinity,
              child: Opacity(
                opacity: v,
                child: lift == null
                    ? Transform.translate(offset: Offset(0, 8 * (1 - v)), child: child)
                    : Transform.translate(
                        offset: Offset(0, _riseBy * (1 - lift)),
                        child: Transform.scale(
                          scale: _riseScale + (1 - _riseScale) * lift,
                          alignment: AlignmentDirectional.bottomEnd,
                          child: child,
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}
