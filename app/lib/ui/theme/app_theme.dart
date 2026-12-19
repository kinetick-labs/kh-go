// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../desktop/platform.dart';
import 'accent.dart';
import 'app_icons.dart';
import 'ink_glow.dart';
import 'page_transitions.dart';
import 'palette.dart';
import 'semantic_colors.dart';
import '../../themes/theme_pack.dart';
import 'shapes.dart';
import 'squircle.dart';
import 'surfaces.dart';
import 'theme_style.dart';
import 'typography.dart';

/// Light theme.
///
/// [accent] is the whole palette (accent color + neutral color hue), see `accent.dart`.
/// When [glassBlur] is off, all glass switches to an almost opaque fill ("Reduce transparency" in settings,
/// or when performance detection determines it's a low-end device).
///
/// [glyphLocale] pins the locale CJK glyphs are picked by (ja -> ja_JP,
/// ko -> ko_KR, en -> zh_CN so Chinese content keeps Chinese shapes).
/// [locale] selects locale-appropriate desktop fonts.
///
/// [instantPages] makes push/exit of secondary pages take no time (when animations are turned off).
///
/// [fluid] Fluid preset: the default ripple is replaced with a press glow ([AppInkGlow]).
ThemeData buildLightTheme({
  AppAccent accent = AppAccent.mist,
  bool glassBlur = true,
  Locale? glyphLocale,
  Locale? locale,
  bool instantPages = false,
  bool fluid = false,
  ThemePack? themePack,
  Map<String, String> loadedFonts = const {},
}) => _build(
  applyThemePackScheme(DshPalette.lightScheme(accent), themePack),
  applyThemePackColors(DshColors.forAccent(Brightness.light, accent), themePack, Brightness.light),
  applyThemePackSurfaces(
    DshSurfaces.light(accent, blurEnabled: glassBlur),
    themePack,
    Brightness.light,
    blurEnabled: glassBlur,
  ),
  accent,
  glyphLocale,
  locale,
  instantPages,
  fluid,
  themePack,
  loadedFonts,
);

/// Dark theme.
ThemeData buildDarkTheme({
  AppAccent accent = AppAccent.mist,
  bool glassBlur = true,
  Locale? glyphLocale,
  Locale? locale,
  bool instantPages = false,
  bool fluid = false,
  ThemePack? themePack,
  Map<String, String> loadedFonts = const {},
}) => _build(
  applyThemePackScheme(DshPalette.darkScheme(accent), themePack),
  applyThemePackColors(DshColors.forAccent(Brightness.dark, accent), themePack, Brightness.dark),
  applyThemePackSurfaces(
    DshSurfaces.dark(accent, blurEnabled: glassBlur),
    themePack,
    Brightness.dark,
    blurEnabled: glassBlur,
  ),
  accent,
  glyphLocale,
  locale,
  instantPages,
  fluid,
  themePack,
  loadedFonts,
);

/// Edge-to-edge system bar style: status bar and navigation bar fully transparent, icons follow light/dark.
///
/// Pages that draw their own top bar (the chat page has no AppBar) must wrap one themselves
/// `AnnotatedRegion<SystemUiOverlayStyle>(value: dshSystemOverlay(...))`,
/// and in `main()` `SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)`.
SystemUiOverlayStyle dshSystemOverlay(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    systemNavigationBarContrastEnforced: false,
    systemStatusBarContrastEnforced: false,
  );
}

/// What Material should behave as on [os]. HarmonyOS is meant to feel like the
/// Android app: page transitions, ink, dialogs and text limits all read this.
/// Written as the Android value because stock Flutter has no `TargetPlatform.ohos`.
@visibleForTesting
TargetPlatform? themePlatformFor(String os) => os == 'ohos' ? TargetPlatform.android : null;

/// Mist-blue glass theme. Three hard rules:
///
/// 1. **Hierarchy relies on material, not shadows.** Pages are gradients; things floating above content (top bar, input bar,
///    overlays) are truly blurred glass, while those lying on the page (cards, pills) are translucent white; M3's
///    elevation always 0, `surfaceTint` transparent. The only shadow is on the outer edge of the glass, and it is very faint.
/// 2. **Thin lines are the skeleton.** Cards, Chips, input fields, and dialogs all have 0.5–1px lines;
///    It is quieter than a shadow, and clearer than a solid block on a light mist-blue background.
/// 3. **Continuous corner radii.** Everything uses `AppShape`'s five levels + capsule, no hand-written radii.
ThemeData _build(
  ColorScheme scheme,
  DshColors colors,
  DshSurfaces surfaces,
  AppAccent accent,
  Locale? glyphLocale,
  Locale? locale,
  bool instantPages,
  bool fluid, [
  ThemePack? themePack,
  Map<String, String> loadedFonts = const {},
]) {
  // iOS-style horizontal push: previous page slides left and dims; system predictive back and edge swipe right both track the finger
  // (see page_transitions.dart). Same set on all platforms; the second-level page's look comes only from here.
  final pages = instantPages
      ? const AppPageTransitionsBuilder.instant()
      : fluid
      ? const AppPageTransitionsBuilder.fluid()
      : const AppPageTransitionsBuilder();
  final transitions = PageTransitionsTheme(builders: {for (final platform in TargetPlatform.values) platform: pages});

  final isDark = scheme.brightness == Brightness.dark;
  final hairline = scheme.outlineVariant;
  // The switch knob: normally a light-colored knob. When the primary color itself is near-white (Graphite's dark mode), the on-state track
  // It blends into the light-colored button; when on, use a dark ink button on the primary color, and switch the check back to the primary color.
  final lightKnob = isDark ? scheme.onSurface : Colors.white;
  final knobBlends = contrastRatio(lightKnob, scheme.primary) < 1.6;
  final onKnob = knobBlends ? scheme.onPrimary : lightKnob;
  final checkOn = knobBlends ? scheme.primary : (isDark ? scheme.inversePrimary : scheme.primary);
  final baseTextTheme = AppType.withGlyphLocale(
    AppType.tracked(AppType.textTheme),
    glyphLocale,
  ).apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);
  final textTheme = applyThemePackTypography(baseTextTheme, themePack, loadedFonts);
  final themeStyle = buildDshThemeStyle(themePack, scheme.brightness, loadedFonts);
  final rSm = themePack == null ? AppShape.sm : themeStyle.scaleRadius(AppShape.sm);
  final rMd = themePack == null ? AppShape.md : themeStyle.scaleRadius(AppShape.md);
  final rXl = themePack == null ? AppShape.xl : themeStyle.scaleRadius(AppShape.xl);
  final radiusMd = themePack == null ? AppShape.radiusMd : BorderRadius.all(Radius.circular(rMd));
  final borderW = themePack == null ? 0.5 : themeStyle.borderWidth;
  final cardBorder = themePack == null ? AppShape.card : SquircleBorder(borderRadius: radiusMd);
  final sheetBorder = themePack == null
      ? AppShape.sheet
      : SquircleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(rXl)));
  // Fill for input fields / Chips: same value as card glass, ensuring "forms grow out of the page".
  final fieldFill = surfaces.card.fallbackFill;
  // Popups (dialogs, menus) use opaque surfaces: they sit on the scrim, so they don't need to and shouldn't be translucent.
  final popupFill = isDark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLowest;

  return ThemeData(
    useMaterial3: true,
    adaptations: const [_SwitchAdaptation()],
    platform: themePlatformFor(Platform.operatingSystem),
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    canvasColor: scheme.surface,
    textTheme: textTheme,
    // Tests run on a computer too and keep the phone's type unless they ask for the desktop.
    fontFamily: isDesktop ? AppType.desktopFamily(Platform.operatingSystem, locale: locale) : null,
    fontFamilyFallback: isDesktop ? AppType.desktopFallback(Platform.operatingSystem, locale: locale) : null,
    extensions: [colors, surfaces, themeStyle],
    pageTransitionsTheme: transitions,
    visualDensity: VisualDensity.standard,
    // Keep the ripple but make it subtler.
    // Pressing an iOS control only changes a background layer; there is no ripple.
    splashFactory: fluid
        ? AppInkGlow.splashFactory
        : (defaultTargetPlatform == TargetPlatform.iOS ? NoSplash.splashFactory : null),
    splashColor: scheme.primary.withValues(alpha: 0.08),
    highlightColor: scheme.primary.withValues(alpha: 0.04),
    hoverColor: scheme.onSurface.withValues(alpha: 0.04),
    focusColor: scheme.primary.withValues(alpha: 0.12),
    iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),

    // Top bar is transparent: the page background is the top bar background; when separation is needed, glass or a thin line handles it.
    appBarTheme: AppBarThemeData(
      backgroundColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
      titleTextStyle: textTheme.titleMedium?.copyWith(fontSize: 17),
      systemOverlayStyle: dshSystemOverlay(scheme.brightness),
    ),

    // Card = translucent white glass (no blur) + 0.5px hairline + zero shadow.
    cardTheme: CardThemeData(
      color: surfaces.card.fill,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: themePack == null
          ? AppShape.outlined(hairline, radius: rMd, width: borderW)
          : themeStyle.cardShape(hairline, borderW),
    ),

    // Input box: a glass pane that grows on the page. The outline uses outline (≥ 3:1, WCAG 1.4.11),
    // Switch primary color on focus.
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: hairline),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.error, width: 1.6),
      ),
      hintStyle: TextStyle(color: colors.textTertiary),
      labelStyle: TextStyle(color: scheme.onSurfaceVariant),
      floatingLabelStyle: TextStyle(color: scheme.primary),
      helperStyle: TextStyle(color: colors.textTertiary),
      prefixIconColor: scheme.onSurfaceVariant,
      suffixIconColor: scheme.onSurfaceVariant,
    ),

    // Primary button: solid primary color + continuous rounded corners (not a pill). On press, switch to a darker shade, not just rely on the ripple.
    filledButtonTheme: FilledButtonThemeData(
      style:
          // No background here: a theme colour would override every
          // FilledButton.tonal too (they would render as solid primary). The
          // variants' own defaults give primary / secondaryContainer.
          FilledButton.styleFrom(
            minimumSize: const Size(64, 50),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            elevation: 0,
            shape: cardBorder,
            textStyle: textTheme.labelLarge?.copyWith(fontSize: 15),
          ),
    ),

    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(64, 50),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        elevation: 0,
        backgroundColor: fieldFill,
        foregroundColor: scheme.onSurface,
        shape: AppShape.outlined(hairline, radius: rMd, width: themePack == null ? 1 : borderW),
        textStyle: textTheme.labelLarge?.copyWith(fontSize: 15),
      ),
    ),

    // Secondary button: stroke is 40% of outline; visible on cards and popovers, yet quieter than the primary button
    // (The hairline color is almost the same as the background on light popovers.) When disabled, the stroke is halved.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            minimumSize: const Size(64, 50),
            padding: const EdgeInsets.symmetric(horizontal: 22),
            foregroundColor: scheme.onSurface,
            shape: cardBorder,
            textStyle: textTheme.labelLarge?.copyWith(fontSize: 15),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: scheme.outline.withValues(alpha: states.contains(WidgetState.disabled) ? 0.2 : 0.4),
              ),
            ),
          ),
    ),

    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 40),
        foregroundColor: scheme.primary,
        shape: Squircle.border(rSm),
        textStyle: textTheme.labelLarge,
      ),
    ),

    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: scheme.onSurfaceVariant),
    ),

    chipTheme: ChipThemeData(
      shape: Squircle.border(rSm),
      side: BorderSide(color: hairline),
      backgroundColor: fieldFill,
      selectedColor: scheme.primaryContainer,
      checkmarkColor: scheme.onPrimaryContainer,
      labelStyle: textTheme.labelMedium?.copyWith(color: scheme.onSurface),
      secondaryLabelStyle: textTheme.labelMedium?.copyWith(color: scheme.onPrimaryContainer),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),

    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: fieldFill,
        selectedBackgroundColor: scheme.primaryContainer,
        selectedForegroundColor: scheme.onPrimaryContainer,
        foregroundColor: scheme.onSurfaceVariant,
        side: BorderSide(color: hairline),
        minimumSize: const Size(0, 44),
        shape: Squircle.border(AppShape.sm),
      ),
    ),

    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(fieldFill),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      shape: WidgetStatePropertyAll(AppShape.outlined(hairline, radius: AppShape.md)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
      hintStyle: WidgetStatePropertyAll(textTheme.bodyLarge?.copyWith(color: colors.textTertiary)),
      constraints: const BoxConstraints(minHeight: 48),
    ),

    // Badge default primary color: the default error red makes "current" read like an error.
    badgeTheme: BadgeThemeData(
      backgroundColor: scheme.primary,
      textColor: scheme.onPrimary,
      largeSize: 18,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      textStyle: AppType.tabular(textTheme.labelSmall!.copyWith(fontWeight: FontWeight.w600)),
    ),

    // Collapsible panel doesn't draw a frame: it's usually already inside a card.
    expansionTileTheme: ExpansionTileThemeData(
      shape: const Border(),
      collapsedShape: const Border(),
      backgroundColor: Colors.transparent,
      collapsedBackgroundColor: Colors.transparent,
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      iconColor: scheme.onSurfaceVariant,
      collapsedIconColor: scheme.onSurfaceVariant,
    ),

    dialogTheme: DialogThemeData(
      // Material's 560 cap: a confirm keeps its shape on a tablet.
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
      elevation: 0,
      backgroundColor: popupFill,
      surfaceTintColor: Colors.transparent,
      barrierColor: surfaces.scrim,
      shape: AppShape.outlined(hairline, radius: rXl, width: borderW),
      titleTextStyle: textTheme.headlineSmall,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
    ),

    // The default sheet is opaque; for a glass sheet, use common/app_sheet.dart's
    // `showAppSheet(glass: true)` (transparent background + GlassSurface).
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surfaces.sheet.fallbackFill,
      modalBackgroundColor: surfaces.sheet.fallbackFill,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      modalBarrierColor: surfaces.scrim,
      dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.35),
      dragHandleSize: const Size(36, 4),
      clipBehavior: Clip.antiAlias,
      shape: sheetBorder,
      showDragHandle: true,
    ),

    snackBarTheme: SnackBarThemeData(
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: scheme.onInverseSurface),
      actionTextColor: scheme.inversePrimary,
      insetPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      shape: cardBorder,
    ),

    dividerTheme: DividerThemeData(color: hairline, thickness: 0.5, space: 1),

    // 2024 M3 progress bar (gap in track + end stops), thin primary-color bar.
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.primary.withValues(alpha: 0.16),
      circularTrackColor: scheme.primary.withValues(alpha: 0.16),
      stopIndicatorColor: scheme.primary,
      linearMinHeight: 4,
      borderRadius: AppShape.radiusXs,
      // ignore: deprecated_member_use
      year2023: false,
    ),

    popupMenuTheme: PopupMenuThemeData(
      color: popupFill,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shadowColor: scheme.shadow.withValues(alpha: 0.5),
      shape: AppShape.outlined(hairline, radius: rMd, width: borderW),
      textStyle: textTheme.bodyMedium,
    ),

    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(popupFill),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(2),
        shadowColor: WidgetStatePropertyAll(scheme.shadow.withValues(alpha: 0.5)),
        shape: WidgetStatePropertyAll(AppShape.outlined(hairline, radius: rMd, width: borderW)),
      ),
    ),

    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      titleTextStyle: textTheme.bodyLarge,
      subtitleTextStyle: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      selectedColor: scheme.onPrimaryContainer,
      selectedTileColor: scheme.primaryContainer,
      minVerticalPadding: 10,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      shape: cardBorder,
    ),

    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: AppShape.bubble,
    ),

    // The drawer falls back to being opaque; the conversation drawer draws its own sheet glass.
    drawerTheme: DrawerThemeData(
      backgroundColor: surfaces.sheet.fallbackFill,
      surfaceTintColor: Colors.transparent,
      scrimColor: surfaces.scrim,
      elevation: 0,
      width: 320,
      shape: const SquircleBorder(
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(AppShape.xl),
          bottomRight: Radius.circular(AppShape.xl),
        ),
      ),
    ),

    // Bottom bar is transparent: the shell puts it in the chrome glass.
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: const StadiumBorder(),
      elevation: 0,
      height: 64,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 22,
          color: states.contains(WidgetState.selected) ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
      ),
    ),

    tabBarTheme: TabBarThemeData(
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: scheme.primary,
      dividerColor: Colors.transparent,
      labelStyle: textTheme.titleSmall,
      unselectedLabelStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w400),
    ),

    // iOS-style switch: both states use the same light-colored round knob; on = primary-colored track, off = visible
    // Neutral track. Disabled state doesn't get its own colors; the whole thing just fades, clearly distinct from "off" at a glance.
    switchTheme: SwitchThemeData(
      // Give the off state a transparent icon too: only with an icon does M3 draw the off-state knob the same size as the on-state one.
      // The check uses one shade darker than the primary color (in dark theme, primary is too light to see clearly on the light knob).
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => Icon(
          AppIcons.selected,
          size: 14,
          color: states.contains(WidgetState.selected)
              ? checkOn.withValues(alpha: states.contains(WidgetState.disabled) ? 0.5 : 1)
              : Colors.transparent,
        ),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith((states) {
        final disabled = states.contains(WidgetState.disabled);
        if (states.contains(WidgetState.selected)) {
          return scheme.primary.withValues(alpha: disabled ? 0.38 : 1);
        }
        // The off-state track is about 1.5:1 on the card: it looks like a switch, not disabled.
        return scheme.onSurface.withValues(alpha: disabled ? 0.09 : 0.22);
      }),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        final knob = states.contains(WidgetState.selected) ? onKnob : lightKnob;
        if (!states.contains(WidgetState.disabled)) return knob;
        return knob.withValues(alpha: isDark ? 0.5 : 0.8);
      }),
    ),

    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: AppShape.radiusSm),
      textStyle: textTheme.bodySmall?.copyWith(color: scheme.onInverseSurface),
      waitDuration: const Duration(milliseconds: 400),
    ),

    textSelectionTheme: TextSelectionThemeData(
      cursorColor: scheme.primary,
      // The selected background can only be one color and can't be blurred; lighten the primary color a bit so it's brighter in dark mode,
      // Read together with the glass handle as a piece of glass that light passes through.
      selectionColor: Color.lerp(
        scheme.primary,
        Colors.white,
        isDark ? 0.16 : 0.08,
      )!.withValues(alpha: isDark ? 0.34 : 0.26),
      selectionHandleColor: scheme.primary,
    ),

    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(scheme.onSurfaceVariant.withValues(alpha: 0.35)),
      radius: const Radius.circular(999),
      thickness: const WidgetStatePropertyAll(4),
      crossAxisMargin: 2,
    ),
  );
}

/// `Switch.adaptive` on iOS draws the system's switch, in the app's colours and without Material's
/// check mark. Other platforms keep the theme as it is.
class _SwitchAdaptation extends Adaptation<SwitchThemeData> {
  const _SwitchAdaptation();

  @override
  SwitchThemeData adapt(ThemeData theme, SwitchThemeData defaultValue) => theme.platform == TargetPlatform.iOS
      ? SwitchThemeData(
          thumbColor: defaultValue.thumbColor,
          trackColor: defaultValue.trackColor,
          trackOutlineColor: defaultValue.trackOutlineColor,
        )
      : defaultValue;
}
