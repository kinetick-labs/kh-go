import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'motion.dart';

/// When switching between light and dark, reveal the new color scheme from the finger (Dynamic tier).
///
/// On the switch only, take one full-screen screenshot (GPU texture, not read back to memory), then each frame just draw this image plus a
/// Circular clip, released when done; normally it only adds one [RepaintBoundary].
class ThemeRevealHost extends StatefulWidget {
  const ThemeRevealHost({super.key, required this.child});

  final Widget child;

  /// During the reveal: `MaterialApp` no longer cross-fades the palette; the new palette below switches in one step.
  static bool get active => _ThemeRevealHostState._active;

  static bool presentIn(BuildContext context) =>
      context.findAncestorStateOfType<_ThemeRevealHostState>() != null;

  /// Run [change] (the theme-changing operation; wait for it to finish); with the dynamic setting and when light/dark actually changes, include the reveal animation.
  static Future<void> run(BuildContext context, Future<void> Function() change) async {
    final host = context.findAncestorStateOfType<_ThemeRevealHostState>();
    if (host == null || !AppMotion.fluid(context)) {
      await change();
      return;
    }
    await host._reveal(change);
  }

  @override
  State<ThemeRevealHost> createState() => _ThemeRevealHostState();
}

class _ThemeRevealHostState extends State<ThemeRevealHost> with SingleTickerProviderStateMixin {
  static bool _active = false;
  static const _duration = Duration(milliseconds: 560);
  static const _curve = Cubic(0.4, 0, 0.2, 1);

  /// After a change, wait at most this many frames for the new color scheme to appear: settings pass through Riverpod to `MaterialApp` a frame later,
  /// More than one frame. Count by frames, not time: wait longer exactly when rebuilding is slow.
  static const _maxWaitFrames = 8;

  final _boundary = GlobalKey();
  late final AnimationController _progress = AnimationController(vsync: this, duration: _duration);
  late final Animation<double> _hole = CurvedAnimation(parent: _progress, curve: _curve);

  ui.Image? _image;
  double _pixelRatio = 1;
  Offset? _lastDown;

  /// The latest toggle. On rapid taps, an older toggle that sees it is no longer latest stops completing.
  int _run = 0;

  @override
  void dispose() {
    _active = false;
    _image?.dispose();
    _progress.dispose();
    super.dispose();
  }

  Future<void> _reveal(Future<void> Function() change) async {
    final run = ++_run;
    final before = Theme.of(context).brightness;
    // Wait for the current frame to finish drawing: the screenshot must capture the frame after the press, and the render object must not still be dirty.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final ui.Image image;
    try {
      // The boundary wraps the mask: switching again while the previous reveal is halfway shows exactly what's on screen, with no jump.
      image = (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImageSync(pixelRatio: ratio);
    } catch (_) {
      // Not capturing a screenshot just means there is no animation.
      await change();
      return;
    }
    final replaced = _image;
    _active = true;
    _pixelRatio = ratio;
    // Reset to zero first: if it stays at the previous 1, the overlay is fully transparent, and the new palette flashes before the animation starts.
    _progress.value = 0;
    setState(() => _image = image);
    WidgetsBinding.instance.addPostFrameCallback((_) => replaced?.dispose());
    try {
      await change();
    } catch (_) {
      // Nothing to reveal, and the screenshot must not stay over the app.
      if (mounted && run == _run) {
        _active = false;
        setState(() => _image = null);
        WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
      }
      rethrow;
    }
    // Before the new color scheme is drawn, the old covered frame is identical to what's on screen.
    var frames = 0;
    while (mounted && run == _run && Theme.of(context).brightness == before && frames++ < _maxWaitFrames) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted || run != _run) return;
    // Same light/dark (light → follow system with system light): nothing to reveal.
    if (Theme.of(context).brightness != before) {
      // Wait for the new color scheme frame to finish before proceeding; no matter how slow the rebuild, don't swallow the start of the animation.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || run != _run) return;
      try {
        await _progress.forward(from: 0).orCancel;
      } on TickerCanceled {
        // Switched again, or the page is gone: both are determined below.
      }
    }
    if (!mounted || run != _run) return;
    _active = false;
    setState(() => _image = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) => _lastDown = event.position,
      child: RepaintBoundary(
        key: _boundary,
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (image != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _RevealPainter(image: image, pixelRatio: _pixelRatio, center: _lastDown, progress: _hole),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Draw the old frame, carving out an increasingly large circle.
class _RevealPainter extends CustomPainter {
  _RevealPainter({required this.image, required this.pixelRatio, required this.center, required this.progress})
    : super(repaint: progress);

  final ui.Image image;
  final double pixelRatio;
  final Offset? center;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final origin = center ?? rect.center;
    final reach = [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ].map((corner) => (corner - origin).distance).reduce(math.max);
    final hole = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect)
      ..addOval(Rect.fromCircle(center: origin, radius: reach * progress.value));
    canvas
      ..save()
      ..clipPath(hole)
      ..scale(1 / pixelRatio)
      ..drawImage(image, Offset.zero, Paint())
      ..restore();
  }

  @override
  bool shouldRepaint(_RevealPainter old) => old.image != image || old.center != center;
}
