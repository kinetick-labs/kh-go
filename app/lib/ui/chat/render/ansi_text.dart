// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/material.dart';

import '../../theme/semantic_colors.dart';

/// CSI sequences (ESC[... final byte). Non-SGR (final byte not m) are always stripped and not rendered.
final _csi = RegExp('\x1B\\[([0-9;?]*)([A-Za-z])');

/// OSC sequences (ESC]... BEL / ESC\), such as terminal titles and hyperlinks. Strip directly.
final _osc = RegExp('\x1B\\][^\x07\x1B]*(?:\x07|\x1B\\\\)');

/// Remove all ANSI escapes (for copy / plain-text scenarios).
String stripAnsi(String input) => input.replaceAll(_osc, '').replaceAll(_csi, '');

/// Whether the text contains ANSI escapes (if not, take the plain-text fast path).
bool hasAnsi(String input) => input.contains('\x1B');

/// Remove OSC sequences and keep SGR coloring.
String stripOsc(String input) => input.replaceAll(_osc, '');

/// How far back to look for the start of an escape sequence: one OSC sequence (the hyperlink address is inside it)
/// It won't be longer than this, and CSI is shorter. With an upper bound, repeatedly querying in a long stretch of text with no escapes is cheap.
const _escapeLookBack = 4096;

/// When [index] falls in the middle of an escape sequence, the sequence's (start, one past the end); otherwise null.
/// Used when truncating long text: an escape sequence is either kept whole or dropped whole.
(int, int)? ansiEscapeAround(String text, int index) {
  if (index <= 0 || index >= text.length) return null;
  var esc = -1;
  final floor = index > _escapeLookBack ? index - _escapeLookBack : 0;
  for (var i = index - 1; i >= floor; i--) {
    if (text.codeUnitAt(i) == 0x1B) {
      esc = i;
      break;
    }
  }
  if (esc < 0 || esc + 1 >= text.length) return null;
  final kind = text.codeUnitAt(esc + 1);
  if (kind == 0x5D) {
    // OSC: only BEL or ST (ESC \) completes it; letters in between are not terminators.
    final limit = esc + _escapeLookBack < text.length ? esc + _escapeLookBack : text.length;
    for (var i = esc + 2; i < limit; i++) {
      final c = text.codeUnitAt(i);
      if (c == 0x07) return i >= index ? (esc, i + 1) : null;
      if (c == 0x1B) {
        final st = i + 1 < text.length && text.codeUnitAt(i + 1) == 0x5C;
        final end = st ? i + 2 : i;
        return end > index ? (esc, end) : null;
      }
    }
    return null;
  }
  // ST's ESC: [index] is sandwiched between ESC and \.
  if (kind == 0x5C) return index == esc + 1 ? (esc, esc + 2) : null;
  if (kind != 0x5B) return null;
  final (params, end) = _csiAt(text, esc);
  if (end > 0) return end > index ? (esc, end) : null;
  // Incomplete CSI (text ends here): [index] is still in its parameters; discard everything from ESC on.
  return params >= index ? (esc, index) : null;
}

/// The maximum length of a CSI recognized as one unit. True color for foreground plus background is only a little over thirty characters;
/// Anything longer (ESC[ followed by megabytes of digits) is not coloring; treat it as ordinary text, so as not to
/// Repeatedly make matches of the same length as it.
const _csiMax = 4000;

/// The `ESC[` at [esc]: where the parameters end, and one past the end of the whole sequence (if no final
/// A letter, or -1 when it exceeds [_csiMax]).
(int, int) _csiAt(String text, int esc) {
  var i = esc + 2;
  final limit = esc + _csiMax < text.length ? esc + _csiMax : text.length;
  while (i < limit) {
    final c = text.codeUnitAt(i);
    if (!((c >= 0x30 && c <= 0x39) || c == 0x3B || c == 0x3F)) break;
    i++;
  }
  if (i >= limit) return (i, -1);
  final c = text.codeUnitAt(i);
  final letter = (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
  return (i, letter ? i + 1 : -1);
}

/// Walk through a piece of text and remember "the coloring still in effect up to this point".
///
/// When tinted text is split in the middle and rendered separately (the truncated tail, each line of the full-text page), here
/// Prefixing a segment with [prefix] makes the color the same as when rendered continuously. Only look at escape sequences; do not build
/// TextSpan; the cursor only moves forward, and the entire text is scanned only once, regardless of how many segments it is split into.
class SgrCarry {
  SgrCarry(this.source);

  final String source;

  /// How many characters the CSI sequences that were traversed (colored and non-colored) took up in total.
  int escapeChars = 0;

  String? _fg;
  String? _bg;
  bool _bold = false;
  bool _italic = false;
  bool _underline = false;
  String? _prefix = '';

  /// Position of the next ESC; -1 means none after this, -2 means not found yet.
  int _next = -2;
  int _from = 0;

  /// Advance to [end] (exclusive). [end] can only move forward.
  void advanceTo(int end) {
    while (true) {
      if (_next == -2) _next = source.indexOf('\x1B', _from);
      if (_next < 0 || _next >= end) return;
      final esc = _next;
      final csi = esc + 1 < source.length && source.codeUnitAt(esc + 1) == 0x5B;
      final (params, stop) = csi ? _csiAt(source, esc) : (esc, -1);
      // Sequences that cross [end] are left for next time.
      if (stop > end) return;
      _from = esc + 1;
      _next = -2;
      if (stop < 0) continue;
      escapeChars += stop - esc;
      if (source.codeUnitAt(params) == 0x6D) _apply(source.substring(esc + 2, params));
    }
  }

  /// Consistent with [parseAnsi]'s interpretation of the same parameter string, but records the parameters themselves rather than colors.
  void _apply(String raw) {
    final params = (raw.isEmpty ? '0' : raw).split(';').map((s) => int.tryParse(s) ?? 0).toList();
    for (var i = 0; i < params.length; i++) {
      final code = params[i];
      switch (code) {
        case 0:
          _fg = _bg = null;
          _bold = _italic = _underline = false;
        case 1:
          _bold = true;
        case 3:
          _italic = true;
        case 4:
          _underline = true;
        case 22:
          _bold = false;
        case 23:
          _italic = false;
        case 24:
          _underline = false;
        case 39:
          _fg = null;
        case 49:
          _bg = null;
        case (>= 30 && <= 37) || (>= 90 && <= 97):
          _fg = '$code';
        case (>= 40 && <= 47) || (>= 100 && <= 107):
          _bg = '$code';
        case 38 || 48:
          if (i + 1 >= params.length) break;
          String? colour;
          if (params[i + 1] == 5) {
            if (i + 2 >= params.length) {
              i += 1;
            } else {
              final n = params[i + 2];
              if (n >= 0 && n <= 255) colour = '$code;5;$n';
              i += 2;
            }
          } else if (params[i + 1] == 2) {
            if (i + 4 >= params.length) {
              i = params.length - 1;
            } else {
              colour = '$code;2;${params[i + 2]};${params[i + 3]};${params[i + 4]}';
              i += 4;
            }
          }
          if (colour != null) {
            if (code == 38) {
              _fg = colour;
            } else {
              _bg = colour;
            }
          }
      }
    }
    _prefix = null;
  }

  /// Sequence prepended to the next text segment; empty string when no coloring is active.
  String get prefix {
    if (_prefix case final cached?) return cached;
    final parts = [if (_bold) '1', if (_italic) '3', if (_underline) '4', ?_fg, ?_bg];
    return _prefix = parts.isEmpty ? '' : '\x1B[${parts.join(';')}m';
  }
}

class _SgrState {
  Color? fg;
  Color? bg;
  bool bold = false;
  bool italic = false;
  bool underline = false;

  void reset() {
    fg = null;
    bg = null;
    bold = false;
    italic = false;
    underline = false;
  }

  TextStyle apply(TextStyle base) => base.copyWith(
    color: fg ?? base.color,
    backgroundColor: bg ?? base.backgroundColor,
    fontWeight: bold ? FontWeight.w600 : base.fontWeight,
    fontStyle: italic ? FontStyle.italic : base.fontStyle,
    decoration: underline ? TextDecoration.underline : base.decoration,
  );
}

/// Parses SGR-colored text into TextSpan. [ansi16] is the SGR 30-37 / 90-97 palette.
TextSpan parseAnsi(String input, TextStyle base, List<Color> ansi16) {
  final source = input.replaceAll(_osc, '');
  if (!hasAnsi(source)) return TextSpan(text: source, style: base);
  final children = <TextSpan>[];
  final sgr = _SgrState();
  var last = 0;
  void flushText(int end) {
    if (end > last) {
      children.add(TextSpan(text: source.substring(last, end), style: sgr.apply(base)));
    }
  }

  for (final m in _csi.allMatches(source)) {
    flushText(m.start);
    last = m.end;
    if (m[2] != 'm') continue;
    final params = (m[1]!.isEmpty ? '0' : m[1]!).split(';').map((s) => int.tryParse(s) ?? 0).toList();
    var i = 0;
    while (i < params.length) {
      final code = params[i];
      switch (code) {
        case 0:
          sgr.reset();
        case 1:
          sgr.bold = true;
        case 3:
          sgr.italic = true;
        case 4:
          sgr.underline = true;
        case 22:
          sgr.bold = false;
        case 23:
          sgr.italic = false;
        case 24:
          sgr.underline = false;
        case 39:
          sgr.fg = null;
        case 49:
          sgr.bg = null;
        case >= 30 && <= 37:
          sgr.fg = ansi16[code - 30];
        case >= 90 && <= 97:
          sgr.fg = ansi16[code - 82];
        case >= 40 && <= 47:
          sgr.bg = ansi16[code - 40].withValues(alpha: 0.18);
        case >= 100 && <= 107:
          sgr.bg = ansi16[code - 92].withValues(alpha: 0.18);
        case 38 || 48:
          final (color, consumed) = _extendedColor(params, i, ansi16);
          if (code == 38) {
            sgr.fg = color ?? sgr.fg;
          } else {
            sgr.bg = color?.withValues(alpha: 0.18) ?? sgr.bg;
          }
          i += consumed;
        default:
          break;
      }
      i++;
    }
  }
  flushText(source.length);
  return TextSpan(style: base, children: children);
}

/// 38;5;n (xterm256) / 38;2;r;g;b (truecolor). Returns (color, number of extra parameters consumed).
(Color?, int) _extendedColor(List<int> params, int i, List<Color> ansi16) {
  if (i + 1 >= params.length) return (null, 0);
  switch (params[i + 1]) {
    case 5:
      if (i + 2 >= params.length) return (null, 1);
      return (_xterm256(params[i + 2], ansi16), 2);
    case 2:
      if (i + 4 >= params.length) return (null, params.length - i - 1);
      return (
        Color.fromARGB(255, params[i + 2].clamp(0, 255), params[i + 3].clamp(0, 255), params[i + 4].clamp(0, 255)),
        4,
      );
    default:
      return (null, 0);
  }
}

Color? _xterm256(int n, List<Color> ansi16) {
  if (n < 0 || n > 255) return null;
  if (n < 16) return ansi16[n];
  if (n < 232) {
    // 6×6×6 color cube
    final v = n - 16;
    const steps = [0, 95, 135, 175, 215, 255];
    return Color.fromARGB(255, steps[v ~/ 36], steps[(v % 36) ~/ 6], steps[v % 6]);
  }
  final gray = 8 + (n - 232) * 10;
  return Color.fromARGB(255, gray, gray, gray);
}

/// Selectable text with ANSI coloring; memoize parse results by (text, palette).
///
/// Can only be laid on the code well ([DshColors.codeWellBg]): the ANSI palette's contrast is tuned for the well background.
class AnsiText extends StatefulWidget {
  const AnsiText({super.key, required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<AnsiText> createState() => _AnsiTextState();
}

class _AnsiTextState extends State<AnsiText> {
  TextSpan? _span;
  String? _parsedText;
  TextStyle? _parsedStyle;
  List<Color>? _parsedPalette;

  @override
  Widget build(BuildContext context) {
    final palette = DshColors.of(context).ansi;
    if (_span == null ||
        _parsedText != widget.text ||
        _parsedStyle != widget.style ||
        !identical(_parsedPalette, palette)) {
      _span = parseAnsi(widget.text, widget.style, palette);
      _parsedText = widget.text;
      _parsedStyle = widget.style;
      _parsedPalette = palette;
    }
    return SelectableText.rich(_span!);
  }
}
