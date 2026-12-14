// What the live stream says about a running turn that the transcript does not
// keep, i.e. how fast tokens are flowing right now (for the whale-tail
// indicator) and whether the context is being compacted. The token estimate
// follows DeepSeek's published rule of thumb (1 Chinese character ≈ 0.6
// token, 1 English character ≈ 0.3 token).

import 'dart:async';
import 'dart:math' as math;

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notify_state.dart' show appForegroundProvider;

/// Token estimate for streaming text: Chinese (including Japanese/Korean) characters × 0.6, other non-whitespace characters × 0.3.
///
/// The coefficient is an empirical value from DeepSeek docs; whitespace is not counted (the tokenizer mostly merges indentation and spaces into
/// adjacent tokens). Used only for speed measurement, not for billing.
double estimateTokens(String text) {
  var cjk = 0;
  var other = 0;
  for (final rune in text.runes) {
    if (rune <= 0x20 || rune == 0x3000) continue;
    if ((rune >= 0x3400 && rune <= 0x9FFF) ||
        (rune >= 0xF900 && rune <= 0xFAFF) ||
        (rune >= 0x3040 && rune <= 0x30FF) ||
        (rune >= 0xAC00 && rune <= 0xD7A3) ||
        (rune >= 0x20000 && rune <= 0x3FFFF)) {
      cjk++;
    } else {
      other++;
    }
  }
  return cjk * 0.6 + other * 0.3;
}

/// Output speed in the sliding window (tokens/sec).
///
/// Each increment comes in with the moment it was produced; speed = tokens within the window ÷ window length. Window
/// At the beginning (within [window] at the head of an output), calculate by actual elapsed time, but at least by
/// [minSpan] calculation, so the first chunk of text isn't divided by a few milliseconds. After the last chunk, silence longer than
/// [stallAfter] even if stopped (waiting for a tool, waiting for your confirmation), speed is 0.
class TokenRateMeter {
  TokenRateMeter({
    this.window = const Duration(milliseconds: 2500),
    this.minSpan = const Duration(milliseconds: 500),
    this.stallAfter = const Duration(milliseconds: 1200),
  });

  final Duration window;
  final Duration minSpan;
  final Duration stallAfter;

  final _samples = <({DateTime at, double tokens})>[];
  int _head = 0;
  double _tokenSum = 0;

  /// When this continuous output stretch started (if it paused for [stallAfter] in between, recompute).
  DateTime? _burstStart;

  /// Time when the last block arrived; null if none.
  DateTime? get lastAt => _head < _samples.length ? _samples.last.at : null;

  void add(DateTime at, double tokens) {
    if (tokens <= 0) return;
    final last = lastAt;
    if (last == null || at.difference(last) > stallAfter) _burstStart = at;
    // Out-of-order times (clock estimate moved) keep the list sorted enough:
    // a sample is never placed before the newest one.
    final when = last != null && at.isBefore(last) ? last : at;
    _samples.add((at: when, tokens: tokens));
    _tokenSum += tokens;
  }

  void clear() {
    _samples.clear();
    _head = 0;
    _tokenSum = 0;
    _burstStart = null;
  }

  /// Speed at [now]; 0 when stopped or no data.
  double rateAt(DateTime now) {
    final last = lastAt;
    if (last == null || now.difference(last) > stallAfter) return 0;
    final from = now.subtract(window);
    while (_head < _samples.length && _samples[_head].at.isBefore(from)) {
      _tokenSum -= _samples[_head].tokens;
      _head++;
    }
    if (_head >= _samples.length) {
      _samples.clear();
      _head = 0;
      _tokenSum = 0;
      return 0;
    }
    if (_head >= 64 && _head * 2 >= _samples.length) {
      _samples.removeRange(0, _head);
      _head = 0;
      var sum = 0.0;
      for (final s in _samples) {
        sum += s.tokens;
      }
      _tokenSum = sum;
    }
    final start = _burstStart != null && _burstStart!.isAfter(from) ? _burstStart! : from;
    final span = now.difference(start);
    final seconds = (span < minSpan ? minSpan : span).inMicroseconds / 1e6;
    return (_tokenSum > 0 ? _tokenSum : 0.0) / seconds;
  }
}

/// Speed → four levels for the whale tail, with hysteresis.
///
/// | Tier | Meaning | Enter | Exit |
/// |---|---|---|---|
/// | 1 | No token streaming (waiting for model's first token, running a tool, waiting for you) | — | — |
/// | 2 | Slow typing | > 0 | Stopped |
/// | 3 | Normal speed | ≥ 30 tok/s | < 24 |
/// | 4 | Blazing fast | ≥ 75 tok/s | < 60 |
///
/// Basis for the threshold: most DeepSeek official API output is from tens to just over a hundred tokens per second
/// (V4 Flash is faster, Pro and long thinking are slower); below 30, it visibly looks like "one character at a time
/// pop", above 75 it comes out in whole chunks. The exit threshold is 0.8× the entry threshold; when speed jitters around the threshold
/// No back-and-forth jumping; also each level stays for at least [minDwell], so the level won't change several times within a second.
class SpeedGauge {
  SpeedGauge({this.minDwell = const Duration(milliseconds: 900)});

  final Duration minDwell;

  static const enterAt = <int, double>{3: 30, 4: 75};
  static const exitRatio = 0.8;

  int _level = 1;
  DateTime? _changedAt;

  int get level => _level;

  /// Advance the tier by [tps] and return; [now] is only used to determine dwell time.
  int update(double tps, DateTime now) {
    final target = targetFor(tps, _level);
    if (target == _level) return _level;
    final changed = _changedAt;
    if (changed != null && now.difference(changed) < minDwell) return _level;
    _level = target;
    _changedAt = now;
    return _level;
  }

  void reset() {
    _level = 1;
    _changedAt = null;
  }

  /// Target level ignoring dwell time (pure function, for tests).
  static int targetFor(double tps, int current) {
    if (tps <= 0) return 1;
    var level = math.max(current, 2);
    while (level < 4 && tps >= enterAt[level + 1]!) {
      level++;
    }
    while (level > 2 && tps < enterAt[level]! * exitRatio) {
      level--;
    }
    return level;
  }
}

/// A session's real-time pulse: whale-tail tier, estimated speed, and whether context is being compacted.
///
/// [ChatController] hands each event to [observe]; the UI listens to it (gear or compression state
/// notify only when it changes). While tokens are streaming, recompute every [tick]; after stopping and returning to level 1, the timer
/// Stops by itself.
class RunPulse extends ChangeNotifier {
  RunPulse({
    DateTime Function()? clock,
    this.tick = const Duration(milliseconds: 250),
    TokenRateMeter? meter,
    SpeedGauge? gauge,
  }) : _clock = clock ?? DateTime.now,
       meter = meter ?? TokenRateMeter(),
       gauge = gauge ?? SpeedGauge();

  final DateTime Function() _clock;
  final Duration tick;
  final TokenRateMeter meter;
  final SpeedGauge gauge;

  Timer? _timer;
  bool _disposed = false;
  bool _samplingEnabled = true;

  /// The sequence number of the next chunk for each attempt (chunks replayed after reconnect are not counted again).
  final _nextIndex = <String, int>{};

  /// Tokens estimated for each attempt, to be calibrated when the usage block arrives.
  final _attemptEstimate = <String, double>{};

  /// Sliding calibration coefficient for usage ÷ estimate (per conversation; 1 when there is no usage).
  double _scale = 1;

  double _tps = 0;
  DateTime? _compactingSince;

  /// Whale tail level 1–4.
  int get level => gauge.level;

  /// Most recently calculated speed (tokens/sec, calibrated); 0 when stopped.
  double get tokensPerSecond => _tps;

  /// When compressing context, this is the start time (Host time).
  DateTime? get compactingSince => _compactingSince;

  /// [skew] is device clock minus Host clock; when known, blocks are counted by the time they were produced (network accumulated a batch
  /// arriving again won't be treated as a sudden burst); when unknown, count by arrival time.
  void observe(DshEvent event, {Duration? skew}) {
    switch (event) {
      case AssistantChunkEvent(:final attemptId, :final index, :final chunk):
        final next = _nextIndex[attemptId] ?? 0;
        if (index < next) return;
        _nextIndex[attemptId] = index + 1;
        _chunk(attemptId, chunk, event.time, skew);
      case AssistantStreamEnded(:final attemptId):
        _nextIndex.remove(attemptId);
        _attemptEstimate.remove(attemptId);
      case SessionSnapshotEvent(:final events, :final isResync):
        if (!isResync) {
          _nextIndex.clear();
          _attemptEstimate.clear();
        }
        _setCompacting(compactingAfter(events, _compactingSince, isResync));
      case SessionLogEvent():
        _setCompacting(compactingAfter([event], _compactingSince, true));
      default:
        break;
    }
  }

  void _chunk(String attempt, StreamChunk chunk, DateTime time, Duration? skew) {
    final text = switch (chunk) {
      TextDeltaChunk(:final text) => text,
      ReasoningDeltaChunk(:final text) => text,
      ToolCallDeltaChunk(:final argumentsDelta) => argumentsDelta,
      _ => null,
    };
    if (chunk is UsageChunk) {
      _calibrate(_attemptEstimate[attempt], chunk.usage.outputTokens);
      return;
    }
    if (text == null || text.isEmpty) return;
    final tokens = estimateTokens(text);
    if (tokens <= 0) return;
    _attemptEstimate[attempt] = (_attemptEstimate[attempt] ?? 0) + tokens;
    final now = _clock();
    final local = skew == null ? now : time.add(skew);
    meter.add(local.isAfter(now) ? now : local, tokens);
    _update();
    _ensureTimer();
  }

  /// Ease slowly toward the real usage when the estimate is too far off (only trust a sufficiently long stretch).
  void _calibrate(double? estimated, int actual) {
    if (estimated == null || estimated < 40 || actual <= 0) return;
    final ratio = (actual / estimated).clamp(0.4, 2.5);
    _scale = _scale * 0.5 + ratio * 0.5;
  }

  void _update() {
    final now = _clock();
    _tps = meter.rateAt(now) * _scale;
    final before = gauge.level;
    if (gauge.update(_tps, now) != before) _notify();
    if (gauge.level == 1 && meter.lastAt == null) _stopTimer();
  }

  /// One tick of the timer (called directly in tests).
  @visibleForTesting
  void tickNow() {
    _update();
    final last = meter.lastAt;
    final idle = gauge.level == 1 && (last == null || _clock().difference(last) > meter.stallAfter);
    if (idle) {
      meter.clear();
      _stopTimer();
    }
  }

  /// Pause only the display clock; event ingestion and usage calibration remain
  /// live. On resume, discard a stale rate before scheduling another tick.
  void setSamplingEnabled(bool enabled) {
    if (_disposed || enabled == _samplingEnabled) return;
    _samplingEnabled = enabled;
    if (!enabled) {
      _stopTimer();
      return;
    }
    tickNow();
    if (meter.lastAt != null) _ensureTimer();
  }

  void _ensureTimer() {
    if (_timer != null || _disposed || !_samplingEnabled) return;
    _timer = Timer.periodic(tick, (_) => tickNow());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _setCompacting(DateTime? since) {
    if (since == _compactingSince) return;
    _compactingSince = since;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTimer();
    super.dispose();
  }
}

/// Whether the context is still being compacted after reading [events]: after the last `compaction/start`
/// there is neither `compaction/end` nor `turn/end` (a half-open bracket left by a crash will be closed by the next
/// finished turn). When [merge] is false, compute from scratch (a new snapshot); otherwise continue from [current].
@visibleForTesting
DateTime? compactingAfter(Iterable<SessionLogEvent> events, DateTime? current, bool merge) {
  var since = merge ? current : null;
  for (final event in events) {
    switch (event.type) {
      case 'compaction/start':
        since = event.time;
      case 'compaction/end' || 'turn/end':
        since = null;
    }
  }
  return since;
}

/// One [RunPulse] per conversation; [ChatController] feeds the data, the activity bar reads it.
final runPulseProvider = Provider.autoDispose.family<RunPulse, String>((ref, sessionId) {
  final pulse = RunPulse();
  ref.listen(appForegroundProvider, (_, foreground) {
    pulse.setSamplingEnabled(foreground);
  }, fireImmediately: true);
  ref.onDispose(pulse.dispose);
  return pulse;
});
