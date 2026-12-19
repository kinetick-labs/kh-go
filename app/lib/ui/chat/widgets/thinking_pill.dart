// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'dart:async';
import 'dart:math' as math;

import 'package:dsh_client/dsh_client.dart' show CotTranslationLimits;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../feel/feel.dart';
import '../../../l10n/l10n.dart';
import '../../../state/cot_translation_state.dart';
import '../../../state/sessions_state.dart';
import '../../common/edge_fade.dart';
import '../../common/expand_reveal.dart';
import '../../common/pressable.dart';
import '../../common/smooth_size.dart';
import '../../common/text_shimmer.dart';
import '../../common/think_glyph.dart';
import '../../engine_settings/engine_settings_page.dart' show openSettingsPage;
import '../../fx/orbs/thinking_orb.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import '../render/markdown_body.dart';
import 'stream_pacer.dart';
import 'stream_row.dart';

/// Thinking process: **a row with the same anatomy as a tool row**.
///
/// ```
/// ⚛ Thinking ⌄   ← the orbit is spinning, below is the live window
/// │ A passage being written, naturally wrapped, moving up line by line ← at most three lines, following only the newest text
/// ⚛ Thinking · the user wants to collapse tool calls...          ⌄   ← collapses after finishing: previews the first line of the full text
/// │ Full text (secondary layout)
/// ```
///
/// During streaming thinking, below is a **continuous text of at most three lines**: it follows the latest written characters; once full
/// One line gently slides up by one line, with fixed height, so the list doesn't jump because thinking grew a few lines. Tapping this line
/// Expand full text; tap again to collapse to three lines. After a turn ends, full text manually expanded also collapses automatically.
///
/// The live window and full text **share the same slot**: only one piece of content exists at a time, so switching does not leave one segment
/// Fade-out and a fade-in segment overlapping.
///
/// The glyph block is brand blue (thinking is DeepSeek's brand moment); everything else uses the process row's secondary color.
///
/// The inline preview when collapsed follows the official Web: after completion, take the first line of the full text, stripping `**`. Expanding is
/// Markdown for secondary typography.
///
/// When the engine has the 'machine translation of reasoning' plugin enabled, an extra 'Translate' button appears above the expanded full text:
/// The translation replaces the original in place; at any time use "View original" to switch back (the behavior of the official cot-translation).
/// DeepSeek brand blue (same color as the whale tail).
const _brandBlue = Color(0xFF4D6BFE);

class ThinkingPill extends StatefulWidget {
  const ThinkingPill({
    super.key,
    required this.reasoning,
    this.active = false,
    this.streaming = false,
    this.growIn = false,
    this.meta,
  });

  final String reasoning;

  /// Shown after the label, as a role-play shows how long it has thought.
  final Widget? meta;

  /// The model is still thinking at this moment (streaming and body text hasn't started).
  final bool active;

  /// This reply is still streaming: when the turn ends (streaming ends), collapse the expanded full text.
  final bool streaming;

  /// Appears after the three waiting dots: the three-line live window grows from 0 rather than appearing in one frame—
  /// The three dots already take up this row's height; the window can't reserve it in advance.
  final bool growIn;

  @override
  State<ThinkingPill> createState() => _ThinkingPillState();
}

/// One-line preview when collapsed (official ReasoningRow rules): first line of the full text, with `**` removed.
String thinkingPreview(String text) => _firstLine(text).replaceAll('**', '').trim();

String _firstLine(String text) {
  final trimmed = text.trimLeft();
  final newline = trimmed.indexOf('\n');
  return newline == -1 ? trimmed : trimmed.substring(0, newline);
}

class _ThinkingPillState extends State<ThinkingPill> {
  bool _expanded = false;

  /// Reasoning can grow while all four inputs to the header stay the same.
  (bool, bool, String, Widget?)? _headerInputs;
  late Widget _header;

  /// The content that still needs to be drawn during the collapse animation: when collapsing it should already be gone from the tree, but the height is retracting
  /// It must stay during the exit transition; it can't vanish with a snap and leave a blank space.
  Widget? _body;

  /// Translation and "view translation or original": persists after collapsing and expanding.
  final _translation = _TranslationHolder();

  /// The window is closed on the first frame and opens on the next, so [ExpandReveal] has something to expand.
  late bool _windowHeld = widget.growIn;

  @override
  void initState() {
    super.initState();
    if (!_windowHeld) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _windowHeld = false);
    });
  }

  @override
  void didUpdateWidget(ThinkingPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Turn ends: process collapses into the summary; even full text expanded manually is not left out.
    if (oldWidget.streaming && !widget.streaming) _expanded = false;
  }

  @override
  void dispose() {
    _translation.dispose();
    super.dispose();
  }

  Widget _buildHeader(BuildContext context, String preview) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    // On dark backgrounds, raise brand blue one brightness step so the graphic doesn't look dull.
    final brand = dark ? Color.lerp(_brandBlue, Colors.white, 0.3)! : _brandBlue;
    final active = widget.active;
    final detail = StreamRow.detail(context);

    final header = Row(
      children: [
        SizedBox.square(
          dimension: StreamRow.lead,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: brand.withValues(alpha: dark ? 0.18 : 0.10),
              shape: Squircle.border(StreamRow.lead * 0.32),
            ),
            child: Center(
              // While thinking, it's a slowly morphing little dot-matrix orb (Libraries.dev thinking orb); when done, it switches back to a static graphic
              // (Switch directly like tabs, without cross-fading).
              child: active
                  ? ThinkingOrb(state: OrbState.breathing, size: OrbSize.px20, displaySize: 18, ink: OrbInk.tint(brand))
                  : ThinkGlyph(size: 15, color: brand),
            ),
          ),
        ),
        const SizedBox(width: StreamRow.gap),
        // The label swaps text directly without fading: two words overlapping in the same spot for a flash is messier.
        ThinkingLabel(active ? l10n.chatThinkingActive : l10n.chatThinking, active: active),
        ?widget.meta,
        if (preview.isNotEmpty) ...[
          const StreamDot(),
          Expanded(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => LinearGradient(
                colors: const [Colors.black, Colors.transparent],
                stops: [((rect.width - 40) / rect.width).clamp(0.0, 1.0), 1],
              ).createShader(rect),
              child: Text(preview, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: detail),
            ),
          ),
        ] else
          const Spacer(),
        const SizedBox(width: 4),
        StreamChevron(open: _expanded),
      ],
    );

    return Semantics(
      button: true,
      expanded: _expanded,
      child: StreamRowFrame(onTap: () {
        Feel.tick();
        setState(() => _expanded = !_expanded);
      }, child: header),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final open = active || _expanded;
    final preview = open ? '' : thinkingPreview(widget.reasoning);
    final heading = (active, _expanded, preview, widget.meta);
    if (heading != _headerInputs) {
      _headerInputs = heading;
      _header = Builder(builder: (context) => _buildHeader(context, preview));
    }

    Widget reasoningBody() {
      if (!_expanded) return ThinkingTicker(text: widget.reasoning);
      // After expanding, tapping the body itself collapses just like tapping the header. Only attach this gesture layer in the expanded state: real-time window
      // It must still support long-press text selection and scroll with the list; it shouldn't add another tap target.
      void collapse() => setState(() => _expanded = false);
      return _hasProviderScope(context)
          ? _TranslatableReasoning(
              text: widget.reasoning.trim(),
              active: active,
              holder: _translation,
              onBodyTap: collapse,
            )
          : _CollapsibleReasoningBody(
              onCollapse: collapse,
              child: MarkdownBody(text: widget.reasoning.trim(), streaming: active, secondary: true, selectable: false),
            );
    }

    // The live window and the expanded full text share the same slot: only one block is drawn at a time. The two blocks each
    // Animating it would fade one segment out and another in, with the two texts overlapping and flickering.
    if (open) {
      _body = SmoothSize(
        // The block height of streaming thinking grows line by line instantly. Animating the height again would overlap with text sliding up and the list chasing the bottom
        // together — the faster the text, the more it looks like it's jittering up and down. Animate only when expanding the full text or collapsing.
        duration: active && !_expanded ? Duration.zero : AppMotion.of(context, AppMotion.quick),
        alignment: AlignmentDirectional.topCenter,
        child: StreamThread(
          child: Padding(padding: const EdgeInsets.only(top: 4, bottom: 8), child: reasoningBody()),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header,
        // One slot: a live window while thinking, tap to expand to full text, collapses when the turn ends.
        ExpandReveal(open: open && !_windowHeld, child: _body ?? const SizedBox.shrink()),
      ],
    );
  }
}

/// Label for the thinking row. While thinking, a band of brightness slowly sweeps across the text: it moves only between the label's gray and the body text's dark color,
/// No color change, no displacement.
///
/// The pacing follows OpenAI's public Codex description (consistent with its desktop app): the first time after thinking begins [lead],
/// Sweeps [sweep] each time, once per [period]. The rest of the time the controller is stopped, the label is not redrawn, and nothing is attached
/// [ShaderMask]. Only one sweep on screen at a time: the one that starts thinking later takes over. If the system disables animations
/// is static text.
///
/// Also moving are the spinning graphic and the scrolling live window. If all three compete for attention at once it looks cheap: the window is information,
/// Don't move it; this sweep is the star of this row; the graphic steps back and spins very slowly (see [ThinkGlyph]).
class ThinkingLabel extends StatelessWidget {
  const ThinkingLabel(this.text, {super.key, this.active = false});

  final String text;
  final bool active;

  static const lead = Duration(milliseconds: 600);
  static const sweep = Duration(seconds: 1);
  static const period = Duration(seconds: 4);

  @override
  Widget build(BuildContext context) {
    final style = StreamRow.label(context);
    final scheme = Theme.of(context).colorScheme;
    final muted = style?.color ?? scheme.onSurfaceVariant;
    final bright = scheme.onSurface;
    final shimmer = TextShimmer(
      text,
      style: style,
      active: active,
      exclusive: true,
      lead: lead,
      sweep: sweep,
      period: period,
      baseColor: muted,
      highlightColor: bright,
    );
    // When an AppMotionScope exists in the tree (normal app and settings toggle tests), follow AppMotion.textShimmer directly;
    // Standalone previews or existing unit tests not attached to an AppMotionScope enable the shine by default, still gated by the system reduced-motion setting.
    if (context.dependOnInheritedWidgetOfExactType<AppMotionScope>() == null) {
      return AppMotionScope(fluid: false, textShimmer: true, child: shimmer);
    }
    return shimmer;
  }
}

/// Expanded full text: the entire body is a target for collapsing, equivalent to tapping the header again.
///
/// The wrapping is particular: the body has built-in text selection ([MarkdownBody]'s `selectable`), while the selection area
/// It installs its own tap gesture and sees the pointer before the outer wrapper — wrap the gesture directly in the selection
/// outside the selection area, and a single tap would be swallowed by the selection area. So here the body is made **without** a selection area, and this layer
/// [SelectionArea] wraps outside the collapse gesture: the collapse tap is further inside and wins; in the body
/// Links and code copy buttons are deeper inside and still take priority; long-press word selection and horizontal swipes go to the selection area
/// and scrolling decides.
class _CollapsibleReasoningBody extends StatelessWidget {
  const _CollapsibleReasoningBody({required this.onCollapse, required this.child});

  final VoidCallback onCollapse;
  final Widget child;

  @override
  Widget build(BuildContext context) => SelectionArea(
    selectionControls: glassSelectionControls,
    child: Semantics(
      button: true,
      hint: context.l10n.commonCollapse,
      onTap: onCollapse,
      child: GestureDetector(
        // When the body is less than one line, the right-side padding also counts as body: tapping there should also collapse.
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onCollapse,
        child: child,
      ),
    ),
  );
}

/// The live window for streaming thinking: a **continuous text**, the window is always three lines high, and written characters come in from the bottom
/// come in; when a line fills, the whole block slides up one line at constant speed. Do not split lines or animate line by line — adjacent frames will not
/// Each draws one copy of the text stacked together, so you don't have to look sideways while reading.
///
/// Block height stays constant throughout: during streaming the list won't chase the bottom line by line, and it won't jitter no matter how fast it writes.
/// With fewer than three lines, text sticks to the top of the window with empty space below; once full, it naturally starts moving up.
class ThinkingTicker extends StatelessWidget {
  const ThinkingTicker({super.key, required this.text});

  final String text;

  /// Number of window rows (TUI's PREVIEW_ROWS).
  static const rows = 3;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.fluid(context)) return _FluidTicker(text: text);
    final style = StreamRow.detail(context);
    final scaler = MediaQuery.textScalerOf(context);
    final lineHeight = scaler.scale(style?.fontSize ?? 13) * (style?.height ?? 1.3);
    final shown = thinkingTickerText(text);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // Measure once: use the smaller of "content height"  and "three rows"  for window height.
        final painter = TextPainter(
          text: TextSpan(text: shown, style: style),
          textDirection: Directionality.of(context),
          textScaler: scaler,
        )..layout(maxWidth: width);
        final textHeight = painter.height;
        // Measure every release: layout objects hold native resources and cannot wait for GC.
        painter.dispose();
        final window = lineHeight * ThinkingTicker.rows;
        // Fixed height of three lines: during streaming the block height doesn't change, so the list doesn't chase the bottom line by line, and it doesn't jitter when writing fast.
        final height = window;
        // The excess is pushed upward, so the last three lines are always visible. When a line fills up, the target only
        // Move up one line, smoothly pushed up by AnimatedContainer — no content swap, no overlapping text.
        final shift = (textHeight - window).clamp(0.0, double.infinity);
        return SizedBox(
          width: width,
          height: height,
          // Lines pushed up fade out at the top rather than being cut off sharply (same as _FluidTicker in the fluid tier).
          child: EdgeFadeMask(
            axis: Axis.vertical,
            start: shift > 0 ? 1 : 0,
            end: 0,
            extent: lineHeight * 0.7,
            child: ClipRect(
              child: AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.quick),
                // Move up at a constant speed: reset the target on every new line; easing would restart at the beginning of each line and at the end
                // Re-ease-stop; chained together, it becomes a stuttering motion.
                curve: Curves.linear,
                transform: Matrix4.translationValues(0, -shift, 0),
                child: OverflowBox(
                  alignment: AlignmentDirectional.topStart,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: SizedBox(
                    width: width,
                    child: Text(shown, style: style),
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

/// Text shown in the live window: remove bold markers, collapse blank lines, and trim leading/trailing whitespace.
///
/// Keep only the last segment: earlier text is outside the window and does not need to participate in layout (no matter how long the thinking is, it will not slow down each frame).
String thinkingTickerText(String text) {
  var tail = text.trimRight();
  if (tail.length > _tickerChars) tail = tail.substring(tail.length - _tickerChars);
  return tail.replaceAll('**', '').replaceAll(_blankRun, '\n').trimLeft();
}

/// Maximum characters at the end.
const _tickerChars = 2000;

/// The fluid window's text. [thinkingTickerText] drops a character off the front for
/// every new one, and past [_tickerChars] that rewraps everything on every update. Here
/// the cut stands still for [_fluidCutStep] characters, and lands on a line break when
/// there is one, so the last lines keep their wrapping.
@visibleForTesting
String fluidTickerText(String text) {
  var tail = text.trimRight();
  if (tail.length > _tickerChars) {
    var cut = ((tail.length - _tickerChars) ~/ _fluidCutStep + 1) * _fluidCutStep;
    cut = math.min(cut, tail.length);
    final breakAt = tail.indexOf('\n', cut);
    if (breakAt >= 0 && breakAt - cut < _fluidCutStep) cut = breakAt + 1;
    tail = tail.substring(cut);
  }
  return tail.replaceAll('**', '').replaceAll(_blankRun, '\n').trimLeft();
}

const _fluidCutStep = 600;

/// [ThinkingTicker] on the fluid tier: the same three-line window, in continuous
/// motion. What made the plain one stutter: text arrives in lumps, each new line starts
/// its own 160ms move and then stops dead, and a long thought rewraps on every update.
///
/// Here the text is paced ([StreamPacer]), and the window holds the text by its bottom
/// edge: a new line only adds to how far the text still has to rise, and that distance
/// is worked off at a speed matched to how fast lines are coming. Between updates only
/// a transform changes; the text isn't laid out again. Lines leave through a soft edge.
class _FluidTicker extends StatefulWidget {
  const _FluidTicker({required this.text});

  final String text;

  @override
  State<_FluidTicker> createState() => _FluidTickerState();
}

class _FluidTickerState extends State<_FluidTicker> with SingleTickerProviderStateMixin {
  /// Text to show at most this often; the motion in between runs every frame.
  static const _publishEvery = 1 / 30;
  static const _minSettle = 0.09;
  static const _maxSettle = 0.45;

  late final Ticker _ticker = createTicker(_tick);
  // Not lazily: made at the first growth, it would take that growth as already shown.
  late final StreamPacer _pacer;

  /// How far the text still has to rise. Only ever a transform.
  final _behind = ValueNotifier(0.0);
  final _painter = TextPainter();
  late String _shown = fluidTickerText(widget.text);

  Duration _last = Duration.zero;
  double _sincePublish = 0;
  double _height = -1;
  double _width = -1;
  double _lineHeight = -1;
  double _sinceLine = 1;

  /// How long the last lines took to come: what the rise is paced by.
  double _settle = 0.2;

  @override
  void initState() {
    super.initState();
    _pacer = StreamPacer(shown: widget.text.length);
    PaintingBinding.instance.systemFonts.addListener(_painter.markNeedsLayout);
  }

  @override
  void didUpdateWidget(_FluidTicker old) {
    super.didUpdateWidget(old);
    if (!widget.text.startsWith(old.text)) {
      _pacer.reset(widget.text.length);
      _shown = fluidTickerText(widget.text);
      // Different text, not more of it: nothing to rise.
      _height = -1;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      unawaited(_ticker.start());
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_painter.markNeedsLayout);
    _painter.dispose();
    _ticker.dispose();
    _behind.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    _sinceLine += seconds;
    final wasCaughtUp = _pacer.caughtUp(widget.text.length);
    _pacer.advance(seconds, widget.text.length);
    _sincePublish += seconds;
    final behind = _behind.value;
    if (behind > 0.1) {
      _behind.value = behind * math.exp(-seconds / _settle);
    } else if (behind != 0) {
      _behind.value = 0;
    }
    // The last of it goes out at once: the ticker is about to stop.
    if (_sincePublish >= _publishEvery || _pacer.caughtUp(widget.text.length)) {
      _sincePublish = 0;
      if (!wasCaughtUp) {
        final next = fluidTickerText(widget.text.substring(0, _pacer.shown));
        if (next != _shown) setState(() => _shown = next);
      }
    }
    if (_pacer.caughtUp(widget.text.length) && _behind.value == 0) _ticker.stop();
  }

  /// Text height at [width], with what growing by a line means for the motion.
  double _measure(TextStyle? style, TextScaler scaler, double width, double lineHeight, double window, String text) {
    // Kept across builds: an arrival rebuilds before the shown text changes, and then
    // the painter hands back its last layout.
    _painter
      ..text = TextSpan(text: text, style: style)
      ..textDirection = Directionality.of(context)
      ..textScaler = scaler
      ..layout(maxWidth: width);
    final height = _painter.height;
    // Only what goes past the window has to rise: below that the text grows into the
    // space it has, and any distance saved up would jump when the window fills.
    final past = math.max(_height, window);
    // A wider line or larger type grows the text too, but that isn't a new line.
    if (_width == width && _lineHeight == lineHeight && _height >= 0 && height > past) {
      final added = height - past;
      if (added < lineHeight * 3) {
        _settle = (0.5 * _settle + 0.5 * _sinceLine * 0.5).clamp(_minSettle, _maxSettle);
        _sinceLine = 0;
      }
      // Set during build for the transform below it: nothing has painted yet. A big lump
      // rises too, from no further down than the window is tall.
      _behind.value = math.min(_behind.value + added, window);
    }
    _height = height;
    _width = width;
    _lineHeight = lineHeight;
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final style = StreamRow.detail(context);
    final scaler = MediaQuery.textScalerOf(context);
    final lineHeight = scaler.scale(style?.fontSize ?? 13) * (style?.height ?? 1.3);
    final window = lineHeight * ThinkingTicker.rows;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = _measure(style, scaler, width, lineHeight, window, _shown);
        final overflows = height > window;
        final text = OverflowBox(
          // Short of a full window it starts at the top; past that, by the bottom edge.
          alignment: overflows ? AlignmentDirectional.bottomStart : AlignmentDirectional.topStart,
          minHeight: 0,
          maxHeight: double.infinity,
          child: SizedBox(
            width: width,
            child: Text(_shown, style: style),
          ),
        );
        return SizedBox(
          width: width,
          height: window,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) {
              final soft = overflows ? (lineHeight * 0.7 / rect.height).clamp(0.0, 0.5) : 0.0;
              return LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [Color(0x00000000), Color(0xFF000000)],
                stops: [0, soft == 0 ? 0.001 : soft],
              ).createShader(rect);
            },
            child: ClipRect(
              child: ValueListenableBuilder<double>(
                valueListenable: _behind,
                child: text,
                // Under a full window the text is just growing downward: nothing to rise.
                builder: (context, behind, child) =>
                    Transform.translate(offset: Offset(0, overflows ? behind : 0), child: child),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Collapse consecutive blank lines into one.
final _blankRun = RegExp(r'\n[ \t]*(\n[ \t]*)+');

/// Golden and geometry tests pump the pill without a ProviderScope; there is
/// no engine to ask then, so the plain text shows.
bool _hasProviderScope(BuildContext context) {
  try {
    ProviderScope.containerOf(context, listen: false);
    return true;
  } on StateError {
    return false;
  }
}

/// A thinking segment's translation state, attached to [_ThinkingPillState] (when the expanded area is collapsed, the subtree is
/// Removed, but the translation must not be lost with it).
class _TranslationHolder {
  ReasoningTranslation? controller;

  /// The UI language when [controller] started translating; once the UI language changes, old translations are no longer used.
  String? language;

  /// Currently viewing the translation (false = user switched back to the original).
  bool showTranslation = false;

  void reset() {
    controller?.dispose();
    controller = null;
    showTranslation = false;
  }

  void dispose() => controller?.dispose();
}

/// The expanded full text + translation toolbar. When the plugin is off, the current model's thinking is already Chinese, or
/// When not connected to the engine, only the full text is shown.
class _TranslatableReasoning extends ConsumerStatefulWidget {
  const _TranslatableReasoning({
    required this.text,
    required this.active,
    required this.holder,
    required this.onBodyTap,
  });

  final String text;
  final bool active;
  final _TranslationHolder holder;

  /// Tapping the body collapses it (equivalent to tapping the header); buttons on the toolbar are unaffected by this gesture layer.
  final VoidCallback onBodyTap;

  @override
  ConsumerState<_TranslatableReasoning> createState() => _TranslatableReasoningState();
}

class _TranslatableReasoningState extends ConsumerState<_TranslatableReasoning> {
  ReasoningTranslation? _listening;

  @override
  void initState() {
    super.initState();
    final controller = widget.holder.controller;
    if (controller != null && widget.holder.language == reasoningUiLanguage) {
      controller.update(widget.text, running: widget.active);
    }
    _listen(controller);
  }

  @override
  void didUpdateWidget(_TranslatableReasoning old) {
    super.didUpdateWidget(old);
    _listen(widget.holder.controller);
    if (old.text != widget.text || old.active != widget.active) {
      widget.holder.controller?.update(widget.text, running: widget.active);
    }
  }

  @override
  void dispose() {
    _listening?.removeListener(_changed);
    super.dispose();
  }

  void _listen(ReasoningTranslation? controller) {
    if (identical(controller, _listening)) return;
    _listening?.removeListener(_changed);
    _listening = controller?..addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _start(CotTranslationLimits limits, ReasoningTranslator translator) {
    final holder = widget.holder;
    final sessionId = ref.read(currentSessionProvider);
    holder.language = reasoningUiLanguage;
    final controller = holder.controller ??= ReasoningTranslation(
      maxTextChars: limits.maxTextChars,
      translate: (text) => translator(text, limits: limits, sessionId: sessionId),
    );
    _listen(controller);
    setState(() => holder.showTranslation = true);
    controller.update(widget.text, running: widget.active);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final holder = widget.holder;
    if (holder.controller != null && holder.language != reasoningUiLanguage) holder.reset();
    final controller = holder.controller;
    final availability = ref.watch(cotTranslationProvider);
    final limits = availability.value;
    final translator = ref.watch(reasoningTranslatorProvider);
    final offered =
        limits != null &&
        translator != null &&
        reasoningNeedsTranslation(widget.text, limits.targetFor(reasoningUiLanguage));
    final failed = controller?.failed ?? availability.hasError;
    final showing = holder.showTranslation && controller != null && !failed;
    final body = _CollapsibleReasoningBody(
      onCollapse: widget.onBodyTap,
      child: MarkdownBody(
        text: showing ? controller.text.trim() : widget.text,
        streaming: widget.active,
        secondary: true,
        // The selection area is wrapped by _CollapsibleReasoningBody around the collapse gesture; only a single tap can collapse it.
        selectable: false,
      ),
    );
    if (controller == null && !offered && !failed) return body;

    final tools = <Widget>[
      if (failed) ...[
        Text(
          l10n.chatTranslationUnavailable,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(color: DshColors.of(context).textTertiary),
        ),
        const SizedBox(width: 8),
        _TranslateChip(
          icon: AppIcons.retry,
          label: l10n.commonRetry,
          onTap: controller?.retry ?? () => ref.invalidate(cotTranslationProvider),
        ),
      ] else if (controller == null)
        _TranslateChip(icon: AppIcons.translate, label: l10n.chatTranslate, onTap: () => _start(limits!, translator!))
      else
        _TranslateChip(
          icon: AppIcons.translate,
          label: showing ? l10n.chatViewOriginal : l10n.chatViewTranslation,
          onTap: () => setState(() => holder.showTranslation = !holder.showTranslation),
        ),
      if (controller != null && controller.pending && !failed) ...[
        const SizedBox(width: 10),
        Semantics(
          label: l10n.chatTranslating,
          child: SizedBox.square(
            dimension: 12,
            child: CircularProgressIndicator(strokeWidth: 1.6, color: DshColors.of(context).textTertiary),
          ),
        ),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: tools),
        ),
        body,
      ],
    );
  }
}

/// Small pill on the toolbar: 10 spacing left/right, icon 14, text 12.5.
class _TranslateChip extends StatelessWidget {
  const _TranslateChip({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Held down: Translation settings (target language, translation service).
  void _settings(BuildContext context) => unawaited(openSettingsPage(context, 'cot-translation'));

  static const height = 26.0;
  static const padding = 10.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final fg = theme.colorScheme.onSurfaceVariant;
    return Pressable(
      onTap: onTap,
      onLongPress: () => _settings(context),
      semanticLabel: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: height),
        padding: const EdgeInsets.symmetric(horizontal: padding),
        decoration: ShapeDecoration(
          color: dark ? Colors.white.withValues(alpha: 0.08) : theme.colorScheme.onSurface.withValues(alpha: 0.06),
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 4),
            Text(label, style: theme.textTheme.labelMedium?.copyWith(fontSize: 12.5, height: 1.2, color: fg)),
          ],
        ),
      ),
    );
  }
}
