// Portions derived from Libraries.dev Distortion waves (https://github.com/Jakubantalik/Libraries.dev), MIT, Copyright (c) 2026 Jakub Antalik. See THIRD_PARTY_NOTICES.md.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Which way the wave goes.
enum DistortionWaveType {
  /// From a wide source at the bottom (a button) upward: first hug the button outline, then open into an arc; offset with the finger.
  vertical,

  /// The vertical kind turns around: from a tall source on the left (edge, sidebar) toward the right.
  horizontal,

  /// Spreads in rings from the center of a circular source (avatar, icon); the source itself does not move, blur, or tint, and can morph in place.
  center,
}

/// Easing with the same control points as CSS `cubic-bezier()`.
@immutable
class DistortionWaveEasing extends Curve {
  const DistortionWaveEasing(this.x1, this.y1, this.x2, this.y2);

  final double x1;
  final double y1;
  final double x2;
  final double y2;

  /// Eased value at time [x] (0–1); clamp to 0 and 1 outside the range.
  double call(double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    // x grows with the curve's parameter, so halving always finds it.
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 24; i++) {
      final s = (low + high) / 2;
      if (_bezier(s, x1, x2) < x) {
        low = s;
      } else {
        high = s;
      }
    }
    return _bezier((low + high) / 2, y1, y2);
  }

  @override
  double transformInternal(double t) => call(t);

  static double _bezier(double s, double a, double b) {
    final r = 1 - s;
    return 3 * r * r * s * a + 3 * r * s * s * b + s * s * s;
  }

  @override
  bool operator ==(Object other) =>
      other is DistortionWaveEasing && other.x1 == x1 && other.y1 == y1 && other.x2 == x2 && other.y2 == y2;

  @override
  int get hashCode => Object.hash(x1, y1, x2, y2);
}

/// Wave colors: several colors flowing along the wavefront and edges, plus a color edge in front of and behind the wavefront.
///
/// The shader uses at most the first 8 colors.
@immutable
class DistortionWavePalette {
  const DistortionWavePalette({required this.colors, required this.ahead, required this.behind});

  /// Follows the theme: primary hue and neighboring hues, with reduced saturation, one lightness level each for light / dark.
  ///
  /// Same idea as the CallPalette for call orbs, just with a few more colors and a lighter front color edge,
  /// Rear color edge is darker.
  factory DistortionWavePalette.fromScheme(ColorScheme scheme) {
    final light = scheme.brightness == Brightness.light;
    final base = HSLColor.fromColor(scheme.primary);
    // A grey theme still gets a whisper of colour; a loud one is calmed down.
    final sat = (base.saturation * 0.62).clamp(0.28, 0.5);
    final l = light ? 0.64 : 0.7;
    Color tone(double shift, double s, double lightness) =>
        HSLColor.fromAHSL(1, (base.hue + shift) % 360, s.clamp(0.0, 1.0), lightness.clamp(0.0, 1.0)).toColor();
    return DistortionWavePalette(
      colors: [
        tone(-30, sat * 0.9, l + 0.06),
        tone(14, sat, l - 0.04),
        tone(-8, sat * 1.1, l - 0.08),
        tone(32, sat * 0.85, l + 0.05),
        tone(-18, sat, l),
        tone(6, sat * 0.9, l + 0.08),
        tone(24, sat * 1.05, l - 0.03),
      ],
      ahead: tone(-22, sat * 0.8, l + 0.12),
      behind: tone(20, sat * 1.05, l - 0.12),
    );
  }

  final List<Color> colors;

  /// Color edge in front of the wavefront.
  final Color ahead;

  /// Color edge behind the wavefront.
  final Color behind;

  /// The original's colors (the VoiceGlow set): pink in front, blue in back.
  static const colorful = DistortionWavePalette(
    colors: [
      Color(0xFFFFC915),
      Color(0xFF7EC4FF),
      Color(0xFFB428E6),
      Color(0xFFEB64A0),
      Color(0xFFFFB07A),
      Color(0xFF9AA0FF),
      Color(0xFF7FD9EE),
    ],
    ahead: Color(0xFFFF7AB6),
    behind: Color(0xFF5ABEFF),
  );

  /// Greens only, from the success badge's #35BA00 to lime and mint.
  static const green = DistortionWavePalette(
    colors: [
      Color(0xFF35BA00),
      Color(0xFF8CEB5A),
      Color(0xFF00C46E),
      Color(0xFFBEFA82),
      Color(0xFF28A03C),
      Color(0xFF6EE1A0),
      Color(0xFF5AD228),
    ],
    ahead: Color(0xFFC4FF78),
    behind: Color(0xFF009646),
  );

  /// Blue and cyan.
  static const ocean = DistortionWavePalette(
    colors: [
      Color(0xFF2878FF),
      Color(0xFF5AC8FF),
      Color(0xFF1450C8),
      Color(0xFF78E6F0),
      Color(0xFF3C96FF),
      Color(0xFF96B4FF),
      Color(0xFF00B4DC),
    ],
    ahead: Color(0xFF96E6FF),
    behind: Color(0xFF1E46DC),
  );

  /// Orange, pink, magenta.
  static const sunset = DistortionWavePalette(
    colors: [
      Color(0xFFFF8C3C),
      Color(0xFFFF5A78),
      Color(0xFFFFC850),
      Color(0xFFF0465A),
      Color(0xFFFFAA78),
      Color(0xFFDC5AC8),
      Color(0xFFFF7850),
    ],
    ahead: Color(0xFFFFDC78),
    behind: Color(0xFFC83CA0),
  );

  /// White and silver.
  static const mono = DistortionWavePalette(
    colors: [
      Color(0xFFF0F0F5),
      Color(0xFFC8CDD7),
      Color(0xFFFFFFFF),
      Color(0xFFAAAFBE),
      Color(0xFFE1E4EB),
      Color(0xFFBEC3CD),
      Color(0xFFF5F5FA),
    ],
    ahead: Color(0xFFFFFFFF),
    behind: Color(0xFFA0A5B4),
  );

  /// Monochrome: lighter in front, darker in back.
  factory DistortionWavePalette.single(Color color) {
    const white = Color(0xFFFFFFFF);
    const black = Color(0xFF000000);
    return DistortionWavePalette(
      colors: [color, Color.lerp(color, white, 0.25)!, color, Color.lerp(color, black, 0.15)!],
      ahead: Color.lerp(color, white, 0.45)!,
      behind: Color.lerp(color, black, 0.3)!,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DistortionWavePalette &&
      other.ahead == ahead &&
      other.behind == behind &&
      listEquals(other.colors, colors);

  @override
  int get hashCode => Object.hash(ahead, behind, Object.hashAll(colors));
}

/// sRGB → OKLab, as the band shader mixes in.
List<double> waveOklab(Color color) {
  double linear(double c) => c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double cbrt(double v) => v < 0 ? -math.pow(-v, 1 / 3).toDouble() : math.pow(v, 1 / 3).toDouble();
  final lr = linear(color.r);
  final lg = linear(color.g);
  final lb = linear(color.b);
  final l = cbrt(0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb);
  final m = cbrt(0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb);
  final s = cbrt(0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb);
  return [
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  ];
}

/// The look and rhythm of a distortion wave. Defaults tuned from three types ([vertical], [horizontal],
/// Start from [center]) and use [copyWith] to change what's needed.
///
/// Length units are logical pixels; time units are seconds. If [palette] is empty, follow the theme
/// ([DistortionWavePalette.fromScheme]); the original's color scheme is on [DistortionWavePalette].
@immutable
class DistortionWaveStyle {
  const DistortionWaveStyle._({
    required this.type,
    this.anticipation = 0.5,
    this.travel = 2.28,
    this.launchGap = 0,
    this.linger = -0.35,
    this.rimFade = 3.03,
    this.rimEasing = const DistortionWaveEasing(0.42, 0, 0.58, 1),
    this.returnSpeed = 1.45,
    this.easing = const DistortionWaveEasing(0.22, 1, 0.36, 1),
    this.pull = 24,
    this.inhale = 56,
    this.gatherGlow = 0.33,
    this.gatherDots = 1,
    this.amplitude = 34,
    this.lensWidth = 150,
    this.aberration = 0.78,
    this.swell = 22,
    this.blur = 18,
    this.blurAhead = 90,
    this.blurBehind = 240,
    this.lead = 130,
    this.tail = 300,
    this.strength = 0.92,
    this.rimWidth = 14,
    this.rimUnevenness = 1,
    this.rimStrength = 0.82,
    this.rimSoftness = 343,
    this.cornerRadius = 62,
    this.rimPulse = 0.6,
    this.hairlineWidth = 1.5,
    this.hairlineOpacity = 0.9,
    this.hairlineWhite = 0.95,
    this.hairlineLinger = 0.47,
    this.hairlineFade = 3,
    this.orientation = 0.91,
    this.particleCount = 64,
    this.particleSize = 1.8,
    this.particleReach = 150,
    this.particleFlight = 30,
    this.particleGap = 24,
    this.particleLife = 2.19,
    this.particleSpread = 1,
    this.palette,
  });

  /// From the bottom button upward, full screen, the original tuned defaults.
  static const vertical = DistortionWaveStyle._(type: DistortionWaveType.vertical);

  /// From the taller source on the left to the right.
  static const horizontal = DistortionWaveStyle._(type: DistortionWaveType.horizontal);

  /// Spreads from the avatar or icon, tuned for a panel or card about 500 high: the circle moves slower, retracts only before starting,
  /// Colors are lighter, with no dispersion (which would split white into red and blue), and small dots remain in the image. The original pairs this type with green
  /// ([DistortionWavePalette.green]); here it follows the theme by default.
  static const center = DistortionWaveStyle._(
    type: DistortionWaveType.center,
    anticipation: 0.25,
    travel: 3.43,
    rimFade: 2.51,
    hairlineLinger: 0.96,
    strength: 0.6,
    rimStrength: 0.6,
    aberration: 0,
    gatherGlow: 0,
    gatherDots: 0,
    particleCount: 89,
    particleLife: 3.93,
    particleSpread: 0.64,
    cornerRadius: 48,
    // A sheet is about 0.6 the height of a screen: its lengths are too.
    pull: 14.4,
    inhale: 33.6,
    amplitude: 20.4,
    lensWidth: 90,
    swell: 13.2,
    blur: 10.8,
    blurAhead: 54,
    blurBehind: 144,
    lead: 78,
    tail: 180,
    rimSoftness: 205.8,
    particleReach: 90,
    particleFlight: 18,
    particleGap: 11,
  );

  /// [type] tuned default values.
  static DistortionWaveStyle of(DistortionWaveType type) => switch (type) {
    DistortionWaveType.vertical => vertical,
    DistortionWaveType.horizontal => horizontal,
    DistortionWaveType.center => center,
  };

  final DistortionWaveType type;

  // ── Timing ──

  /// Seconds to pull everything toward the source before starting.
  final double anticipation;

  /// Seconds from leaving the source until the wavefront settles.
  final double travel;

  /// How far outside the source outline the wavefront starts.
  final double launchGap;

  /// How many seconds after leaving the source to start erasing the edge color; negative means earlier, right behind the wavefront.
  final double linger;

  /// Seconds for the edge color to fade out.
  final double rimFade;

  /// Easing for wiping edge color: slow start and stop.
  final DistortionWaveEasing rimEasing;

  /// How many times faster collapsing is than expanding.
  final double returnSpeed;

  /// How the wavefront travels in [travel]: leave the source at full speed and gently stop at the other side of the screen.
  final DistortionWaveEasing easing;

  // ── Gravity ──

  /// How far content is pulled toward the source before starting.
  final double pull;

  /// How far from the source the color ring starts.
  final double inhale;

  /// How saturated the color is before departure, 0–2: 1 builds up to half at departure, 2 builds to full; 0 means no color before departure.
  final double gatherGlow;

  /// How visible the small dot is when setting off toward the source jump, 0–1.
  final double gatherDots;

  // ── Swell ──

  /// How high content is lifted as the bulge passes.
  final double amplitude;

  /// Width of the bulge.
  final double lensWidth;

  /// The degree of red/blue separation, calculated from how far the content is displaced: where nothing moves, the colors do not separate.
  final double aberration;

  /// How much the wavefront bends along the length direction.
  final double swell;

  // ── Progressive blur ──

  /// Blur radius on the wavefront.
  final double blur;

  /// How far in front of the wavefront the blur gathers.
  final double blurAhead;

  /// How far behind the wavefront the blur spreads.
  final double blurBehind;

  // ── Colour on the front ──

  /// How far the color feathers ahead of the wavefront.
  final double lead;

  /// How long the color trails behind the wavefront.
  final double tail;

  /// Opacity when the color is strongest.
  final double strength;

  // ── Colour on the edges ──

  /// How far the edge color extends inward.
  final double rimWidth;

  /// Edge color thickness unevenness, 0–2.
  final double rimUnevenness;

  /// Opacity when edge color is strongest.
  final double rimStrength;

  /// Soft edge of the edge-color wipe.
  final double rimSoftness;

  /// Corner radius of the area the wave fills (the screen's or the panel's); edge color and hairlines follow it.
  final double cornerRadius;

  /// How "alive" the edge color is, 0–1: blob drift breathing, light running around the edge, color flowing.
  final double rimPulse;

  /// Width of the thin line along the edge; 0 means not drawn.
  final double hairlineWidth;

  /// Opacity when the thin line is strongest.
  final double hairlineOpacity;

  /// How much thin lines whiten where the light passes.
  final double hairlineWhite;

  /// After the edge color starts wiping away, keep the thin line a few seconds longer.
  final double hairlineLinger;

  /// How many seconds to erase the thin line.
  final double hairlineFade;

  // ── Touch ──

  /// How far it shifts toward the pressed position, 0–1; the center type doesn't shift.
  final double orientation;

  // ── Particles ──

  /// Number of dots.
  final int particleCount;

  /// Maximum dot diameter.
  final double particleSize;

  /// How far outside the source the farthest dot spawns before departure.
  final double particleReach;

  /// How far each hop flies toward the source.
  final double particleFlight;

  /// How close the dot gets to the source before fading out.
  final double particleGap;

  /// Seconds after departure within which the last dot fades out.
  final double particleLife;

  /// How far the small dot is thrown, calculated by the distance the wavefront travels, 0–1.
  final double particleSpread;

  // ── Colour ──

  /// Color flowing along the wavefront and edges; null follows the theme.
  final DistortionWavePalette? palette;

  /// Duration of the whole process in seconds: by then the bulge has stopped, the edges are clear, and the last small dot has gone out.
  double get duration =>
      anticipation +
      math.max(
        math.max(travel * 0.6, linger + rimFade),
        math.max(linger + hairlineLinger + hairlineFade, particleLife),
      );

  /// [palette]; if not provided, take it from [scheme].
  DistortionWavePalette paletteFor(ColorScheme scheme) => palette ?? DistortionWavePalette.fromScheme(scheme);

  DistortionWaveStyle copyWith({
    double? anticipation,
    double? travel,
    double? launchGap,
    double? linger,
    double? rimFade,
    DistortionWaveEasing? rimEasing,
    double? returnSpeed,
    DistortionWaveEasing? easing,
    double? pull,
    double? inhale,
    double? gatherGlow,
    double? gatherDots,
    double? amplitude,
    double? lensWidth,
    double? aberration,
    double? swell,
    double? blur,
    double? blurAhead,
    double? blurBehind,
    double? lead,
    double? tail,
    double? strength,
    double? rimWidth,
    double? rimUnevenness,
    double? rimStrength,
    double? rimSoftness,
    double? cornerRadius,
    double? rimPulse,
    double? hairlineWidth,
    double? hairlineOpacity,
    double? hairlineWhite,
    double? hairlineLinger,
    double? hairlineFade,
    double? orientation,
    int? particleCount,
    double? particleSize,
    double? particleReach,
    double? particleFlight,
    double? particleGap,
    double? particleLife,
    double? particleSpread,
    DistortionWavePalette? palette,
  }) => DistortionWaveStyle._(
    type: type,
    anticipation: anticipation ?? this.anticipation,
    travel: travel ?? this.travel,
    launchGap: launchGap ?? this.launchGap,
    linger: linger ?? this.linger,
    rimFade: rimFade ?? this.rimFade,
    rimEasing: rimEasing ?? this.rimEasing,
    returnSpeed: returnSpeed ?? this.returnSpeed,
    easing: easing ?? this.easing,
    pull: pull ?? this.pull,
    inhale: inhale ?? this.inhale,
    gatherGlow: gatherGlow ?? this.gatherGlow,
    gatherDots: gatherDots ?? this.gatherDots,
    amplitude: amplitude ?? this.amplitude,
    lensWidth: lensWidth ?? this.lensWidth,
    aberration: aberration ?? this.aberration,
    swell: swell ?? this.swell,
    blur: blur ?? this.blur,
    blurAhead: blurAhead ?? this.blurAhead,
    blurBehind: blurBehind ?? this.blurBehind,
    lead: lead ?? this.lead,
    tail: tail ?? this.tail,
    strength: strength ?? this.strength,
    rimWidth: rimWidth ?? this.rimWidth,
    rimUnevenness: rimUnevenness ?? this.rimUnevenness,
    rimStrength: rimStrength ?? this.rimStrength,
    rimSoftness: rimSoftness ?? this.rimSoftness,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    rimPulse: rimPulse ?? this.rimPulse,
    hairlineWidth: hairlineWidth ?? this.hairlineWidth,
    hairlineOpacity: hairlineOpacity ?? this.hairlineOpacity,
    hairlineWhite: hairlineWhite ?? this.hairlineWhite,
    hairlineLinger: hairlineLinger ?? this.hairlineLinger,
    hairlineFade: hairlineFade ?? this.hairlineFade,
    orientation: orientation ?? this.orientation,
    particleCount: particleCount ?? this.particleCount,
    particleSize: particleSize ?? this.particleSize,
    particleReach: particleReach ?? this.particleReach,
    particleFlight: particleFlight ?? this.particleFlight,
    particleGap: particleGap ?? this.particleGap,
    particleLife: particleLife ?? this.particleLife,
    particleSpread: particleSpread ?? this.particleSpread,
    palette: palette ?? this.palette,
  );
}
