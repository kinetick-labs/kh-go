// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

/// Font spec: **system sans-serif handles all text; monospace only for code**.
///
/// ## Why we don't bundle Chinese fonts or use serif headings
///
/// - Source Han Sans / Serif at a single weight is 10–20 MB; the APK already carries a Linux runtime and cannot add more;
/// - Domestic ROMs (MIUI/HyperOS, ColorOS, OriginOS, HarmonyOS) replace the system font with
///   MiSans, OPPO Sans, vivo Sans, HarmonyOS Sans, all good quality, and with matching
///   Latin glyphs — following the system is the most harmonious;
/// - These ROMs generally do **not** have Noto Serif CJK; serif headings on them will become
///   A mix of "Latin is serif, Chinese is sans-serif." So headings use sans-serif + size / color hierarchy.
///
/// ## Only two font weights
///
/// AOSP / Pixel ships only the Noto Sans CJK **Regular** weight; w500 gets mapped back to the nearest
/// Regular; w600+ uses synthetic bold. So hierarchy relies only on the two weights 400 / 600 + font size + color,
/// Don't expect 500 and 400 to look different in Chinese. Large display text uses 300 (when there are multiple weights
/// Lighter on the system; fall back to 400 when unavailable, without affecting readability).
///
/// ## Monospace
///
/// JetBrains Mono (OFL, Regular + Medium + Bold, about 0.8 MB). Android's
/// `monospace` is Droid Sans Mono / Cutive Mono on different devices, and the look varies; code
/// This is one of the app's main contents and worth bundling. Fall back to the system monospace when missing.
///
/// ## Chinese character glyphs
///
/// For CJK unified ideographs, the same code point has different glyphs in different regions (e.g. 'straight', 'write'). Be sure to
/// Declare `supportedLocales: [Locale('zh', 'CN'),...]` in `MaterialApp` and wire it in
/// `GlobalMaterialLocalizations`; otherwise Japanese glyphs will be picked up under non-Chinese system languages.
abstract final class AppType {
  /// Sans-serif family. `null` = system default (Android: Roboto + system Chinese font).
  /// If a Latin UI font is bundled in the future, change only this place.
  static const String? sansFamily = null;

  /// Bundled monospace family name (the family in pubspec `fonts:`).
  static const monoFamily = 'JetBrainsMono';

  /// Source operators remain separate glyphs (<=, !=, ->), not programming
  /// ligatures. This changes shaping only, never the text copied or selected.
  static const monoFeatures = [FontFeature.disable('calt'), FontFeature.disable('liga')];

  /// Monospace fallback: system monospace → Chinese (Chinese in code comments falls back to the system sans-serif).
  static const monoFallback = <String>['monospace', 'Noto Sans Mono CJK SC', 'Noto Sans CJK SC'];

  /// [t] with every style's glyph locale set to [locale] (null: unchanged).
  /// The English UI passes zh_CN so Chinese content keeps Chinese shapes.
  static TextTheme withGlyphLocale(TextTheme t, Locale? locale) {
    if (locale == null) return t;
    final s = TextStyle(locale: locale);
    return t.merge(
      TextTheme(
        displayLarge: s,
        displayMedium: s,
        displaySmall: s,
        headlineLarge: s,
        headlineMedium: s,
        headlineSmall: s,
        titleLarge: s,
        titleMedium: s,
        titleSmall: s,
        bodyLarge: s,
        bodyMedium: s,
        bodySmall: s,
        labelLarge: s,
        labelMedium: s,
        labelSmall: s,
      ),
    );
  }

  /// ThemeData merges Material's tracking in under [textTheme]. It's made for Roboto and reads loose
  /// in San Francisco and PingFang, so iOS sets its own: none, and a little less on big titles, as
  /// the system's own type does.
  static TextTheme tracked(TextTheme t) {
    if (defaultTargetPlatform != TargetPlatform.iOS) return t;
    const none = TextStyle(letterSpacing: 0);
    const tight = TextStyle(letterSpacing: -0.2);
    return t.merge(
      const TextTheme(
        displayLarge: tight,
        displayMedium: tight,
        displaySmall: tight,
        headlineLarge: tight,
        headlineMedium: tight,
        headlineSmall: tight,
        titleLarge: tight,
        titleMedium: none,
        titleSmall: none,
        bodyLarge: none,
        bodyMedium: none,
        bodySmall: none,
        labelLarge: none,
        labelMedium: none,
        labelSmall: none,
      ),
    );
  }

  /// The single exit point for monospace styles—business code must not write fontFamily literals anymore.
  static TextStyle mono({double size = 13, FontWeight? weight, Color? color, double height = 1.55}) {
    return TextStyle(
      fontFamily: monoFamily,
      fontFeatures: monoFeatures,
      fontFamilyFallback: monoFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      leadingDistribution: TextLeadingDistribution.even,
    );
  }

  /// Tool / terminal output body.
  static TextStyle monoSmall({Color? color}) => mono(size: 12, color: color, height: 1.5);

  /// Parameter summary, command line, path chip, diff stats.
  static TextStyle monoLabel({Color? color, FontWeight? weight}) =>
      mono(size: 12, color: color, weight: weight, height: 1.35);

  /// Chat body (user bubble and assistant body share the same source; streaming → render completion does not jump font size).
  ///
  /// [scale] / [height] come from user settings (suggested scale 0.85–1.3, height 1.5–1.9);
  /// The theme itself does not depend on any state.
  static TextStyle chatBody(BuildContext context, {double scale = 1, double? height, Color? color}) {
    final base = Theme.of(context).textTheme.bodyLarge ?? textTheme.bodyLarge!;
    return base.copyWith(fontSize: (base.fontSize ?? 16) * scale, height: height ?? base.height, color: color);
  }

  /// Welcome message / empty-state large text: large and light, not bold.
  static TextStyle display({double size = 28, Color? color}) => TextStyle(
    fontFamily: sansFamily,
    fontSize: size,
    fontWeight: FontWeight.w300,
    height: 1.25,
    color: color,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Wordmark "KH Go": sans-serif bold + slight letter spacing.
  static TextStyle wordmark({double size = 18, Color? color}) => TextStyle(
    fontFamily: sansFamily,
    fontSize: size,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
    height: 1.2,
    color: color,
  );

  /// Section subheadings ("Recent chats", "Engine"): small font + letter spacing, replacing heavy dividers.
  static TextStyle eyebrow({Color? color}) => TextStyle(
    fontFamily: sansFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.8,
    height: 1.35,
    color: color,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Monospaced digits (timers, token counts, percentages) to prevent width jitter from changing numbers.
  static TextStyle tabular(TextStyle style) => style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  static const _even = TextLeadingDistribution.even;

  /// Material 3 type scale (colors are applied uniformly by scheme in app_theme).
  ///
  /// | Role | Font size / line height | Usage |
  /// |---|---|---|
  /// | displaySmall | 28 / 1.25 w300 | Welcome message, large install-complete text |
  /// | headlineMedium | 22 / 1.3 w600 | Page title (settings, engine) |
  /// | headlineSmall | 20 / 1.35 w600 | Dialog title |
  /// | titleLarge | 18 / 1.4 w600 | Sheet title, top bar conversation name (expanded) |
  /// | titleMedium | 16 / 1.45 w600 | Card / list titles, body subheadings |
  /// | titleSmall | 14 / 1.45 w600 | Tool row name, group name |
  /// | bodyLarge | 16 / 1.65 | Chat body |
  /// | bodyMedium | 14 / 1.55 | UI body text |
  /// | bodySmall | 12 / 1.5 | Captions, metadata |
  /// | labelLarge | 14 / 1.4 w600 | Button |
  /// | labelMedium | 12 / 1.35 w600 | Chip, capsule |
  /// | labelSmall | 11 / 1.35 | Timestamps, badges |
  static const textTheme = TextTheme(
    displayLarge: TextStyle(fontSize: 36, fontWeight: FontWeight.w300, height: 1.2, leadingDistribution: _even),
    displayMedium: TextStyle(fontSize: 32, fontWeight: FontWeight.w300, height: 1.2, leadingDistribution: _even),
    displaySmall: TextStyle(fontSize: 28, fontWeight: FontWeight.w300, height: 1.25, leadingDistribution: _even),
    headlineLarge: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, height: 1.3, leadingDistribution: _even),
    headlineMedium: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, height: 1.3, leadingDistribution: _even),
    headlineSmall: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, height: 1.35, leadingDistribution: _even),
    titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.4, leadingDistribution: _even),
    titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.45, leadingDistribution: _even),
    titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.45, leadingDistribution: _even),
    bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, height: 1.65, leadingDistribution: _even),
    bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, height: 1.55, leadingDistribution: _even),
    bodySmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, height: 1.5, leadingDistribution: _even),
    labelLarge: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.4,
      letterSpacing: 0.1,
      leadingDistribution: _even,
    ),
    labelMedium: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.35,
      letterSpacing: 0.2,
      leadingDistribution: _even,
    ),
    labelSmall: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w400,
      height: 1.35,
      letterSpacing: 0.2,
      leadingDistribution: _even,
    ),
  );
}
