// The full text behind a clipped tool output (or a clipped section of the
// step page): every line of it, built a screenful at a time, ANSI colours
// kept, selectable, with copy-all and a jump to the end.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../common/brief_notice.dart';
import '../common/side_insets.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'render/ansi_text.dart';

/// Integer with thousands separators ("12,480 lines").
String formatCount(BuildContext context, int value) =>
    NumberFormat.decimalPattern(context.l10n.localeName).format(value);

/// When a line exceeds this many characters, split it into segments laid out separately (JSON compressed onto one line can be several MB;
/// cut not visible with automatic line wrapping).
const _maxRowChars = 4000;

/// The scrollbar can be dragged when the line count does not exceed this.
const _dragRows = 1500;

/// Full-text page for a long text.
class OutputPage extends StatefulWidget {
  const OutputPage({super.key, required this.title, required this.text, this.ansi = false, this.color});

  final String title;
  final String text;

  /// Parse with ANSI coloring; when off, display as-is.
  final bool ansi;

  /// Text color; defaults to the code well foreground color (pass danger color for errors).
  final Color? color;

  static Route<void> route({required String title, required String text, bool ansi = false, Color? color}) =>
      MaterialPageRoute<void>(
        builder: (_) => OutputPage(title: title, text: text, ansi: ansi, color: color),
      );

  @override
  State<OutputPage> createState() => _OutputPageState();
}

/// Each segment's [start, end) in the source text (excluding line-ending newline). Long lines are split again by [_maxRowChars],
/// Do not split surrogate pairs or escape sequences.
List<int> _rowBounds(String text, {required bool ansi}) {
  final bounds = <int>[];
  var start = 0;
  while (true) {
    final nl = text.indexOf('\n', start);
    final end = nl < 0 ? text.length : nl;
    var from = start;
    while (end - from > _maxRowChars) {
      var cut = from + _maxRowChars;
      if (ansi) {
        if (ansiEscapeAround(text, cut) case (final escape, _) when escape > from) cut = escape;
      }
      if ((text.codeUnitAt(cut - 1) & 0xFC00) == 0xD800) cut--;
      bounds
        ..add(from)
        ..add(cut);
      from = cut;
    }
    bounds
      ..add(from)
      ..add(end);
    if (nl < 0) return bounds;
    start = nl + 1;
  }
}

class _OutputPageState extends State<OutputPage> {
  final _controller = ScrollController(keepScrollOffset: false);

  late final bool _coloured = widget.ansi && hasAnsi(widget.text);

  /// Text used for layout: when coloring, strip OSC first (title, hyperlinks), leaving only color sequences.
  late final String _source = _coloured ? stripOsc(widget.text) : widget.text;

  /// Boundaries of each segment; segment text is sliced and colors parsed only when used.
  late final List<int> _bounds = _rowBounds(_source, ansi: _coloured);

  /// When coloring, the color sequences still active at the start of each segment (only non-empty ones are recorded): if red text spans three lines,
  /// The latter two lines must prepend that red when parsed separately. Scan escape sequences only once; do not build TextSpans.
  late final Map<int, String> _carried = _carry();
  int _escapeChars = 0;

  late final int _lines = '\n'.allMatches(widget.text).length + 1;

  Map<int, String> _carry() {
    if (!_coloured) return const {};
    final carried = <int, String>{};
    final carry = SgrCarry(_source);
    for (var row = 0; row * 2 < _bounds.length; row++) {
      final prefix = carry.prefix;
      if (prefix.isNotEmpty) carried[row] = prefix;
      carry.advanceTo(_bounds[row * 2 + 1]);
    }
    _escapeChars = carry.escapeChars;
    return carried;
  }

  /// Ordered backward from the end (reversed list). The list builds rows on demand and row heights vary; to scroll far, only
  /// Laying out every line along the way would freeze with tens of thousands of lines; so "jump to end" doesn't scroll, but switches to
  /// A list laid out from the last line, regardless of line count.
  bool _fromEnd = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleEnd() {
    // Fits on one screen: nothing to jump to, and reverse ordering would sink content to the bottom.
    if (!_fromEnd && _controller.hasClients && _controller.position.maxScrollExtent <= 0) return;
    Feel.tick();
    setState(() => _fromEnd = !_fromEnd);
  }

  Future<void> _copyAll() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Feel.tap();
    await Clipboard.setData(ClipboardData(text: widget.ansi ? stripAnsi(widget.text) : widget.text));
    messenger?.showBriefNotice(l10n.chatOutputCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final padding = MediaQuery.paddingOf(context);
    final style = AppType.mono(size: 12.5, color: widget.color ?? dsh.codeWellFg, height: 1.55);

    final source = _source;
    final carried = _carried;
    final palette = dsh.ansi;
    final rows = _bounds.length ~/ 2;
    // Character count does not include color control codes.
    final chars = source.length - _escapeChars;
    InlineSpan rowAt(int i) {
      final text = source.substring(_bounds[i * 2], _bounds[i * 2 + 1]);
      if (!_coloured) return TextSpan(text: text);
      final prefix = carried[i];
      return parseAnsi(prefix == null ? text : prefix + text, style, palette);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dshSystemOverlay(theme.brightness),
      child: AppBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SideSafeArea(
            child: Column(
              children: [
                SizedBox(height: padding.top),
                SizedBox(
                  height: 56,
                  child: BackdropGroup(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          GlassIconButton(
                            icon: AppIcons.back,
                            tooltip: l10n.commonBack,
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(height: 1.25),
                                ),
                                Text(
                                  l10n.chatOutputSummary(
                                    _lines,
                                    formatCount(context, _lines),
                                    formatCount(context, chars),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 12, color: dsh.textTertiary),
                                ),
                              ],
                            ),
                          ),
                          GlassIconButton(
                            icon: _fromEnd ? AppIcons.scrollToTop : AppIcons.scrollToBottom,
                            tooltip: _fromEnd ? l10n.chatOutputToStart : l10n.chatOutputToEnd,
                            onPressed: _toggleEnd,
                          ),
                          const SizedBox(width: 8),
                          GlassIconButton(icon: AppIcons.copy, tooltip: l10n.chatOutputCopyAll, onPressed: _copyAll),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, math.max(padding.bottom, 16)),
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: dsh.codeWellBg,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: AppShape.radiusMd,
                          side: BorderSide(color: dsh.codeWellBorder, width: 0.5),
                        ),
                      ),
                      child: Squircle.clip(
                        radius: AppShape.md,
                        child: SelectionArea(
                          selectionControls: glassSelectionControls,
                          child: Scrollbar(
                            controller: _controller,
                            // Dragging the slider is like scrolling far away; with many rows it still stutters.
                            interactive: rows <= _dragRows,
                            child: ListView.builder(
                              // Changing direction means switching to another list, starting from its own beginning.
                              key: ValueKey(_fromEnd),
                              controller: _controller,
                              reverse: _fromEnd,
                              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                              itemCount: rows,
                              itemBuilder: (context, i) => Text.rich(rowAt(_fromEnd ? rows - 1 - i : i), style: style),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
