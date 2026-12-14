// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/material.dart';

import '../../../state/composer_quote.dart' show splitQuote;
import '../../common/expand_reveal.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import '../media/generate_header.dart';
import '../media/media_format.dart' show mediaParamsLine;
import '../mention/mention_chip.dart';
import '../secret_mask.dart';
import 'message_actions.dart';
import 'message_selection.dart';
import 'quote_chip.dart';
import 'theme_role_tag.dart';

/// User message: **right-aligned soft bubble**, one level deeper than the page, like "pressed in".
///
/// Forbidden pairing: on bubble backgrounds use only primary text / secondary text; tertiary text (4.32) and primary color (4.22)
/// Does not pass AA.
///
/// Long-press text in the bubble to select it in place ([MessageSelection]); you can directly "Edit and Resend"  ([onEdit]);
///  "More"  on the selection opens the full menu.
///
/// Messages that start with a quote block (quote follow-up); the quote is drawn at the top of the bubble ([BubbleQuote]),
/// Below is the body; copy, select text, and edit still get the original sent text.
///
/// Recognizable credentials (API keys, tokens, private keys, passwords in addresses) are only obscured on screen
/// ([SecretText]); copy, text selection, and editing all get the original text. For sent messages, each paragraph
/// With an eye it can be shown; optimistic bubbles only obscure.
class UserBubble extends StatelessWidget {
  const UserBubble({
    super.key,
    required this.text,
    this.attachments,
    this.pendingLabel,
    this.pendingIcon = AppIcons.queued,
    this.pendingActions = const [],
    this.onEdit,
    this.onQuote,
    this.onTap,
    this.stamp,
  });

  final String text;

  /// Images and file cards, shown right-aligned above the bubble (attachments are not stuffed into
  /// inside the bubble).
  final Widget? attachments;

  /// Non-null = optimistic bubble (not yet echoed by KH Go), displayed below the bubble ("Sending" / "Queued").
  final String? pendingLabel;
  final IconData pendingIcon;

  /// Small text actions after the pending label ("Change to interject", "Withdraw").
  final List<(String, VoidCallback)> pendingActions;

  /// "Resend after editing" in the selection toolbar and the full menu. Optimistic
  /// bubbles leave it out; they have "Recall" instead.
  final VoidCallback? onEdit;

  /// "Quote" in the long-press menu (and in Select text); null leaves it out.
  final ValueChanged<String>? onQuote;

  /// A tap on the bubble (its text or its padding); the list opens [stamp].
  final VoidCallback? onTap;

  /// The line under the bubble that a tap opens (when it was sent).
  final Widget? stamp;

  /// What the bubble shows: a generation request without its header.
  String get _shown => GenerateHeader.parse(text)?.description ?? text;

  Future<void> _menu(BuildContext context) async {
    final onEdit = this.onEdit;
    final onQuote = this.onQuote;
    final action = await showMessageMenu(
      context,
      // The preview at the top of the menu is also display and likewise covered; the preview deletes `**` as bold,
      // So use • here.
      text: maskSecrets(_shown, mark: '•'),
      actions: [
        MessageAction.copy,
        MessageAction.selectText,
        if (onQuote != null) MessageAction.quote,
        if (onEdit != null) MessageAction.edit,
      ],
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case MessageAction.copy:
        await copyMessage(context, _shown);
      case MessageAction.selectText:
        await showSelectTextSheet(context, _shown, onQuote: onQuote);
      case MessageAction.edit:
        onEdit?.call();
      case MessageAction.quote:
        // The message's own words: an earlier quote it opened with stays out.
        onQuote?.call(splitQuote(_shown).body);
      case MessageAction.share || MessageAction.readAloud || MessageAction.regenerate || MessageAction.branch:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = DshSurfaces.of(context);
    final themeStyle = DshThemeStyle.of(context);
    final scheme = Theme.of(context).colorScheme;
    final bubbleVariant = themeStyle.components.userBubbleStyle;
    final textColor = switch (bubbleVariant) {
      ThemeUserBubbleStyle.accent => scheme.onPrimaryContainer,
      ThemeUserBubbleStyle.minimal => scheme.onSurface,
      ThemeUserBubbleStyle.gradient => scheme.onPrimary,
      _ => surfaces.onUserBubble,
    };
    final style = AppType.chatBody(context, color: textColor);
    // A generation request (generation mode's parameter header on the first
    // line): the description is the bubble, the parameters a small line under
    // the bubble; the header itself is for the host's plugin.
    final generate = GenerateHeader.parse(text);
    final shown = generate?.description ?? text;
    final (:quote, :body) = splitQuote(shown);
    final interactive = pendingLabel == null;
    // Long-press selects in place. `@` references draw as chips; text with a
    // credential stays a plain SecretText.
    Widget content = ReferenceText(quote == null ? shown : body, style: style, interactive: interactive);
    if (quote != null) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The quote is display too: credentials in it stay masked.
          BubbleQuote(
            maskSecrets(quote, mark: '•'),
            color: bubbleVariant == ThemeUserBubbleStyle.gradient ? textColor : null,
          ),
          if (body.isNotEmpty) ...[const SizedBox(height: 6), content],
        ],
      );
    }

    // Its own semantics node, carrying the text; a screen reader's long-press
    // opens the menu.
    final Decoration bubbleDecoration = themeStyle.pack == null
        ? ShapeDecoration(color: surfaces.userBubble, shape: AppShape.bubble)
        : switch (bubbleVariant) {
            ThemeUserBubbleStyle.soft => ShapeDecoration(color: surfaces.userBubble, shape: themeStyle.bubbleShape()),
            ThemeUserBubbleStyle.outlined => ShapeDecoration(
              color: surfaces.userBubble.withValues(alpha: 0.72),
              shape: themeStyle.bubbleShape(
                themeStyle.userBubbleBorder ?? scheme.outlineVariant,
                themeStyle.borderWidth.clamp(0.8, 2.0),
              ),
            ),
            ThemeUserBubbleStyle.accent => ShapeDecoration(
              color: scheme.primaryContainer,
              shape: themeStyle.bubbleShape(),
            ),
            ThemeUserBubbleStyle.minimal => BoxDecoration(
              border: Border(right: BorderSide(color: themeStyle.rule ?? scheme.primary, width: 2.5)),
            ),
            ThemeUserBubbleStyle.gradient => ShapeDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.primary,
                  Oklch.fromColor(scheme.primary).copyWith(h: (Oklch.fromColor(scheme.primary).h + 24) % 360).toColor(),
                ],
              ),
              shape: themeStyle.bubbleShape(),
            ),
          };
    final bubble = Semantics(
      container: true,
      header: true,
      onLongPress: () => _menu(context),
      // The padding's taps; the text's come through MessageSelection.
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: bubbleDecoration,
          child: Padding(
            padding: themeStyle.pack == null
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
                : EdgeInsets.symmetric(
                    horizontal: themeStyle.shapes.bubblePadH,
                    vertical: themeStyle.shapes.bubblePadV,
                  ),
            child: MessageSelection(
              text: _shown,
              onQuote: onQuote,
              onEdit: onEdit,
              onMore: () => _menu(context),
              onTap: onTap,
              child: content,
            ),
          ),
        ),
      ),
    );

    final roleTag = themeStyle.pack == null ? null : themeRoleTag(context, themeStyle, user: true);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth * (themeStyle.pack == null ? 0.82 : themeStyle.shapes.bubbleMaxWidth);
        // Explicit nodes: the bubble's long-press node must not pull the
        // attachments' labels into one merged node.
        return Semantics(
          explicitChildNodes: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ?roleTag,
              if (attachments case final a?)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: pendingLabel == null ? a : Opacity(opacity: 0.72, child: a),
                ),
              if (attachments != null && shown.trim().isNotEmpty) const SizedBox(height: 8),
              if (shown.trim().isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: AnimatedOpacity(
                    opacity: pendingLabel == null ? 1 : 0.72,
                    duration: AppMotion.of(context, AppMotion.quick),
                    child: bubble,
                  ),
                ),
              if (generate case (:final header, description: _))
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: shown.trim().isEmpty && attachments == null ? 0 : GenerateParamsLine.gap,
                      right: GenerateParamsLine.inset,
                    ),
                    child: GenerateParamsLine(header: header),
                  ),
                ),
              ?stamp,
              _PendingSlot(label: pendingLabel, icon: pendingIcon, actions: pendingActions),
            ],
          ),
        );
      },
    );
  }
}

/// Position of [_PendingMeta]: when echoed (same row, label becomes null), this row and the input bar
/// the pill collapses in the same rhythm, the bubble settles smoothly, and won't "snap" shorter. While collapsing it still draws
/// Last state.
class _PendingSlot extends StatefulWidget {
  const _PendingSlot({required this.label, required this.icon, required this.actions});

  final String? label;
  final IconData icon;
  final List<(String, VoidCallback)> actions;

  @override
  State<_PendingSlot> createState() => _PendingSlotState();
}

class _PendingSlotState extends State<_PendingSlot> {
  late _PendingMeta? _last = _meta();

  _PendingMeta? _meta() => switch (widget.label) {
    final label? => _PendingMeta(label: label, icon: widget.icon, actions: widget.actions),
    null => null,
  };

  @override
  void didUpdateWidget(_PendingSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Echoed: keep the last line (without its buttons) while it folds away.
    _last =
        _meta() ??
        switch (_last) {
          final last? => _PendingMeta(label: last.label, icon: last.icon, actions: const []),
          null => null,
        };
  }

  @override
  Widget build(BuildContext context) => ExpandReveal(
    open: widget.label != null,
    duration: AppMotion.standard,
    curve: AppMotion.std,
    child: Align(alignment: Alignment.centerRight, child: _last ?? const SizedBox.shrink()),
  );
}

/// The status and text actions below the optimistic bubble; wrap at the available width when they don't fit.
///
/// The right end aligns with the bubble's straight edge (inset 8): when there is only status, the status text keeps 8; when there are actions, the last
/// Each action has its own 8pt tap area on the left and right; the text also stops at 8.
class _PendingMeta extends StatelessWidget {
  const _PendingMeta({required this.label, required this.icon, required this.actions});

  final String label;
  final IconData icon;
  final List<(String, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = DshColors.of(context).textTertiary;
    final style = theme.textTheme.labelSmall?.copyWith(color: muted);
    return Padding(
      padding: EdgeInsets.only(top: actions.isEmpty ? 4 : 0, right: actions.isEmpty ? 8 : 0),
      child: Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: muted),
              const SizedBox(width: 4),
              Flexible(child: Text(label, style: style)),
            ],
          ),
          for (final (text, onTap) in actions)
            TextButton(
              onPressed: onTap,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.padded,
                visualDensity: VisualDensity.compact,
                textStyle: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              child: Text(text),
            ),
        ],
      ),
    );
  }
}

///  "Image · 3:4 · 2 images"  under a generation request: the pending line's look
/// (12 icon, small tertiary text), its right end 8 in from the bubble's
/// straight edge.
class GenerateParamsLine extends StatelessWidget {
  const GenerateParamsLine({super.key, required this.header});

  final GenerateHeader header;

  /// Bubble → line.
  static const gap = 4.0;

  /// The bubble's right edge → the line's end.
  static const inset = 8.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = DshColors.of(context).textTertiary;
    final video = header.kind == GenerateKind.video;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(video ? AppIcons.generateVideo : AppIcons.generateImage, size: 12, color: muted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            mediaParamsLine(
              video: video,
              aspect: header.aspect,
              count: header.count,
              seconds: header.seconds,
              resolution: header.resolution,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.tabular(theme.textTheme.labelSmall!.copyWith(color: muted)),
          ),
        ),
      ],
    );
  }
}
