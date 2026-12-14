// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/widgets.dart';

/// Continuous-curvature corner (squircle).
///
/// Ordinary rounded corners have an abrupt curvature change at the seam between the straight line and the arc—zooming in reveals a "corner"; continuous-curvature rounded corners make
/// Smooth curvature transition; this is why iOS rounded corners look softer.
///
/// Use the engine-native `RoundedSuperellipseBorder`:
/// - The curve is the same as iOS continuous rounded corners, not an approximate n=5 superellipse;
/// - Impeller has a dedicated fast path; stroke and antialiasing are handled by the engine;
/// - Supports `lerp`: shape animations in `AnimatedContainer` / `ShapeBorderTween` do not jump;
/// - The stroke is inset correctly according to `strokeAlign`.
typedef SquircleBorder = RoundedSuperellipseBorder;

/// Convenience constructor for common continuous corners.
abstract final class Squircle {
  /// Continuous rounded border with the same radius on all four corners.
  static RoundedSuperellipseBorder border(double radius, {BorderSide side = BorderSide.none}) =>
      RoundedSuperellipseBorder(borderRadius: BorderRadius.all(Radius.circular(radius)), side: side);

  /// Clip the subtree by continuous rounded corners (images, code wells, glass content).
  static Widget clip({required double radius, required Widget child, Clip clipBehavior = Clip.antiAlias}) =>
      ClipRSuperellipse(
        borderRadius: BorderRadius.all(Radius.circular(radius)),
        clipBehavior: clipBehavior,
        child: child,
      );
}
