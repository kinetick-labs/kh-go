// The live "what is happening now" pill above the composer while a turn runs
// (layer 1 of the run information): live status, the model's `⏵` narration,
// rotating copy and easter eggs (see activity_copy.dart), and the turn clock.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../feel/feel.dart';
import '../../../l10n/l10n.dart';
import '../../../state/android_features.dart';
import '../../../state/chat_state.dart';
import '../../../state/run_pulse.dart';
import '../../common/fluid_bits.dart';
import '../../common/text_shimmer.dart';
import '../../pets/pet_perch.dart';
import '../../theme/theme.dart';
import '../activity_copy.dart';
import '../dock/dock_pill.dart';
import '../run_info.dart';
import 'live_clock.dart';
import 'whale_tail.dart';

/// While generating, a glass capsule right above the input bar: whale tail (swim speed = character output speed) + what it is doing now
/// what + a one-line self-description or fun caption + this turn's elapsed time; when there are to-dos, the right end shows progress. Tap to see this turn's
/// Trace; a long press for a few seconds switches to this step's duration and estimated speed.
///
/// ```
/// ( 🐋 run flutter test test/auth 0:19 │ progress 3/5 ▰▰▰▱▱)
/// ( 🐋 Thinking brain is smoking 0:07)
/// ```
///
/// Only subscribes to the result of [runActivityOf] (no rebuild when values are equal) and [RunPulse] (gear change, compression
/// Notify only at start and end); ticking seconds and copy rotation rebuild only the text segment.
class ActivityStripSlot extends ConsumerStatefulWidget {
  const ActivityStripSlot({super.key, required this.sessionId, this.onTap, this.todoProgress = true});

  final String sessionId;
  final VoidCallback? onTap;

  /// See [ActivityStrip.todoProgress].
  final bool todoProgress;

  @override
  ConsumerState<ActivityStripSlot> createState() => _ActivityStripSlotState();
}

/// When it appears, the pill rises from behind the input bar; when it collapses, it sinks back: the slot height follows the animation (the list's
/// bottom margin changes accordingly), and the pill itself is always drawn whole, never clipped or faded. The lower half exposed outside the slot
/// is covered by the input bar drawn later; through its frosted glass you only see a blur, and it won't overlap with the messages behind
/// Text overlaps, and there are no hard edges from clipping.
class _ActivityStripSlotState extends ConsumerState<ActivityStripSlot> with SingleTickerProviderStateMixin {
  late final AnimationController _rise = AnimationController(vsync: this, duration: AppMotion.standard)
    ..addStatusListener(_onStatus);
  // Sinking decelerates too (not the rise played backwards), in step with
  // the reply actions and new rows that grow while it sinks.
  late final CurvedAnimation _height = CurvedAnimation(
    parent: _rise,
    curve: AppMotion.std,
    reverseCurve: AppMotion.std.flipped,
  );

  /// The last activity shown, kept on screen while the strip sinks away.
  RunActivity? _last;
  int _lastLevel = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rise.duration = AppMotion.of(context, AppMotion.standard);
  }

  @override
  void dispose() {
    _height.dispose();
    _rise.dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed) return;
    // May fire inside build (no animations: sinking ends at once).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _rise.isDismissed) setState(() => _last = null);
    });
  }

  /// Starts rising / sinking right away, from build: its clock then counts
  /// from this frame, like the reply actions and the "Sending" line that
  /// start in didUpdateWidget, so they all move in step.
  void _drive(bool visible) {
    final status = _rise.status;
    final going = visible
        ? status != AnimationStatus.forward && status != AnimationStatus.completed
        : status != AnimationStatus.reverse && status != AnimationStatus.dismissed;
    if (!going) return;
    visible ? _rise.forward() : _rise.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final sessionId = widget.sessionId;
    final activity = ref.watch(runActivityProvider(sessionId));
    final pulse = ref.watch(runPulseProvider(sessionId));
    final operatingSystem = ref.watch(operatingSystemProvider);
    return ListenableBuilder(
      listenable: pulse,
      builder: (context, _) {
        final compacting = pulse.compactingSince;
        final shown = compacting != null ? compactionActivity(ref.read(chatProvider(sessionId)), compacting) : activity;
        if (shown != null) {
          _last = shown;
          // Slowest level while waiting for you (0), but never stops.
          _lastLevel = shown.waiting || shown.kind == ActivityKind.stopping ? 0 : pulse.level;
        }
        _drive(shown != null);
        final strip = _last;
        if (strip == null) return const SizedBox(width: double.infinity);
        // The chat page's pet stands on the strip: one mascot a screen, so
        // the whale tail steps aside while it does.
        final perches = PetPerchScope.maybeOf(context);
        return AnimatedBuilder(
          animation: _height,
          builder: (context, child) => Align(alignment: Alignment.topCenter, heightFactor: _height.value, child: child),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: PetPerch(
              kind: PerchKind.strip,
              active: shown != null,
              child: DockCardFace(
                stadium: true,
                child: ValueListenableBuilder<PerchKind?>(
                  valueListenable: perches?.occupied ?? _noPet,
                  builder: (context, occupied, _) => ActivityStrip(
                    activity: strip,
                    speedLevel: _lastLevel,
                    tokensPerSecond: () => pulse.tokensPerSecond,
                    onTap: shown == null ? null : widget.onTap,
                    todoProgress: widget.todoProgress,
                    whale: occupied != PerchKind.strip,
                    operatingSystem: operatingSystem,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Outside a pet stage nothing ever stands on the strip.
final _noPet = ValueNotifier<PerchKind?>(null);

class ActivityStrip extends StatefulWidget {
  const ActivityStrip({
    super.key,
    required this.activity,
    this.speedLevel = 1,
    this.tokensPerSecond,
    this.onTap,
    this.whaleColor,
    this.todoProgress = true,
    this.whale = true,
    this.operatingSystem,
  });

  final RunActivity activity;

  /// Whale tail level: 0 waiting for you, 1–4 see [SpeedGauge] (see [WhaleTail]).
  final int speedLevel;

  /// Read the current estimated speed once on long press.
  final double Function()? tokensPerSecond;
  final VoidCallback? onTap;

  /// Whale tail color; defaults to DeepSeek blue (brightened in dark mode), and is a warning color while waiting for you.
  final Color? whaleColor;

  /// The to-do progress at the right end; turn it off when there's a to-do bar above the chat page, so it isn't said twice.
  final bool todoProgress;

  /// The whale tail at the left end. It collapses when the pet stands on the pill (the space is removed too, with equal left and right padding).
  final bool whale;

  /// Current running platform (`operatingSystemProvider`), used to mix in platform-specific tips.
  final String? operatingSystem;

  /// How long the stats show after a long press.
  static const statsFor = Duration(seconds: 4);

  @override
  State<ActivityStrip> createState() => _ActivityStripState();
}

class _ActivityStripState extends State<ActivityStrip> {
  Timer? _statsTimer;

  @override
  void dispose() {
    _statsTimer?.cancel();
    super.dispose();
  }

  void _showStats() {
    Feel.tick();
    _statsTimer?.cancel();
    _statsTimer = Timer(ActivityStrip.statsFor, () {
      if (mounted) setState(() => _statsTimer = null);
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final a = widget.activity;
    final whale = widget.whaleColor ?? (a.waiting ? dsh.warning : whaleColorFor(theme.brightness));

    return Semantics(
      button: widget.onTap != null,
      label: '${a.title} ${a.detail}',
      onTapHint: l10n.chatViewTurnTrace,
      onTap: widget.onTap,
      onLongPress: _showStats,
      excludeSemantics: true,
      child: GlassSurface(
        tier: GlassTier.chrome,
        stadium: true,
        // One backdrop sample with the deck's other bars (chat page).
        grouped: true,
        onTap: widget.onTap,
        onLongPress: _showStats,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: widget.whale ? 1 : 0),
            duration: AppMotion.of(context, AppMotion.standard),
            curve: AppMotion.std,
            builder: (context, t, _) => Padding(
              // 9 + whale: the tail's own air makes up the difference; without
              // it both ends are 14.
              padding: EdgeInsets.fromLTRB(14 - 5 * t, 6, 14, 6),
              child: Row(
                children: [
                  if (t > 0)
                    ClipRect(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: t,
                        child: Opacity(
                          opacity: t,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Its own layer: the whale tail animates every frame without forcing the rest of the glass content to redraw.
                              RepaintBoundary(
                                child: WhaleTail(level: widget.speedLevel, color: whale, height: 20),
                              ),
                              const SizedBox(width: 6),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: LiveElapsed(
                      since: a.turnStart ?? a.since,
                      skew: a.skew,
                      builder: (context, elapsed) => _Line(
                        activity: a,
                        elapsed: elapsed,
                        stats: _statsTimer == null ? null : _stats(a, widget.tokensPerSecond?.call() ?? 0),
                        operatingSystem: widget.operatingSystem,
                      ),
                    ),
                  ),
                  if (widget.todoProgress && a.todoTotal > 0) ...[
                    Container(
                      width: 0.5,
                      height: 14,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: theme.colorScheme.outlineVariant,
                    ),
                    TodoProgress(done: a.todoDone, total: a.todoTotal),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// During the few seconds of long-press: how long this step has taken + estimated output speed.
  static String _stats(RunActivity a, double tps) {
    final since = a.since;
    final step = since == null ? null : formatClock(LiveElapsed.elapsedSince(since, a.skew));
    final speed = tps >= 1 ? appL10n.chatTokensPerSecond(tps.round()) : appL10n.chatNoTokensStreaming;
    return [if (step != null) appL10n.chatCurrentStep(step), speed].join(' · ');
  }
}

/// Title + second paragraph (tool goal / self-description / copy / stats) + time taken for this turn.
class _Line extends StatelessWidget {
  const _Line({required this.activity, required this.elapsed, this.stats, this.operatingSystem});

  final RunActivity activity;
  final Duration? elapsed;
  final String? stats;
  final String? operatingSystem;

  // Leave the transition unkeyed so AnimatedSwitcher assigns each fade its own key.
  // The same activity can return while an older copy is still fading out.
  static Widget _fade(Widget child, Animation<double> animation) => FadeTransition(opacity: animation, child: child);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final a = activity;

    // Three tiers: what (title, onSurface 600) › on what (detail, secondary)
    // › colour (narration secondary, fun copy and the clock tertiary).
    final flavor = stats != null ? null : activityFlavor(a, runClock(), operatingSystem: operatingSystem);
    final secondary = colors.onSurfaceVariant;
    final body = theme.textTheme.bodySmall?.copyWith(height: 1.3);
    final spans = <TextSpan>[
      if (stats != null)
        TextSpan(
          text: stats,
          style: body?.copyWith(color: secondary),
        )
      else ...[
        if (a.detail.isNotEmpty)
          TextSpan(
            text: a.detail,
            style: a.detailIsCode
                ? AppType.mono(size: 12, color: secondary, height: 1.3)
                : body?.copyWith(color: secondary),
          ),
        if (flavor != null)
          TextSpan(
            text: a.detail.isNotEmpty ? ' · ${flavor.text}' : flavor.text,
            style: body?.copyWith(
              color: flavor.source == FlavorSource.narration && a.detail.isEmpty ? secondary : dsh.textTertiary,
            ),
          ),
      ],
    ];
    final second = spans.map((s) => s.text).join();

    final titleStyle = theme.textTheme.labelMedium?.copyWith(
      color: a.waiting ? dsh.warning : colors.onSurface,
      height: 1.3,
    );
    final clockStyle = AppType.tabular(
      theme.textTheme.labelSmall!.copyWith(fontSize: 12, color: a.waiting ? dsh.warning : dsh.textTertiary),
    );

    return Row(
      children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.quick),
            transitionBuilder: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
                ? _fade
                : AnimatedSwitcher.defaultTransitionBuilder,
            layoutBuilder: (current, previous) =>
                Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
            child: Row(
              key: ValueKey('${a.title}\u0000$second'),
              children: [
                TextShimmer(a.title, style: titleStyle, active: !a.waiting),
                if (second.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text.rich(
                      TextSpan(children: spans),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (elapsed != null) ...[const SizedBox(width: 8), Text(formatClock(elapsed!), style: clockStyle)],
      ],
    );
  }
}

/// `progress 3/5` + a 3dp thin bar.
class TodoProgress extends StatelessWidget {
  const TodoProgress({super.key, required this.done, required this.total, this.barWidth = 30, this.showLabel = true});

  final int done;
  final int total;
  final double barWidth;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final fraction = total == 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    final duration = AppMotion.of(context, AppMotion.standard);
    final barColor = fraction >= 1 ? dsh.success : colors.primary;
    return Semantics(
      label: l10n.chatTodoProgress(done, total),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RollingCount(
            showLabel ? l10n.chatProgress(done, total) : '$done/$total',
            style: AppType.tabular(theme.textTheme.labelSmall!.copyWith(fontSize: 12, color: dsh.textTertiary)),
          ),
          const SizedBox(width: 7),
          Container(
            width: barWidth,
            height: 3,
            alignment: Alignment.centerLeft,
            decoration: ShapeDecoration(color: colors.onSurface.withValues(alpha: 0.10), shape: const StadiumBorder()),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: fraction),
              duration: duration,
              curve: AppMotion.std,
              builder: (context, value, _) => FractionallySizedBox(
                widthFactor: value,
                child: AnimatedContainer(
                  duration: duration,
                  curve: AppMotion.std,
                  height: 3,
                  decoration: ShapeDecoration(color: barColor, shape: const StadiumBorder()),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
