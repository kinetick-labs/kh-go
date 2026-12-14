// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../../performance/refresh_rate.dart';
import '../../../speech/read_aloud.dart';
import '../../speech/speech_ui.dart';
import '../../common/expand_reveal.dart';
import '../../common/typing_indicator.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import '../dsh_ui/dsh_ui.dart';
import '../../plugins/native/message_plugin_menu.dart';
import '../../share/share_entry.dart' show shareReply;
import '../render/markdown_body.dart';
import 'message_actions.dart';
import 'message_selection.dart';
import 'stream_row.dart';
import 'theme_role_tag.dart';
import 'thinking_pill.dart';

/// Three dots hand over to the next content block: the old fades out linearly, the new fades in and moves up slightly.
const _handOffOut = Duration(milliseconds: 90);
const _handOffIn = AppMotion.quick;
const _handOffCurve = Cubic(0.23, 1, 0.32, 1);
const _handOffRise = 3.0;

/// The first body paragraph fades in after thinking.
const _firstTextIn = Duration(milliseconds: 200);

/// Assistant message: **unframed, bare full-width body text**, with no avatar and no byline.
///
/// ```
/// (Thinking process ⌄)
/// Body Markdown...▍
/// ⚠ Response was interrupted
/// ⧉ ⇪ ⑂ ↻ ⋯        ← only on the last message of a turn (fork depends on whether KH Go supports it;
///                    ↻ Regenerate only for the last message in the whole conversation)
/// ```
///
/// ⇪ and "Share"  in the menu open the same share panel. ⋯: message menu (copy / select text / quote /
/// Share / Regenerate / Branch from here). Long-press the body to select text in place ([MessageSelection]); on the selection,
/// "More" also opens this menu.
class AssistantMessage extends StatefulWidget {
  const AssistantMessage({
    super.key,
    required this.item,
    this.showActions = false,
    this.onBranch,
    this.branching = false,
    this.onRegenerate,
    this.regenerating = false,
    this.onQuote,
    this.footnote,
    this.onTap,
    this.stamp,
  });

  final AssistantChatItem item;

  /// Whether to show actions such as copy below the body (only for the last assistant body in a turn).
  final bool showActions;

  /// "Branch from here"; null = this is not the last reply of a completed round.
  final VoidCallback? onBranch;

  /// Forking from here: the fork button spins and can no longer be clicked.
  final bool branching;

  /// "Regenerate answer"; null = this is not the last reply in the conversation, or the question cannot be sent a second time.
  final VoidCallback? onRegenerate;

  /// Preparing to answer again: the regenerate button spins and cannot be clicked.
  final bool regenerating;

  /// "Quote": the whole reply, or a selected passage in "Select text", placed above the input box.
  final ValueChanged<String>? onQuote;

  /// Turn footnote (this turn ends at this reply), attached to the right end of the action row.
  final Widget? footnote;

  /// A tap on the text (not on a link, a block's button, an image); the list
  /// opens [stamp].
  final VoidCallback? onTap;

  /// The line under the text that a tap opens (when it was answered, by which
  /// model), above the actions.
  final Widget? stamp;

  @override
  State<AssistantMessage> createState() => _AssistantMessageState();
}

class _AssistantMessageState extends State<AssistantMessage> {
  ThinkingPill? _thinking;
  Widget? _body;
  String? _bodyText;
  bool? _bodyStreaming;
  bool? _bodyReveal;

  /// This reply waited here (three dots were drawn). Only it wraps the handoff animation: existing ones when the conversation is opened,
  /// Replies rebuilt by scrolling back don't add this layer.
  bool _waited = false;

  /// Body starts after thinking: the first paragraph fades in.
  bool _textAfterThinking = false;

  static bool _waiting(AssistantChatItem item) =>
      item.streaming && item.text.trimRight().isEmpty && item.reasoning.trim().isEmpty;

  /// This reply started empty here, so all of it can be revealed as it arrives. One
  /// mounted halfway (the chat opened mid-stream, scrolled back to) shows what is there.
  bool _startedEmpty = false;

  /// The fluid tier's reveal, once it started it stays for this reply: see
  /// [MarkdownBody.reveal].
  bool _reveal = false;

  @override
  void initState() {
    super.initState();
    _waited = _waiting(widget.item);
    _startedEmpty = widget.item.text.trimRight().isEmpty;
  }

  @override
  void didUpdateWidget(AssistantMessage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.item;
    final item = widget.item;
    _waited = _waited || _waiting(item);
    if (!_textAfterThinking &&
        old.streaming &&
        old.text.trimRight().isEmpty &&
        old.reasoning.trim().isNotEmpty &&
        item.text.trimRight().isNotEmpty) {
      _textAfterThinking = true;
    }
  }

  /// When the body is still growing and thinking has not changed, reuse the same thinking bar instance; Flutter will not go further down.
  ThinkingPill _thinkingPill(String reasoning, bool active, bool streaming) {
    final pill = _thinking;
    if (pill != null &&
        pill.reasoning == reasoning &&
        pill.active == active &&
        pill.streaming == streaming &&
        pill.growIn == _waited) {
      return pill;
    }
    return _thinking = ThinkingPill(reasoning: reasoning, active: active, streaming: streaming, growIn: _waited);
  }

  /// Build the Markdown subtree only once for the same text: when the list rebuilds every 32ms,
  /// Unchanged messages reuse the same widget instance directly; Flutter will not traverse further down.
  Widget _markdown(String text, bool streaming) {
    final reveal = _reveal = _reveal || (streaming && _startedEmpty && AppMotion.fluid(context));
    if (_body == null || _bodyText != text || _bodyStreaming != streaming || _bodyReveal != reveal) {
      // Selection is the message's own (MessageSelection around the text).
      // repairBareViews: a model that forgets the ```dsh-ui fence still gets
      // its view drawn instead of a wall of JSON.
      _body = MarkdownBody(
        text: text,
        streaming: streaming,
        reveal: reveal,
        selectable: false,
        repairBareViews: true,
        replyTypography: true,
      );
      _bodyText = text;
      _bodyStreaming = streaming;
      _bodyReveal = reveal;
    }
    if (!reveal) return _body!;
    // The reveal has no cursor: a long pause gets a quiet dot under the text instead.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _body!,
        if (streaming)
          PositionedDirectional(
            start: 1,
            bottom: -_StallDot.size - 6,
            child: _StallDot(text: text),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final item = widget.item;
    final text = item.text.trimRight();
    final reasoning = item.reasoning.trim();
    final streaming = item.streaming;

    if (text.isEmpty && reasoning.isEmpty) {
      if (streaming) {
        return _HandOff(
          waiting: true,
          child: Align(
            key: const ValueKey('dots'),
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: Semantics(label: l10n.chatReplying, child: const TypingIndicator()),
          ),
        );
      }
      if (!item.interrupted) return const SizedBox.shrink();
    }

    final actions = widget.showActions && !streaming && text.isNotEmpty;
    final reply = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (reasoning.isNotEmpty) ...[
          _thinkingPill(reasoning, streaming && text.isEmpty, streaming),
          if (text.isNotEmpty && !_textAfterThinking) const SizedBox(height: 8),
        ],
        // Always wrapped, streaming too: the Markdown subtree keeps its place
        // when the turn ends.
        if (text.isNotEmpty)
          _wrapAssistantBody(
            context,
            MessageSelection(
              text: text,
              onQuote: widget.onQuote,
              onMore: () => _menu(text),
              onTap: widget.onTap,
              live: streaming,
              child: _textAfterThinking ? _FirstTextIn(child: _markdown(text, streaming)) : _markdown(text, streaming),
            ),
          ),
        if (item.interrupted) const _InterruptedMark(),
        ?widget.stamp,
        // At the end of a turn, it expands in the same rhythm as the pill on the input bar: as much as the pill retracts, this grows
        // how much, the answer won't first be pushed up and then fall back. When a conversation is opened, already-finished turns expand directly.
        ExpandReveal(
          open: actions,
          duration: AppMotion.standard,
          curve: AppMotion.std,
          child: actions
              ? Consumer(
                  builder: (context, ref, _) => ReplyActionRow(
                    // Copy / share carry a one-line summary of each visual
                    // reply, never its raw JSON.
                    text: () => dshUiPlainText(text),
                    onBranch: widget.onBranch,
                    branching: widget.branching,
                    onShare: () => shareReply(context, widget.item),
                    onReadAloud: () => readAloudReply(context, widget.item.key, dshUiPlainText(text)),
                    reading: ref.watch(readAloudProvider.select((s) => s.phaseOf(widget.item.key))),
                    onRegenerate: widget.onRegenerate,
                    regenerating: widget.regenerating,
                    onMore: () => _menu(text),
                    trailing: widget.footnote,
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
    // A reply is one group in the screen reader; the paragraphs and headings inside are read one by one as usual.
    // A screen reader's long-press opens the menu (a finger's selects text).
    final message = Semantics(
      key: const ValueKey('reply'),
      container: true,
      explicitChildNodes: true,
      onLongPress: streaming || text.isEmpty ? null : () => _menu(text),
      child: reply,
    );
    return _waited ? _HandOff(waiting: false, child: message) : message;
  }

  Widget _wrapAssistantBody(BuildContext context, Widget child) {
    final themeStyle = DshThemeStyle.of(context);
    if (themeStyle.pack == null) return child;
    final scheme = Theme.of(context).colorScheme;
    final rule = themeStyle.rule ?? scheme.primary.withValues(alpha: 0.65);
    final Widget body = switch (themeStyle.components.assistantStyle) {
      ThemeAssistantStyle.plain => child,
      // Full width: a short reply's card is as wide as a long one's.
      ThemeAssistantStyle.card => SizedBox(
        width: double.infinity,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: themeStyle.assistantBubble ?? DshSurfaces.of(context).card.fill,
            shape: themeStyle.cardShape(themeStyle.assistantBorder ?? scheme.outlineVariant, themeStyle.borderWidth),
          ),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: child),
        ),
      ),
      ThemeAssistantStyle.leftRule => DecoratedBox(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: rule, width: 2.5)),
        ),
        child: Padding(padding: const EdgeInsets.only(left: 12), child: child),
      ),
      // Only the tint and the rule are clipped to the card's corners; the
      // text is not, so nothing in it is cut.
      ThemeAssistantStyle.quote => SizedBox(
        width: double.infinity,
        child: Stack(
          children: [
            Positioned.fill(
              child: themeStyle.clipFor(
                themeStyle.cardRadius,
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.06),
                    border: Border(left: BorderSide(color: rule, width: 3)),
                  ),
                ),
              ),
            ),
            if (themeStyle.assistantBorder case final border?)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: ShapeDecoration(shape: themeStyle.cardShape(border, themeStyle.borderWidth)),
                ),
              ),
            Padding(padding: const EdgeInsets.fromLTRB(15, 10, 12, 10), child: child),
          ],
        ),
      ),
      ThemeAssistantStyle.glass => SizedBox(
        width: double.infinity,
        child: Builder(
          builder: (context) {
            final card = DshSurfaces.of(context).card;
            final customFill = themeStyle.assistantBubble;
            final fallbackFill = customFill == null
                ? card.fallbackFill
                : Color.alphaBlend(customFill, card.fallbackFill);
            return GlassSurface(
              tier: GlassTier.card,
              borderRadius: BorderRadius.all(Radius.circular(themeStyle.cardRadius)),
              style: card.copyWith(
                fill: customFill ?? card.fill,
                fallbackFill: fallbackFill,
                hairline: themeStyle.assistantBorder ?? card.hairline,
                hairlineWidth: themeStyle.borderWidth,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: child,
            );
          },
        ),
      ),
    };
    final tag = themeRoleTag(context, themeStyle, user: false);
    if (tag == null) return body;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [tag, body]);
  }

  Future<void> _menu(String markdown) async {
    final text = dshUiPlainText(markdown);
    final onBranch = widget.onBranch;
    final onRegenerate = widget.onRegenerate;
    final onQuote = widget.onQuote;
    final action = await showMessageMenu(
      context,
      text: text,
      // Plugins' items for this reply, under each plugin's name.
      extra: nativeMessageMenuGroups(context, widget.item, text: markdown),
      actions: [
        MessageAction.copy,
        MessageAction.selectText,
        if (onQuote != null) MessageAction.quote,
        MessageAction.share,
        MessageAction.readAloud,
        if (onRegenerate != null && !widget.regenerating) MessageAction.regenerate,
        if (onBranch != null && !widget.branching) MessageAction.branch,
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case MessageAction.copy:
        await copyMessage(context, text);
      case MessageAction.selectText:
        await showSelectTextSheet(context, text, markdown: true, onQuote: onQuote);
      case MessageAction.quote:
        onQuote?.call(text);
      case MessageAction.share:
        await shareReply(context, widget.item);
      case MessageAction.readAloud:
        readAloudReply(context, widget.item.key, text);
      case MessageAction.regenerate:
        onRegenerate?.call();
      case MessageAction.branch:
        onBranch?.call();
      case MessageAction.edit:
        break;
    }
  }
}

/// The handoff between the three waiting dots and the incoming content: one slot with cross-fade stacked.
///
/// While waiting, hold the height of the thinking row: what follows is the thinking row, its height does not change, and the bottom-anchored list does not need to
/// follow; what comes in is a slightly shorter body, and the extra few pixels are slowly given back while fading in.
class _HandOff extends StatelessWidget {
  const _HandOff({required this.waiting, required this.child});

  final bool waiting;
  final Widget child;

  static Widget _transition(Widget child, Animation<double> animation) => FadeTransition(
    opacity: animation,
    child: AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) => Transform.translate(
        // Only incoming items move up; outgoing ones fade in place.
        offset: Offset(0, animation.status == AnimationStatus.reverse ? 0 : _handOffRise * (1 - animation.value)),
        child: child,
      ),
    ),
  );

  // passthrough: the reply gets the same constraints as when this layer isn't wrapped (full row width; the long-press hit point doesn't shrink).
  static Widget _layout(Widget? current, List<Widget> previous) => Stack(
    fit: StackFit.passthrough,
    alignment: AlignmentDirectional.topStart,
    clipBehavior: Clip.none,
    children: [...previous, ?current],
  );

  @override
  Widget build(BuildContext context) {
    final body = AppType.chatBody(context);
    final line = MediaQuery.textScalerOf(context).scale(body.fontSize ?? 16) * (body.height ?? 1.65);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: waiting ? StreamRow.minHeight : line),
      duration: AppMotion.of(context, _handOffIn),
      curve: AppMotion.std,
      builder: (context, height, child) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: child,
      ),
      child: AnimatedSwitcher(
        duration: AppMotion.of(context, _handOffIn),
        reverseDuration: AppMotion.of(context, _handOffOut),
        switchInCurve: _handOffCurve,
        switchOutCurve: Curves.linear,
        transitionBuilder: _transition,
        layoutBuilder: _layout,
        child: child,
      ),
    );
  }
}

/// The first body paragraph after thinking: fades in, growing with the spacing above from 0 to full height. The thinking window at this moment is
/// collapse, growing while collapsing; a bottom-pinned list moves in only one direction and will not first be pushed up and then fall back.
class _FirstTextIn extends StatelessWidget {
  const _FirstTextIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: AppMotion.of(context, _firstTextIn),
    curve: AppMotion.collapseCurve,
    builder: (context, t, child) => ClipRect(
      // After settling, the same wrapping layer is used and no longer clipped (code blocks in the body will overflow to both sides).
      clipBehavior: t < 1 ? Clip.hardEdge : Clip.none,
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: t,
        child: SizedBox(
          width: double.infinity,
          child: Opacity(opacity: t, child: child),
        ),
      ),
    ),
    child: Padding(padding: const EdgeInsets.only(top: 8), child: child),
  );
}

/// Cancelled / interrupted: a line of small danger text at the end of the body, without changing the body color.
class _InterruptedMark extends StatelessWidget {
  const _InterruptedMark();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final danger = DshColors.of(context).danger;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.stopped, size: 16, color: danger),
          const SizedBox(width: 4),
          Text(
            l10n.chatInterrupted,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: danger, height: 1.3),
          ),
        ],
      ),
    );
  }
}

/// A reply that has gone quiet but isn't over: after a moment with no new text, one
/// small dot breathes where the next line would start. New text puts it away.
class _StallDot extends StatefulWidget {
  const _StallDot({required this.text});

  /// What has arrived so far: a change is the stream moving.
  final String text;

  static const size = 5.0;
  static const _after = Duration(milliseconds: 900);

  @override
  State<_StallDot> createState() => _StallDotState();
}

class _StallDotState extends State<_StallDot> with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(vsync: this, duration: AppMotion.breath ~/ 2);
  late final Animation<double> _level = Tween(
    begin: 0.25,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _breath, curve: Curves.easeInOut));
  Timer? _wait;
  bool _shown = false;
  final _passive = PassiveMotionHandle();

  @override
  void initState() {
    super.initState();
    _arm();
  }

  void _syncBreath() {
    final tickersEnabled = TickerMode.valuesOf(context).enabled;
    if (!_shown) {
      _passive.setActive(false);
      return;
    }
    if (AppMotion.reduced(context)) {
      _breath.stop();
      _breath.value = 1;
      _passive.setActive(false);
    } else {
      if (!_breath.isAnimating) unawaited(_breath.repeat(reverse: true));
      _passive.setActive(tickersEnabled);
    }
  }

  void _arm() {
    _wait?.cancel();
    _wait = Timer(_StallDot._after, () {
      if (!mounted) return;
      setState(() => _shown = true);
      _syncBreath();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncBreath();
  }

  @override
  void didUpdateWidget(_StallDot old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    _breath.stop();
    _passive.setActive(false);
    if (_shown) setState(() => _shown = false);
    _arm();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _passive.dispose();
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = DshColors.of(context).textTertiary;
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: AppMotion.of(context, AppMotion.standard),
        child: RepaintBoundary(
          child: FadeTransition(
            opacity: _level,
            child: Container(
              width: _StallDot.size,
              height: _StallDot.size,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
        ),
      ),
    );
  }
}
