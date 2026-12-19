// The row model between KH Go ChatItems and the chat list.

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../state/artifacts.dart';
import '../../state/chat_state.dart';
import 'tool_view.dart';
import 'turn_summary.dart';

/// One row of the message list. Derived from the transcript by [deriveRows].
sealed class ChatRow {
  const ChatRow();

  /// Stable primary key (used by list diff and viewport anchoring).
  String get key;

  /// Candidates used as viewport boundary anchors: rows whose content will no longer be merged / replaced.
  bool get stable => false;
}

final class UserRow extends ChatRow {
  const UserRow(this.item);
  final UserChatItem item;

  /// The optimistic bubble's key once echoed: the row keeps its element, so
  /// the bubble eases from 'Sending' into place instead of being swapped.
  @override
  String get key => switch (item.requestId) {
    final id? => 'p$id',
    null => item.key,
  };
  @override
  bool get stable => true;
}

/// Message just sent locally that KH Go hasn't echoed yet.
final class PendingRow extends ChatRow {
  const PendingRow(this.prompt);
  final PendingPrompt prompt;
  @override
  String get key => 'p${prompt.requestId}';
}

final class AssistantRow extends ChatRow {
  const AssistantRow(this.item, {this.showActions = false, this.footnote});
  final AssistantChatItem item;

  /// Last assistant body text in a turn: the copy button is attached below.
  final bool showActions;

  /// The round ends here: a turn footnote (time taken, steps...) hangs at the right end of the action row.
  final TurnTrace? footnote;
  @override
  String get key => item.key;
  @override
  bool get stable => !item.streaming && item.seq != null;
}

final class ToolCallRow extends ChatRow {
  const ToolCallRow(this.item, {this.card = ToolCardPlacement.inline});
  final ToolChatItem item;

  /// Where the card is drawn when there is a native card; calls without a card are always inline.
  /// The card exposed after collapsing keeps this call's primary key: the same element goes from "tool row + card"
  /// Turns into "only a card"; don't play it as new content entering.
  final ToolCardPlacement card;
  @override
  String get key => item.key;
}

/// Consecutive ≥ [toolGroupThreshold] tool calls are collapsed into one group.
final class ToolGroupRow extends ChatRow {
  const ToolGroupRow(this.tools, {this.live = false});
  final List<ToolChatItem> tools;
  final bool live;
  @override
  String get key => 'g${tools.first.key}';
}

/// 和别的 Agent 的一段来往:连续的几次「问 / 等 / 答」画成一条对话。它是给人看的,
/// 一轮收起后留在外面。
final class PeerTalkRow extends ChatRow {
  const PeerTalkRow(this.tools, {this.earlier = const [], this.live = false});
  final List<ToolChatItem> tools;

  /// What this turn already said to them, in runs before this one: whom it waits
  /// for may have been asked there.
  final List<ToolChatItem> earlier;

  /// The turn runs and this is the last of it.
  final bool live;
  @override
  String get key => 'pt${tools.first.key}';
}

final class NoticeRowData extends ChatRow {
  const NoticeRowData(this.item);
  final NoticeChatItem item;
  @override
  String get key => item.key;
  @override
  bool get stable => true;
}

/// Approvals not attached to any visible tool row (the asker didn't provide a callId, or the tool row hasn't appeared yet).
final class ApprovalRow extends ChatRow {
  const ApprovalRow(this.request);
  final ApprovalRequest request;
  @override
  String get key => 'ap${request.eventId}';
}

final class QuestionRow extends ChatRow {
  const QuestionRow(this.request);
  final UserQuestionRequest request;
  @override
  String get key => 'q${request.eventId}';
}

/// The changes card at the end of a round: which files changed in this round, with +/− for each.
final class ChangeCardRow extends ChatRow {
  const ChangeCardRow(this.files, {required this.anchor});
  final List<FileChange> files;

  /// callId of the first modifying tool in this turn (stable primary key).
  final String anchor;
  @override
  String get key => 'chg$anchor';
}

/// Artifact card at the end of a turn: files delivered (`present`) or generated in this turn (see
/// `state/artifacts.dart`). Attached after the change card, left outside the whole-turn collapse.
final class ArtifactCardRow extends ChatRow {
  const ArtifactCardRow(this.group);
  final TurnArtifacts group;
  @override
  String get key => 'art${group.endSeq}';
}

/// A normally finished turn: reasoning, tool calls, and interim messages collapse into a one-line summary; the final answer stays
/// outside (the official Web's foldCompletedTurns). After expanding, [rows] grow inside this row.
/// Stopped or failed turns are not collected; you should see at a glance which step it stopped at.
///
/// When an interjection during a run splits a turn into pieces, each piece gets one line: for the piece before the interjection, [cut] is that
/// Seq of the interjection; the last slice (with the final answer and footnote) has [cut] as null.
final class TurnProcessRow extends ChatRow {
  const TurnProcessRow(this.trace, this.rows, {required this.toolCalls, required this.messages, this.cut});
  final TurnTrace trace;
  final List<ChatRow> rows;

  /// Number of tool calls collected.
  final int toolCalls;

  /// Number of received assistant messages with body text.
  final int messages;

  /// Which interjection this slice ends at (the seq of a user message); the last slice of a turn is null.
  final int? cut;

  /// The last slice keeps using `tp<turn start>` (the list's collapse animation and expansion state identify by it);
  /// Pre-interjection chunks also carry the interjection's seq; chunks don't interleave.
  @override
  String get key => switch (cut) {
    final seq? => 'tp${trace.startSeq}@$seq',
    null => 'tp${trace.startSeq}',
  };
  @override
  bool get stable => true;
}

/// A finished turn has no reply to attach a footnote to (error, stopped, tool calls only):
/// The footnote takes its own line.
final class TurnFootnoteRow extends ChatRow {
  const TurnFootnoteRow(this.trace);
  final TurnTrace trace;
  @override
  String get key => 'ft${trace.startSeq}';
  @override
  bool get stable => true;
}

/// Execution records of slash commands (`command/run` + `command/done`, or ones just sent from this device).
final class CommandNoticeRow extends ChatRow {
  const CommandNoticeRow(this.notice);
  final CommandNotice notice;
  @override
  String get key => notice.key;
  @override
  bool get stable => notice.done && notice.seq != null;
}

const toolGroupThreshold = 3;

/// How many times [deriveRows] ran: the streaming guard tests count it.
@visibleForTesting
int debugDeriveRowsCount = 0;

/// Fold the transcript into list rows:
/// - Split content into the turns of [turns] by seq (`turn/start` to `turn/end`); one segment
///   (between two user messages) how many rounds were squeezed in (auto-triggered rounds, target rounds, background task callbacks)
///   then each turn ends separately; an interjection during running splits a turn into slices, and slices before the interjection also end separately;
/// - 3 or more consecutive tool calls are merged into [ToolGroupRow]; calls with native cards don't join the group,
///   Split consecutive calls apart (cards are expanded by default and cannot be hidden in a group);
/// - The last assistant body in each slice is marked `showActions` (the turn has not ended and nothing is inserted after it
///   then not marked);
/// - For a turn that changed files, append a [ChangeCardRow] after this turn's content; if there are [artifacts]
///   the turn is followed by another [ArtifactCardRow] (matched by `turn/end`);
/// - A finished turn carries a turn footnote: attached to the action row of the last reply in that turn; if there is no such
///   a separate line [TurnFootnoteRow] when replying;
/// - With [foldTurns], each piece of a normally ended turn folds its process into one row [TurnProcessRow]:
///   The last slice keeps the final answer; the slice before an interjection keeps the last thing it said (the answer's own thinking is also
///   included); user messages are not included; for calls with native cards, the tool row is included, while the card
///   itself stays outside (attached after the process line);
/// - Slash commands are inserted at the position when they execute, by seq; those not yet persisted locally are appended at the end;
/// - Omit the "Stopped" notice after an interrupted assistant body (the body already has a marker at the end);
/// - Floating approvals, question cards, and optimistic messages without echoes are appended at the end in order (while waiting, by the input bar's
///    represented by a pill; no three-dot item is inserted into the list: it flickers in and out between steps and makes the whole column jump);
///   Approvals already auto-allowed by "allow all for this conversation" no longer get their own card.
List<ChatRow> deriveRows({
  required List<ChatItem> items,
  List<ApprovalRequest> approvals = const [],
  List<UserQuestionRequest> questions = const [],
  List<PendingPrompt> pending = const [],
  bool running = false,
  Set<String> autoAnswered = const {},
  List<CommandNotice> commands = const [],
  List<TurnTrace> turns = const [],
  bool foldTurns = false,
  List<TurnArtifacts> artifacts = const [],
  bool compactTools = false,
}) {
  debugDeriveRowsCount++;
  // Her conversation (Companion Room): what she used is folded away, one call or many,
  // and so is every ended turn's process, however it ended.
  final groupAt = compactTools ? 1 : toolGroupThreshold;
  final rows = <ChatRow>[];
  final attached = <String>{};
  var tools = <ToolChatItem>[];
  var nextCommand = 0;

  // The starting point in rows of the current slice (within the same turn, after the previous closing point); there is no content yet
  // is null at that time; the end position of this content slice; the index of the last assistant message with body text.
  int? pieceStart;
  var pieceEnd = 0;
  int? lastText;
  // The current turn (null when not loaded in [turns]) and all its tool calls (split by an interjection
  // are counted together, and change cards are output per full turn).
  TurnTrace? turn;
  var turnTools = <ToolChatItem>[];

  void flushTools({bool live = false}) {
    if (tools.isEmpty) return;
    pieceStart ??= rows.length;
    // Calls with native cards get their own row, splitting the surrounding content into segments, each treated as before (groups of ≥ 3).
    var run = <ToolChatItem>[];
    void flushRun({bool live = false}) {
      if (run.length >= groupAt) {
        rows.add(ToolGroupRow(run, live: live));
      } else {
        for (final tool in run) {
          rows.add(ToolCallRow(tool));
        }
      }
      run = <ToolChatItem>[];
    }

    for (var i = 0; i < tools.length; i++) {
      final tool = tools[i];
      if (isPeerTool(tool)) {
        var end = i + 1;
        while (end < tools.length && isPeerTool(tools[end])) {
          end++;
        }
        final talk = tools.sublist(i, end);
        // Looking who is here, with nobody spoken to, is an ordinary call.
        if (talk.any((tool) => tool.name == 'peers_send' || tool.name == 'peers_wait')) {
          flushRun();
          rows.add(
            PeerTalkRow(
              talk,
              earlier: turnTools.takeWhile((tool) => !identical(tool, talk.first)).where(isPeerTool).toList(),
              live: live && end == tools.length,
            ),
          );
          i = end - 1;
          continue;
        }
      }
      if (hasToolCard(tool)) {
        flushRun();
        rows.add(ToolCallRow(tool));
      } else {
        run.add(tool);
      }
    }
    flushRun(live: live);
    tools = <ToolChatItem>[];
    pieceEnd = rows.length;
  }

  // The seq occupied by each turn: turn/start to turn/end; those without turn/end (still running, or
  // Host disappeared midway) until the next round starts. [turns] are sorted by start point (the order of traceTurns).
  var cursor = 0;
  TurnTrace? turnAt(int seq) {
    if (turns.isEmpty) return null;
    while (cursor + 1 < turns.length && turns[cursor + 1].startSeq <= seq) {
      cursor++;
    }
    while (cursor > 0 && turns[cursor].startSeq > seq) {
      cursor--;
    }
    final trace = turns[cursor];
    if (trace.startSeq > seq) return null;
    if (trace.endSeq case final end? when seq > end) return null;
    return trace;
  }

  // Artifact card: fetched by turn/end.
  var nextArtifacts = 0;
  List<TurnArtifacts> takeArtifacts(int? beforeSeq) {
    final start = nextArtifacts;
    while (nextArtifacts < artifacts.length && (beforeSeq == null || artifacts[nextArtifacts].endSeq < beforeSeq)) {
      nextArtifacts++;
    }
    return artifacts.sublist(start, nextArtifacts);
  }

  /// Collapse the process of the current slice while keeping the explicit formal answer; when there is no marker, fall back to [reply].
  /// Returns the new index of the last exposed reply (null when all are folded in). [cut]: which interjection this slice ends at.
  int? fold(TurnTrace trace, int? reply, {int? cut}) {
    final start = pieceStart!;
    // Prefer explicit final answers: a late subagent result can produce another
    // answer in the same turn. Older hosts/models keep the positional fallback.
    final hasFinalAnswer = rows
        .getRange(start, pieceEnd)
        .whereType<AssistantRow>()
        .any((row) => row.item.isFinalAnswer && row.item.text.trim().isNotEmpty);
    var answer = hasFinalAnswer ? null : reply;
    if (answer != null) {
      for (var i = answer + 1; i < pieceEnd; i++) {
        final row = rows[i];
        if (row is ToolCallRow || row is ToolGroupRow || row is AssistantRow) {
          answer = null;
          break;
        }
      }
    }
    final end = answer ?? pieceEnd;
    final process = <ChatRow>[];
    final kept = <ChatRow>[];
    int? keptAnswer;
    var toolCalls = 0;
    var messages = 0;
    for (var i = start; i < end; i++) {
      switch (rows[i]) {
        case final ToolCallRow row when hasToolCard(row.item):
          // Native cards are for humans: tool rows are collapsed inside, cards stay outside.
          toolCalls++;
          process.add(ToolCallRow(row.item, card: ToolCardPlacement.rowOnly));
          kept.add(ToolCallRow(row.item, card: ToolCardPlacement.cardOnly));
        case final ToolCallRow row:
          toolCalls++;
          process.add(row);
        case final ToolGroupRow row:
          toolCalls += row.tools.length;
          process.add(row);
        case final AssistantRow row when row.item.isFinalAnswer && row.item.text.trim().isNotEmpty:
          var item = row.item;
          if (item.reasoning.trim().isNotEmpty) {
            final (thinking, reply) = _splitReasoning(item);
            process.add(AssistantRow(thinking));
            item = reply;
          }
          keptAnswer = kept.length;
          kept.add(AssistantRow(item));
        case final AssistantRow row:
          if (row.item.text.trim().isNotEmpty) messages++;
          process.add(AssistantRow(row.item));
        case final NoticeRowData row:
          process.add(row);
        case final row:
          kept.add(row);
      }
    }
    var answerRow = answer == null ? null : rows[answer] as AssistantRow;
    if (answerRow != null && answerRow.item.reasoning.trim().isNotEmpty) {
      final (thinking, reply) = _splitReasoning(answerRow.item);
      process.add(AssistantRow(thinking));
      answerRow = AssistantRow(reply);
    }
    // Only one thinking segment (ordinary Q&A): the thinking pill is already one line, so no need to wrap it in another layer.
    if (toolCalls == 0 && messages == 0 && process.length <= 1) return reply;
    final replacement = [
      TurnProcessRow(trace, List.unmodifiable(process), toolCalls: toolCalls, messages: messages, cut: cut),
      ...kept,
      ?answerRow,
    ];
    final removed = (answer == null ? end : answer + 1) - start;
    rows.replaceRange(start, start + removed, replacement);
    pieceEnd += replacement.length - removed;
    if (answerRow != null) return start + replacement.length - 1;
    return keptAnswer == null ? null : start + 1 + keptAnswer;
  }

  /// Finish off the current segment. [cut] is null: this turn ends here (for segments whose turn is unknown
  /// content also counts as ended), attach footnotes, connect change cards, and the turn that ended before [artifactsBefore]
  /// Artifact card (null = all the rest); otherwise, where the interjection [cut] splits this turn,
  /// Process for collecting only this slice.
  void close({int? cut, int? artifactsBefore}) {
    flushTools();
    final last = cut == null;
    final trace = turn;
    final done = trace != null && !trace.running && trace.endSeq != null ? trace : null;
    var index = lastText;
    if (foldTurns && done != null && pieceStart != null && (compactTools || (done.endReason?.isCompleted ?? false))) {
      index = fold(done, index, cut: cut);
    }
    final footnote = last ? done : null;
    if (index != null) {
      final row = rows[index] as AssistantRow;
      rows[index] = AssistantRow(row.item, showActions: true, footnote: footnote);
    } else if (footnote != null && rows.isNotEmpty) {
      rows.insert(pieceEnd, TurnFootnoteRow(footnote));
      pieceEnd++;
    }
    lastText = null;
    pieceStart = null;
    if (!last) return;
    if (turnTools.isNotEmpty) {
      final files = fileChangesOf(turnTools);
      if (files.isNotEmpty) {
        final anchor = turnTools.firstWhere((t) => toolKindOf(t) == ToolKind.edit).callId;
        rows.insert(pieceEnd, ChangeCardRow(files, anchor: anchor));
      }
    }
    final groups = takeArtifacts(artifactsBefore);
    if (groups.isNotEmpty && rows.isNotEmpty) {
      var at = pieceEnd;
      if (at < rows.length && rows[at] is ChangeCardRow) at++;
      for (final group in groups) {
        rows.insert(at++, ArtifactCardRow(group));
      }
    }
    turnTools = <ToolChatItem>[];
    pieceEnd = rows.length;
  }

  /// Instruction lines: persisted ones are inserted before [beforeSeq] by seq, null = all the rest.
  void emitCommands(int? beforeSeq) {
    var flushed = false;
    while (nextCommand < commands.length) {
      final command = commands[nextCommand];
      final seq = command.seq;
      if (beforeSeq != null && (seq == null || seq >= beforeSeq)) break;
      if (!flushed) {
        flushTools();
        flushed = true;
      }
      rows.add(CommandNoticeRow(command));
      nextCommand++;
    }
  }

  int? seqOf(ChatItem item) => switch (item) {
    UserChatItem(:final seq) => seq,
    AssistantChatItem(:final seq) => seq,
    ToolChatItem(:final seq) => seq,
    NoticeChatItem(:final seq) => seq,
  };

  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    // Those without a seq (drafts still streaming out) follow the content before them.
    if (seqOf(item) case final seq?) {
      final owner = turnAt(seq);
      if (!identical(owner, turn)) {
        // New turn: the previous turn (or content whose turn is unknown) ends here.
        close(artifactsBefore: (turn?.endSeq ?? seq - 1) + 1);
        turn = owner;
      }
      emitCommands(seq);
    }
    switch (item) {
      case ToolChatItem():
        if (item.pendingApproval case final request?) {
          attached.add(request.eventId);
        }
        tools.add(item);
        turnTools.add(item);
      case UserChatItem():
        // User messages in the same round are mid-run interjections: the segment before the interjection gets its own ending.
        // When it's unclear which turn something belongs to, one user message marks a turn boundary.
        close(cut: turn == null ? null : item.seq, artifactsBefore: item.seq);
        rows.add(UserRow(item));
        pieceEnd = rows.length;
      case AssistantChatItem():
        flushTools();
        pieceStart ??= rows.length;
        rows.add(AssistantRow(item));
        if (item.text.trim().isNotEmpty) lastText = rows.length - 1;
      case NoticeChatItem():
        flushTools();
        final previous = i > 0 ? items[i - 1] : null;
        if (item.kind == 'aborted' && previous is AssistantChatItem && previous.interrupted) {
          break;
        }
        pieceStart ??= rows.length;
        rows.add(NoticeRowData(item));
    }
    if (item is AssistantChatItem || item is NoticeChatItem) {
      pieceEnd = rows.length;
    }
  }
  if (running) {
    flushTools(live: true);
  } else {
    close();
  }
  emitCommands(null);

  final orphans = [
    for (final request in approvals)
      if (!attached.contains(request.eventId) && !autoAnswered.contains(request.eventId)) ApprovalRow(request),
  ];

  rows.addAll(orphans);
  for (final question in questions) {
    rows.add(QuestionRow(question));
  }
  for (final prompt in pending) {
    // KH Go's own context for the model is nobody's message (the controller
    // leaves it out already).
    if (prompt.isEngineNote) continue;
    rows.add(PendingRow(prompt));
  }
  return rows;
}

/// The answer's own thinking is folded into process rows: split into one entry with only thinking and one with only body text.
(AssistantChatItem, AssistantChatItem) _splitReasoning(AssistantChatItem item) => (
  AssistantChatItem(
    id: '${item.id}#r',
    rowKey: '${item.key}#r',
    seq: item.seq,
    time: item.time,
    text: '',
    reasoning: item.reasoning,
    model: item.model,
  ),
  AssistantChatItem(
    id: item.id,
    rowKey: item.rowKey,
    seq: item.seq,
    time: item.time,
    text: item.text,
    reasoning: '',
    interrupted: item.interrupted,
    usage: item.usage,
    model: item.model,
    isFinalAnswer: item.isFinalAnswer,
  ),
);
