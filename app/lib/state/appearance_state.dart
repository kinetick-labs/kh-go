import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../themes/accent.dart';
import '../themes/theme_library.dart';
import '../themes/theme_pack.dart';

/// Where the color scheme comes from.
enum AccentSource {
  /// One of six presets ([AppearanceSettings.presetId]).
  preset,

  /// The color the user picked ([AppearanceSettings.customColor]), passed through the contrast guard.
  custom,

  /// System wallpaper color extraction (Android 12+).
  wallpaper,
}

/// The color scheme section in Appearance settings. The appearance mode (light / dark / follow system) is still
/// `themeMode` from `settings_state.dart`, only the UI moved to the Appearance page.
class AppearanceSettings {
  const AppearanceSettings({
    this.source = AccentSource.preset,
    this.presetId = 'mist',
    this.customColor = defaultCustom,
    this.themePackId,
    this.loaded = false,
  });

  final AccentSource source;

  /// The most recently selected preset; used when switching to custom / wallpaper and back.
  final String presetId;

  /// Custom color (ARGB), the original color before the guard.
  final int customColor;

  /// The currently enabled theme pack ID (built-in such as `paper`, or installed such as `user-xxx`); null means the default glass theme.
  final String? themePackId;
  final bool loaded;

  /// Initial value of the custom color: a gray-toned moss green (hue 140°), on first open with the six presets
  /// None collide.
  static const defaultCustom = 0xFF5F7A55;

  AppearanceSettings copyWith({
    AccentSource? source,
    String? presetId,
    int? customColor,
    String? themePackId,
    bool clearThemePack = false,
    bool? loaded,
  }) => AppearanceSettings(
    source: source ?? this.source,
    presetId: presetId ?? this.presetId,
    customColor: customColor ?? this.customColor,
    themePackId: clearThemePack ? null : (themePackId ?? this.themePackId),
    loaded: loaded ?? this.loaded,
  );
}

class AppearanceController extends Notifier<AppearanceSettings> {
  static const _sourceKey = 'appearance.accent_source';
  static const _presetKey = 'appearance.preset';
  static const _customKey = 'appearance.custom_color';
  static const _themePackKey = 'appearance.theme_pack';

  /// Light primary color of the current palette (ARGB), read as the accent color for native notifications
  /// (`ThemeAccent` in `DynamicColorPlugin.kt`).
  static const notifyColorKey = 'appearance.notify_color';

  late Future<void> _loaded;

  @override
  AppearanceSettings build() {
    _loaded = _load();
    return const AppearanceSettings();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final source = AccentSource.values.asNameMap()[prefs.getString(_sourceKey)] ?? AccentSource.preset;
      state = AppearanceSettings(
        source: source,
        presetId: AppAccent.preset(prefs.getString(_presetKey)).id,
        customColor: prefs.getInt(_customKey) ?? AppearanceSettings.defaultCustom,
        themePackId: prefs.getString(_themePackKey),
        loaded: true,
      );
    } catch (_) {
      // No preferences backend (tests): the default palette.
      state = state.copyWith(loaded: true);
    }
  }

  /// After existence is read: values changed right after startup won't be overwritten by a late read.
  Future<void> _save(AppearanceSettings next, Future<void> Function(SharedPreferences prefs) write) async {
    await _loaded;
    state = next.copyWith(loaded: true);
    try {
      await write(await SharedPreferences.getInstance());
    } catch (_) {
      // Kept for this run only.
    }
  }

  Future<void> selectPreset(String id) =>
      _save(state.copyWith(source: AccentSource.preset, presetId: id, clearThemePack: true), (p) async {
        await p.setString(_sourceKey, AccentSource.preset.name);
        await p.setString(_presetKey, id);
        await p.remove(_themePackKey);
      });

  /// Selected custom; if [color] is provided, also change the color (hue bar, suggested colors).
  Future<void> selectCustom([int? color]) =>
      _save(state.copyWith(source: AccentSource.custom, customColor: color, clearThemePack: true), (p) async {
        await p.setString(_sourceKey, AccentSource.custom.name);
        if (color != null) await p.setInt(_customKey, color);
        await p.remove(_themePackKey);
      });

  Future<void> selectWallpaper() => _save(
    state.copyWith(source: AccentSource.wallpaper, clearThemePack: true),
    (p) async {
      await p.setString(_sourceKey, AccentSource.wallpaper.name);
      await p.remove(_themePackKey);
    },
  );

  /// Enable or exit the theme pack (pass null to return to the regular glass theme).
  Future<void> selectThemePack(String? id) => _save(
    state.copyWith(themePackId: id, clearThemePack: id == null),
    (p) async {
      if (id == null || id.isEmpty) {
        await p.remove(_themePackKey);
      } else {
        await p.setString(_themePackKey, id);
      }
    },
  );

  /// Turn off follow wallpaper: return to the previous preset.
  Future<void> leaveWallpaper() => selectPreset(state.presetId);
}

final appearanceProvider = NotifierProvider<AppearanceController, AppearanceSettings>(AppearanceController.new);

/// The system's wallpaper color extraction (Android 12+'s `system_accent1_*`). On older versions, or when unavailable,
/// null; the appearance page uses this to hide the entire "Follow wallpaper" row.
class DynamicColorChannel {
  const DynamicColorChannel([this._methods = const MethodChannel('dsh/dynamic_color')]);

  final MethodChannel _methods;

  /// Wallpaper primary color (mid-tone of accent1); null when unsupported.
  Future<Color?> wallpaperAccent() async {
    try {
      final palette = await _methods.invokeMapMethod<String, Object?>('palette');
      final value = palette?['accent'] ?? palette?['accentLight'];
      return value is int ? Color(value) : null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

final dynamicColorChannelProvider = Provider<DynamicColorChannel>((ref) => const DynamicColorChannel());

/// Wallpaper dominant color; reread when the app returns to foreground (the user may have just changed the wallpaper).
final wallpaperAccentProvider = FutureProvider<Color?>((ref) {
  final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.watch(dynamicColorChannelProvider).wallpaperAccent();
});

/// Pure in-memory temporary theme preview override (strictly forbidden to persist to SharedPreferences or the theme library directory).
class ThemePreviewOverride {
  const ThemePreviewOverride({
    required this.pack,
    this.fonts = const {},
    this.onDispose,
  });

  final ThemePack pack;
  final Map<String, String> fonts;
  final FutureOr<void> Function()? onDispose;
}

class ThemePreviewOverrideController extends Notifier<ThemePreviewOverride?> {
  ThemePreviewOverride? _active;

  @override
  ThemePreviewOverride? build() {
    ref.onDispose(() {
      final current = _active;
      _active = null;
      if (current?.onDispose case final dispose?) {
        unawaited(Future.sync(dispose));
      }
    });
    return null;
  }

  /// Start a zero-persistence temporary preview; if there's already a previous preview session, automatically release the old session's resources first.
  void startThemePreview({
    required ThemePack pack,
    Map<String, String> fonts = const {},
    FutureOr<void> Function()? onDispose,
  }) {
    final previous = _active;
    final next = ThemePreviewOverride(
      pack: pack,
      fonts: Map.unmodifiable(fonts),
      onDispose: onDispose,
    );
    _active = next;
    state = next;
    if (previous?.onDispose case final dispose?) {
      unawaited(Future.sync(dispose));
    }
  }

  /// Exit the temporary preview: immediately restore the original theme and release the temp directory and temp fonts.
  void clearThemePreview() {
    final previous = _active;
    if (previous == null) return;
    _active = null;
    state = null;
    if (previous.onDispose case final dispose?) {
      unawaited(Future.sync(dispose));
    }
  }
}

/// In-memory temporary theme preview state; when non-null, overrides [activeThemePackProvider] / [activeThemeFontsProvider].
final themePreviewOverrideProvider =
    NotifierProvider<ThemePreviewOverrideController, ThemePreviewOverride?>(
      ThemePreviewOverrideController.new,
    );

/// The currently active theme pack (temporary preview takes priority; null when unselected or uninstalled).
final activeThemePackProvider = Provider<ThemePack?>((ref) {
  final preview = ref.watch(themePreviewOverrideProvider);
  if (preview != null) return preview.pack;
  final id = ref.watch(appearanceProvider.select((s) => s.themePackId));
  if (id == null || id.isEmpty) return null;
  final builtIn = ThemePack.builtInById(id);
  if (builtIn != null) return builtIn;
  return ref.watch(themePackByIdProvider(id)).value;
});

/// Font family mapping inside the currently active theme package that has been dynamically loaded (temporary preview takes priority).
final activeThemeFontsProvider = Provider<Map<String, String>>((ref) {
  final preview = ref.watch(themePreviewOverrideProvider);
  if (preview != null) return preview.fonts;
  final id = ref.watch(appearanceProvider.select((s) => s.themePackId));
  if (id == null || id.isEmpty || ThemePack.builtInById(id) != null) return const {};
  return ref.watch(themeLoadedFontsProvider(id)).value ?? const {};
});

/// The currently effective color scheme. If the wallpaper color has not been read yet (or cannot be read), use the last preset for now.
/// Never write the temporary primary color to SharedPreferences during a temporary preview (`appearance.notify_color`).
final accentProvider = Provider<AppAccent>((ref) {
  final previewing = ref.watch(themePreviewOverrideProvider) != null;
  final s = ref.watch(appearanceProvider);
  final themePack = ref.watch(activeThemePackProvider);
  if (themePack != null) {
    final packAccent = AppAccent.fromThemePack(themePack);
    if (s.loaded && !previewing) unawaited(_publishNotifyColor(packAccent));
    return packAccent;
  }
  final preset = AppAccent.preset(s.presetId);
  final accent = switch (s.source) {
    AccentSource.preset => preset,
    AccentSource.custom => AppAccent.derive(Color(s.customColor)),
    AccentSource.wallpaper => switch (ref.watch(wallpaperAccentProvider).value) {
      final c? => AppAccent.derive(c, id: AppAccent.wallpaperId, label: appL10n.stateWallpaper),
      null => preset,
    },
  };
  if (s.loaded && !previewing) unawaited(_publishNotifyColor(accent));
  return accent;
});

int? _published;

/// Native notifications read this value to tint the small icon; write only when it changes.
Future<void> _publishNotifyColor(AppAccent accent) async {
  final argb = accent.seed.toARGB32();
  if (_published == argb) return;
  _published = argb;
  try {
    await (await SharedPreferences.getInstance()).setInt(AppearanceController.notifyColorKey, argb);
  } catch (_) {
    // Tests: no backend.
  }
}
