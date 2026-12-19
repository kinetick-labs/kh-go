/// A default profile, not a benchmark score. Android owns the classification.
enum DeviceTier { low, medium, high }

enum PerformanceMode { auto, full, light }

class PerformanceSnapshot {
  const PerformanceSnapshot({
    this.sequence = -1,
    this.device = const {},
    this.thermal = const {},
    this.loaded = false,
    this.available = false,
  });

  factory PerformanceSnapshot.fromMap(Map<Object?, Object?> raw) {
    Map<String, Object?> section(Object? value) => value is Map
        ? {
            for (final entry in value.entries)
              if (entry.key is String) entry.key as String: entry.value,
          }
        : const {};
    return PerformanceSnapshot(
      sequence: (raw['sequence'] as num?)?.toInt() ?? 0,
      device: section(raw['device']),
      thermal: section(raw['thermal']),
      loaded: raw['device'] is Map,
      available: true,
    );
  }

  final int sequence;
  final Map<String, Object?> device;
  final Map<String, Object?> thermal;
  final bool loaded;
  final bool available;

  DeviceTier get tier => DeviceTier.values.asNameMap()[device['tier']] ?? DeviceTier.medium;
  bool get thermalLightweight => thermal['lightweight'] == true;

  Map<String, Object?> toMap() => {'available': available, 'loaded': loaded, 'device': device, 'thermal': thermal};
}

/// Screen refresh rate (Settings → Performance). Some systems cap third-party apps at 60Hz by default; once the app declares
/// If you manage the refresh rate yourself, the system shows the switch as "In-app settings" — so here you must actually give the user a
/// Selection, including "Follow system" to hand the decision back.
enum RefreshRateMode {
  /// Use the screen's highest refresh rate during animation, scrolling, and streaming output; hand control back to the system when stopped.
  auto,

  /// Always use the highest refresh rate.
  max,

  /// Does not declare a preference; determined entirely by the system refresh rate setting.
  system,
}

/// Null per-feature values mean "use the current profile". Defaults are never persisted.
class PerformancePrefs {
  const PerformancePrefs({
    this.mode = PerformanceMode.auto,
    this.blur,
    this.animations,
    this.fluid,
    this.progressiveBlur,
    this.textShimmer,
    this.textScramble,
    this.dynamicToolbar,
    this.refreshRate = RefreshRateMode.auto,
    this.frameCache = true,
    this.loaded = false,
  });

  final PerformanceMode mode;
  final bool? blur;
  final bool? animations;

  /// Fluid motion (see `AppMotion.fluid`).
  final bool? fluid;

  /// Progressive edge blur (see `AppMotion.progressiveBlur`).
  final bool? progressiveBlur;

  /// Shimmer on thinking and execution status text (see `AppMotion.textShimmer`).
  final bool? textShimmer;

  /// Titles and status transitions enter with character decoding (see `AppMotion.textScramble`, off by default).
  final bool? textScramble;

  /// Spring animation for showing and expanding the toolbar (see `AppMotion.dynamicToolbar`).
  final bool? dynamicToolbar;
  final RefreshRateMode refreshRate;

  /// HarmonyOS's engine holds back one frame to smooth rate changes, at slightly more touch
  /// delay. A switch because the difference can only be judged on a device.
  final bool frameCache;
  final bool loaded;

  /// Whether any per-effect override is active instead of following the profile.
  bool get hasEffectOverrides =>
      blur != null ||
      animations != null ||
      fluid != null ||
      progressiveBlur != null ||
      textShimmer != null ||
      textScramble != null ||
      dynamicToolbar != null;

  PerformancePrefs copyWith({
    PerformanceMode? mode,
    bool? blur,
    bool? animations,
    bool? fluid,
    bool? progressiveBlur,
    bool? textShimmer,
    bool? textScramble,
    bool? dynamicToolbar,
    RefreshRateMode? refreshRate,
    bool? frameCache,
    bool? loaded,
    bool resetEffects = false,
  }) => PerformancePrefs(
    mode: mode ?? this.mode,
    blur: resetEffects ? null : blur ?? this.blur,
    animations: resetEffects ? null : animations ?? this.animations,
    fluid: resetEffects ? null : fluid ?? this.fluid,
    progressiveBlur: resetEffects ? null : progressiveBlur ?? this.progressiveBlur,
    textShimmer: resetEffects ? null : textShimmer ?? this.textShimmer,
    textScramble: resetEffects ? null : textScramble ?? this.textScramble,
    dynamicToolbar: resetEffects ? null : dynamicToolbar ?? this.dynamicToolbar,
    refreshRate: refreshRate ?? this.refreshRate,
    frameCache: frameCache ?? this.frameCache,
    loaded: loaded ?? this.loaded,
  );
}

class PerformanceDefaults {
  const PerformanceDefaults({
    required this.lightweight,
    required this.blur,
    required this.reduceMotion,
    required this.fluidMotion,
    this.progressiveBlur = false,
    this.textShimmer = false,
    this.textScramble = false,
    this.dynamicToolbar = false,
    required this.petEnabled,
    required this.autoStartLocal,
    required this.recommendRemote,
  });

  factory PerformanceDefaults.resolve(PerformanceSnapshot snapshot, PerformancePrefs prefs) {
    final light =
        snapshot.thermalLightweight ||
        switch (prefs.mode) {
          PerformanceMode.auto => snapshot.tier == DeviceTier.low,
          PerformanceMode.full => false,
          PerformanceMode.light => true,
        };
    final blur = prefs.blur ?? !light;
    final reduceMotion = !(prefs.animations ?? !light);
    return PerformanceDefaults(
      lightweight: light,
      blur: blur,
      reduceMotion: reduceMotion,
      fluidMotion: !reduceMotion && (prefs.fluid ?? !light),
      progressiveBlur: blur && !reduceMotion && (prefs.progressiveBlur ?? !light),
      textShimmer: !reduceMotion && (prefs.textShimmer ?? !light),
      textScramble: !reduceMotion && (prefs.textScramble ?? false),
      dynamicToolbar: !reduceMotion && (prefs.dynamicToolbar ?? !light),
      petEnabled: !light,
      autoStartLocal: !light,
      recommendRemote: light || snapshot.tier == DeviceTier.low,
    );
  }

  final bool lightweight;
  final bool blur;
  final bool reduceMotion;

  /// Dynamic tier: animations are not off, and the user selected it or the current tier defaults to on (defaults off on low-end devices and when hot).
  final bool fluidMotion;

  /// Progressive edge blur: applies by level or override when neither blur nor motion is disabled.
  final bool progressiveBlur;

  /// Shimmer sweep for thinking and execution status text.
  final bool textShimmer;

  /// Character-decode entrance for title and status switches (off by default; preserves the original effect).
  final bool textScramble;

  /// Spring transition for popping out and expanding the toolbar.
  final bool dynamicToolbar;
  final bool petEnabled;
  final bool autoStartLocal;
  final bool recommendRemote;

  /// Reserved for 7b. No tier opts into extra background residency by default.
  bool get keepEngineInBackground => false;

  Map<String, Object?> toMap() => {
    'lightweight': lightweight,
    'blur': blur,
    'reduceMotion': reduceMotion,
    'fluidMotion': fluidMotion,
    'progressiveBlur': progressiveBlur,
    'textShimmer': textShimmer,
    'textScramble': textScramble,
    'dynamicToolbar': dynamicToolbar,
    'petEnabledDefault': petEnabled,
    'autoStartLocalDefault': autoStartLocal,
    'recommendRemote': recommendRemote,
    'keepEngineInBackgroundDefault': keepEngineInBackground,
  };
}
