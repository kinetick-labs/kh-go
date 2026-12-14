// Portions derived from Libraries.dev Image (https://github.com/Jakubantalik/Libraries.dev), MIT, Copyright (c) 2026 Jakub Antalik. See THIRD_PARTY_NOTICES.md.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../theme/motion.dart';
import 'cycle.dart';
import 'field.dart';
import 'presets.dart';
import 'renderer.dart';
import 'reveal.dart';

export 'cycle.dart' show ImageGenerationPhase;
export 'presets.dart' show ImageGenerationPreset;

/// Image-generation placeholder: while the image is still generating, the box holds a slowly churning pixel mosaic; when the image arrives, the mosaic
/// Dissolves cell by cell into this image and stops; when generating again, the image shatters back into churning pixels, and the new image dissolves out of that churn.
///
/// Ported from Libraries.dev's Image (npm `img-fx`): the mosaic is the original library's WebGL shader's
/// Flutter fragment shader version (two passes: a per-cell grid field once per cell, then per-pixel compositing), dissolve, freeze,
/// fade-out, then regenerate churn copy the state machine and timings from the original library `reveal.ts` (dissolve 3 s, fade-out 300 ms,
/// churning pixelation 0.8 seconds, new image handoff about 2 seconds); frame rate capped at 10fps like the original library.
///
/// Size follows the parent (requires bounded constraints; usually the outside is a box with the final image aspect ratio). Default colors follow the theme:
/// Primary hue, low saturation, lightness follows the theme; `themed: false` uses the original library's preset grayscale.
///
/// When the system requests reduced motion, draw a single static mosaic frame; show the image directly when it arrives, with no dissolve.
class ImageGeneration extends StatefulWidget {
  const ImageGeneration({
    super.key,
    this.image,
    this.generating = false,
    this.preset = ImageGenerationPreset.pixelsOrganic,
    this.themed = true,
    this.colors,
    this.cardBg,
    this.brightness,
    this.strength = 1,
    this.speed = 1,
    this.pixelScale = 1,
    this.paused = false,
    this.frameRate = 10,
    this.tintFromImage = true,
    this.borderRadius,
    this.onPhase,
    this.onImageError,
    this.child,
  });

  /// The generated image. When null, it is a churning mosaic; when there is an image (and [generating] is false), the mosaic dissolves into
  /// it and stop; when switching to another image, the old image breaks into pixels and dissolves into the new one.
  final ImageProvider? image;

  /// Generating. If the image is already shown, opening it makes the image shatter back into pixels churning continuously (the original library's Regenerate), until it
  /// turns back to false, [image] dissolves out of the churn again; clearing [image] during this still churns. When there is no image
  /// Does not affect anything.
  final bool generating;

  /// Which effect to run.
  final ImageGenerationPreset preset;

  /// Follow the theme colors (default). false uses the original library preset's own colors.
  final bool themed;

  /// Override the palette cell by cell (up to 7 cells); cells that are null keep the preset or theme color.
  final List<Color?>? colors;

  /// Card base color: drawn at the very bottom, and also the color the shader uses for contrast (cells too close to it fade out).
  /// When following the theme by default, use `colorScheme.surfaceContainerHigh`; when using a preset palette, use the preset's base color.
  final Color? cardBg;

  /// light/dark, defaulting to `Theme.of(context).brightness`.
  final Brightness? brightness;

  /// 0..2. 0..1 only changes the mosaic opacity; above 1 strengthens coloring and highlights.
  final double strength;

  /// Animation speed multiplier; 1 is the preset's own pace.
  final double speed;

  /// Pixel grid size multiplier: 2 doubles the cell size, 0.5 halves it.
  final double pixelScale;

  /// Freeze the animation at the current frame; dissolve and similar actions stop too and continue after unfreezing.
  final bool paused;

  /// Frame-rate cap (1..60). The original library uses 10: the mosaic drifts slowly; 10 fps is enough to look good and saves power.
  final double frameRate;

  /// When regenerated, the surging colors are taken from the image that is breaking apart (original library `tintFromImage`).
  final bool tintFromImage;

  /// Corner radius, clipped with RSuperellipse. When null, do not clip; leave it to the outside.
  final BorderRadius? borderRadius;

  /// Phase changes (dissolve starts, image fully shown, fade-out starts, back to mosaic).
  final ValueChanged<ImageGenerationPhase>? onPhase;

  /// [image] failed to decode; when not provided, report the error the Flutter way. After failure, stay on the mosaic.
  final ImageErrorListener? onImageError;

  /// Content drawn above the effect (such as progress text), filling the whole block.
  final Widget? child;

  /// Fixes the random start, cell orders and churn pick (previews, tests).
  @visibleForTesting
  static int? debugSeed;

  @override
  State<ImageGeneration> createState() => _ImageGenerationState();
}

class _ImageGenerationState extends State<ImageGeneration> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _renderer = FxRenderer();

  /// Engine frame serial; the painter repaints on it.
  final _frame = ValueNotifier<int>(0);
  late final math.Random _random = math.Random(ImageGeneration.debugSeed);
  late final FxReveal _reveal = FxReveal(now: () => _clockMs, random: _random);
  late final FxCycle _cycle = FxCycle(reveal: _reveal, load: _load, onPhase: _onCyclePhase, onError: _onLoadError);

  /// The instance clock (`accumulatedTime`), seconds; random start so cards
  /// don't move in lockstep.
  late double _time = _random.nextDouble() * 1000;

  /// Engine clock, ms: advances only while the ticker runs.
  double _clockMs = 0;
  double _tickerBase = 0;
  double _lastFrameMs = 0;
  double _lastTickMs = 0;
  Size _size = Size.zero;
  bool _reduced = false;

  late Brightness _brightness;
  late FxPresetMode _mode;
  late FxLook _look;
  late FxField _field;
  double? _fieldStrength;

  /// The regenerate churn's image-born palette and its pixel preset (when the
  /// authored one is the sweep); cleared once the next image is visible.
  FxLook? _tint;
  ImageGenerationPreset? _churnPreset;

  /// Reduced motion: the picture shown without a reveal.
  RevealImage? _still;
  ImageProvider? _stillSrc;

  @override
  void initState() {
    super.initState();
    // Made here, not lazily: under reduced motion it may first be touched in dispose().
    _ticker = createTicker(_onTick);
    FxPrograms.load().then((_) {
      if (mounted) _frame.value++;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = AppMotion.reduced(context);
    if (reduced != _reduced) {
      _reduced = reduced;
      if (reduced) {
        _cycle.stop();
        _tint = null;
        _churnPreset = null;
      } else {
        _stillSrc = null;
        _still?.dispose();
        _still = null;
      }
    }
    _sync();
  }

  @override
  void didUpdateWidget(ImageGeneration oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _cycle.dispose();
    _reveal.dispose();
    _renderer.dispose();
    _still?.dispose();
    _frame.dispose();
    super.dispose();
  }

  /// Map [ImageGeneration.image] / [ImageGeneration.generating] onto the
  /// cycle: reveal and hold, regenerate, or hide.
  void _sync() {
    if (_reduced) {
      _syncStill();
      return;
    }
    final img = widget.image;
    final phase = _reveal.phase;
    final shown = phase == RevealPhase.reveal || phase == RevealPhase.hold;
    if (img != null && !widget.generating) {
      if (_cycle.currentSrc != img) {
        // A different picture over a shown one churns first; the idle that
        // follows reveals it over the churn.
        if (shown) {
          _regenerate();
        } else if (phase != RevealPhase.hide) {
          _cycle.triggerOnce(img);
        }
      }
    } else if (widget.generating && shown) {
      _regenerate();
    } else if (img == null && !widget.generating && (shown || phase == RevealPhase.boil)) {
      _cycle.triggerHide();
    } else {
      // Nothing may be revealed now: forget a decode still running, or a
      // picture already handed to the churn.
      _cycle.cancel();
    }
    _updateTicker();
  }

  /// `triggerRegenerate`: churn on a pixel preset, recoloured from the image.
  void _regenerate() {
    final authored = widget.preset;
    final churn = authored.isPixelChurn
        ? null
        : (_random.nextBool() ? ImageGenerationPreset.pixelsMechanic : ImageGenerationPreset.pixelsOrganic);
    final pixels = widget.tintFromImage ? _reveal.image?.tintPixels : null;
    final tint = pixels == null ? null : sampleTint(pixels, (churn ?? authored).mode(_brightness).colors);
    setState(() {
      if (tint != null) _tint = tint;
      if (churn != null) _churnPreset = churn;
    });
    _cycle.triggerBoil();
  }

  void _onCyclePhase(ImageGenerationPhase phase, ImageProvider? src) {
    if (phase == ImageGenerationPhase.visible && (_tint != null || _churnPreset != null)) {
      setState(() {
        _tint = null;
        _churnPreset = null;
      });
    }
    final onPhase = widget.onPhase;
    if (onPhase != null) {
      // Phases can change while this widget updates; tell the parent after the frame.
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onPhase?.call(phase);
        });
      } else {
        onPhase(phase);
      }
    }
    if (phase == ImageGenerationPhase.idle) {
      _sync();
    } else {
      _updateTicker();
    }
  }

  void _onLoadError(Object error, StackTrace? stack) {
    if (!mounted) return;
    final onError = widget.onImageError;
    if (onError != null) {
      onError(error, stack);
    } else {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'image generation',
          context: ErrorDescription('decoding the generated image'),
        ),
      );
    }
  }

  /// `loadImage`: the first frame of [src], decoded.
  Future<RevealImage> _load(ImageProvider src) {
    final completer = Completer<RevealImage>();
    final stream = src.resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        completer.complete(RevealImage(info.image));
      },
      onError: (error, stack) {
        stream.removeListener(listener);
        completer.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  void _syncStill() {
    final src = widget.image != null && !widget.generating ? widget.image : null;
    if (src == _stillSrc) return;
    _stillSrc = src;
    _still?.dispose();
    _still = null;
    if (src == null) return;
    _load(src).then((img) {
      if (!mounted || _stillSrc != src) {
        img.dispose();
        return;
      }
      // The same picture may have been asked for twice; keep the newer decode.
      setState(() {
        _still?.dispose();
        _still = img;
      });
    }, onError: _onLoadError);
  }

  void _updateTicker() {
    final want = !_reduced && !widget.paused && _reveal.phase != RevealPhase.hold;
    if (want == _ticker.isActive) return;
    if (want) {
      _tickerBase = _clockMs;
      _lastTickMs = _clockMs;
      // Draw the first frame at once rather than an interval later.
      _lastFrameMs = _clockMs - 1000;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  /// renderer.ts `tick`: frames capped at [ImageGeneration.frameRate].
  void _onTick(Duration elapsed) {
    final now = _tickerBase + elapsed.inMicroseconds / 1000;
    _clockMs = now;
    final interval = 1000 / widget.frameRate.clamp(1, 60);
    final since = now - _lastFrameMs;
    if (since < interval) return;
    _lastFrameMs = now - since % interval;
    _time += (now - _lastTickMs) / 1000 * widget.speed;
    _lastTickMs = now;
    if (_size.isEmpty) return;
    final before = _reveal.phase;
    _reveal.frame(
      FxFrame(mode: _mode, look: _look, size: _size, pixelScale: widget.pixelScale, time: _time, sample: _sample),
      now,
    );
    _frame.value++;
    // Read the shown image back once, ready for a regenerate's tint.
    if (widget.tintFromImage) _reveal.image?.prepareTint(_size);
    // A hide the cycle doesn't track (out of a churn) ended: catch up.
    if (before == RevealPhase.hide && _reveal.phase == RevealPhase.idle) _sync();
    _updateTicker();
  }

  Uint8List? _sample(bool fresh) => _renderer.sample(fresh, _field, _mode, _look, _size, _time, widget.pixelScale);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    _brightness = widget.brightness ?? theme.brightness;
    final mode = (_churnPreset ?? widget.preset).mode(_brightness);
    final look =
        _tint ??
        (widget.themed
            ? FxLook.themed(
                mode,
                theme.colorScheme.primary,
                widget.cardBg ?? theme.colorScheme.surfaceContainerHigh,
                colors: widget.colors,
              )
            : FxLook.preset(mode, cardBg: widget.cardBg, colors: widget.colors));
    if (_fieldStrength == null || !identical(mode, _mode) || look != _look || widget.strength != _fieldStrength) {
      _mode = mode;
      _look = look;
      _fieldStrength = widget.strength;
      _field = FxField(mode, look, strength: widget.strength);
    }
    Widget result = LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        return RepaintBoundary(
          child: CustomPaint(painter: _FxPainter(this), child: const SizedBox.expand()),
        );
      },
    );
    if (widget.child case final child?) {
      result = Stack(fit: StackFit.expand, children: [result, child]);
    }
    if (widget.borderRadius case final radius?) {
      result = ClipRSuperellipse(borderRadius: radius, child: result);
    }
    return result;
  }
}

class _FxPainter extends CustomPainter {
  _FxPainter(this.s) : super(repaint: s._frame);

  final _ImageGenerationState s;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = s._look.cardBg);
    final FxOverlay? overlay;
    final double mosaic, overlayOpacity;
    if (s._reduced) {
      final still = s._still;
      overlay = still == null ? null : FxOverlayImage(still);
      mosaic = still == null ? 1 : 0;
      overlayOpacity = 1;
    } else {
      overlay = s._reveal.overlay;
      mosaic = s._reveal.shaderOpacity;
      overlayOpacity = s._reveal.overlayOpacity;
    }
    final opacity = s.widget.strength.clamp(0.0, 1.0) * mosaic;
    if (opacity > 0.001) {
      s._renderer.paintMosaic(
        canvas,
        size,
        s._field,
        s._mode,
        s._look,
        s._time,
        s.widget.pixelScale,
        opacity,
        s._frame.value,
      );
    }
    s._renderer.paintOverlay(canvas, size, overlay, overlayOpacity);
  }

  @override
  bool shouldRepaint(_FxPainter oldDelegate) => true;
}
