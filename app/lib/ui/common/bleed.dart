import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Makes a row's **tap highlight** extend [horizontal] beyond its content, while the content itself still hugs its column's
/// Left and right edges.
///
/// Tool rows, thinking rows, and action icons in chat must align with the left edge of the body text; but their ripples need
/// A little padding keeps it from feeling cramped. Translating the whole row (`Transform.translate`) pulls the right end in with it,
/// So conversely: child widgets lay out by "column width + 2×[horizontal]",
/// Drawn at `-horizontal`; it reports only the column width — both left and right ends of the content align with the body text,
/// The highlight overflows by [horizontal] on each side; the overflow remains tappable.
///
/// Inside the child widget this is usually `InkWell` + `Padding(horizontal: horizontal)`.
class Bleed extends SingleChildRenderObjectWidget {
  const Bleed({super.key, this.horizontal = 6, super.child});

  final double horizontal;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBleed(horizontal);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderBleed).bleed = horizontal;
  }
}

class _RenderBleed extends RenderShiftedBox {
  _RenderBleed(this._bleed) : super(null);

  double _bleed;
  set bleed(double value) {
    if (value == _bleed) return;
    _bleed = value;
    markNeedsLayout();
  }

  BoxConstraints _inner(BoxConstraints c) => BoxConstraints(
    minWidth: c.minWidth + 2 * _bleed,
    maxWidth: c.maxWidth.isFinite ? c.maxWidth + 2 * _bleed : c.maxWidth,
    minHeight: c.minHeight,
    maxHeight: c.maxHeight,
  );

  Size _outer(BoxConstraints c, Size child) => c.constrain(Size(math.max(0, child.width - 2 * _bleed), child.height));

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(0, (child?.getMinIntrinsicWidth(height) ?? 0) - 2 * _bleed);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(0, (child?.getMaxIntrinsicWidth(height) ?? 0) - 2 * _bleed);

  @override
  double computeMinIntrinsicHeight(double width) => child?.getMinIntrinsicHeight(width + 2 * _bleed) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) => child?.getMaxIntrinsicHeight(width + 2 * _bleed) ?? 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return _outer(constraints, child.getDryLayout(_inner(constraints)));
  }

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) =>
      child?.getDryBaseline(_inner(constraints), baseline);

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_inner(constraints), parentUsesSize: true);
    size = _outer(constraints, child.size);
    (child.parentData! as BoxParentData).offset = Offset(-_bleed, 0);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final inside =
        position.dy >= 0 && position.dy < size.height && position.dx >= -_bleed && position.dx < size.width + _bleed;
    if (!inside) return false;
    if (hitTestChildren(result, position: position) || hitTestSelf(position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}
