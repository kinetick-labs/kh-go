// How to keep text on wallpaper readable: one brightness threshold, each end handles half.
//
//   Wallpaper side (wallpaper_render.dart): every small grid background is baked within bounds — light is no darker than, dark is no brighter than
//   the brightness of "secondary text at exactly 4.6:1" (in dark mode it is calculated against the thin white layer of cards and capsules, and text inside cards is sufficient too). Cells that fall short get a page-color overlay (Morning Mist in light, Slate in dark), overlaid only until
//   just enough, then spreads and smooths into a gradient; the boundaries at the top (status bar + top bar) and bottom (input area + navigation bar) are closer
//   the page's own color, so those two grow a gradient mask themselves when needed.
//
//   On the text side (guardTheme): colors lighter than secondary text (tertiary text, primary, status colors) shift a bit on the wallpaper
//   lightness, moving it also gives 4.6:1 against this boundary. Primary and secondary text already pass.
//
// 4.6 instead of 4.5: leave a little room for 8-bit rounding and compositing.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../themes/accent.dart';
import '../themes/oklch.dart';
import '../themes/palette.dart';
import '../themes/semantic_colors.dart';
import '../themes/surfaces.dart';

/// The contrast every text colour keeps on the wallpaper (WCAG AA is 4.5).
const double wallpaperContrast = 4.6;

/// WCAG contrast of two relative luminances.
double contrastOf(double a, double b) => (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);

/// One palette's page in one mode, as the wallpaper sees it.
@immutable
class WallpaperLook {
  const WallpaperLook({
    required this.brightness,
    required this.veilTop,
    required this.veilBottom,
    required this.bound,
    required this.edgeBound,
    this.lift = 0,
  });

  /// The look for [accent]'s page in [brightness] (what the app's own theme is built from).
  factory WallpaperLook.forAccent(AppAccent accent, Brightness brightness) =>
      _cache[(accent, brightness)] ??= _make(accent, brightness);

  /// The look for the page [context] is on. Follows a theme change at its midpoint, not every
  /// frame of the cross-fade.
  factory WallpaperLook.of(BuildContext context) {
    final theme = Theme.of(context);
    return WallpaperLook.forAccent(DshSurfaces.of(context).accent, theme.brightness);
  }

  static final _cache = <(AppAccent, Brightness), WallpaperLook>{};

  /// How far toward black the dark page's veil is taken.
  static const deepen = 0.55;

  static WallpaperLook _make(AppAccent accent, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final surfaces = dark ? DshSurfaces.dark(accent) : DshSurfaces.light(accent);
    final scheme = dark ? DshPalette.darkScheme(accent) : DshPalette.lightScheme(accent);
    final secondary = scheme.onSurfaceVariant.computeLuminance();
    final bound = dark ? (secondary + 0.05) / wallpaperContrast - 0.05 : wallpaperContrast * (secondary + 0.05) - 0.05;
    // Dark cards and pills are a little white over the page, and text sits on them too.
    final lift = dark
        ? [
            for (final g in [surfaces.card, surfaces.pill]) ...[g.fill.a, g.fallbackFill.a],
          ].reduce(math.max)
        : 0.0;
    double lum(Color c) => liftOf(c, lift).computeLuminance();
    final top = lum(surfaces.backdropTop);
    final bottom = lum(surfaces.backdropBottom);
    // The page's own luminance at its least favourable end.
    final page = dark ? math.max(top, bottom) : math.min(top, bottom);
    // Light: the page's mist. Dark: the page's slate taken most of the way to black, so a
    // bright picture darkens like a photo dimmed (its colours kept) rather than going grey.
    Color veil(Color c) => dark ? Color.lerp(c, const Color(0xFF000000), deepen)! : c;
    return WallpaperLook(
      brightness: brightness,
      veilTop: veil(surfaces.backdropTop),
      veilBottom: veil(surfaces.backdropBottom),
      bound: bound,
      edgeBound: (bound + page) / 2,
      lift: lift,
    );
  }

  /// [c] under [lift] of white.
  static Color liftOf(Color c, double lift) =>
      lift <= 0 ? c : Color.alphaBlend(const Color(0xFFFFFFFF).withValues(alpha: lift), c);

  final Brightness brightness;

  /// The page's own gradient, laid over the picture where it needs calming.
  final Color veilTop;
  final Color veilBottom;

  /// Relative luminance what text sits on stays within: light, no darker than this; dark, no
  /// lighter (the page under [lift]). The secondary text colour reads at [wallpaperContrast] on it.
  final double bound;

  /// The same under the bars at the top and bottom: halfway from [bound] to the page itself.
  final double edgeBound;

  /// Dark: the most white a surface that carries text (a card, a pill) lays over the page. Text
  /// keeps its contrast on those too. Light: 0 (white surfaces only help dark text).
  final double lift;

  bool get dark => brightness == Brightness.dark;

  /// Whether a background of luminance [l] is within [limit].
  bool fits(double l, double limit) => dark ? l <= limit : l >= limit;

  /// The worst contrast a text colour of luminance [text] has on any background within [bound].
  double worstContrast(Color text) => contrastOf(text.computeLuminance(), bound);

  /// [color] moved in lightness (hue and chroma kept) just far enough to read at
  /// [wallpaperContrast] on any background within [bound]; unchanged when it already does.
  Color guard(Color color) {
    if (worstContrast(color) >= wallpaperContrast) return color;
    final o = Oklch.fromColor(color);
    // Light: darker; dark: lighter. The far end (black / white) always reads.
    var lo = o.l;
    var hi = dark ? 1.0 : 0.0;
    for (var i = 0; i < 24; i++) {
      final mid = (lo + hi) / 2;
      if (worstContrast(o.copyWith(l: mid).toColor(alpha: color.a)) >= wallpaperContrast) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return o.copyWith(l: hi).toColor(alpha: color.a);
  }

  /// [theme] for a page on the wallpaper: the colours text takes that are fainter than the
  /// secondary one, [guard]ed.
  ThemeData guardTheme(ThemeData theme) {
    final scheme = theme.colorScheme;
    final colors = theme.extension<DshColors>();
    return theme.copyWith(
      colorScheme: scheme.copyWith(
        primary: guard(scheme.primary),
        secondary: guard(scheme.secondary),
        tertiary: guard(scheme.tertiary),
        error: guard(scheme.error),
        onSurfaceVariant: guard(scheme.onSurfaceVariant),
        onSurface: guard(scheme.onSurface),
      ),
      extensions: [
        for (final e in theme.extensions.values)
          if (e is! DshColors) e,
        if (colors != null)
          colors.copyWith(
            textTertiary: guard(colors.textTertiary),
            success: guard(colors.success),
            warning: guard(colors.warning),
            danger: guard(colors.danger),
            info: guard(colors.info),
          ),
      ],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WallpaperLook &&
      other.brightness == brightness &&
      other.veilTop == veilTop &&
      other.veilBottom == veilBottom &&
      other.bound == bound &&
      other.edgeBound == edgeBound &&
      other.lift == lift;

  @override
  int get hashCode => Object.hash(brightness, veilTop, veilBottom, bound, edgeBound, lift);
}
