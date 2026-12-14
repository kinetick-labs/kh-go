// Portions derived from Libraries.dev Voice (https://github.com/Jakubantalik/Libraries.dev), MIT, Copyright (c) 2026 Jakub Antalik. See THIRD_PARTY_NOTICES.md.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../theme/motion.dart';
import 'voice_driver.dart';
import 'voice_painter.dart';
import 'voice_style.dart';

export 'voice_driver.dart' show VoiceBeamMotion, VoiceLevelScale;
export 'voice_style.dart' show VoiceBandColors, VoiceBeamColorVariant, VoiceBeamType;

/// Colored light that rises from the bottom edge with the voice (Libraries.dev's Voice / `voice-glow`).
///
/// The light is centered along the bottom edge of [child], rising, widening, and spreading with [level].
///
/// - Input field dictation: `type: standard`, [level] receives the dictation volume.
/// - Bottom of the call page: `type: mobile`, uses microphone volume while listening and read-aloud volume while she speaks —
///   When changing audio source, replace [levelScale] as well.
///
/// The author's MIT package does not have the "processing" left-right sweep (that's Libraries Pro's); it only has
/// Underlying [motion]: gather light into a beam and place it somewhere.
/// The light is drawn above [child] and below [foreground]: put text and buttons that must stay clear into
/// [foreground] (the author's approach is to give them `z-index: 5`). Just by [borderRadius]
/// Clipped to rounded corners; [child] itself is not clipped.
///
/// Volume is supplied from outside; the component does not touch the microphone. Read [level] once per frame; it does not cause an outer rebuild.
/// No loops when the system asks to reduce motion: no breathing, no flowing; only on [level] or [motion]
/// Switch a frame when it changes (light is just a volume meter; volume is still shown).
class VoiceBeam extends StatefulWidget {
  const VoiceBeam({
    super.key,
    required this.child,
    this.foreground,
    this.type = VoiceBeamType.standard,
    this.level,
    this.levelScale = VoiceLevelScale.linear,
    this.motion,
    this.active = true,
    this.paused = false,
    this.colorVariant,
    this.colors,
    this.bandColors,
    this.theme,
    this.borderRadius = 16,
    this.scale,
    this.sensitivity = 3.1,
    this.threshold = 0.015,
    this.attack = 0.325,
    this.release = 0.86,
    this.idle,
    this.breatheDuration = 5.2,
    this.bands = true,
    this.reach,
    this.spread,
    this.flow,
    this.bend,
    this.bandStrength,
    this.bandWidth,
    this.glowSize,
    this.strength,
    this.brightness,
    this.saturation,
    this.staticColors = false,
    this.hueRange,
    this.hueDuration,
  });

  /// What's under the light (host background color, border). Determines the component's size.
  final Widget child;

  /// Things above the glow: text, buttons. Fill the size of [child].
  final Widget? foreground;

  /// Host type: input field, recording capsule, bottom of full phone screen.
  final VoiceBeamType type;

  /// Volume from 0–1, read once per frame. See [levelScale] for how to interpret this value.
  final ValueListenable<double>? level;

  /// What scale [level] is on: the system recognizer's 0–1 uses [VoiceLevelScale.linear];
  /// Call capture uses [VoiceLevelScale.callCapture]; read-aloud playback and cloud dictation recording use
  /// [VoiceLevelScale.playback]。
  final VoiceLevelScale levelScale;

  /// The light's large-scale pose, read once per frame (the author's `motion`); if absent, it is sound-driven light.
  final ValueListenable<VoiceBeamMotion>? motion;

  /// Fades out when turned off (0.5 s), fades in when turned on (0.6 s); stops rendering after the fade.
  final bool active;

  /// Freeze on the current frame; do not fade out.
  final bool paused;

  /// One of the author's eight palettes; if not provided, follow the theme color (primary and adjacent hues, with saturation lowered).
  final VoiceBeamColorVariant? colorVariant;

  /// The colors of its own seven light blobs, center first, then in pairs outward; missing positions come from the palette.
  final List<Color>? colors;

  /// The color of the light band; when omitted, follows [colorVariant]: theme palettes use the theme hue, author palettes use the author's.
  final VoiceBandColors? bandColors;

  /// Tuned for dark or light backgrounds; if omitted, follows `Theme.of(context).brightness`.
  final Brightness? theme;

  /// Corner radius of [child]; light is clipped and bends according to it.
  final double borderRadius;

  /// Overall size; all pixel dimensions are multiplied together. The author tuned it for an input box about 371 wide; when narrower, pass
  /// `min(1, width / 371)`. If not provided, use the type's (`mobile` 1.25, `pill` 0.45).
  final double? scale;

  /// Input gain; applies only to volume on the dBFS scale.
  final double sensitivity;

  /// Noise gate, 0–1: below it counts as quiet.
  final double threshold;

  /// Seconds for rising.
  final double attack;

  /// Seconds for falling back.
  final double release;

  /// Breathing presence when quiet, 0–1; 0 means completely invisible when quiet.
  final double? idle;

  /// Breathing period in seconds.
  final double breatheDuration;

  /// The low / mid / high bands each drive different light blobs (synthesized from volume when there's no spectrum).
  final bool bands;

  /// Multiple of the resting height when at full volume.
  final double? reach;

  /// How much wider at full volume (ratio of resting width).
  final double? spread;

  /// Speed at which colors flow to the side while speaking, px/s; negative flows left, 0 does not flow.
  final double? flow;

  /// How many px the top edge of the full-volume light arches up in the middle.
  final double? bend;

  /// Opacity of the light band; 0 hides it.
  final double? bandStrength;

  /// Thickness of the light band.
  final double? bandWidth;

  /// Multiplier for the glow blur radius.
  final double? glowSize;

  /// Overall strength, 0–1.
  final double? strength;

  /// Light brightness multiplier.
  final double? brightness;

  /// Light saturation multiplier.
  final double? saturation;

  /// Disable the slow hue drift.
  final bool staticColors;

  /// Hue drift amplitude, in degrees.
  final double? hueRange;

  /// Hue drift period, in seconds.
  final double? hueDuration;

  @override
  State<VoiceBeam> createState() => _VoiceBeamState();
}

class _VoiceBeamState extends State<VoiceBeam> with SingleTickerProviderStateMixin {
  final _engine = VoiceGlowEngine();
  final _renderer = VoiceGlowRenderer();
  final _repaint = _Repaint();
  late final Ticker _ticker = createTicker(_tick);
  late VoiceGlowConfig _config;
  Duration? _last;
  bool _reduced = false;
  ValueListenable<double>? _levelHeard;
  ValueListenable<VoiceBeamMotion>? _motionHeard;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = AppMotion.reduced(context);
    _config = _resolve();
    _sync();
  }

  @override
  void didUpdateWidget(VoiceBeam oldWidget) {
    super.didUpdateWidget(oldWidget);
    _config = _resolve();
    _sync();
  }

  VoiceGlowConfig _resolve() {
    final theme = Theme.of(context);
    final w = widget;
    return VoiceGlowConfig.resolve(
      type: w.type,
      dark: (w.theme ?? theme.brightness) == Brightness.dark,
      scheme: theme.colorScheme,
      colorVariant: w.colorVariant,
      colors: w.colors,
      bandColors: w.bandColors,
      radius: w.borderRadius,
      levelScale: w.levelScale,
      sensitivity: w.sensitivity,
      threshold: w.threshold,
      attack: w.attack,
      release: w.release,
      breatheDuration: w.breatheDuration,
      bands: w.bands,
      scale: w.scale,
      glowSize: w.glowSize,
      idle: w.idle,
      reach: w.reach,
      spread: w.spread,
      flow: w.flow,
      bend: w.bend,
      bandStrength: w.bandStrength,
      bandWidth: w.bandWidth,
      strength: w.strength,
      brightness: w.brightness,
      saturation: w.saturation,
      staticColors: w.staticColors,
      hueRange: w.hueRange,
      hueDuration: w.hueDuration,
      reducedMotion: _reduced,
    );
  }

  /// Runs the ticker while something moves: active and not paused, or
  /// fading out. Reduced motion never runs it; it redraws a still frame
  /// whenever the level or the motion changes instead.
  void _sync() {
    final level = _reduced ? widget.level : null;
    if (!identical(level, _levelHeard)) {
      _levelHeard?.removeListener(_still);
      _levelHeard = level?..addListener(_still);
    }
    final motion = _reduced ? widget.motion : null;
    if (!identical(motion, _motionHeard)) {
      _motionHeard?.removeListener(_still);
      _motionHeard = motion?..addListener(_still);
    }
    if (_reduced) {
      if (_ticker.isActive) _ticker.stop();
      _still();
      return;
    }
    final run = widget.active ? !widget.paused : _engine.visible;
    if (run && !_ticker.isActive) {
      _last = null;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _still() {
    _engine.still(
      _config,
      input: widget.level?.value ?? 0,
      motion: widget.motion?.value ?? VoiceBeamMotion.rest,
      active: widget.active,
    );
    _repaint.notify();
  }

  void _tick(Duration elapsed) {
    final last = _last;
    _last = elapsed;
    final dt = last == null ? 1 / 60 : ((elapsed - last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _engine.step(
      _config,
      dt: dt,
      input: widget.level?.value ?? 0,
      motion: widget.motion?.value ?? VoiceBeamMotion.rest,
      active: widget.active,
      frozen: widget.paused,
    );
    _repaint.notify();
    if (!widget.active && !_engine.visible) _ticker.stop();
  }

  @override
  void dispose() {
    _levelHeard?.removeListener(_still);
    _motionHeard?.removeListener(_still);
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: VoiceGlowPainter(renderer: _renderer, engine: _engine, config: _config, repaint: _repaint),
              ),
            ),
          ),
        ),
        if (widget.foreground case final foreground?) Positioned.fill(child: foreground),
      ],
    );
  }
}

class _Repaint extends ChangeNotifier {
  void notify() => notifyListeners();
}
