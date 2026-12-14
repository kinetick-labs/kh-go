// Background images are decoded frame by frame: one decoder, animated images loop to the next frame according to frame duration, and only the current frame is kept at any time. The painter
// (the painter in lib/ui/theme/backdrop.dart) treats it as a repaint signal: a new frame only repaints, does not rebuild. Still image (theme pack
// background image) also goes through here: stop once a unique frame is resolved.
//
// Static images are decoded at the size the screen needs. Animated images cannot be: the engine ignores the target size when decoding animated images, every frame is at the original size, so
// Animated images that are too large are not played; only the first frame is used (FrameSource.maxSide).
//
// The same image at the same size shares one stream across the whole App (pictureFramesProvider): stop and release when nobody is watching; when the App goes to
// Pause in the background, resume playing when back. Just losing focus (tapping the other side in split screen, pulling down the notification shade) is still visible and doesn't stop. First frame
// Decode regardless of pause: a still image has only this frame.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../performance/refresh_rate.dart';

/// A picture file and how large its frames are decoded.
@immutable
class FrameSource {
  const FrameSource({
    required this.path,
    required this.coverWidth,
    required this.coverHeight,
    this.maxSide = 2048,
    this.loop = true,
    this.revision = 0,
  });

  final String path;

  /// The pixels a still has to cover: it is decoded no larger than that takes, and never larger
  /// than the file.
  final int coverWidth;
  final int coverHeight;

  /// A still's long side at most. An animation's frames come at their own size whatever is
  /// asked, so one longer than this shows its first frame only.
  final int maxSide;

  /// An animation plays. False: its first frame only.
  final bool loop;

  /// Changes when the file at [path] does.
  final int revision;

  /// The size a [width] × [height] picture is decoded at.
  ui.TargetImageSize target(int width, int height) {
    final cover = math.max(coverWidth / width, coverHeight / height);
    final scale = math.min(1.0, math.min(cover, maxSide / math.max(width, height)));
    return ui.TargetImageSize(
      width: math.max(1, (width * scale).round()),
      height: math.max(1, (height * scale).round()),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FrameSource &&
      other.path == path &&
      other.coverWidth == coverWidth &&
      other.coverHeight == coverHeight &&
      other.maxSide == maxSide &&
      other.loop == loop &&
      other.revision == revision;

  @override
  int get hashCode => Object.hash(path, coverWidth, coverHeight, maxSide, loop, revision);
}

/// One picture's frames, one at a time: [value] is the frame to draw now (null until the first
/// is decoded, and when the picture can't be read). It owns the frame; whoever draws it reads
/// [value] as it paints and keeps nothing.
class FrameLoop extends ChangeNotifier implements ValueListenable<ui.Image?> {
  FrameLoop(this._open, {this.loop = true, this.maxSide}) {
    unawaited(_advance());
  }

  final Future<ui.Codec> Function() _open;

  /// An animation plays. False: its first frame only.
  final bool loop;

  /// An animation with frames longer than this on a side doesn't play either.
  final int? maxSide;

  /// 30 frames a second at most.
  static const minInterval = Duration(milliseconds: 33);

  /// A frame that says 0 (GIFs do) stays this long.
  static const unsetInterval = Duration(milliseconds: 100);

  /// How long a frame of [duration] stays up.
  static Duration intervalFor(Duration duration) {
    if (duration <= Duration.zero) return unsetInterval;
    return duration < minInterval ? minInterval : duration;
  }

  ui.Image? _frame;
  ui.Codec? _codec;
  Timer? _timer;
  bool _playing = false;
  bool _decoding = false;
  bool _done = false;
  bool _disposed = false;

  @override
  ui.Image? get value => _frame;

  /// No other frame is coming: a still, or an animation that doesn't play, with its frame up;
  /// or a picture that can't be read ([value] stays null).
  bool get settled => _done;

  /// Decoding the next frame when the current one's time is up. Off: the frame up stays (the
  /// first one is decoded all the same: a still is nothing else).
  bool get playing => _playing;
  set playing(bool value) {
    if (_disposed || value == _playing) return;
    _playing = value;
    if (value) {
      unawaited(_advance());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> _advance() async {
    _timer = null;
    if (_decoding || _done || _disposed || (_frame != null && !_playing)) return;
    _decoding = true;
    final clock = Stopwatch()..start();
    try {
      final codec = _codec ??= await _open();
      final next = await codec.getNextFrame();
      if (_disposed) {
        next.image.dispose();
        return;
      }
      final last = _frame;
      _frame = next.image;
      final side = math.max(next.image.width, next.image.height);
      _done = !loop || codec.frameCount < 2 || (maxSide != null && side > maxSide!);
      if (!_done && last != null) RefreshRateService.instance.markPassiveFrame();
      notifyListeners();
      // What was drawn with it keeps the pixels alive; the handle goes now.
      last?.dispose();
      if (!_done && _playing) {
        // The decode's own time comes off the wait, so a slow decoder doesn't slow the picture.
        final wait = intervalFor(next.duration) - clock.elapsed;
        _timer = Timer(wait.isNegative ? Duration.zero : wait, () => unawaited(_advance()));
      }
    } catch (error) {
      debugPrint('frames: unreadable: $error');
      _done = true;
      // Whoever waits for a frame learns that none is coming.
      if (!_disposed) notifyListeners();
    } finally {
      _decoding = false;
      if (_done || _disposed) {
        _codec?.dispose();
        _codec = null;
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    // A decode in flight lets go of the codec itself.
    if (!_decoding) {
      _codec?.dispose();
      _codec = null;
    }
    _frame?.dispose();
    _frame = null;
    super.dispose();
  }
}

/// [source]'s file, opened at its decode size.
Future<ui.Codec> openFrames(FrameSource source) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(source.path);
  return ui.instantiateImageCodecWithSize(buffer, getTargetSize: source.target);
}

/// The frames of a [FrameSource]: one decoder for everything that shows it, let go when nothing
/// does, paused while the app is in the background.
final pictureFramesProvider = Provider.autoDispose.family<FrameLoop, FrameSource>((ref, source) {
  final frames = FrameLoop(() => openFrames(source), loop: source.loop, maxSide: source.maxSide);
  final lifecycle = AppLifecycleListener(onStateChange: (state) => frames.playing = _onScreen(state));
  ref.onDispose(() {
    lifecycle.dispose();
    frames.dispose();
  });
  frames.playing = _onScreen(WidgetsBinding.instance.lifecycleState);
  return frames;
});

/// Inactive is still on screen: the other half of a split screen has the focus, or the
/// notification shade is down.
bool _onScreen(AppLifecycleState? state) =>
    state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
