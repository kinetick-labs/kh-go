// Portions derived from Libraries.dev Thinking orbs (https://github.com/Jakubantalik/Libraries.dev), MIT, Copyright (c) 2026 Jakub Antalik. See THIRD_PARTY_NOTICES.md.

// The ThinkingOrb widget, translated from thinking-orbs `src/ThinkingOrb.tsx`
// and the ink rule in `src/engine/core.ts`, with the SwiftUI and React Native
// ports' `displaySize`. Plain circles and lines on a CustomPainter: no shader,
// no filters, drawn as vectors at the device pixel ratio.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../theme/motion.dart';
import 'orb_core.dart';
import 'orb_modes.dart';
import 'orb_presets.dart';

export 'orb_presets.dart' show OrbSize, OrbState;

/// The instant shown under reduced motion and before a paused orb has ever run;
/// the web build freezes at the same raw engine time.
const _stillT = 0.6;

/// Which background color determines the dot's shade.
enum OrbTheme {
  /// follows the light/dark mode of [Theme.of]. When the orb is placed on a card whose lightness is opposite the theme's (a dark panel in a light app),
  /// Pin to [dark] or [light].
  auto,

  /// Dark background: nearby dots are light.
  dark,

  /// Light background: nearby dots are dark.
  light,
}

/// Ink color of the orb. Nearby dots are this color; the farther away, the darker on a dark background and the paler on a light background,
/// So the 3D feel stays the same even when colors change (the author's shading rules).
@immutable
final class OrbInk {
  /// Follow theme color (default): the primary hue with reduced saturation; lightness follows the background, letting only a little color through.
  const OrbInk.theme() : color = null, _mono = false;

  /// The author's original grayscale ink: white on dark backgrounds, black on light backgrounds.
  const OrbInk.mono() : color = null, _mono = true;

  /// Specify ink color (the author's `color` property).
  const OrbInk.tint(Color this.color) : _mono = false;

  final Color? color;
  final bool _mono;

  /// The nearest ink on a [dark] or light substrate.
  Color resolve(ColorScheme scheme, {required bool dark}) {
    if (color case final c?) return c;
    if (_mono) return dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final base = HSLColor.fromColor(scheme.primary);
    // Close to the stock white / black so depth reads as strongly as the
    // grayscale original, with a whisper of the theme's hue.
    final sat = (base.saturation * 0.62).clamp(0.22, 0.42);
    return HSLColor.fromAHSL(1, base.hue, sat, dark ? 0.9 : 0.16).toColor();
  }

  @override
  bool operator ==(Object other) => other is OrbInk && other.color == color && other._mono == _mono;

  @override
  int get hashCode => Object.hash(color, _mono);
}

/// Dot-matrix orb: a loading indicator showing what the AI is doing. Each of the nine states ([OrbState]) is a hand-tuned animation set,
/// The two sizes ([OrbSize]) each have their own dot count, dot size, and speed.
///
/// Usage (the author's rule): place next to a line of explanatory text ( "Searching..."), or on its own when there is no room for text;
/// Don't use it for waits under 2 seconds; a flash looks like a glitch. For determinate progress (uploads, known step counts), use a progress bar.
/// Do not put dozens on one screen at once.
///
/// Uses no power when invisible: animations stop with [TickerMode] (pages switched away, collapsed tabs); when the system requests reduced
/// During animation, only one still frame is drawn. All orbs read the same frame clock, so several on screen stay in sync.
class ThinkingOrb extends StatefulWidget {
  const ThinkingOrb({
    super.key,
    this.state = OrbState.working,
    this.size = OrbSize.px64,
    this.theme = OrbTheme.auto,
    this.ink = const OrbInk.theme(),
    this.speed = 1,
    this.paused = false,
    this.displaySize,
    this.semanticLabel,
  });

  /// Which animation to play.
  final OrbState state;

  /// The tuned size tiers: 64 for avatar spots, 20 alongside a line of text.
  final OrbSize size;

  /// Whether to draw on a dark or light background.
  final OrbTheme theme;

  /// Ink color; defaults to the theme color.
  final OrbInk ink;

  /// Multiplier applied on top of the author-tuned speed.
  final double speed;

  /// Stop at the current frame.
  final bool paused;

  /// How much space it actually takes (logical pixels). Geometry still uses the [size] tier, just drawn after overall scaling, and still sharp;
  /// The author's own example puts 64 steps into a 56 capsule. If it differs too much from the step count, dots look too coarse or too fragmented.
  final double? displaySize;

  /// Screen-reader text. Leave empty when explanatory text is already nearby; the orb does not enter the semantics tree.
  final String? semanticLabel;

  @override
  State<ThinkingOrb> createState() => _ThinkingOrbState();
}

class _ThinkingOrbState extends State<ThinkingOrb> with SingleTickerProviderStateMixin {
  final _clock = _OrbClock();
  final _frame = OrbFrame();
  late final Ticker _ticker = createTicker((_) => _clock.tick());
  bool _reduced = false;
  double? _frozen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = AppMotion.reduced(context);
    _frozen = context.dependOnInheritedWidgetOfExactType<OrbFrozenTime>()?.t;
    _sync();
  }

  @override
  void didUpdateWidget(ThinkingOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    _clock.speed = resolvePreset(widget.state, widget.size).speed * widget.speed;
    final still = _frozen ?? (_reduced ? _stillT : null);
    final run = still == null && !widget.paused;
    _clock.running = run;
    if (still != null && still != _clock.t) {
      _clock
        ..t = still
        ..tick();
    }
    if (run && !_ticker.isActive) {
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = switch (widget.theme) {
      OrbTheme.dark => true,
      OrbTheme.light => false,
      OrbTheme.auto => theme.brightness == Brightness.dark,
    };
    final box = widget.displaySize ?? widget.size.px;
    Widget orb = SizedBox.square(
      dimension: box,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _OrbPainter(
            clock: _clock,
            frame: _frame,
            preset: resolvePreset(widget.state, widget.size),
            size: widget.size.px,
            dark: dark,
            ink: widget.ink.resolve(theme.colorScheme, dark: dark),
          ),
        ),
      ),
    );
    final label = widget.semanticLabel;
    if (label != null) orb = Semantics(label: label, image: true, child: orb);
    return orb;
  }
}

/// Freezes every [ThinkingOrb] below at engine time [t] seconds (verbatim, no speed multiplier), and they stop moving. For screenshots and
/// For testing (a constantly moving orb makes `pumpAndSettle` wait forever); the author's SwiftUI version's `orbFrozenTime`.
class OrbFrozenTime extends InheritedWidget {
  const OrbFrozenTime({super.key, required this.t, required super.child});

  final double t;

  @override
  bool updateShouldNotify(OrbFrozenTime oldWidget) => t != oldWidget.t;
}

/// The shared clock. Every orb reads the same frame timestamp, so orbs on
/// screen stay in phase and resume in phase (the web build's single
/// `performance.now()`); the ticker only asks for a repaint.
class _OrbClock extends ChangeNotifier {
  /// Engine seconds per real second: the preset's baked speed times the
  /// widget's multiplier.
  double speed = 1;
  bool running = false;

  /// Engine time of the last painted frame; held while paused.
  double t = _stillT;

  double now() {
    if (running) {
      t = SchedulerBinding.instance.currentFrameTimeStamp.inMicroseconds / Duration.microsecondsPerSecond * speed;
    }
    return t;
  }

  void tick() => notifyListeners();
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.clock,
    required this.frame,
    required this.preset,
    required this.size,
    required this.dark,
    required this.ink,
  }) : _r = ink.r * 255,
       _g = ink.g * 255,
       _b = ink.b * 255,
       super(repaint: clock);

  final _OrbClock clock;
  final OrbFrame frame;
  final OrbPreset preset;

  /// The tuned size the geometry is built at.
  final double size;
  final bool dark;
  final Color ink;
  final double _r, _g, _b;
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;

  /// One ink value to a colour: grayscale or tinted, the ramp running toward
  /// black on dark substrates and toward white on light ones. Channels are
  /// rounded to 8 bits as the canvas painter does; alpha is clamped as CSS
  /// clamps it (braid's outer strands reach just past 1).
  Color _inkOf(double white, double alpha) {
    final w = white.clamp(0.0, 1.0);
    final double r, g, b;
    if (dark) {
      r = (_r * (1 - w)).roundToDouble();
      g = (_g * (1 - w)).roundToDouble();
      b = (_b * (1 - w)).roundToDouble();
    } else {
      r = (_r + (255 - _r) * w).roundToDouble();
      g = (_g + (255 - _g) * w).roundToDouble();
      b = (_b + (255 - _b) * w).roundToDouble();
    }
    return Color.from(alpha: math.min(1.0, alpha), red: r / 255, green: g / 255, blue: b / 255);
  }

  @override
  void paint(Canvas canvas, Size box) {
    final f = frame;
    modeFrames[preset.mode]!(f, size, clock.now(), preset.opts);
    final zoom = box.width / size;
    if (zoom != 1) {
      canvas
        ..save()
        ..scale(zoom);
    }
    // lines first, so nodes sit on top of their edges
    for (var k = 0; k < f.lineCount; k++) {
      _stroke
        ..color = _inkOf(f.lineWhite(k), f.lineA(k))
        ..strokeWidth = f.lineW(k);
      canvas.drawLine(Offset(f.lineX1(k), f.lineY1(k)), Offset(f.lineX2(k), f.lineY2(k)), _stroke);
    }
    // dots are already z-sorted into draw order, far to near
    for (var k = 0; k < f.dotCount; k++) {
      _fill.color = _inkOf(f.white(k), f.a(k));
      canvas.drawCircle(Offset(f.x(k), f.y(k)), f.r(k), _fill);
    }
    if (zoom != 1) canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.preset != preset || old.size != size || old.dark != dark || old.ink != ink || old.clock != clock;
}
