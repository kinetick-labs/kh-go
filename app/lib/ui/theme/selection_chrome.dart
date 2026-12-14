// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../common/expandable_toolbar.dart';
import '../common/smooth_size.dart';
import 'glass.dart';
import 'motion.dart';
import 'shapes.dart';
import 'surfaces.dart';

/// Side length of the selection handle. Material defaults to 22; enlarged a bit here for easier tapping, while still leaving room for the inset.
const glassSelectionHandleSize = 26.0;

/// Glass-style selection handle.
///
/// Same shape as Material (circle + square in the top-left quadrant, rotated per the selection direction), so the framework
/// The anchor semantics of [TextSelectionControls.getHandleAnchor] used still hold as-is; what is replaced is
/// Drawing: primary color gradient, white inner lining, top reflection, and a soft shadow ring; bounces gently when appearing.
final TextSelectionControls glassSelectionControls = _GlassSelectionControls();

class _GlassSelectionControls extends TextSelectionControls with TextSelectionHandleControls {
  @override
  Size getHandleSize(double textLineHeight) => const Size(glassSelectionHandleSize, glassSelectionHandleSize);

  @override
  Widget buildHandle(BuildContext context, TextSelectionHandleType type, double textLineHeight, [VoidCallback? onTap]) {
    final Widget handle = _GlassHandle(onTap: onTap);
    return switch (type) {
      TextSelectionHandleType.left => Transform.rotate(angle: math.pi / 2, child: handle),
      TextSelectionHandleType.right => handle,
      TextSelectionHandleType.collapsed => Transform.rotate(angle: math.pi / 4, child: handle),
    };
  }

  @override
  Offset getHandleAnchor(TextSelectionHandleType type, double textLineHeight) => switch (type) {
    TextSelectionHandleType.collapsed => const Offset(glassSelectionHandleSize / 2, -4),
    TextSelectionHandleType.left => const Offset(glassSelectionHandleSize, 0),
    TextSelectionHandleType.right => Offset.zero,
  };
}

class _GlassHandle extends StatefulWidget {
  const _GlassHandle({this.onTap});

  final VoidCallback? onTap;

  @override
  State<_GlassHandle> createState() => _GlassHandleState();
}

class _GlassHandleState extends State<_GlassHandle> with SingleTickerProviderStateMixin {
  /// After entering, breathe gently twice, then settle on a steadily lit glow. Breathe only a finite number of times: an infinite loop would
  /// Any pumpAndSettle will never settle.
  late final _breath = AnimationController(vsync: this, duration: _pulseStep, value: 0.3);

  static const _pulseStep = Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    unawaited(_pulse());
  }

  Future<void> _pulse() async {
    try {
      for (var i = 0; i < 2; i++) {
        await _breath.animateTo(1, duration: _pulseStep, curve: Curves.easeOut).orCancel;
        await _breath.animateTo(0.3, duration: _pulseStep, curve: Curves.easeIn).orCancel;
      }
    } on TickerCanceled {
      // The handle disappears first: breathing ends here.
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = TextSelectionTheme.of(context).selectionHandleColor ?? scheme.primary;
    return TweenAnimationBuilder<double>(
      // Same beat as the toolbar fade-in: one size smaller first, then spring into place.
      tween: Tween(begin: 0.72, end: 1),
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
      child: SizedBox.square(
        dimension: glassSelectionHandleSize,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: widget.onTap,
          child: CustomPaint(
            painter: _GlassHandlePainter(color, dark: scheme.brightness == Brightness.dark, breath: _breath),
          ),
        ),
      ),
    );
  }
}

class _GlassHandlePainter extends CustomPainter {
  _GlassHandlePainter(this.color, {required this.dark, required this.breath}) : super(repaint: breath);

  final Color color;
  final bool dark;
  final Animation<double> breath;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width / 2;
    final path = Path()
      ..addOval(Rect.fromCircle(center: Offset(radius, radius), radius: radius))
      ..addRect(Rect.fromLTWH(0, 0, radius, radius));

    // Breathing glow: a soft same-color halo outside the shape, brightening and widening with the animation.
    final glow = breath.value;
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: (dark ? 0.20 : 0.15) * glow)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + 3 * glow),
    );

    // Soft shadow: glass floats above the text, not stuck onto it.
    canvas.drawPath(
      path.shift(const Offset(0, 1.4)),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.34 : 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6),
    );

    // Body: a diagonal gradient from light to dark within the same hue. In light theme it can't be lifted toward white — the handle sits on
    // On white pages and bubbles, brightening washes out the outline (contrast drops to 2.6:1); on dark, it's the opposite—brighten instead.
    final body = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        dark ? Color.lerp(color, Colors.white, 0.38)! : color,
        dark ? color : Color.lerp(color, Colors.black, 0.18)!,
      ],
    );
    canvas.drawPath(path, Paint()..shader = body.createShader(Offset.zero & size));

    // Inner lining: white hairline edge; the glass edge must catch the light.
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: dark ? 0.50 : 0.70),
    );

    // Top highlight: an ellipse only inside the shape; overlapping the edge looks dirty.
    canvas.save();
    canvas.clipPath(path);
    canvas.drawOval(
      Rect.fromCircle(center: Offset(radius * 0.92, radius * 0.74), radius: radius * 0.46),
      Paint()
        ..color = Colors.white.withValues(alpha: dark ? 0.26 : 0.34)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassHandlePainter oldDelegate) => oldDelegate.color != color || oldDelegate.dark != dark;
}

/// The action bar after selecting text: the content is still the framework's [TextSelectionToolbarTextButton],
/// Positioning and overflow are left to [TextSelectionToolbar]; only the outer Material card is replaced.
Widget glassSelectionToolbar(
  BuildContext context,
  TextSelectionToolbarAnchors anchors,
  List<ContextMenuButtonItem> items,
) {
  if (items.isEmpty) return const SizedBox.shrink();
  return TextSelectionToolbar(
    anchorAbove: anchors.primaryAnchor,
    anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
    // The framework's buttons are TextButton and must have a Material ancestor; the glass itself is not Material.
    toolbarBuilder: (context, child) {
      final dynamicMotion = AppMotion.dynamicToolbar(context);
      final glass = GlassSurface(
        tier: GlassTier.chrome,
        borderRadius: AppShape.radiusLg,
        child: Material(
          type: MaterialType.transparency,
          child: SmoothSize(
            duration: dynamicMotion ? AppMotion.standard : Duration.zero,
            curve: AppMotion.glide,
            alignment: Alignment.center,
            child: child,
          ),
        ),
      );
      if (!dynamicMotion) return glass;
      return DynamicToolbar(alignment: Alignment.bottomCenter, animateSize: false, child: glass);
    },
    // Items from the system often have no label (the framework fills it in with MaterialLocalizations),
    // Follow its mapping, or the button will be blank.
    children: [
      for (var i = 0; i < items.length; i++)
        TextSelectionToolbarTextButton(
          padding: TextSelectionToolbarTextButton.getPadding(i, items.length),
          onPressed: items[i].onPressed,
          alignment: AlignmentDirectional.centerStart,
          child: Text(AdaptiveTextSelectionToolbar.getButtonLabel(context, items[i])),
        ),
    ],
  );
}
