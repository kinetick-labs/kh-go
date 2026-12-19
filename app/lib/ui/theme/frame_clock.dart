import 'dart:io' show Platform;

import 'package:flutter/services.dart' show BinaryMessenger;
import 'package:flutter/widgets.dart';

import '../../clipboard/paste_button_messenger.dart';
import '../../desktop/channels.dart';
import '../../desktop/platform.dart';
import '../../desktop/wheel_glide.dart';

/// Animation clock prevents frame skips.
///
/// Animation follows wall-clock time: if one frame stalls for 150ms (first layout of a new page, shader compilation), the next animation frame will
/// Jumping straight to halfway swallows the beginning entirely and looks like a "stutter". Here the clock advances at most per frame
/// [maxStep]: after a stutter, the animation continues from where it got stuck; it just arrives a little later and no longer jumps.
///
/// Applies to all animations in the App and has almost no overhead itself. When it stays below 30 fps, animations slow down a bit instead of
/// Dropped frames skip ahead. [maxStep] is an absolute duration, not calculated by screen refresh rate: on a 120Hz screen running at 60 fps it won't slow down.
///
/// Only changes the time seen by animations: `Timer`, `DateTime`, and pointer-event timestamps are unaffected.
class FrameClock {
  FrameClock({this.maxStep = const Duration(milliseconds: 34)});

  /// the one used by [SteadyFrameBinding]; `lib/app.dart` sets [enabled] according to the motion effects toggle.
  static final instance = FrameClock();

  final Duration maxStep;

  /// Once off, no new skipped amount accumulates; already skipped amounts continue to be deducted, and time does not jump backward or forward.
  bool enabled = false;

  Duration? _last;
  Duration _skipped = Duration.zero;

  /// Convert a frame's raw timestamp to the timestamp seen by the animation.
  Duration adjust(Duration raw) {
    final last = _last;
    _last = raw;
    if (enabled && last != null) {
      final step = raw - last;
      if (step > maxStep) _skipped += step - maxStep;
    }
    return raw - _skipped;
  }

  @visibleForTesting
  void reset() {
    _last = null;
    _skipped = Duration.zero;
    enabled = false;
  }
}

/// Wire [FrameClock] into frame scheduling. It must be created before any other binding, and only once.
class SteadyFrameBinding extends WidgetsFlutterBinding {
  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    super.handleBeginFrame(rawTimeStamp == null ? null : FrameClock.instance.adjust(rawTimeStamp));
  }

  /// On a computer a wheel's notches are played out over a few frames (wheel_glide.dart).
  late final WheelGlide? _wheel = isDesktop ? WheelGlide(send: super.handlePointerEvent) : null;

  @override
  void handlePointerEvent(PointerEvent event) {
    if (_wheel?.take(event) ?? false) return;
    super.handlePointerEvent(event);
  }

  @override
  BinaryMessenger createBinaryMessenger() =>
      withDesktopChannels(clipboardMessengerFor(Platform.operatingSystem, super.createBinaryMessenger()));
}
