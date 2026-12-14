// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';

/// "yield at the end" for nested vertical scrolling.
///
/// The tool output well, code blocks, and diffs each have their own vertical scroll area. The inner scrollable wins the
/// gesture arena first; when a finger drags on the inner layer, the outer message list never receives that drag—even if the inner layer
/// Already scrolled to the end. Wrap this layer: after the inner layer reaches the edge, keep dragging; the unconsumed delta
/// (OverscrollNotification) is forwarded directly to the nearest outer Scrollable (chat list).
class OverscrollForwarder extends StatelessWidget {
  const OverscrollForwarder({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // This context is **above** the inner Scrollable, so it finds the outer list.
    final outer = Scrollable.maybeOf(context);
    if (outer == null) return child;
    return NotificationListener<OverscrollNotification>(
      onNotification: (notification) {
        // Only handles the vertical axis: horizontal edge deltas from code blocks must not be used to bounce the message list vertically.
        if (notification.metrics.axis != Axis.vertical) return false;
        final position = outer.position;
        final target = (position.pixels + notification.overscroll).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        if (target != position.pixels) {
          position.jumpTo(target.toDouble());
        }
        return true;
      },
      // A bounce reports no overscroll, so on iOS the drag would stay in here and the list above
      // would never move. Android clamps by default.
      child: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(physics: const ClampingScrollPhysics(parent: RangeMaintainingScrollPhysics())),
              child: child,
            )
          : child,
    );
  }
}
