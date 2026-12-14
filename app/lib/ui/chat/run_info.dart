// The words and numbers of the run-information layers
// (live activity, turn footnote, trajectory rows), derived from KH Go turn
// traces. Timing semantics follow the official trajectory view (TTFT from
// step start to first token; work in progress has no invented end).

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../state/chat_state.dart';
import '../../state/run_activity.dart';
import '../../state/usage_state.dart';
import '../common/tool_glyph.dart';
import 'activity_copy.dart';
import 'tool_view.dart';
import 'turn_summary.dart';

export '../../state/run_activity.dart';

// -----------------------------------------------------------------------------
// Duration and amount

/// Static durations: `0.3 s`, `4.2 s`, `47 s`, `1 min 05 s`, `1 h 02 min`.
String formatSpan(Duration d) {
  final ms = d.inMilliseconds;
  if (ms < 0) return appL10n.activitySpanZero;
  if (ms < 100) return appL10n.activitySpanTiny;
  if (ms < 10000) {
    final text = (ms / 1000).toStringAsFixed(1);
    return appL10n.activitySpanSecondsText(text.endsWith('.0') ? text.substring(0, text.length - 2) : text);
  }
  final seconds = (ms / 1000).round();
  if (seconds < 60) return appL10n.activitySpanSeconds(seconds);
  if (seconds < 3600) {
    return appL10n.activitySpanMinutesSeconds(seconds ~/ 60, (seconds % 60).toString().padLeft(2, '0'));
  }
  final minutes = seconds ~/ 60;
  return appL10n.activitySpanHoursMinutes(minutes ~/ 60, (minutes % 60).toString().padLeft(2, '0'));
}

/// Running timer: `0:07`, `12:45`, `1:02:05`.
String formatClock(Duration d) {
  final total = d.isNegative ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = (total % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

/// Routes with a known unit price; null if none (the UI doesn't show amounts, see [knownPricing]).
TokenPricing? pricingFor(String? provider, String? model) {
  if (provider == null || model == null) return null;
  return knownPricing['$provider/$model'];
}

/// Estimated cost for a turn: uncached input and cache writes at the input price, cache hits at the hit price.
double estimateTraceCost(TraceUsage usage, TokenPricing pricing) =>
    ((usage.uncachedInput + usage.cacheWrite) * pricing.inputPerMillion +
        usage.cacheRead * pricing.cacheHitPerMillion +
        usage.output * pricing.outputPerMillion) /
    1e6;

/// `about ¥0.03`; under one cent, write `less than ¥0.01`.
String formatCost(double amount, String currency) {
  final symbol = currency == 'USD' ? r'$' : '¥';
  if (amount < 0.01) return appL10n.activityCostUnderCent(symbol);
  return appL10n.activityCostApprox(symbol, amount.toStringAsFixed(2));
}

/// Cost estimate for one round; null when the model unit price is unknown.
String? turnCostLabel(TurnTrace trace) {
  final model = trace.lastModel;
  final pricing = pricingFor(model.provider, model.model);
  if (pricing == null || trace.usage.isEmpty) return null;
  return formatCost(estimateTraceCost(trace.usage, pricing), pricing.currency);
}

/// Output speed for these turns: total output tokens from model requests ÷ total decode duration.
///
/// Same measure as single-step details (first character to message settled, [TraceSpan.decoding]); one round may have
/// Multiple requests (reopened after each tool round trip); passing the whole session gives the average over the entire run. If it cannot be measured (no usage
/// or first-token time) is null.
double? tracesTokensPerSecond(Iterable<TurnTrace> traces) {
  var output = 0;
  var decoding = 0;
  for (final trace in traces) {
    for (final span in trace.spans) {
      final tokens = span.usage?.outputTokens ?? 0;
      final time = span.decoding;
      if (span.kind != TraceKind.model || tokens <= 0 || time == null) continue;
      output += tokens;
      decoding += time.inMilliseconds;
    }
  }
  if (output <= 0 || decoding < 200) return null;
  return output / (decoding / 1000);
}

/// Text output speed per round.
double? turnTokensPerSecond(TurnTrace trace) => tracesTokensPerSecond([trace]);

/// Numeric part of speed (`117`, `8.5`); unit is written separately; null when it cannot be measured.
///
/// One decimal place only up to 9.9; round from 9.95 onward, so `9.99` doesn't become `10.0`.
String? speedFigure(double? speed) => speed == null
    ? null
    : speed < 9.95
    ? speed.toStringAsFixed(1)
    : speed.round().toString();

/// `117 tokens/sec`; null when it cannot be measured.
String? speedText(double? speed) {
  final figure = speedFigure(speed);
  if (figure == null) return null;
  return appL10n.activityStepTokenSpeed(figure);
}

/// A turn's `117 tokens/sec`; null when it cannot be measured.
String? turnSpeedLabel(TurnTrace trace) => speedText(turnTokensPerSecond(trace));

// -----------------------------------------------------------------------------
// What is a trajectory called?

/// Trace row text: title ("Thinking"/"Running"), optional summary (command, path).
typedef SpanLabel = ({String title, String detail, bool detailIsCode});

/// Display view for a tool call: prefer the real item in the list (with result and status),
/// If none, build one from the parameters.
ToolView viewOfSpan(TraceSpan span, [ToolChatItem? item]) {
  final callId = span.callId ?? 'span${span.seq}';
  final tool =
      item ??
      ToolChatItem(
        callId: callId,
        name: span.toolName ?? '',
        arguments: span.arguments ?? '',
        status: span.open
            ? ToolStatus.running
            : span.failed
            ? ToolStatus.failed
            : ToolStatus.succeeded,
      );
  return ToolView.of(tool);
}

SpanLabel spanLabel(TraceSpan span, [ToolChatItem? item]) {
  switch (span.kind) {
    case TraceKind.model:
      final title = span.open
          ? appL10n.activityThinking
          : span.toolCalls == 0 && span.hasText
          ? (span.interrupted ? appL10n.activityReplyInterrupted : appL10n.commonReply)
          : appL10n.activityThinking;
      final notes = [
        if (span.retries > 0) appL10n.activitySpanRetries(span.retries),
        if (!span.open && span.toolCalls > 0) appL10n.activitySpanToolCalls(span.toolCalls),
      ];
      return (title: title, detail: notes.join(' · '), detailIsCode: false);
    case TraceKind.approval:
      final view = viewOfSpan(span, item);
      return (
        title: span.open ? appL10n.commonWaitingApproval : appL10n.activityWaitingApproval,
        detail: '${view.verb} ${view.summary}'.trim(),
        detailIsCode: false,
      );
    case TraceKind.question:
      final view = viewOfSpan(span, item);
      return (
        title: span.open ? appL10n.commonWaitingAnswer : appL10n.activityWaitingAnswer,
        detail: view.summary,
        detailIsCode: false,
      );
    case TraceKind.tool:
      final view = viewOfSpan(span, item);
      return (title: view.verb, detail: view.summary, detailIsCode: view.summaryIsCode);
  }
}

/// A row in the trace table: one segment, or a group of ≥ 3 consecutive tool calls in the same step collapsed together.
sealed class TrajectoryRow {
  const TrajectoryRow();
  DateTime get start;
  DateTime? get end;
  Duration? get duration => end?.difference(start);
}

final class SpanRow extends TrajectoryRow {
  const SpanRow(this.span);
  final TraceSpan span;
  @override
  DateTime get start => span.start;
  @override
  DateTime? get end => span.end;
}

final class SpanGroupRow extends TrajectoryRow {
  SpanGroupRow(this.spans)
    : start = spans.first.start,
      end = spans.map((s) => s.end!).reduce((a, b) => a.isAfter(b) ? a : b);
  final List<TraceSpan> spans;
  @override
  final DateTime start;
  @override
  final DateTime end;
}

/// Trace row: consecutive tool calls in the same step, ≥ [toolGroupThreshold] times, all finished, are folded into one group.
List<TrajectoryRow> trajectoryRows(TurnTrace trace) {
  final rows = <TrajectoryRow>[];
  var run = <TraceSpan>[];
  void flush() {
    if (run.length >= 3) {
      rows.add(SpanGroupRow(run));
    } else {
      rows.addAll(run.map(SpanRow.new));
    }
    run = <TraceSpan>[];
  }

  for (final span in trace.spans) {
    final groupable = span.kind == TraceKind.tool && !span.open;
    if (groupable && (run.isEmpty || run.first.step == span.step)) {
      run.add(span);
      continue;
    }
    flush();
    if (groupable) {
      run.add(span);
    } else {
      rows.add(SpanRow(span));
    }
  }
  flush();
  return rows;
}

/// Summary of a group of tool calls ('Ran 2 commands · Read 3 files').
String groupLabel(List<TraceSpan> spans, Map<String, ToolChatItem> tools) =>
    summarizeTools([for (final span in spans) tools[span.callId] ?? viewOfSpan(span).item]).label;

/// Tool calls in the list, by callId.
Map<String, ToolChatItem> toolsById(List<ChatItem> items) => {
  for (final item in items)
    if (item is ToolChatItem) item.callId: item,
};

// -----------------------------------------------------------------------------
// What are you doing right now

/// [runActivityOf] of a conversation, worked out once per chat update for the
/// activity strip and the pet alike. Its titles are in the language of the
/// moment: the app invalidates it after switching [appL10n].
final runActivityProvider = Provider.autoDispose.family<RunActivity?, String>(
  (ref, sessionId) => ref.watch(chatProvider(sessionId).select(runActivityOf)),
);

/// What is happening at this generation moment: stopping > waiting for you > running tool > streaming reply /
/// Reasoning > retry > wait for first token.
RunActivity? runActivityOf(ChatState s) {
  if (!s.running) return null;
  if (s.stopping) {
    return RunActivity(kind: ActivityKind.stopping, title: appL10n.commonStopping);
  }
  final trace = s.runningTurn;
  final spans = trace?.spans ?? const <TraceSpan>[];
  final open = [
    for (final span in spans)
      if (span.open) span,
  ];
  final todos = s.todos ?? const <TodoItem>[];
  final done = todos.where((t) => t.status == 'completed').length;
  final models = spans.where((sp) => sp.kind == TraceKind.model).length;
  final toolsDone = spans.where((sp) => sp.kind == TraceKind.tool && !sp.open).length;

  RunActivity make(
    ActivityKind kind,
    String title, {
    String detail = '',
    bool code = false,
    String? toolName,
    DateTime? since,
    bool rateLimited = false,
  }) {
    final model = kind == ActivityKind.waiting || kind == ActivityKind.thinking || kind == ActivityKind.writing;
    return RunActivity(
      kind: kind,
      title: title,
      detail: detail,
      detailIsCode: code,
      toolName: toolName,
      since: since,
      skew: s.clockSkew,
      todoDone: done,
      todoTotal: todos.length,
      turnStart: trace?.start,
      narration: model ? narrationOf(s.items) : null,
      firstStep: models <= 1,
      after: model ? _afterTool(spans, s.items) : null,
      toolsDone: toolsDone,
      rateLimited: rateLimited,
    );
  }

  DateTime? openSince(bool Function(TraceSpan) test) {
    for (final span in open.reversed) {
      if (test(span)) return span.start;
    }
    return null;
  }

  if (s.questions.isNotEmpty) {
    final question = s.questions.first.questions.firstOrNull?.question ?? '';
    return make(
      ActivityKind.question,
      appL10n.commonWaitingAnswer,
      detail: question.trim().replaceAll(RegExp(r'\s+'), ' '),
      since: openSince((sp) => sp.kind == TraceKind.question),
    );
  }

  final asking = [
    for (final a in s.approvals)
      if (!s.autoAnswered.contains(a.eventId)) a,
  ];
  if (asking.isNotEmpty) {
    final request = asking.first;
    final tool = request.callId == null
        ? null
        : s.items.whereType<ToolChatItem>().lastWhere(
            (t) => t.callId == request.callId,
            orElse: () => ToolChatItem(
              callId: request.callId!,
              name: request.toolName,
              arguments: '',
              status: ToolStatus.awaitingApproval,
            ),
          );
    final view = tool == null ? null : ToolView.of(tool);
    return make(
      ActivityKind.approval,
      appL10n.commonWaitingApproval,
      detail: tool == null || view == null
          ? ToolGlyphs.labelFor(request.toolName)
          : '${toolVerb(tool, view)} ${view.summary}'.trim(),
      toolName: request.toolName,
      since: openSince(
        (sp) => sp.kind == TraceKind.approval && (request.callId == null || sp.callId == request.callId),
      ),
    );
  }

  final model = open.where((sp) => sp.kind == TraceKind.model).lastOrNull;

  // The newest active thing in the list: drafts and running calls are last.
  for (final item in s.items.reversed) {
    switch (item) {
      case ToolChatItem(:final status)
          when status == ToolStatus.running || status == ToolStatus.streaming || status == ToolStatus.awaitingApproval:
        final view = ToolView.of(item);
        // Calls running side by side in this turn (scan back to its prompt).
        var running = 0;
        for (final other in s.items.reversed) {
          if (other is UserChatItem) break;
          if (other is ToolChatItem && other.status == ToolStatus.running) {
            running++;
          }
        }
        final more = running > 1 ? appL10n.activityRunningItems(running) : '';
        return make(
          ActivityKind.tool,
          toolVerb(item, view),
          detail: [view.summary, more].where((p) => p.isNotEmpty).join('  '),
          code: view.summaryIsCode,
          toolName: item.name,
          since: openSince((sp) => sp.callId == item.callId) ?? openSince((sp) => sp.kind == TraceKind.model),
        );
      case AssistantChatItem(:final streaming, :final text, :final reasoning) when streaming:
        final writing = text.trimLeft().isNotEmpty;
        final thinking = reasoning.trimLeft().isNotEmpty;
        return make(
          writing
              ? ActivityKind.writing
              : thinking
              ? ActivityKind.thinking
              : ActivityKind.waiting,
          writing ? appL10n.activityWriting : appL10n.activityThinkingNow,
          since: model?.start,
        );
      case UserChatItem():
        break;
      default:
        continue;
    }
    break;
  }

  final retries = model?.retries ?? 0;
  if (retries > 0) {
    final limited = model!.retryFailures.any(
      // l10n:keep engine rate-limit error matching
      (f) => RegExp(r'429|rate.?limit|rate limit', caseSensitive: false).hasMatch(f),
    );
    return make(
      ActivityKind.retry,
      appL10n.activityRetrying,
      detail: appL10n.activityRetryAttempt(retries),
      since: model.start,
      rateLimited: limited,
    );
  }
  return make(ActivityKind.waiting, appL10n.activityThinkingNow, since: model?.start ?? trace?.start);
}

/// Content of the activity bar while context is being compacted (manual `/compact` outside a turn also counts).
RunActivity compactionActivity(ChatState s, DateTime since) {
  final todos = s.running ? s.todos ?? const <TodoItem>[] : const <TodoItem>[];
  return RunActivity(
    kind: ActivityKind.compaction,
    title: appL10n.activityCompacting,
    since: since,
    skew: s.clockSkew,
    todoDone: todos.where((t) => t.status == 'completed').length,
    todoTotal: todos.length,
    turnStart: s.runningTurn?.start ?? since,
  );
}

/// The `⏵` self-description written in this turn's latest reply with body text; if that reply doesn't write one, there is none.
String? narrationOf(List<ChatItem> items) {
  for (final item in items.reversed) {
    if (item is UserChatItem) return null;
    if (item is AssistantChatItem && item.text.trimLeft().isNotEmpty) {
      return extractNarration(item.text);
    }
  }
  return null;
}

/// If the most recently finished segment is a tool, it's this one (the model request follows immediately after).
AfterTool? _afterTool(List<TraceSpan> spans, List<ChatItem> items) {
  TraceSpan? last;
  for (final span in spans) {
    final end = span.end;
    if (end == null || span.kind == TraceKind.approval) continue;
    if (last == null || !end.isBefore(last.end!)) last = span;
  }
  if (last == null || last.kind != TraceKind.tool) return null;
  ToolChatItem? item;
  for (final candidate in items.reversed) {
    if (candidate is ToolChatItem && candidate.callId == last.callId) {
      item = candidate;
      break;
    }
  }
  final view = viewOfSpan(last, item);
  return (name: last.toolName ?? '', command: view.command, failed: last.failed);
}

/// Short verbs used by the activity bar: run / read / edit / write / search / find...
String toolVerb(ToolChatItem tool, ToolView view) {
  return switch (toolKindOf(tool)) {
    ToolKind.command => appL10n.activityVerbRun,
    ToolKind.edit =>
      tool.name == 'write' || view.arg('command') == 'create' ? appL10n.activityVerbWrite : appL10n.activityVerbEdit,
    ToolKind.read => tool.name == 'read_image' ? appL10n.activityVerbImage : appL10n.activityVerbRead,
    ToolKind.search => tool.name == 'glob' ? appL10n.activityVerbFind : appL10n.activityVerbSearch,
    ToolKind.web => tool.name == 'web_search' ? appL10n.activityVerbWebSearch : appL10n.activityVerbWebView,
    ToolKind.agent => tool.name == 'subagent' ? appL10n.activityVerbSubagent : view.verb,
    ToolKind.todo => appL10n.activityVerbTodo,
    ToolKind.other => view.verb,
  };
}
