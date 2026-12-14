import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import '../render/code_block.dart';
import 'dsh_ui_dialect_card.dart';
import 'dsh_ui_model.dart';
import 'dsh_ui_partial.dart';
import 'dsh_ui_reply.dart';
import 'dsh_ui_scope.dart';
import 'dsh_ui_skeleton.dart';
import 'dsh_ui_widgets.dart';
import '../../common/smooth_size.dart';

/// A ```` ```dsh-ui ```` fenced code block, hooked into `MarkdownBody`'s `codeBuilder`
/// After:
///
/// | Case | Display |
/// |---|---|
/// | Fence not closed, still streaming, with completed components | View cards: completed components appear one by one; the one being written is drawn as a gray block |
/// | Fence not closed, still streaming (cursor sentinel in code) | Skeleton (guess shape from half text) |
/// | Fence not closed, not streaming (interrupted) | Fallback: "View did not finish generating" + raw code |
/// | Closed, parse failure / unrecognized root node / too large | Fallback:  "This view's format is invalid"  + raw code +  "Ask it to resend"  |
/// | Closed, genui format (`DshUiView.dialect`) | Read-only plugin view; falls back when the whole block can't be drawn, but offers no "Let It Resend"  |
/// | Closed, drawable | View card |
///
/// Context needed for interaction is read from [DshUiScope]; if absent, it is read-only.
class DshUiBlock extends StatefulWidget {
  const DshUiBlock({super.key, required this.source, this.streaming = false, this.closed = true});

  /// Text inside the fence (cursor sentinel removed).
  final String source;

  /// This reply is still streaming, and the cursor is in this block.
  final bool streaming;

  /// Fence is closed (gpt_markdown `codeBuilder`'s `closed`).
  final bool closed;

  @override
  State<DshUiBlock> createState() => _DshUiBlockState();
}

class _DshUiBlockState extends State<DshUiBlock> {
  /// This block streamed in during this display: the chart growth plays only when generation finishes. It does not play when browsing history.
  bool _sawStreaming = false;
  DshUiSkeleton? _skeleton;

  // While streaming: the finished part, drawn as the card it will become.
  // Each is rebuilt only when what it shows changes, not on every token.
  int _partialSignature = -1;
  DshUiView? _partialView;
  bool _partialLive = false;
  List<DshUiGhostPart>? _tailParts;
  Widget? _tail;
  Widget? _partialCard;
  DshUiView? _cardView;
  Widget? _cardTail;

  /// The finished part was shown as a card while streaming.
  bool _shownPartial = false;

  String _scanned = '';
  DshUiPartial? _scan;

  /// [_scan] is what [_scanned] reads as (null included: nothing finished yet).
  bool _hasScan = false;

  /// [readDshUiPartial], read again only when the text added since the last
  /// read has a bracket: nothing can finish or start without one, and most
  /// tokens have none.
  DshUiPartial? _readPartial(String source) {
    final previous = _scanned;
    _scanned = source;
    if (_hasScan && source.length >= previous.length && source.startsWith(previous)) {
      if (!_brackets.hasMatch(source.substring(previous.length))) return _scan;
    }
    _hasScan = true;
    return _scan = readDshUiPartial(source);
  }

  /// The card for what of [source] is finished, or null while there is
  /// nothing finished to show (the skeleton stays).
  Widget? _streamingCard(String source) {
    final partial = _readPartial(source);
    // The source only grows: what was shown stays (a malformed stretch
    // later on does not take it away).
    if (partial == null) return _partialCard;
    if (partial.signature != _partialSignature) {
      _partialSignature = partial.signature;
      if (_parsePartial(partial) case DshUiParsed(:final view) when view.dialect == null) {
        _partialLive = view.live != null;
        // A live card's inputs come alive once it is finished; until then its
        // drawing is the first one, from its starting data.
        _partialView = view.live == null
            ? view
            : DshUiView(
                root: view.root,
                title: view.title,
                issues: view.issues,
                bytes: view.bytes,
                version: view.version,
              );
      }
    }
    final view = _partialView;
    if (view == null) return null;
    final parts = partial.finished
        ? const <DshUiGhostPart>[]
        : partial.tailStart < 0
        ? const [DshUiGhostPart(DshUiGhost.text)]
        : guessDshUiShape(source.substring(partial.tailStart)).parts;
    if (!listEquals(parts, _tailParts)) {
      _tailParts = parts;
      _tail = parts.isEmpty ? null : DshUiGhostParts(key: const ValueKey('tail'), parts: parts);
    }
    if (_partialCard == null || !identical(_cardView, view) || !identical(_cardTail, _tail)) {
      _cardView = view;
      _cardTail = _tail;
      _partialCard = DshUiCard(
        key: const ValueKey('card'),
        view: view,
        animate: true,
        appear: true,
        liveLook: _partialLive,
        trailing: _tail,
      );
    }
    _shownPartial = true;
    return _partialCard;
  }

  bool _resending = false;
  bool _resent = false;

  Future<void> _resend(DshUiSend send, String text) async {
    if (_resending || _resent) return;
    setState(() => _resending = true);
    var ok = false;
    try {
      ok = await send(text);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _resending = false;
      _resent = ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final source = widget.source;
    final Widget child;
    final String key;
    final streamed = !widget.closed && widget.streaming ? _streamingCard(source) : null;
    if (streamed != null) {
      _sawStreaming = true;
      key = 'view';
      child = streamed;
    } else if (!widget.closed && widget.streaming) {
      _sawStreaming = true;
      key = 'skeleton';
      final shape = guessDshUiShape(source);
      final previous = _skeleton;
      child = previous != null && previous.shape.title == shape.title && listEquals(previous.shape.parts, shape.parts)
          ? previous
          : DshUiSkeleton(shape: shape);
    } else if (!widget.closed) {
      key = 'interrupted';
      child = DshUiFallback(source: source, message: l10n.viewUiIncomplete);
    } else {
      switch (parseDshUi(source)) {
        case DshUiParsed(:final view) when view.dialect != null:
          key = 'view';
          child = DshUiDialectCard(key: ValueKey(source), view: view, animate: _sawStreaming);
        case DshUiParsed(:final view):
          key = 'view';
          // Also for a card without data: its timers and checklists keep their state.
          final scope = DshUiScope.maybeOf(context);
          child = DshUiCard(
            // The same card the streamed part was drawn in: what is already
            // on screen stays put; only what is new arrives.
            key: _shownPartial ? const ValueKey('card') : ValueKey(source),
            view: view,
            // A live card is rebuilt around its inputs once finished; what was
            // already shown must not grow in a second time.
            animate: _sawStreaming && !(_shownPartial && view.live != null),
            appear: _shownPartial,
            // The whole source, not its hash: a revised card never picks up another's edits.
            memoryKey: scope == null ? null : '${scope.sessionId}/${scope.messageId}/$source',
          );
        case DshUiInvalid(dialect: _?):
          // Another plugin's format that maps to nothing here: fine where it
          // came from, so no resend.
          key = 'invalid';
          child = DshUiFallback(source: source, message: l10n.viewUiDialectInvalid);
        case DshUiInvalid(:final resendText):
          key = 'invalid';
          final scope = DshUiScope.maybeOf(context);
          final send = scope?.onAskResend;
          final canSend = send != null && scope!.state.canAnswer && !_resent;
          child = DshUiFallback(
            source: source,
            message: l10n.viewUiInvalid,
            busy: _resending,
            onResend: canSend ? () => _resend(send, resendText) : null,
          );
      }
    }
    final duration = AppMotion.of(context, AppMotion.standard);
    _skeleton = child is DshUiSkeleton ? child : null;
    return SmoothSize(
      duration: duration,
      curve: AppMotion.std,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: AppMotion.enter,
        switchOutCurve: AppMotion.exit,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
        child: KeyedSubtree(key: ValueKey(key), child: child),
      ),
    );
  }
}

final _brackets = RegExp(r'[{}\[\]]');

/// The finished part as a view; null when it cannot be drawn (it never
/// throws: a half-written card must not take the message down with it).
DshUiParse? _parsePartial(DshUiPartial partial) {
  try {
    return parseDshUiUncached(jsonEncode(partial.json));
  } on Object {
    return null;
  }
}

/// Fallback: one line of small text + raw code (JSON highlighted) + optional "Ask it to resend".
class DshUiFallback extends StatelessWidget {
  const DshUiFallback({super.key, required this.source, required this.message, this.onResend, this.busy = false});

  final String source;
  final String message;

  /// When null, the button is not shown (no scope, this turn is still running, already sent, or already expired).
  final VoidCallback? onResend;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 32,
          child: Row(
            children: [
              Icon(AppIcons.info, size: 16, color: dsh.textTertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(message, style: theme.textTheme.bodySmall?.copyWith(color: dsh.textTertiary)),
              ),
              if (onResend != null || busy)
                TextButton(
                  onPressed: busy ? null : onResend,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const StadiumBorder(),
                  ),
                  child: busy
                      ? SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: theme.colorScheme.primary),
                        )
                      : Text(l10n.viewUiResend),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        CodeBlock(code: source.trim(), language: 'json'),
      ],
    );
  }
}

/// If a user message is `[dsh-ui reply]`, the small label text to use on the bubble ( "Selected: Plan A");
/// It does not return null.
String? dshUiReplyChip(String text) => parseDshUiReply(text)?.chipLabel;
