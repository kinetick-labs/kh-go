// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/clojure.dart';
import 'package:re_highlight/languages/cmake.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/csharp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/diff.dart';
import 'package:re_highlight/languages/dockerfile.dart';
import 'package:re_highlight/languages/dos.dart';
import 'package:re_highlight/languages/elixir.dart';
import 'package:re_highlight/languages/erlang.dart';
import 'package:re_highlight/languages/fsharp.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/gradle.dart';
import 'package:re_highlight/languages/graphql.dart';
import 'package:re_highlight/languages/groovy.dart';
import 'package:re_highlight/languages/haskell.dart';
import 'package:re_highlight/languages/http.dart';
import 'package:re_highlight/languages/ini.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/julia.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/latex.dart';
import 'package:re_highlight/languages/less.dart';
import 'package:re_highlight/languages/lua.dart';
import 'package:re_highlight/languages/makefile.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/matlab.dart';
import 'package:re_highlight/languages/nginx.dart';
import 'package:re_highlight/languages/nix.dart';
import 'package:re_highlight/languages/objectivec.dart';
import 'package:re_highlight/languages/ocaml.dart';
import 'package:re_highlight/languages/perl.dart';
import 'package:re_highlight/languages/php.dart';
import 'package:re_highlight/languages/powershell.dart';
import 'package:re_highlight/languages/properties.dart';
import 'package:re_highlight/languages/protobuf.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/r.dart';
import 'package:re_highlight/languages/ruby.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/scala.dart';
import 'package:re_highlight/languages/scss.dart';
import 'package:re_highlight/languages/shell.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/verilog.dart';
import 'package:re_highlight/languages/vim.dart';
import 'package:re_highlight/languages/vue.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';

import '../../../feel/feel.dart';
import '../../../l10n/l10n.dart';
import '../../common/edge_fade.dart';
import '../../common/fluid_bits.dart';
import '../../common/overscroll_forwarder.dart';
import '../../common/smooth_size.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import 'diff_view.dart' show DiffLineKind, parseUnifiedDiff;
import 'markdown_blocks.dart' show MarkdownReplyScope;
import 'mermaid_preview.dart';

/// Beyond this length, skip syntax highlighting (render as plain monospace) to avoid lag on large output.
const _kHighlightMaxChars = 20000;

final Highlight _hl = Highlight()
  ..registerLanguages({
    'bash': langBash,
    'c': langC,
    'clojure': langClojure,
    'cmake': langCmake,
    'cpp': langCpp,
    'csharp': langCsharp,
    'css': langCss,
    'dart': langDart,
    'diff': langDiff,
    'dockerfile': langDockerfile,
    'dos': langDos,
    'elixir': langElixir,
    'erlang': langErlang,
    'fsharp': langFsharp,
    'go': langGo,
    'gradle': langGradle,
    'graphql': langGraphql,
    'groovy': langGroovy,
    'haskell': langHaskell,
    'http': langHttp,
    'ini': langIni,
    'java': langJava,
    'javascript': langJavascript,
    'json': langJson,
    'julia': langJulia,
    'kotlin': langKotlin,
    'latex': langLatex,
    'less': langLess,
    'lua': langLua,
    'makefile': langMakefile,
    'markdown': langMarkdown,
    'matlab': langMatlab,
    'nginx': langNginx,
    'nix': langNix,
    'objectivec': langObjectivec,
    'ocaml': langOcaml,
    'perl': langPerl,
    'php': langPhp,
    'powershell': langPowershell,
    'properties': langProperties,
    'protobuf': langProtobuf,
    'python': langPython,
    'r': langR,
    'ruby': langRuby,
    'rust': langRust,
    'scala': langScala,
    'scss': langScss,
    'shell': langShell,
    'sql': langSql,
    'swift': langSwift,
    'typescript': langTypescript,
    'verilog': langVerilog,
    'vim': langVim,
    'vue': langVue,
    'xml': langXml,
    'yaml': langYaml,
  });

const _aliases = <String, String>{
  'js': 'javascript',
  'jsx': 'javascript',
  'mjs': 'javascript',
  'cjs': 'javascript',
  'node': 'javascript',
  'ts': 'typescript',
  'tsx': 'typescript',
  'py': 'python',
  'sh': 'bash',
  'zsh': 'bash',
  'fish': 'bash',
  'console': 'shell',
  'yml': 'yaml',
  'toml': 'ini',
  'html': 'xml',
  'htm': 'xml',
  'svg': 'xml',
  'c++': 'cpp',
  'cc': 'cpp',
  'cxx': 'cpp',
  'h': 'c',
  'hpp': 'cpp',
  'rs': 'rust',
  'kt': 'kotlin',
  'kts': 'kotlin',
  'md': 'markdown',
  'patch': 'diff',
  'rb': 'ruby',
  'docker': 'dockerfile',
  'make': 'makefile',
  'cs': 'csharp',
  'c#': 'csharp',
  'objc': 'objectivec',
  'objective-c': 'objectivec',
  'mm': 'objectivec',
  'pl': 'perl',
  'ps1': 'powershell',
  'pwsh': 'powershell',
  'ps': 'powershell',
  'bat': 'dos',
  'cmd': 'dos',
  'batch': 'dos',
  'tex': 'latex',
  'proto': 'protobuf',
  'gql': 'graphql',
  'hs': 'haskell',
  'ex': 'elixir',
  'exs': 'elixir',
  'erl': 'erlang',
  'fs': 'fsharp',
  'f#': 'fsharp',
  'ml': 'ocaml',
  'jl': 'julia',
  'sass': 'scss',
  'jsonc': 'json',
  'json5': 'json',
  'conf': 'ini',
  'cfg': 'ini',
  'env': 'properties',
  'sv': 'verilog',
  'vimscript': 'vim',
  'jsonl': 'json',
  'psql': 'sql',
  'mysql': 'sql',
  'postgresql': 'sql',
  'sqlite': 'sql',
};

final Set<String> _registeredLanguages = _hl.listLanguages().toSet();
final _topLevel = RegExp(r'^[A-Za-z0-9_]');

/// [language] as the highlighter knows it (`ts` → `typescript`); null when
/// it has no grammar for it.
String? normalizedLanguage(String? language) => _normalizeLanguage(language);

String? _normalizeLanguage(String? language) {
  if (language == null) return null;
  final lower = language.trim().toLowerCase();
  if (lower.isEmpty) return null;
  final resolved = _aliases[lower] ?? lower;
  return _registeredLanguages.contains(resolved) ? resolved : null;
}

/// Infer the highlight language from the file extension; return null if unknown.
String? languageForPath(String path) {
  final name = path.split('/').last;
  if (name == 'Dockerfile') return 'dockerfile';
  if (name == 'Makefile') return 'makefile';
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) return null;
  return _normalizeLanguage(name.substring(dot + 1));
}

/// Syntax highlighting is a TextSpan; when the language is unknown, it is a plain-text span.
///
/// Long code is highlighted in chunks by [codeChunks] and cached per chunk: during streaming append, earlier chunks are reused as-is,
/// Recompute only the last block; only if a single block is too long does it degrade to plain text.
TextSpan highlightCode(
  String code,
  String? language,
  Brightness brightness, {
  TextStyle? style,
  AppAccent accent = AppAccent.mist,
  ThemeSyntaxColors? syntax,
}) {
  final base = style ?? AppType.mono();
  final lang = _normalizeLanguage(language);
  if (lang == null) return TextSpan(text: code, style: base);
  final chunks = codeChunks(code);
  if (chunks.length == 1) return _highlightChunk(code, lang, brightness, base, accent, syntax);
  return TextSpan(
    style: base,
    children: [for (final chunk in chunks) _highlightChunk(chunk, lang, brightness, base, accent, syntax)],
  );
}

/// Recently highlighted blocks (LRU).
final _chunkSpans = <(String, String, Brightness, TextStyle, AppAccent, ThemeSyntaxColors?), TextSpan>{};

TextSpan _highlightChunk(
  String code,
  String language,
  Brightness brightness,
  TextStyle base,
  AppAccent accent,
  ThemeSyntaxColors? syntax,
) {
  if (code.length > _kHighlightMaxChars) return TextSpan(text: code, style: base);
  final key = (code, language, brightness, base, accent, syntax);
  final cached = _chunkSpans.remove(key);
  if (cached != null) return _chunkSpans[key] = cached;
  var span = TextSpan(text: code, style: base);
  try {
    final result = _hl.highlight(code: code, language: language);
    final renderer = TextSpanRenderer(base, dshHighlightTheme(brightness, accent, syntax));
    result.render(renderer);
    span = renderer.span ?? span;
  } catch (_) {}
  _chunkSpans[key] = span;
  if (_chunkSpans.length > 64) _chunkSpans.remove(_chunkSpans.keys.first);
  return span;
}

/// Split long code into separately highlightable chunks that concatenate exactly to the original.
///
/// Up to 200 lines is one block. Longer ones are cut after 200 lines from the previous cut, at an "empty line
/// before the next line starting at column zero (usually the next declaration); don't split inside block comments or multiline strings;
/// Hard cut if not found within 400 lines.
@visibleForTesting
List<String> codeChunks(String code) {
  var startOfLine = 0;
  for (var line = 0; line < 200; line++) {
    final end = code.indexOf('\n', startOfLine);
    if (end < 0 || end + 1 == code.length) return [code];
    startOfLine = end + 1;
  }
  final lines = <String>[];
  for (var at = 0; at < code.length;) {
    final end = code.indexOf('\n', at);
    final next = end < 0 ? code.length : end + 1;
    lines.add(code.substring(at, next));
    at = next;
  }
  final chunks = <String>[];
  var start = 0;
  var comments = 0;
  String? quote;
  for (var line = 0; line < lines.length; line++) {
    final text = lines[line];
    final count = line - start;
    if (count >= 400 ||
        (count >= 200 && comments == 0 && quote == null && lines[line - 1].trim().isEmpty && _topLevel.hasMatch(text))) {
      chunks.add(lines.sublist(start, line).join());
      start = line;
    }
    // Roughly scan this line and record whether block comments and strings continue to the next line.
    for (var i = 0; i < text.length;) {
      final open = quote;
      if (comments > 0) {
        if (text.startsWith('/*', i)) {
          comments++;
          i += 2;
        } else if (text.startsWith('*/', i)) {
          comments--;
          i += 2;
        } else {
          i++;
        }
      } else if (open != null) {
        if (text[i] == r'\') {
          i += 2;
        } else if (text.startsWith(open, i)) {
          quote = null;
          i += open.length;
        } else {
          i++;
        }
      } else if (text.startsWith('//', i) || text[i] == '#') {
        break;
      } else if (text.startsWith('/*', i)) {
        comments++;
        i += 2;
      } else if ('"\'`'.contains(text[i])) {
        final mark = text[i];
        quote = text.startsWith(mark * 3, i) ? mark * 3 : mark;
        i += quote.length;
      } else {
        i++;
      }
    }
    // Single- and double-quoted strings do not span lines (apostrophes and Rust lifetimes must not swallow everything after them).
    if (quote == '"' || quote == "'") quote = null;
  }
  chunks.add(lines.sublist(start).join());
  return chunks;
}

/// Code well: language label + header bar with a copy button + horizontally scrolling highlighted code, with optional line numbers.
///
/// All monospace foregrounds (syntax colors, line numbers) are laid only on [DshColors.codeWellBg] — that is
/// The only background color for which contrast was checked.
class CodeBlock extends StatefulWidget {
  const CodeBlock({
    super.key,
    required this.code,
    this.language,
    this.showLineNumbers = false,
    this.firstLineNumber = 1,
    this.maxHeight,
    this.embedded = false,
    this.replyActions = false,
    this.dense = false,
    this.onPreview,
  });

  final String code;
  final String? language;
  final bool showLineNumbers;
  final int firstLineNumber;
  final double? maxHeight;

  /// Embedded in the tool-row details: draw no outer frame or title bar, only the code (the outer layer already has the code-well base).
  final bool embedded;

  /// Code in the reply body: the header bar has an extra "Wrap lines" toggle; Mermaid diagrams have an extra
  ///  "Preview".
  final bool replyActions;

  /// Code in tool details: 12pt font, small heading above, left and right aligned with the small heading.
  final bool dense;

  /// Code in a reply that can be viewed as a web page (```html): the title bar gets an extra "Preview"; tapping it swaps in the web page.
  final VoidCallback? onPreview;

  @override
  State<CodeBlock> createState() => _CodeBlockState();
}

class _CodeBlockState extends State<CodeBlock> {
  /// [_cachedCode] highlighted.
  TextSpan? _span;

  /// What is drawn: [_span], plus the code that came after it, plain.
  TextSpan? _shown;
  String? _cachedCode;
  String? _cachedLanguage;
  Brightness? _cachedBrightness;
  AppAccent? _cachedAccent;
  ThemeSyntaxColors? _cachedSyntax;
  bool? _cachedDense;
  String? _cachedFontFamily;
  double? _cachedFontSize;

  /// After a successful copy, the icon flashes in place into a checkmark then reverts — lighter than a SnackBar.
  late _CopyButton _copyButton = _CopyButton(copied: false, onTap: _copy);

  /// Long lines wrap instead of scrolling horizontally.
  bool _wrap = false;
  _HeaderButton? _wrapButton;

  _HeaderButton _wrapControl(L10n l10n) {
    final hint = _wrap ? l10n.chatUnwrapLines : l10n.chatWrapLines;
    final button = _wrapButton;
    if (button != null && button.selected == _wrap && button.tooltip == hint) return button;
    return _wrapButton = _HeaderButton(
      icon: AppIcons.wrapLines,
      tooltip: hint,
      selected: _wrap,
      onTap: () {
        Feel.tap();
        setState(() => _wrap = !_wrap);
      },
    );
  }

  /// While code streams in, it is highlighted again at most this often (the
  /// last chunk of up to 8000 characters, every delta, was the cost); what
  /// came since shows plain until then.
  static const _highlightEvery = Duration(milliseconds: 250);
  Timer? _cooldown;
  Timer? _copiedReset;

  @override
  void dispose() {
    _cooldown?.cancel();
    _copiedReset?.cancel();
    super.dispose();
  }

  void _cooled() {
    _cooldown = null;
    // Still behind the code: highlight the rest.
    if (mounted && !identical(_shown, _span)) setState(() {});
  }

  bool get _mermaid => widget.language?.trim().toLowerCase() == 'mermaid';

  String get _trimmedCode {
    var code = widget.code;
    if (code.endsWith('\n')) code = code.substring(0, code.length - 1);
    return code;
  }

  void _setCopied(bool copied) => setState(() => _copyButton = _CopyButton(copied: copied, onTap: _copy));

  void _copy() {
    Clipboard.setData(ClipboardData(text: _trimmedCode));
    Feel.tap();
    _setCopied(true);
    _copiedReset?.cancel();
    _copiedReset = Timer(const Duration(milliseconds: 1200), () {
      _copiedReset = null;
      if (mounted) _setCopied(false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final brightness = Theme.of(context).brightness;
    final surfaces = DshSurfaces.of(context);
    final accent = surfaces.accent;
    final hasWallpaper = surfaces.hasWallpaper;
    final code = _trimmedCode;
    final themeStyle = DshThemeStyle.of(context);
    final syntax = themeStyle.syntax;
    final baseStyle = widget.dense ? AppType.monoSmall(color: dsh.codeWellFg) : AppType.mono(color: dsh.codeWellFg);
    final style = themeStyle.pack == null ? baseStyle : themeStyle.codeTextStyle(baseStyle);

    final diff = !widget.showLineNumbers && normalizedLanguage(widget.language) == 'diff';
    final previous = _cachedCode;
    final sameLook =
        _span != null &&
        _cachedLanguage == widget.language &&
        _cachedBrightness == brightness &&
        _cachedAccent == accent &&
        _cachedSyntax == syntax &&
        _cachedDense == widget.dense &&
        _cachedFontFamily == style.fontFamily &&
        _cachedFontSize == style.fontSize;
    if (diff) {
      // Diff rows paint their own colours; discard any previous highlighted text.
      _span = _shown = null;
      _cachedCode = null;
      _cooldown?.cancel();
      _cooldown = null;
    } else if (!sameLook || previous != code) {
      final grows = sameLook && previous != null && code.length > previous.length && code.startsWith(previous);
      if (grows && _cooldown != null) {
        _shown = TextSpan(
          style: style,
          children: [
            _span!,
            TextSpan(text: code.substring(previous.length)),
          ],
        );
      } else {
        final old = grows ? _span : null;
        _span = _shown = highlightCode(code, widget.language, brightness, style: style, accent: accent, syntax: syntax);
        // Code that grew replaced its cached prefix: the old span itself (one chunk) or its
        // last chunk (several). Drop that from the global cache unless the new span reuses it.
        for (final stale in [?old, ?old?.children?.lastOrNull]) {
          if (identical(stale, _span) || (_span!.children?.any((c) => identical(c, stale)) ?? false)) continue;
          _chunkSpans.removeWhere((_, span) => identical(span, stale));
        }
        _cachedCode = code;
        _cachedLanguage = widget.language;
        _cachedBrightness = brightness;
        _cachedAccent = accent;
        _cachedSyntax = syntax;
        _cachedDense = widget.dense;
        _cachedFontFamily = style.fontFamily;
        _cachedFontSize = style.fontSize;
        _cooldown?.cancel();
        _cooldown = grows ? Timer(_highlightEvery, _cooled) : null;
      }
    } else if (!identical(_shown, _span)) {
      // Back to exactly what was highlighted (a resync): drop the plain tail
      // the cooldown was showing after it.
      _shown = _span;
    }

    Widget body;
    if (diff) {
      body = _DiffLines(code: code, style: style, wrap: _wrap);
    } else {
      body = Padding(
        padding: EdgeInsets.fromLTRB(
          widget.dense || widget.showLineNumbers ? 12 : 16,
          widget.dense ? 4 : 12,
          widget.dense ? 12 : 16,
          12,
        ),
        child: Text.rich(_shown!),
      );
      if (!_wrap) {
        body = HorizontalEdgeFade(
          child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: body),
        );
      }
    }
    // Long-press to select text; the selection area wraps outside the horizontal swipe: in the gesture arena the horizontal swipe arrives first, and dragging goes to scrolling (placed inside the
    // SelectableText will swallow horizontal drags on Android). There is already a selection outside (selecting text
    // page) merge into that one.
    if (SelectionContainer.maybeOf(context) == null) {
      body = SelectionArea(selectionControls: glassSelectionControls, child: body);
    }
    if (widget.showLineNumbers) {
      final lineCount = '\n'.allMatches(code).length + 1;
      final gutter = List.generate(lineCount, (i) => '${widget.firstLineNumber + i}').join('\n');
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: widget.dense ? const EdgeInsets.fromLTRB(12, 4, 0, 12) : const EdgeInsets.fromLTRB(16, 12, 0, 12),
            child: SelectionContainer.disabled(
              child: Text(
                gutter,
                textAlign: TextAlign.right,
                style: AppType.tabular(style.copyWith(color: dsh.lineNumberFg)),
              ),
            ),
          ),
          Expanded(child: body),
        ],
      );
    }
    if (widget.maxHeight != null) {
      body = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight!),
        // After scrolling vertically to the end, yield to the outer message list.
        child: OverscrollForwarder(child: SingleChildScrollView(child: body)),
      );
    }

    if (widget.embedded) return body;

    final label = widget.language?.trim();
    final codeRadius = themeStyle.pack == null ? AppShape.md : themeStyle.codeRadius;
    final codeBorderRadius = themeStyle.pack == null
        ? AppShape.radiusMd
        : BorderRadius.all(Radius.circular(codeRadius));
    final codeStyle = themeStyle.components.codeBlockStyle;
    // In a reply that is itself a card, the block drops its own outline:
    // one frame, not two. A frame-only block then needs the well's fill.
    final framed =
        themeStyle.pack != null &&
        MarkdownReplyScope.of(context) &&
        (themeStyle.components.assistantStyle == ThemeAssistantStyle.card ||
            themeStyle.components.assistantStyle == ThemeAssistantStyle.quote ||
            themeStyle.components.assistantStyle == ThemeAssistantStyle.glass);
    final wellBg = hasWallpaper ? dsh.codeWellBg.withValues(alpha: 0.72) : dsh.codeWellBg;
    final wellHeader = hasWallpaper ? dsh.codeWellHeader.withValues(alpha: 0.72) : dsh.codeWellHeader;
    final wellBorder = hasWallpaper ? dsh.codeWellBorder.withValues(alpha: 0.55) : dsh.codeWellBorder;
    final boxFill = switch (codeStyle) {
      ThemeCodeBlockStyle.well => wellBg,
      ThemeCodeBlockStyle.outlined when framed => wellBg,
      ThemeCodeBlockStyle.outlined => colors.surface.withValues(alpha: 0.72),
      ThemeCodeBlockStyle.card => surfaces.card.fallbackFill,
    };
    final headerFill = switch (codeStyle) {
      _ when themeStyle.components.codeHeaderStyle == ThemeCodeHeaderStyle.plain => Colors.transparent,
      ThemeCodeBlockStyle.well => wellHeader,
      ThemeCodeBlockStyle.outlined => dsh.codeWellHeader.withValues(alpha: 0.45),
      ThemeCodeBlockStyle.card => dsh.codeWellHeader.withValues(alpha: hasWallpaper ? 0.50 : 0.7),
    };
    final boxBorderColor = codeStyle == ThemeCodeBlockStyle.outlined ? colors.outlineVariant : wellBorder;
    final boxBorderWidth = themeStyle.pack == null
        ? 0.5
        : (codeStyle == ThemeCodeBlockStyle.outlined
              ? themeStyle.borderWidth.clamp(1.0, 2.0)
              : themeStyle.borderWidth.clamp(0.5, 2.0));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: boxFill,
          shape: themeStyle.shapeFor(
            codeBorderRadius,
            framed ? BorderSide.none : BorderSide(color: boxBorderColor, width: boxBorderWidth),
          ),
        ),
        child: themeStyle.clipFor(
          codeRadius,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Title bar: language name on the left,  "Copy"  on the right, with 16 on each end (the copy button has its own 8
              // point tap edge, so the bar's right inner padding is 8).
              ColoredBox(
                color: headerFill,
                child: SizedBox(
                  height: math.max(36, _headerButtonHeight(context) + 8),
                  child: Row(
                    children: [
                      const SizedBox(width: 16),
                      if (_mermaid) ...[
                        Icon(AppIcons.diagram, size: 14, color: colors.onSurfaceVariant),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          _mermaid
                              ? l10n.chatMermaidChart
                              : label == null || label.isEmpty
                              ? 'text'
                              : label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _mermaid
                              ? theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant, fontSize: 12)
                              : AppType.monoLabel(color: colors.onSurfaceVariant),
                        ),
                      ),
                      if (widget.replyActions && widget.onPreview != null)
                        _HeaderButton(icon: AppIcons.preview, label: l10n.chatPreview, onTap: widget.onPreview!),
                      if (widget.replyActions && _mermaid)
                        _HeaderButton(
                          icon: AppIcons.preview,
                          label: l10n.chatPreview,
                          onTap: () => Navigator.of(context).push(MermaidPreviewPage.route(source: code)),
                        )
                      else if (widget.replyActions)
                        _wrapControl(l10n),
                      _copyButton,
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
              body,
            ],
          ),
        ),
      ),
    );
  }
}

/// Height of buttons with text on the title bar: 28; grows with larger font sizes so text is not clipped.
double _headerButtonHeight(BuildContext context) => math.max(28, MediaQuery.textScalerOf(context).scale(12) * 1.35 + 8);

/// Small buttons on the code well header bar ("Wrap lines" toggle, "Preview"): 28 high, same as "Copy"
/// Same set of padding; with only an icon, it's a 28 square tap target.
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.icon, required this.onTap, this.label, this.tooltip, this.selected = false});

  final IconData icon;
  final String? label;
  final String? tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    final text = label;
    Widget button = InkWell(
      onTap: onTap,
      customBorder: const StadiumBorder(),
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: AppMotion.of(context, AppMotion.quick),
        curve: AppMotion.std,
        builder: (context, animatedColor, _) {
          final ink = animatedColor ?? color;
          return SizedBox(
            height: text == null ? 28 : _headerButtonHeight(context),
            width: text == null ? 28 : null,
            child: text == null
                ? Icon(icon, size: 16, color: ink)
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 14, color: ink),
                        const SizedBox(width: 4),
                        Text(text, style: theme.textTheme.labelSmall?.copyWith(color: ink, fontSize: 12)),
                      ],
                    ),
                  ),
          );
        },
      ),
    );
    final hint = tooltip ?? label;
    button = Semantics(
      button: true,
      toggled: label == null ? selected : null,
      label: hint,
      excludeSemantics: true,
      onTap: onTap,
      child: hint == null ? button : Tooltip(message: hint, child: button),
    );
    return button;
  }
}

/// ```diff code block: whole-line coloring for additions/removals (same diff colors as the change card), hunk header with a light background;
/// When not wrapping, scroll horizontally; the row background fills the widest row.
class _DiffLines extends StatelessWidget {
  const _DiffLines({required this.code, required this.style, required this.wrap});

  final String code;
  final TextStyle style;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final dsh = DshColors.of(context);
    final colors = Theme.of(context).colorScheme;
    final hasWallpaper = DshSurfaces.maybeOf(context)?.hasWallpaper ?? false;
    final lines = parseUnifiedDiff(code);
    Widget row(String text, DiffLineKind kind) {
      final (bg, fg) = switch (kind) {
        DiffLineKind.add => (hasWallpaper ? dsh.diffAddBg.withValues(alpha: 0.78) : dsh.diffAddBg, dsh.diffAddFg),
        DiffLineKind.del => (hasWallpaper ? dsh.diffDelBg.withValues(alpha: 0.78) : dsh.diffDelBg, dsh.diffDelFg),
        DiffLineKind.hunk => (hasWallpaper ? dsh.codeWellHeader.withValues(alpha: 0.72) : dsh.codeWellHeader, dsh.diffHunkFg),
        DiffLineKind.meta => (null, colors.onSurfaceVariant),
        DiffLineKind.context => (null, dsh.codeWellFg),
      };
      return Container(
        color: bg,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          text.isEmpty ? ' ' : text,
          style: style.copyWith(color: fg),
          softWrap: wrap,
        ),
      );
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        for (final line in lines) row(line.text, line.kind),
        const SizedBox(height: 12),
      ],
    );
    if (wrap) return column;
    return LayoutBuilder(
      builder: (context, constraints) => HorizontalEdgeFade(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: IntrinsicWidth(child: column),
          ),
        ),
      ),
    );
  }
}

///  "⧉ Copy" → "✓ Copied"  on the code well title bar; the icon and text cross-fade together.
class _CopyButton extends StatelessWidget {
  const _CopyButton({required this.copied, required this.onTap});

  final bool copied;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final color = copied ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label: copied ? l10n.commonCopied : l10n.commonCopy,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: copied ? l10n.commonCopied : l10n.commonCopy,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: SizedBox(
            height: _headerButtonHeight(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: SmoothSize(
                duration: AppMotion.of(context, AppMotion.quick),
                curve: AppMotion.std,
                alignment: AlignmentDirectional.centerEnd,
                child: AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.quick),
                  child: Row(
                    key: ValueKey(copied),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (copied && AppMotion.fluid(context))
                        DrawnCheck(size: 14, color: color)
                      else
                        Icon(copied ? AppIcons.done : AppIcons.copy, size: 14, color: color),
                      const SizedBox(width: 4),
                      Text(
                        copied ? l10n.commonCopied : l10n.commonCopy,
                        style: theme.textTheme.labelSmall?.copyWith(color: color, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
