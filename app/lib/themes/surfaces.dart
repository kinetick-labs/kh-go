import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'accent.dart';
import 'palette.dart';

/// Glass level. Determines fill opacity, whether to blur, stroke, and shadow.
///
/// | Level | Used where | Blur |
/// |---|---|---|
/// | [chrome] | Top bar pill, round buttons, input bar, bottom bar — floating over scrolling content | Yes |
/// | [sheet] | bottom sheets, menus, drawers | yes |
/// | [card] | Settings card, approval card, tool group — resting on the page background | None |
/// | [pill] | Thinking pill, model pill, status chip — small items in scrolling lists | None |
///
/// Only chrome / sheet are truly blurred: there is scrolling content behind them, so blur is meaningful;
/// Behind card / pill is only a static gradient; translucent white (or white light) already reads as "frosted",
/// Adding `BackdropFilter` on top just burns GPU for nothing (dozens in a list means dozens of blurs).
enum GlassTier { chrome, sheet, card, pill }

/// All parameters for one glass material.
@immutable
class GlassStyle {
  const GlassStyle({
    required this.fill,
    required this.fallbackFill,
    required this.hairline,
    required this.rim,
    this.blurSigma = 0,
    this.saturation = 1,
    this.hairlineWidth = 0.5,
    this.shadows = const [],
  });

  /// Fill when blur is enabled (with opacity).
  final Color fill;

  /// Fill when blur is off (low-end devices, power saving, "Reduce transparency", high-contrast mode).
  /// Must be nearly opaque; otherwise, without blur, text behind will show through and interfere with reading.
  final Color fallbackFill;

  /// Hairline stroke: defines the glass edge. Light mode is cool ink 8%, dark mode is white 9%.
  final Color hairline;
  final double hairlineWidth;

  /// Top-edge highlight start color, fading to transparent 45% of the way down — light hitting the glass edge from above.
  final Color rim;

  /// Gaussian blur σ (logical pixels). 0 = no blur.
  final double blurSigma;

  /// Saturation gain after blur (1 = unchanged). iOS-style "see-through": colors behind come through a bit more vividly.
  final double saturation;

  /// A shadow drawn only **outside** the shape (the glass interior isn't dirtied by the shadow).
  final List<BoxShadow> shadows;

  bool get blurs => blurSigma > 0;

  GlassStyle copyWith({
    Color? fill,
    Color? fallbackFill,
    Color? hairline,
    Color? rim,
    double? blurSigma,
    double? saturation,
    double? hairlineWidth,
    List<BoxShadow>? shadows,
  }) {
    return GlassStyle(
      fill: fill ?? this.fill,
      fallbackFill: fallbackFill ?? this.fallbackFill,
      hairline: hairline ?? this.hairline,
      rim: rim ?? this.rim,
      blurSigma: blurSigma ?? this.blurSigma,
      saturation: saturation ?? this.saturation,
      hairlineWidth: hairlineWidth ?? this.hairlineWidth,
      shadows: shadows ?? this.shadows,
    );
  }

  static GlassStyle lerp(GlassStyle a, GlassStyle b, double t) {
    return GlassStyle(
      fill: Color.lerp(a.fill, b.fill, t)!,
      fallbackFill: Color.lerp(a.fallbackFill, b.fallbackFill, t)!,
      hairline: Color.lerp(a.hairline, b.hairline, t)!,
      rim: Color.lerp(a.rim, b.rim, t)!,
      blurSigma: lerpDouble(a.blurSigma, b.blurSigma, t)!,
      saturation: lerpDouble(a.saturation, b.saturation, t)!,
      hairlineWidth: lerpDouble(a.hairlineWidth, b.hairlineWidth, t)!,
      shadows: BoxShadow.lerpList(a.shadows, b.shadows, t) ?? const [],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is GlassStyle &&
      other.fill == fill &&
      other.fallbackFill == fallbackFill &&
      other.hairline == hairline &&
      other.hairlineWidth == hairlineWidth &&
      other.rim == rim &&
      other.blurSigma == blurSigma &&
      other.saturation == saturation &&
      listEquals(other.shadows, shadows);

  @override
  int get hashCode =>
      Object.hash(fill, fallbackFill, hairline, hairlineWidth, rim, blurSigma, saturation, Object.hashAll(shadows));
}

/// Page material extensions: background gradient, glow, user bubbles, four kinds of glass.
///
/// Unlike `DshColors`, this **changes with accent** (glows and bubbles carry the primary hue),
/// Also changes with "whether blur is allowed."
class DshSurfaces extends ThemeExtension<DshSurfaces> {
  const DshSurfaces({
    required this.backdropTop,
    required this.backdropBottom,
    required this.glowPrimary,
    required this.glowSecondary,
    required this.userBubble,
    required this.onUserBubble,
    required this.scrim,
    required this.chrome,
    required this.sheet,
    required this.card,
    required this.pill,
    this.accent = AppAccent.mist,
    this.blurEnabled = true,
    this.hasWallpaper = false,
    this.wallpaperGuarded = false,
  });

  /// Top / bottom of the page's vertical gradient.
  final Color backdropTop;
  final Color backdropBottom;

  /// Primary-color glow in the top-right corner (opacity included).
  final Color glowPrimary;

  /// The bottom-left glow (opacity included): a neighboring hue paired with the primary color; misty blue with dusk purple.
  final Color glowSecondary;

  /// User bubble: the primary hue one step darker than the page (a soft "pressed-in" bubble).
  final Color userBubble;
  final Color onUserBubble;

  /// Drawer / modal scrim (opacity already included).
  final Color scrim;

  final GlassStyle chrome;
  final GlassStyle sheet;
  final GlassStyle card;
  final GlassStyle pill;

  /// Which palette this material set comes from. Where a theme is created outside the theme (share cards, terminal pages)
  /// Use it to rebuild according to the current color scheme instead of falling back to default.
  final AppAccent accent;

  /// Master switch. When off, all [GlassTier] use `fallbackFill` and no longer create
  /// `BackdropFilter`. Determined by "Reduce transparency effects" in settings or performance probing.
  final bool blurEnabled;

  /// Whether the current page has a custom wallpaper applied (injected downward by `WallpaperBackdrop`).
  /// When true, cards, code blocks, and in-card input fields use a softer translucent surface.
  final bool hasWallpaper;

  /// Custom wallpaper with automatic text protection (`guard`) enabled. Only under protected wallpaper, inline code and table headers
  /// Switches to a low-opacity mist background to avoid insufficient text contrast on unprotected extreme light/dark wallpapers.
  final bool wallpaperGuarded;

  static DshSurfaces of(BuildContext context) => Theme.of(context).extension<DshSurfaces>()!;

  static DshSurfaces? maybeOf(BuildContext context) => Theme.of(context).extension<DshSurfaces>();

  /// Softened material over a wallpaper background: keeps foreground contrast in range while letting the wallpaper's color temperature show through naturally.
  /// When a theme pack explicitly overrides `cardFill`, keep its card material and only set [hasWallpaper].
  DshSurfaces forWallpaper(Brightness brightness, {bool preserveCardFill = false, bool guarded = true}) {
    if (preserveCardFill) return copyWith(hasWallpaper: true, wallpaperGuarded: guarded);
    const white = Color(0xFFFFFFFF);
    if (brightness == Brightness.dark) {
      return copyWith(
        hasWallpaper: true,
        wallpaperGuarded: guarded,
        card: card.copyWith(
          fill: white.withValues(alpha: 0.06),
          fallbackFill: white.withValues(alpha: 0.07),
          hairline: white.withValues(alpha: 0.10),
        ),
      );
    }
    final ink = NeutralTones.forAccent(accent).shadowInk;
    return copyWith(
      hasWallpaper: true,
      wallpaperGuarded: guarded,
      card: card.copyWith(
        fill: white.withValues(alpha: 0.36),
        fallbackFill: white.withValues(alpha: 0.44),
        hairline: ink.withValues(alpha: 0.09),
        rim: white.withValues(alpha: 0.55),
      ),
      pill: pill.copyWith(
        fill: white.withValues(alpha: 0.34),
        fallbackFill: white.withValues(alpha: 0.42),
        hairline: ink.withValues(alpha: 0.09),
        rim: white.withValues(alpha: 0.55),
      ),
    );
  }

  GlassStyle glass(GlassTier tier) => switch (tier) {
    GlassTier.chrome => chrome,
    GlassTier.sheet => sheet,
    GlassTier.card => card,
    GlassTier.pill => pill,
  };

  /// Light: morning mist gradient + white glass. Gradients, shadows, and solid fallbacks follow the palette's neutrals;
  /// The glass itself is white, and the highlights are white too — change the color scheme, and the glass is still glass.
  factory DshSurfaces.light(AppAccent accent, {bool blurEnabled = true, bool hasWallpaper = false}) {
    final n = NeutralTones.forAccent(accent);
    final ink = n.shadowInk;
    const white = Color(0xFFFFFFFF);
    return DshSurfaces(
      backdropTop: n.mistTop,
      backdropBottom: n.mistBottom,
      glowPrimary: accent.glow.withValues(alpha: 0.42),
      glowSecondary: accent.haze.withValues(alpha: 0.38),
      userBubble: accent.bubble,
      onUserBubble: n.ink,
      scrim: n.scrim.withValues(alpha: 0.32),
      accent: accent,
      blurEnabled: blurEnabled,
      hasWallpaper: hasWallpaper,
      chrome: GlassStyle(
        fill: white.withValues(alpha: 0.70),
        fallbackFill: n.mistLowest.withValues(alpha: 0.96),
        hairline: ink.withValues(alpha: 0.08),
        rim: white.withValues(alpha: 0.85),
        blurSigma: 18,
        saturation: 1.3,
        shadows: [
          BoxShadow(color: ink.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8)),
          BoxShadow(color: ink.withValues(alpha: 0.05), blurRadius: 3, offset: const Offset(0, 1)),
        ],
      ),
      sheet: GlassStyle(
        fill: n.mistLow.withValues(alpha: 0.82),
        fallbackFill: n.mistLow,
        hairline: ink.withValues(alpha: 0.07),
        rim: white.withValues(alpha: 0.90),
        blurSigma: 24,
        saturation: 1.4,
        shadows: [BoxShadow(color: ink.withValues(alpha: 0.10), blurRadius: 32, offset: const Offset(0, 8))],
      ),
      card: GlassStyle(
        fill: white.withValues(alpha: 0.62),
        fallbackFill: white.withValues(alpha: 0.72),
        hairline: ink.withValues(alpha: 0.06),
        rim: white.withValues(alpha: 0.70),
      ),
      pill: GlassStyle(
        fill: white.withValues(alpha: 0.55),
        fallbackFill: white.withValues(alpha: 0.66),
        hairline: ink.withValues(alpha: 0.07),
        rim: white.withValues(alpha: 0.75),
      ),
    );
  }

  /// Dark: deep-sea slate gradient + smoke glass (slate and smoke follow the theme's neutral colors).
  factory DshSurfaces.dark(AppAccent accent, {bool blurEnabled = true, bool hasWallpaper = false}) {
    final n = NeutralTones.forAccent(accent);
    const white = Color(0xFFFFFFFF);
    const black = Color(0xFF000000);
    // In mist blue this is OKLCH(0.30, 0.022, 266): one step lighter than the page's slate gray.
    final smoke = n.smoke;
    return DshSurfaces(
      backdropTop: n.nightTop,
      backdropBottom: n.nightBottom,
      glowPrimary: accent.glowDark.withValues(alpha: 0.28),
      glowSecondary: accent.hazeDark.withValues(alpha: 0.24),
      userBubble: accent.bubbleDark,
      onUserBubble: n.paper,
      scrim: black.withValues(alpha: 0.48),
      accent: accent,
      blurEnabled: blurEnabled,
      hasWallpaper: hasWallpaper,
      chrome: GlassStyle(
        fill: smoke.withValues(alpha: 0.72),
        fallbackFill: smoke.withValues(alpha: 0.97),
        hairline: white.withValues(alpha: 0.09),
        rim: white.withValues(alpha: 0.12),
        blurSigma: 18,
        saturation: 1.2,
        shadows: [
          BoxShadow(color: black.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 8)),
          BoxShadow(color: black.withValues(alpha: 0.25), blurRadius: 3, offset: const Offset(0, 1)),
        ],
      ),
      sheet: GlassStyle(
        fill: n.sheetDark.withValues(alpha: 0.86),
        fallbackFill: n.sheetDark,
        hairline: white.withValues(alpha: 0.08),
        rim: white.withValues(alpha: 0.10),
        blurSigma: 24,
        saturation: 1.2,
        shadows: [BoxShadow(color: black.withValues(alpha: 0.40), blurRadius: 32, offset: const Offset(0, 8))],
      ),
      card: GlassStyle(
        fill: white.withValues(alpha: 0.05),
        fallbackFill: white.withValues(alpha: 0.06),
        hairline: white.withValues(alpha: 0.07),
        rim: white.withValues(alpha: 0.06),
      ),
      pill: GlassStyle(
        fill: white.withValues(alpha: 0.06),
        fallbackFill: white.withValues(alpha: 0.07),
        hairline: white.withValues(alpha: 0.08),
        rim: white.withValues(alpha: 0.08),
      ),
    );
  }

  @override
  DshSurfaces copyWith({
    Color? backdropTop,
    Color? backdropBottom,
    Color? glowPrimary,
    Color? glowSecondary,
    Color? userBubble,
    Color? onUserBubble,
    Color? scrim,
    GlassStyle? chrome,
    GlassStyle? sheet,
    GlassStyle? card,
    GlassStyle? pill,
    AppAccent? accent,
    bool? blurEnabled,
    bool? hasWallpaper,
    bool? wallpaperGuarded,
  }) {
    return DshSurfaces(
      backdropTop: backdropTop ?? this.backdropTop,
      backdropBottom: backdropBottom ?? this.backdropBottom,
      glowPrimary: glowPrimary ?? this.glowPrimary,
      glowSecondary: glowSecondary ?? this.glowSecondary,
      userBubble: userBubble ?? this.userBubble,
      onUserBubble: onUserBubble ?? this.onUserBubble,
      scrim: scrim ?? this.scrim,
      chrome: chrome ?? this.chrome,
      sheet: sheet ?? this.sheet,
      card: card ?? this.card,
      pill: pill ?? this.pill,
      accent: accent ?? this.accent,
      blurEnabled: blurEnabled ?? this.blurEnabled,
      hasWallpaper: hasWallpaper ?? this.hasWallpaper,
      wallpaperGuarded: wallpaperGuarded ?? this.wallpaperGuarded,
    );
  }

  @override
  DshSurfaces lerp(DshSurfaces? other, double t) {
    if (other is! DshSurfaces) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return DshSurfaces(
      backdropTop: mix(backdropTop, other.backdropTop),
      backdropBottom: mix(backdropBottom, other.backdropBottom),
      glowPrimary: mix(glowPrimary, other.glowPrimary),
      glowSecondary: mix(glowSecondary, other.glowSecondary),
      userBubble: mix(userBubble, other.userBubble),
      onUserBubble: mix(onUserBubble, other.onUserBubble),
      scrim: mix(scrim, other.scrim),
      chrome: GlassStyle.lerp(chrome, other.chrome, t),
      sheet: GlassStyle.lerp(sheet, other.sheet, t),
      card: GlassStyle.lerp(card, other.card, t),
      pill: GlassStyle.lerp(pill, other.pill, t),
      accent: t < 0.5 ? accent : other.accent,
      blurEnabled: t < 0.5 ? blurEnabled : other.blurEnabled,
      hasWallpaper: t < 0.5 ? hasWallpaper : other.hasWallpaper,
      wallpaperGuarded: t < 0.5 ? wallpaperGuarded : other.wallpaperGuarded,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DshSurfaces &&
      other.backdropTop == backdropTop &&
      other.backdropBottom == backdropBottom &&
      other.glowPrimary == glowPrimary &&
      other.glowSecondary == glowSecondary &&
      other.userBubble == userBubble &&
      other.onUserBubble == onUserBubble &&
      other.scrim == scrim &&
      other.chrome == chrome &&
      other.sheet == sheet &&
      other.card == card &&
      other.pill == pill &&
      other.accent == accent &&
      other.blurEnabled == blurEnabled &&
      other.hasWallpaper == hasWallpaper &&
      other.wallpaperGuarded == wallpaperGuarded;

  @override
  int get hashCode => Object.hash(
    backdropTop,
    backdropBottom,
    glowPrimary,
    glowSecondary,
    userBubble,
    onUserBubble,
    scrim,
    chrome,
    sheet,
    card,
    pill,
    accent,
    blurEnabled,
    hasWallpaper,
    wallpaperGuarded,
  );
}
