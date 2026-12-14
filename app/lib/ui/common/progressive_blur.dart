import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/motion.dart';
import '../theme/surfaces.dart';
import 'ui_trace.dart';

/// Edge progressive blur primitive:
/// - **Impeller path (Android / iOS real devices)**: uses a single-pass per-pixel variable blur fragment shader
///   (`shaders/fx/progressive_blur.frag` + `ui.ImageFilter.shader`) samples the background directly,
///   At the clear outer edge, the blur radius converges continuously to `0.0` mathematically, completely eliminating stepped horizontal lines and hard boundaries.
/// - **Skia / test fallback path**: uses 7 levels of `t^2.2` ease-in stepped clipping [BackdropFilter] (outermost
///   initial σ is only about `0.11dp`), and likewise does not wrap [ShaderMask] / outer [Opacity] to avoid offscreen isolation of background sampling.
///
/// Performance and fallback conventions:
/// - Scroll fade-in scales the blur radius directly through [intensity] (0..1), without using an outer `Opacity`;
/// - When [enabled] is false, the effective σ ≤ 0.08, theme blur is off (`!DshSurfaces.of(context).blurEnabled`),
///   when the system is in high contrast, `uiTraceNoBlur`, `AppMotion.reduced(context)`, or `!AppMotion.progressiveBlur(context)`,
///   Creates no blur layer and passes [child] through directly (returns an empty box when there is no [child]).
class ProgressiveBlur extends StatelessWidget {
  const ProgressiveBlur({
    super.key,
    required this.direction,
    required this.height,
    this.maxSigma = 8,
    this.layers = 7,
    this.intensity = 1,
    this.enabled = true,
    this.child,
  });

  /// Blur boost direction:
  /// - [AxisDirection.up]: blurriest near the top edge, gradually clearer downward (for the top bar);
  /// - [AxisDirection.down]: most blurred near the bottom edge and gradually clearer upward (for the bottom bar);
  /// - [AxisDirection.left] / [AxisDirection.right]: gradually increase toward the left/right edge.
  final AxisDirection direction;

  /// Thickness of the progressive blur band (height in the vertical direction, width in the horizontal direction).
  final double height;

  /// Target equivalent blur radius σ after stacking at the outermost edge (logical pixels).
  final double maxSigma;

  /// Number of stepped blur layers for the Skia fallback path (default 7 layers, sharing the `t^2.2` ease-in curve with the shader).
  final int layers;

  /// Blur strength (0..1), smoothly driven by the scroll state, avoiding wrapping in `Opacity` which cuts off background sampling.
  final double intensity;

  /// Callers start/stop it dynamically based on scroll state (e.g. pass false when the list hasn't scrolled under the bar to avoid an extra offscreen layer).
  final bool enabled;

  /// Optional masked content; when provided, the progressive blur is layered over its corresponding edge; otherwise it renders as a standalone edge band.
  final Widget? child;

  static const _shaderAsset = 'shaders/fx/progressive_blur.frag';
  static const _rampExponent = 2.2;
  static final Map<int, ui.ImageFilter> _filterCache = <int, ui.ImageFilter>{};
  static final ValueNotifier<ui.FragmentProgram?> _shaderProgram = ValueNotifier<ui.FragmentProgram?>(null);
  static bool _shaderRequested = false;

  static void _ensureShaderLoaded() {
    if (_shaderRequested || !ui.ImageFilter.isShaderFilterSupported) return;
    _shaderRequested = true;
    unawaited(
      ui.FragmentProgram.fromAsset(_shaderAsset)
          .then<void>((program) => _shaderProgram.value = program, onError: (Object _) {}),
    );
  }

  static ui.ImageFilter _filterFor(double sigma) {
    final key = (sigma * 100).round();
    final cached = _filterCache[key];
    if (cached != null) return cached;
    if (_filterCache.length >= 64) _filterCache.clear();
    return _filterCache[key] = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: ui.TileMode.clamp);
  }

  /// Computes the incremental blur σ for layer [index] in the Skia fallback path (from the widest, lightest 0 to the narrowest, deepest [count]-1),
  /// makes the equivalent radius after layer-by-layer stacking, `sqrt(Σ σ_k²)`, ease smoothly from near zero to [maxSigma] according to `t^2.2`.
  @visibleForTesting
  static double layerSigma(int index, int count, double maxSigma) {
    final prevTarget = index == 0 ? 0.0 : maxSigma * math.pow(index / count, _rampExponent).toDouble();
    final nextTarget = maxSigma * math.pow((index + 1) / count, _rampExponent).toDouble();
    return math.sqrt(math.max(0.0, nextTarget * nextTarget - prevTarget * prevTarget));
  }

  /// Computes the length ratio of layer [index] within the entire blur band (decreasing from 1.0 to 1/[count]).
  @visibleForTesting
  static double layerFraction(int index, int count) => 1.0 - (index / count);

  @override
  Widget build(BuildContext context) {
    final blurEnabled = Theme.of(context).extension<DshSurfaces>()?.blurEnabled ?? true;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final clampedIntensity = intensity.clamp(0.0, 1.0);
    final effectiveSigma = maxSigma * clampedIntensity;
    final active =
        enabled &&
        height > 0 &&
        effectiveSigma > 0.08 &&
        layers > 0 &&
        blurEnabled &&
        !highContrast &&
        !uiTraceNoBlur &&
        !AppMotion.reduced(context) &&
        AppMotion.progressiveBlur(context);
    final inner = child;
    if (!active) {
      if (inner == null) return const SizedBox.shrink();
      return Stack(fit: StackFit.passthrough, children: [inner]);
    }

    final Widget strip;
    if (ui.ImageFilter.isShaderFilterSupported) {
      _ensureShaderLoaded();
      final dpr = MediaQuery.devicePixelRatioOf(context);
      strip = ValueListenableBuilder<ui.FragmentProgram?>(
        valueListenable: _shaderProgram,
        builder: (context, program, _) {
          if (program == null) return _buildSteppedStrip(effectiveSigma);
          return _ShaderProgressiveStrip(
            program: program,
            direction: direction,
            maxRadiusPx: effectiveSigma * 2.0 * dpr,
            dpr: dpr,
          );
        },
      );
    } else {
      strip = _buildSteppedStrip(effectiveSigma);
    }

    if (inner == null) {
      final vertical = direction == AxisDirection.up || direction == AxisDirection.down;
      return IgnorePointer(
        child: SizedBox(
          width: vertical ? double.infinity : height,
          height: vertical ? height : double.infinity,
          child: strip,
        ),
      );
    }

    return Stack(
      fit: StackFit.passthrough,
      children: [
        inner,
        _positionLayer(
          extent: height,
          child: IgnorePointer(child: strip),
        ),
      ],
    );
  }

  Widget _buildSteppedStrip(double effectiveSigma) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < layers; i++)
          _positionLayer(
            extent: height * layerFraction(i, layers),
            child: ClipRect(
              child: BackdropFilter(
                filter: _filterFor(layerSigma(i, layers, effectiveSigma)),
                child: const SizedBox.expand(),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _positionLayer({required double extent, required Widget child}) => switch (direction) {
    AxisDirection.up => Positioned(top: 0, left: 0, right: 0, height: extent, child: child),
    AxisDirection.down => Positioned(bottom: 0, left: 0, right: 0, height: extent, child: child),
    AxisDirection.left => Positioned(left: 0, top: 0, bottom: 0, width: extent, child: child),
    AxisDirection.right => Positioned(right: 0, top: 0, bottom: 0, width: extent, child: child),
  };
}

/// Impeller single-pass per-pixel progressive blur render layer: updates with real-time global physical coordinates during the `paint` phase
/// shader start and end boundaries, ensuring that when the keyboard appears, the input bar grows, and during scroll transitions, the outer edge always eases in strictly from `radius = 0`.
class _ShaderProgressiveStrip extends SingleChildRenderObjectWidget {
  const _ShaderProgressiveStrip({
    required this.program,
    required this.direction,
    required this.maxRadiusPx,
    required this.dpr,
  }) : super(child: const SizedBox.expand());

  final ui.FragmentProgram program;
  final AxisDirection direction;
  final double maxRadiusPx;
  final double dpr;

  @override
  _RenderShaderProgressiveStrip createRenderObject(BuildContext context) =>
      _RenderShaderProgressiveStrip(program, direction, maxRadiusPx, dpr);

  @override
  void updateRenderObject(BuildContext context, _RenderShaderProgressiveStrip renderObject) {
    renderObject
      ..program = program
      ..direction = direction
      ..maxRadiusPx = maxRadiusPx
      ..dpr = dpr;
  }
}

class _RenderShaderProgressiveStrip extends RenderProxyBox {
  _RenderShaderProgressiveStrip(this._program, this._direction, this._maxRadiusPx, this._dpr);

  ui.FragmentProgram _program;
  set program(ui.FragmentProgram value) {
    if (identical(_program, value)) return;
    _program = value;
    _invalidateFilter();
    markNeedsPaint();
  }

  AxisDirection _direction;
  set direction(AxisDirection value) {
    if (_direction == value) return;
    _direction = value;
    markNeedsPaint();
  }

  double _maxRadiusPx;
  set maxRadiusPx(double value) {
    if ((_maxRadiusPx - value).abs() < 0.05) return;
    _maxRadiusPx = value;
    markNeedsPaint();
  }

  double _dpr;
  set dpr(double value) {
    if (_dpr == value) return;
    _dpr = value;
    markNeedsPaint();
  }

  final LayerHandle<ClipRectLayer> _clipHandle = LayerHandle<ClipRectLayer>();
  final LayerHandle<BackdropFilterLayer> _filterHandle = LayerHandle<BackdropFilterLayer>();

  ui.FragmentShader? _shader;
  ui.ImageFilter? _cachedFilter;
  double? _lastStart;
  double? _lastEnd;
  double? _lastAxis;
  double? _lastRadius;

  void _invalidateFilter() {
    _shader?.dispose();
    _shader = null;
    _cachedFilter = null;
    _lastStart = null;
    _lastEnd = null;
    _lastAxis = null;
    _lastRadius = null;
  }

  ui.ImageFilter _resolveFilter(double startPx, double endPx, double axis, double radiusPx) {
    final existing = _cachedFilter;
    if (existing != null &&
        _lastStart != null &&
        (startPx - _lastStart!).abs() < 0.25 &&
        (endPx - _lastEnd!).abs() < 0.25 &&
        axis == _lastAxis &&
        (radiusPx - _lastRadius!).abs() < 0.08) {
      return existing;
    }
    final shader = (_shader ??= _program.fragmentShader())
      ..setFloat(2, startPx)
      ..setFloat(3, endPx)
      ..setFloat(4, axis)
      ..setFloat(5, radiusPx);
    _lastStart = startPx;
    _lastEnd = endPx;
    _lastAxis = axis;
    _lastRadius = radiusPx;
    return _cachedFilter = ui.ImageFilter.shader(shader);
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty || _maxRadiusPx <= 0.12) {
      _clipHandle.layer = null;
      _filterHandle.layer = null;
      return;
    }
    final topLeft = localToGlobal(Offset.zero) * _dpr;
    final bottomRight = localToGlobal(size.bottomRight(Offset.zero)) * _dpr;
    final (double startPx, double endPx, double axis) = switch (_direction) {
      AxisDirection.up => (bottomRight.dy, topLeft.dy, 0.0),
      AxisDirection.down => (topLeft.dy, bottomRight.dy, 0.0),
      AxisDirection.left => (bottomRight.dx, topLeft.dx, 1.0),
      AxisDirection.right => (topLeft.dx, bottomRight.dx, 1.0),
    };
    if ((endPx - startPx).abs() < 0.5) {
      _clipHandle.layer = null;
      _filterHandle.layer = null;
      return;
    }
    final filter = _resolveFilter(startPx, endPx, axis, _maxRadiusPx);
    _clipHandle.layer = context.pushClipRect(needsCompositing, offset, Offset.zero & size, (context, offset) {
      final layer = _filterHandle.layer ??= BackdropFilterLayer();
      layer.filter = filter;
      context.pushLayer(layer, super.paint, offset);
    }, oldLayer: _clipHandle.layer);
  }

  @override
  void dispose() {
    _clipHandle.layer = null;
    _filterHandle.layer = null;
    _invalidateFilter();
    super.dispose();
  }
}
