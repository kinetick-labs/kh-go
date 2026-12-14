// Pure-Dart run-activity model shared by chat run info (`ui/chat/run_info.dart`)
// and pet state signals (`pets/pet_signals.dart`).

enum ActivityKind {
  /// Stopping this turn.
  stopping,

  /// The request has been sent, and not a single word has come back yet (or between two steps).
  waiting,

  /// Reasoning is streaming.
  thinking,

  /// Reply body is streaming.
  writing,

  /// The tool is running (or the model is writing its parameters).
  tool,

  /// Waiting for your confirmation.
  approval,

  /// Waiting for your answer.
  question,

  /// The provider asked to retry; backing off.
  retry,

  /// Compressing context.
  compaction,
}

/// The tool that just finished, immediately before the current model request (the easter egg looks at it).
typedef AfterTool = ({String name, String? command, bool failed});

/// Content of the activity bar above the input bar. If values are equal, no rebuild is needed.
class RunActivity {
  const RunActivity({
    required this.kind,
    required this.title,
    this.detail = '',
    this.detailIsCode = false,
    this.toolName,
    this.since,
    this.skew = Duration.zero,
    this.todoDone = 0,
    this.todoTotal = 0,
    this.turnStart,
    this.narration,
    this.firstStep = false,
    this.after,
    this.toolsDone = 0,
    this.rateLimited = false,
  });

  final ActivityKind kind;
  final String title;
  final String detail;
  final bool detailIsCode;
  final String? toolName;

  /// When this started (Host time); null if unknown.
  final DateTime? since;
  final Duration skew;
  final int todoDone;
  final int todoTotal;

  /// When this round started (Host time); the timer on the capsule and the copy seed both use it.
  final DateTime? turnStart;

  /// The model's latest line this round `⏵ what it is doing` (see `extractNarration`).
  final String? narration;

  /// This is the first model request in a turn (holidays, weekends, and rare Easter eggs only appear here).
  final bool firstStep;

  /// The tool that ended immediately before this model request.
  final AfterTool? after;

  /// Number of tools that have finished running this round.
  final int toolsDone;

  /// Retry is due to rate limiting (429 / rate limit).
  final bool rateLimited;

  bool get waiting => kind == ActivityKind.approval || kind == ActivityKind.question;

  /// The model is outputting or preparing to output text (the whale tail may be swimming).
  bool get modelPhase => kind == ActivityKind.waiting || kind == ActivityKind.thinking || kind == ActivityKind.writing;

  @override
  bool operator ==(Object other) =>
      other is RunActivity &&
      other.kind == kind &&
      other.title == title &&
      other.detail == detail &&
      other.detailIsCode == detailIsCode &&
      other.toolName == toolName &&
      other.since == since &&
      other.skew == skew &&
      other.todoDone == todoDone &&
      other.todoTotal == todoTotal &&
      other.turnStart == turnStart &&
      other.narration == narration &&
      other.firstStep == firstStep &&
      other.after == after &&
      other.toolsDone == toolsDone &&
      other.rateLimited == rateLimited;

  @override
  int get hashCode => Object.hash(
    kind,
    title,
    detail,
    detailIsCode,
    toolName,
    since,
    skew,
    todoDone,
    todoTotal,
    turnStart,
    narration,
    firstStep,
    after,
    toolsDone,
    rateLimited,
  );
}
