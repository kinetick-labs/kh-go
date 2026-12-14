import 'dart:convert';

import 'package:dsh_client/dsh_client.dart';

import '../../l10n/l10n.dart';
import '../common/tool_glyph.dart';
import 'dsh_ui/dsh_ui_model.dart' show DshUiParse, DshUiParsed;
import 'dsh_ui/dsh_ui_plugin.dart';
import '../../state/sessions_state.dart' show localWorkspaceDir;
import 'render/code_block.dart' show languageForPath;
import 'render/diff_view.dart';

/// Native card for plugin tools (the `dsh-go/view` in result meta, see
/// `docs/design/native-plugins-views.md` §8): null = none;
/// `DshUiInvalid` = present but can't be drawn. Read only on successful calls; parsed and cached per meta object.
DshUiParse? toolCardParse(ToolChatItem item) {
  if (item.status != ToolStatus.succeeded) return null;
  final meta = item.meta;
  if (meta is! Map || !meta.containsKey(toolCardViewKey)) return null;
  return parsePluginView(meta[toolCardViewKey], budget: PluginViewBudget.toolCard);
}

/// Generated images / videos (`dsh-go/media` in the result meta, see
/// `docs/design/media-generation.md` §2.5): null = none. Read in any state (video
/// First return a "Generating", with reason even on failure); parsing is cached by meta object.
MediaMeta? toolMedia(ToolChatItem item) {
  final meta = item.meta;
  if (meta is! Map || !meta.containsKey(mediaMetaKey)) return null;
  final cached = _media[meta];
  if (cached != null) return cached.$1;
  final parsed = MediaMeta.fromToolMeta(meta);
  _media[meta] = (parsed,);
  return parsed;
}

final _media = Expando<(MediaMeta?,)>('media');

typedef QuestionReply = ({String id, String question, String answer});

final _questionReplies = Expando<List<QuestionReply>>('question replies');

/// A durable receipt, only from a successful question tool's saved answer.
/// Unknown/malformed results retain the ordinary raw tool detail.
List<QuestionReply> toolQuestionReplies(ToolChatItem item) {
  if (item.name != 'ask_user_question' || item.status != ToolStatus.succeeded) return const [];
  return _questionReplies[item] ??= _parseQuestionReplies(item);
}

List<QuestionReply> _parseQuestionReplies(ToolChatItem item) {
  final questions = ToolView._decode(item.arguments)?['questions'];
  final answers = ToolView._decode(item.resultText)?['answers'];
  if (questions is! List || answers is! List || answers.isEmpty) return const [];
  final labels = <String, String>{};
  for (final question in questions) {
    if (question is! Map) return const [];
    final id = question['id'];
    final text = question['question'];
    if (id is! String || id.isEmpty || text is! String || text.trim().isEmpty || labels.containsKey(id)) {
      return const [];
    }
    final header = question['header'];
    labels[id] = header is String && header.trim().isNotEmpty ? header : text;
  }
  final replies = <QuestionReply>[];
  final seen = <String>{};
  for (final answer in answers) {
    if (answer is! Map) return const [];
    final id = answer['id'];
    final selected = answer['selected'];
    final custom = answer['custom'];
    if (id is! String ||
        !labels.containsKey(id) ||
        !seen.add(id) ||
        selected is! List ||
        selected.any((value) => value is! String || value.trim().isEmpty) ||
        (custom != null && custom is! String)) {
      return const [];
    }
    final text = [...selected.cast<String>(), if (custom is String && custom.trim().isNotEmpty) custom].join('\n');
    if (text.isEmpty) return const [];
    replies.add((id: id, question: labels[id]!, answer: text));
  }
  return List.unmodifiable(replies);
}

/// This call carries a renderable native card (plugin card, media card, or question receipt).
bool hasToolCard(ToolChatItem item) =>
    toolCardParse(item) is DshUiParsed || toolMedia(item) != null || toolQuestionReplies(item).isNotEmpty;

/// Tool call with a native card; where the card is drawn (`ToolCallRow.card`).
enum ToolCardPlacement {
  /// In the tool row: the card is expanded by default; parameters and results are tucked under "Details"  below the card.
  inline,

  /// The card itself left in the message stream after a turn collapses (no tool rows).
  cardOnly,

  /// The line folded into the process: the card is already outside, so this is just a normal tool row.
  rowOnly,
}

/// When there is no sandbox backend on the device, the first bash under KH Go's default `workspace-write` preset is rejected,
/// The model then retries with `danger-full-access` and triggers approval. This failure is not the user's fault,
/// The tool row should show this as a neutral "needs authorization", not a red error.
const _sandboxUnavailableMarker = 'no sandbox backend is usable';

// KH Go 0.3 keeps what grep / glob found when ripgrep could not read part of the
// tree, and ends the result with this note; the presentation meta does not
// carry the flag, so the text is the only signal.
const _partialSearchMarker = '(Incomplete result: ripgrep reported an error for part of this search';

/// Display view for one tool call: verb, summary, command, diff, read window...
///
/// Everything is computed on the fly from [ToolChatItem], but diff (LCS) isn't cheap, so lazy + driven by the tool row's
/// State is reused by input identity ([matches]).
class ToolView {
  ToolView._(this.item);

  factory ToolView.of(ToolChatItem item, [ToolView? previous]) =>
      previous != null && previous.matches(item) ? previous : ToolView._(item);

  final ToolChatItem item;
  final _locale = AppLocale.current;

  /// Parsed arguments; null while streaming (incomplete JSON). Parse on use: each activity bar update is for the previous tool
  /// builds the view and only reads [command]; it shouldn't parse the entire write content every time.
  late final Map<String, Object?>? args = _decode(item.arguments);

  String get name => item.name;

  /// Reuse if the input hasn't changed (result fragment and meta come from the event object; identity is stable).
  bool matches(ToolChatItem other) => _locale == AppLocale.current && sameInput(item, other);

  static bool sameInput(ToolChatItem item, ToolChatItem other) =>
      identical(item, other) ||
      (other.callId == item.callId &&
          other.name == item.name &&
          other.status == item.status &&
          other.arguments == item.arguments &&
          identical(other.resultParts, item.resultParts) &&
          identical(other.meta, item.meta) &&
          other.failure == item.failure &&
          other.pendingApproval?.eventId == item.pendingApproval?.eventId);

  static Map<String, Object?>? _decode(String raw) {
    // An object's JSON ends in `}`. Arguments still streaming mostly don't:
    // skip the parse that would throw on every delta.
    if (!raw.trimRight().endsWith('}')) return null;
    try {
      final value = jsonDecode(raw);
      return value is Map<String, Object?> ? value : null;
    } on FormatException {
      return null;
    }
  }

  static final _argPatterns = <String, RegExp>{};
  static final _escape = RegExp(r'\\(u[0-9a-fA-F]{4}|.)');
  static final _whitespace = RegExp(r'\s+');
  static final _httpScheme = RegExp(r'^https?://');
  static final _numberedLine = RegExp(r'^(\d+): ?(.*)$');
  static const _maxSummaryInput = 512;

  /// Reads a string parameter; while the JSON is still streaming, extract as much as possible from the partial raw text.
  String? arg(String key) {
    final value = args?[key];
    if (value is String) return value;
    if (args != null) return null;
    final pos = item.arguments.indexOf('"$key"');
    if (pos < 0) return null;
    final pattern = _argPatterns[key] ??= RegExp('"${RegExp.escape(key)}"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)');
    final match = pattern.matchAsPrefix(item.arguments, pos) ?? pattern.allMatches(item.arguments, pos).firstOrNull;
    if (match == null) return null;
    return _unescape(match.group(1)!);
  }

  static String _unescape(String s) {
    if (!s.contains(r'\')) return s;
    return s.replaceAllMapped(_escape, (m) {
      final e = m.group(1)!;
      return switch (e[0]) {
        'n' => '\n',
        't' => '\t',
        'r' => '',
        'u' when e.length == 5 => String.fromCharCode(int.parse(e.substring(1), radix: 16)),
        _ => e,
      };
    });
  }

  bool get isTerminal => const {'bash', 'pwsh', 'job_output'}.contains(name);

  bool get isActive => switch (item.status) {
    ToolStatus.streaming || ToolStatus.running || ToolStatus.awaitingApproval => true,
    _ => false,
  };

  /// The first bash hits the "no sandbox available" rejection (see [_sandboxUnavailableMarker]).
  late final bool sandboxBlocked =
      item.status == ToolStatus.failed &&
      ((item.resultText.contains(_sandboxUnavailableMarker)) ||
          (item.failure?.reason?.contains(_sandboxUnavailableMarker) ?? false));

  /// grep / glob succeeded, but some places could not be read, so results are incomplete (see [_partialSearchMarker]).
  late final bool searchIncomplete =
      (name == 'grep' || name == 'glob') &&
      item.status == ToolStatus.succeeded &&
      item.resultText.contains(_partialSearchMarker);

  /// The result as shown: an incomplete search without the engine's English
  /// note for the model (the row says it in the person's words), keeping
  /// ripgrep's own lines about what it could not read.
  String get shownResultText {
    if (!searchIncomplete) return item.resultText;
    final at = item.resultText.indexOf(_partialSearchMarker);
    final end = item.resultText.indexOf(')', at);
    return (item.resultText.substring(0, at) + (end < 0 ? '' : item.resultText.substring(end + 1))).trimRight();
  }

  /// Verbs for tool lines ("run", "read",...).
  String get verb {
    if (name == 'str_replace_editor') {
      return switch (arg('command')) {
        'view' => appL10n.activityToolRead,
        'create' => appL10n.activityToolWrite,
        _ => appL10n.commonEdit,
      };
    }
    if (name.isEmpty) return appL10n.activityToolCall;
    return ToolGlyphs.labelFor(name);
  }

  /// read / write / edit / str_replace_editor: in Details, only list paths, do not expand parameters.
  bool get isFileTool => const {'read', 'write', 'edit', 'str_replace_editor', 'read_image'}.contains(name);

  /// Path for file-type tools.
  String? get path => arg('file_path') ?? arg('path');

  /// Full command for bash / pwsh.
  String? get command => isTerminal ? arg('command') : null;

  /// Whether the summary is a command / path / pattern (use monospace).
  bool get summaryIsCode => switch (name) {
    'bash' ||
    'pwsh' ||
    'read' ||
    'write' ||
    'edit' ||
    'str_replace_editor' ||
    'read_image' ||
    'grep' ||
    'glob' ||
    'job_output' ||
    'job_kill' => true,
    _ => false,
  };

  /// One-line summary (Text truncates it itself when displayed inline).
  String get summary => _summary();

  /// Native card for plugin tools; see [toolCardParse].
  /// Read through the parse cache each time: it starts over when the
  /// person's palette changes (a card that asked for `accent: "app"`).
  DshUiParse? get pluginView => toolCardParse(item);

  /// Generated media; see [toolMedia].
  late final MediaMeta? media = toolMedia(item);

  late final List<QuestionReply> questionReplies = toolQuestionReplies(item);

  /// Title for the native card: used as the collapsed row's summary (null when the card cannot be drawn or no title was written).
  String? get pluginTitle => switch (pluginView) {
    DshUiParsed(:final view) => view.title,
    _ => null,
  };

  String _summary() {
    String oneLine(String s) {
      final trimmed = s.trimLeft();
      if (trimmed.isEmpty) return '';
      var end = trimmed.length;
      if (end > _maxSummaryInput) {
        end = _maxSummaryInput;
        if ((trimmed.codeUnitAt(end - 1) & 0xFC00) == 0xD800) end--;
      }
      final truncated = end < trimmed.length;
      final prefix = truncated ? trimmed.substring(0, end) : trimmed;
      final normalized = prefix.trimRight().replaceAll(_whitespace, ' ');
      return truncated ? '$normalized…' : normalized;
    }
    switch (name) {
      case 'bash' || 'pwsh':
        return oneLine(arg('command') ?? arg('description') ?? '');
      // present: `files: [{path, description?}]` (the declared deliverables).
      case 'present' when args?['files'] is List:
        return [
          for (final file in args!['files'] as List)
            if (file is Map && file['path'] is String) (file['path'] as String).split('/').last,
        ].join(appL10n.activityToolListSeparator);
      case 'read' || 'write' || 'edit' || 'read_image' || 'str_replace_editor' || 'present':
        final p = path;
        return p == null ? '' : displayPath(p);
      case 'grep':
        final pattern = arg('pattern') ?? '';
        final where = arg('path');
        return where == null || where.isEmpty ? pattern : '$pattern · ${displayPath(where)}';
      case 'glob':
        return arg('pattern') ?? '';
      case 'web_fetch':
        return (arg('url') ?? '').replaceFirst(_httpScheme, '');
      case 'web_search':
        return arg('query') ?? '';
      case 'todo_write':
        final todos = args?['todos'];
        return todos is List ? appL10n.commonItemCount(todos.length) : '';
      case 'job_output' || 'job_kill':
        return arg('job_id') ?? arg('id') ?? '';
      case 'ask_user_question':
        final questions = args?['questions'];
        if (questions is List && questions.isNotEmpty) {
          final first = questions.first;
          if (first is Map && first['question'] is String) {
            return oneLine(first['question'] as String);
          }
        }
        return '';
      case 'subagent' || 'send_message' || 'workflow' || 'ralph':
        return oneLine(arg('description') ?? arg('prompt') ?? '');
      case 'skill':
        return arg('name') ?? arg('skill') ?? '';
    }
    for (final key in const [
      'command',
      'file_path',
      'path',
      'pattern',
      'query',
      'url',
      'description',
      'prompt',
      'name',
    ]) {
      final value = arg(key);
      if (value != null && value.trim().isNotEmpty) return oneLine(value);
    }
    final map = args;
    if (map != null) {
      for (final value in map.values) {
        if (value is String && value.trim().isNotEmpty) return oneLine(value);
      }
    }
    return '';
  }

  /// Readable form of parameters (the "Parameters" column in the expanded area).
  late final String prettyArguments = _pretty();

  String _pretty() {
    final map = args;
    if (map == null) return item.arguments;
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  /// Durable image blocks are authoritative; never guess images from result text.
  late final List<ImageAttachment> images = item.status == ToolStatus.succeeded
      ? item.resultParts.whereType<ImagePart>().map((part) => part.attachment).toList(growable: false)
      : const [];

  /// Legacy path-only image reads use the Host file API, not the phone filesystem.
  String? get imagePath {
    if (item.status != ToolStatus.succeeded || images.isNotEmpty || name != 'read_image') return null;
    final meta = item.meta;
    return meta is Map && meta['path'] is String ? meta['path'] as String : path;
  }

  bool get hasImages => images.isNotEmpty || imagePath != null;

  /// Explicit image reads (`read_image`, or `read` that returned an image block)
  /// preview directly beneath the standalone row without opening raw details.
  /// High-frequency capture tools stay collapsed on standalone rows and surface
  /// through group / turn thumbnail strips instead.
  bool get hasInlineImagePreview =>
      hasImages &&
      media == null &&
      pluginView is! DshUiParsed &&
      (name == 'read_image' || (name == 'read' && images.isNotEmpty));

  /// Result text (as-is, including ANSI).
  String get resultText => item.resultText;

  /// What a phone tool on HarmonyOS's engine reported, in place of a bare success
  /// or failure: opening a page isn't the job done, and an unknown isn't a
  /// failure. Null for everything else (Android's phone tools answer in prose).
  late final DshPhoneResult? phoneResult = _phoneResult();

  DshPhoneResult? _phoneResult() {
    if (!name.startsWith('mcp__phone__') || isActive) return null;
    final text = item.resultText;
    final start = text.indexOf('{');
    if (start < 0) return null;
    try {
      return DshPhoneResult.fromJson(jsonDecode(text.substring(start)));
    } catch (_) {
      return null;
    }
  }

  /// Failure reason (result text first, then failure.reason).
  String? get failureText {
    if (item.status != ToolStatus.failed) return null;
    final text = item.resultText.trim();
    if (text.isNotEmpty) return text;
    return item.failure?.reason ?? item.failure?.code;
  }

  // ---------------------------------------------------------------------------
  // Structured results: diff for edit / write, line-number window for read

  /// line-level diff for edit / write / str_replace_editor; null when no information is available.
  late final List<DiffLine>? diff = _diff();

  /// The old → new text blocks for each change this time (in file order): KH Go in the result meta takes priority
  /// Precomputed hunk (with 3 lines of context), then old/new from the parameters. null = not this kind of change.
  late final List<({String? oldText, String newText})>? changeBlocks = _changeBlocks();

  List<({String? oldText, String newText})>? _changeBlocks() {
    final fromMeta = _diffsFromMeta(item.meta);
    if (fromMeta != null) return fromMeta;
    if (name == 'edit') {
      final from = arg('old_string');
      final to = arg('new_string');
      if (from != null && to != null) return [(oldText: from, newText: to)];
    }
    if (name == 'str_replace_editor' && arg('command') == 'str_replace') {
      final from = arg('old_str');
      final to = arg('new_str');
      if (from != null && to != null) return [(oldText: from, newText: to)];
    }
    return null;
  }

  /// Line-level diff for each block in [changeBlocks], computed only once (shared by details and this round's changes).
  /// For pure insertions, the `oldText` written by KH Go is null.
  late final List<List<DiffLine>>? blockDiffs = changeBlocks == null
      ? null
      : [for (final block in changeBlocks!) computeLineDiff(block.oldText ?? '', block.newText)];

  List<DiffLine>? _diff() {
    final blocks = blockDiffs;
    if (blocks != null && blocks.isNotEmpty) return _merge(blocks);
    if (looksLikeUnifiedDiff(item.resultText)) {
      return parseUnifiedDiff(item.resultText);
    }
    return null;
  }

  static List<DiffLine> _merge(List<List<DiffLine>> blocks) {
    if (blocks.length == 1) return blocks.single;
    return [
      for (var i = 0; i < blocks.length; i++) ...[
        DiffLine(DiffLineKind.hunk, appL10n.activityDiffBlockMarker(i + 1, blocks.length)),
        ...blocks[i],
      ],
    ];
  }

  static List<({String? oldText, String newText})>? _diffsFromMeta(Object? meta) {
    if (meta is! Map) return null;
    final diffs = meta['diffs'];
    if (diffs is! List || diffs.isEmpty) return null;
    final out = <({String? oldText, String newText})>[];
    for (final d in diffs) {
      if (d is! Map) continue;
      final newText = d['newText'];
      if (newText is! String) continue;
      final oldText = d['oldText'];
      out.add((oldText: oldText is String ? oldText : null, newText: newText));
    }
    return out.isEmpty ? null : out;
  }

  /// Contents newly written to the file (write creates, or str_replace_editor create).
  String? get writtenContent {
    if (name == 'write') return arg('content');
    if (name == 'str_replace_editor' && arg('command') == 'create') {
      return arg('file_text');
    }
    return null;
  }

  late final ({int added, int removed})? diffCounts = _counts();

  ({int added, int removed})? _counts() {
    if (item.status != ToolStatus.succeeded) return null;
    final lines = diff;
    if (lines != null) return diffStats(lines);
    final content = writtenContent;
    if (content != null && content.isNotEmpty) {
      return (added: '\n'.allMatches(content.trimRight()).length + 1, removed: 0);
    }
    return null;
  }

  /// Line-number window for read: prefer meta, falling back to the `N: text` lines in the parsed result text.
  late final ({String code, int firstLine, String? language})? readWindow = readFresh();

  /// Same as [readWindow], but assembled fresh each time and not kept in the view: the change summary is borrowed only once,
  /// Don't let views in the global cache stay resident over the whole window body.
  ({String code, int firstLine, String? language})? readFresh() {
    if (name != 'read' || item.status != ToolStatus.succeeded) return null;
    final meta = item.meta;
    final p = path;
    String? language = p == null ? null : languageForPath(p);
    if (meta is Map && meta['lines'] is List) {
      final lines = <String>[];
      int? first;
      for (final line in meta['lines'] as List) {
        if (line is! Map) continue;
        final number = line['number'];
        final text = line['text'];
        if (number is! int || text is! String) continue;
        first ??= number;
        lines.add(text);
      }
      if (meta['lang'] is String) language ??= meta['lang'] as String;
      if (first != null) {
        return (code: lines.join('\n'), firstLine: first, language: language);
      }
    }
    final lines = <String>[];
    int? first;
    for (final raw in item.resultText.split('\n')) {
      final m = _numberedLine.firstMatch(raw);
      if (m == null) {
        if (first != null) break;
        continue;
      }
      first ??= int.parse(m.group(1)!);
      lines.add(m.group(2)!);
    }
    if (first == null) return null;
    return (code: lines.join('\n'), firstLine: first, language: language);
  }
}

/// Paths inside the workspace have the workspace prefix removed; the rest is unchanged.
String displayPath(String path) {
  final prefix = '$localWorkspaceDir/';
  if (path.startsWith(prefix)) return path.substring(prefix.length);
  if (path == localWorkspaceDir) return '.';
  return path;
}

/// How a [DshPhoneResult] reads in the chat: a word for the row's end, a sentence
/// for its details, and whether it deserves the row's failure red.
extension PhoneResultText on DshPhoneResult {
  bool get _unsupported => code == 'unsupported';

  /// Unknown and unsupported aren't faults of the call, and a stop was asked for.
  bool get isFault => switch (status) {
    DshPhoneStatus.failed => !_unsupported,
    DshPhoneStatus.timedOut => true,
    _ => false,
  };

  String get word => switch (status) {
    DshPhoneStatus.succeeded when evidence == DshPhoneEvidence.openedUi => appL10n.systemActionsOpenedUi,
    DshPhoneStatus.succeeded when evidence == DshPhoneEvidence.userConfirmed => appL10n.phoneDecisionContinued,
    DshPhoneStatus.succeeded when effect == DshPhoneEffect.reminderScheduled => appL10n.harmonyReminderSet,
    DshPhoneStatus.succeeded => appL10n.phoneDecisionDone,
    DshPhoneStatus.unknown => appL10n.systemActionsResultUnknown,
    DshPhoneStatus.cancelled => appL10n.commonStopped,
    DshPhoneStatus.timedOut => appL10n.phoneDecisionTimeout,
    DshPhoneStatus.failed when _unsupported => appL10n.systemActionsNotSupported,
    DshPhoneStatus.failed => appL10n.systemActionsNotRun,
  };

  String get sentence => switch (status) {
    DshPhoneStatus.succeeded => switch (effect) {
      DshPhoneEffect.openedUi => appL10n.systemActionsResultOpened,
      DshPhoneEffect.notificationPublished => appL10n.systemActionsResultNotified,
      DshPhoneEffect.clipboardWritten => appL10n.systemActionsResultClipboard,
      DshPhoneEffect.reminderScheduled => appL10n.systemActionsResultReminder,
      DshPhoneEffect.none => appL10n.systemActionsResultContinued,
    },
    DshPhoneStatus.unknown => appL10n.systemActionsResultUnknownDetail,
    DshPhoneStatus.cancelled => appL10n.systemActionsResultStopped,
    DshPhoneStatus.timedOut => appL10n.systemActionsResultTimeout,
    DshPhoneStatus.failed => switch (code) {
      'unsupported' => appL10n.systemActionsResultUnsupported,
      'not_foreground' => appL10n.systemActionsResultOffScreen,
      'native_unavailable' || 'owner_retired' || 'closed' => appL10n.systemActionsResultUnavailable,
      'reminder_refused' when AppLocale.isEnglish => appL10n.harmonyReminderRefused,
      // The native side's own reason says which part of it; it only has Chinese.
      _ => AppLocale.isEnglish ? appL10n.systemActionsResultNotRun : message,
    },
  };
}
