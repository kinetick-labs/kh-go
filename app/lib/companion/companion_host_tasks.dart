import 'dart:async';

import 'package:dsh_client/dsh_client.dart';

import 'companion_reminder.dart';

/// A single, just-accepted command's current-page opportunity. This value is
/// never persisted or reconstructed by a read, reconnect or process restart.
typedef CompanionNotesForegroundCapture = ({MemoryRow task, DshClient client, CompanionTasksCapability capability});

/// One task detail owns this exchange. Closing it never closes the shared
/// client, cancels the durable task, or grants a later foreground opportunity.
class CompanionNotesForeground {
  CompanionNotesForeground._(this.captured, this.client, this.hostKey);
  final MemoryRow captured;
  final DshClient client;
  final String hostKey;
  final abort = DshHttpAbort();
  final _finished = Completer<void>();
  bool _withdrawn = false;
  void Function()? _onWithdraw;
  ({Object error, StackTrace stack})? _failure;
  Future<void> get finished => _finished.future;
  bool get active => !_withdrawn && !abort.isAborted && !_finished.isCompleted;
  void close() {
    if (_withdrawn || _finished.isCompleted) {
      return;
    }
    _withdrawn = true;
    try {
      _onWithdraw?.call();
    } on Object catch (error, stack) {
      // The owned response must still close if recording uncertainty fails.
      // Its retained future reports the failure after the reader has drained.
      _failure ??= (error: error, stack: stack);
    } finally {
      abort.abort();
    }
  }
}

/// Phone ownership ends at durable commands and complete Host snapshots. The
/// original Host owns execution, approvals and files even after leaving the
/// room. Refresh is read-only. Only an explicit retry may replay an immutable
/// command after an actual read of that same original store.
class CompanionHostTasks {
  CompanionHostTasks({required this.store, required this.changed, required this.retainReceipt});
  final CompanionMemoryStore store;
  final void Function() changed;
  final void Function(Future<void>) retainReceipt;
  final Map<(String, int, String), Future<MemoryRow>> _pending = {};
  final Map<String, CompanionNotesForeground> _foregrounds = {};

  CompanionNotesForeground foreground(
    MemoryRow captured, {
    required DshClient client,
    required String hostKey,
    required CompanionTasksCapability capability,
    required bool Function() isCurrent,
    required void Function(MemoryRow task) observed,
  }) {
    final id = captured['task_id']! as String;
    if (_foregrounds.containsKey(id)) {
      throw const DshRemoteException('companion/task-conflict', 'The original foreground request is still closing');
    }
    final owned = CompanionNotesForeground._(captured, client, hostKey);
    _foregrounds[id] = owned;
    retainReceipt(owned.finished);
    unawaited(() async {
      try {
        final snapshot = await client.readCompanionHostTask(
          hostStoreId: captured['host_store_id']! as String,
          taskId: id,
        );
        if (snapshot == null) {
          throw const DshRemoteException('companion/task-not-found', 'The original task was not found');
        }
        final checked = store.importHostTaskSnapshot(taskId: id, hostKey: hostKey, snapshot: snapshot);
        if (!owned.active || !isCurrent()) {
          return;
        }
        observed(checked);
        final request = store.prepareHostTaskForeground(
          taskId: id,
          taskRev: captured['task_rev']! as int,
          hostKey: hostKey,
          hostStoreId: captured['host_store_id']! as String,
          hostExecutionId: captured['host_execution_id']! as String,
        );
        var lastReceiptSeq = checked['applied_host_receipt_seq']! as int;
        int? uncertainSeq;
        bool mark(int seq) => store.markHostTaskForegroundUncertain(
          taskId: id,
          taskRev: captured['task_rev']! as int,
          hostKey: hostKey,
          hostStoreId: captured['host_store_id']! as String,
          hostExecutionId: captured['host_execution_id']! as String,
          expectedHostReceiptSeq: seq,
        );
        owned._onWithdraw = () {
          if (mark(lastReceiptSeq)) {
            uncertainSeq = lastReceiptSeq;
          }
        };
        // No await separates the durable uncertainty, last page guard and POST.
        if (!owned.active || !isCurrent()) {
          owned.close();
          return;
        }
        await client.runCompanionNotesForeground(
          capability,
          taskId: id,
          request: request,
          abort: owned.abort,
          onAbnormal: (error, stack) {
            if (!owned.abort.isAborted) {
              owned._failure ??= (error: error, stack: stack);
            }
            owned.close();
          },
          onSnapshot: (value) {
            late final before = store.hostTask(id)!;
            final keepUncertain =
                owned._withdrawn &&
                uncertainSeq != null &&
                before['applied_host_receipt_seq'] == uncertainSeq &&
                before['state'] == 'unknown' &&
                before['wait_reason'] == 'host_receipt_unknown';
            final imported = store.importHostTaskSnapshot(taskId: id, hostKey: hostKey, snapshot: value);
            lastReceiptSeq = value['runnerReceiptSeq']! as int;
            if (keepUncertain) {
              uncertainSeq = mark(lastReceiptSeq) ? lastReceiptSeq : null;
            }
            if (owned.active && isCurrent()) {
              observed(imported);
            }
            changed();
          },
        );
      } on Object catch (error, stack) {
        if (!owned.abort.isAborted) {
          owned._failure ??= (error: error, stack: stack);
        }
        owned.close();
      } finally {
        // Do not re-mark here: a later GET may already have settled the same
        // sequence while this old reader was draining.
        final failure = owned._failure;
        if (failure == null) {
          owned._finished.complete();
        } else {
          owned._finished.completeError(failure.error, failure.stack);
        }
        if (identical(_foregrounds[id], owned)) {
          _foregrounds.remove(id);
        }
        changed();
      }
    }());
    return owned;
  }

  void closeForegrounds() {
    for (final owned in _foregrounds.values) {
      owned.close();
    }
  }

  Future<MemoryRow> run(
    MemoryRow captured, {
    required DshClient client,
    required String hostKey,
    bool initialOpportunity = false,
    bool submitPending = false,
    bool retryWaiting = false,
    bool replayMissing = false,
    bool resendPendingCommand = false,
    CompanionTasksCapability? capability,
  }) {
    final id = captured['task_id']! as String;
    final revision = captured['task_rev']! as int;
    final key = (
      id,
      revision,
      resendPendingCommand
          ? 'command'
          : retryWaiting
          ? 'retry'
          : replayMissing
          ? 'recover'
          : submitPending
          ? 'submit'
          : 'read',
    );
    final pending = _pending[key];
    if (pending != null) {
      return pending;
    }
    final completed = Completer<MemoryRow>();
    _pending[key] = completed.future;
    // Registration precedes even the first capability/read request.
    retainReceipt(completed.future.then<void>((_) {}));
    unawaited(() async {
      try {
        completed.complete(
          await _execute(
            id,
            revision,
            client,
            hostKey,
            initialOpportunity,
            submitPending,
            retryWaiting,
            replayMissing,
            resendPendingCommand,
            capability,
          ),
        );
      } on Object catch (error, stack) {
        completed.completeError(error, stack);
      } finally {
        _pending.remove(key);
      }
    }());
    return completed.future;
  }

  Future<MemoryRow> _execute(
    String id,
    int revision,
    DshClient client,
    String hostKey,
    bool initialOpportunity,
    bool submitPending,
    bool retryWaiting,
    bool replayMissing,
    bool resendPendingCommand,
    CompanionTasksCapability? capability,
  ) async {
    var current = store.hostTask(id)!;
    if (current['host_key'] != hostKey) {
      throw const DshRemoteException('companion/task-original-host', 'Connect the original task Host');
    }
    final commands = store.hostTaskCommands(id);
    if (current['state'] == 'cancelled' && commands.every((row) => row['possible_sent_at_ms'] == null)) {
      return current;
    }
    var hostStore = current['host_store_id'] as String?;
    var readOriginal = false;
    var missingOriginal = false;
    if (submitPending &&
        const ['host.find_draft', 'host.compare_drafts', 'host.receipts_to_sheet'].contains(current['kind']) &&
        commands.every((row) => row['possible_sent_at_ms'] == null)) {
      final available = capability ?? await client.readCompanionTasksCapability();
      if (available == null ||
          (current['kind'] == 'host.find_draft'
              ? !available.findDraft || !available.sourceRead
              : current['kind'] == 'host.compare_drafts'
              ? !available.compareDrafts
              : !available.receiptsToSheet || !available.artifactRead)) {
        throw const DshRemoteException('companion/task-unavailable', 'The Host cannot accept this find task');
      }
      if (available.hostStoreId != hostStore) {
        throw const DshRemoteException(
          'companion/task-store-mismatch',
          'The selected directory belongs to the original task store',
        );
      }
    }
    if (hostStore != null) {
      final snapshot = await client.readCompanionHostTask(hostStoreId: hostStore, taskId: id);
      readOriginal = true;
      missingOriginal = snapshot == null;
      if (snapshot != null) {
        current = store.importHostTaskSnapshot(taskId: id, hostKey: hostKey, snapshot: snapshot);
        changed();
      }
    } else {
      if (!submitPending) {
        return current;
      }
      final available = capability ?? await client.readCompanionTasksCapability();
      if (available == null ||
          available.hostStoreId == null ||
          (current['kind'] == 'host.find_draft'
              ? !available.findDraft
              : current['kind'] == 'host.compare_drafts'
              ? !available.compareDrafts
              : current['kind'] == 'host.receipts_to_sheet'
              ? !available.receiptsToSheet
              : !available.notes)) {
        throw const DshRemoteException('companion/task-unavailable', 'The Host cannot durably accept this task');
      }
      hostStore = available.hostStoreId!;
    }
    // A newer real command may have arrived while the GET was pending. Its
    // owner sends that command; this old caller may only import its receipt.
    current = store.hostTask(id)!;
    if (current['task_rev'] != revision) {
      return current;
    }
    if (retryWaiting) {
      return _dispatch(
        id,
        1,
        client,
        hostKey,
        hostStore,
        initialOpportunity: false,
        readOriginal: readOriginal,
        retryWaiting: true,
      );
    }
    final recoverMissing = replayMissing && readOriginal && missingOriginal && current['snapshot'] == null;
    final observed = current['snapshot'] as Map?;
    // An unacknowledged higher amendment/cancellation is an existing command,
    // not permission to rerun an unknown physical step. Only this explicit
    // action may replay it after an actual read of the original task store.
    final resendCommand =
        resendPendingCommand &&
        readOriginal &&
        const ['amend', 'cancel'].contains(current['operation']) &&
        (observed == null || (observed['taskRev']! as int) < revision);
    if (!recoverMissing &&
        !resendCommand &&
        (!submitPending || store.hostTaskCommands(id).last['possible_sent_at_ms'] != null)) {
      // This per-call observation is not a new persisted task state. A page
      // cannot enable an old approval just because a cached snapshot remains
      // readable after the original store returned a real 404.
      return {...current, 'observed_host_snapshot': readOriginal && !missingOriginal};
    }
    current = await _dispatch(
      id,
      revision,
      client,
      hostKey,
      hostStore,
      initialOpportunity: initialOpportunity,
      readOriginal: readOriginal,
    );
    final snapshot = current['snapshot'] as Map?;
    if (current['task_rev'] == revision &&
        current['operation'] == 'amend' &&
        current['cancel_requested'] == 0 &&
        snapshot?['taskRev'] == revision &&
        snapshot?['originalCreatePresent'] == false) {
      // The Host has durably stored the new full agreement but still needs
      // the unchanged original identity. It must never execute revision one.
      current = await _dispatch(
        id,
        1,
        client,
        hostKey,
        hostStore,
        initialOpportunity: initialOpportunity,
        readOriginal: readOriginal,
      );
    }
    return current;
  }

  Future<MemoryRow> _dispatch(
    String id,
    int revision,
    DshClient client,
    String hostKey,
    String hostStore, {
    required bool initialOpportunity,
    required bool readOriginal,
    bool retryWaiting = false,
  }) async {
    final command = store.prepareHostTaskOperation(
      taskId: id,
      taskRev: revision,
      hostKey: hostKey,
      hostStoreId: hostStore,
      initialOpportunity: initialOpportunity,
      replayAfterRead: readOriginal,
      retryWaiting: retryWaiting,
    );
    changed();
    if (command == null) {
      return store.hostTask(id)!;
    }
    try {
      final snapshot = await client.writeCompanionHostTask(
        taskId: id,
        operation: command['operation']! as String,
        request: Map<String, Object?>.from(command['request']! as Map),
      );
      final result = store.importHostTaskSnapshot(taskId: id, hostKey: hostKey, snapshot: snapshot);
      changed();
      return result;
    } on DshRemoteException catch (error) {
      final snapshot = error.details['snapshot'];
      if (snapshot is Map<String, Object?>) {
        store.importHostTaskSnapshot(taskId: id, hostKey: hostKey, snapshot: snapshot);
        changed();
      }
      rethrow;
    }
  }
}

/// Rejects quoted, negated, hypothetical or narrating text before any parser
/// treats it as an actionable command.
bool _deniedHostCommand(String text) {
  return RegExp(
    r'''^(?:[“”‘’"']|do not\b|don['’]?t\b|does not\b|not\b|never\b|if\b|suppose\b|supposing\b|assuming\b|story\b|script\b|novel\b|dialogue\b|lines\b|hypothetically\b|in the story\b|he said\b|she said\b|you (?:just )?said\b|what i just said\b|it['’]s not\b)''',
    caseSensitive: false,
  ).hasMatch(text.trim());
}

String _hostClause(String raw) {
  var clause = raw.trim().toLowerCase().replaceAll('’', "'");
  clause = clause.replaceFirst(RegExp(r'^and\s+'), '');
  return clause.trim();
}

bool _isHostContinueClause(String clause) => const {
  'continue even if i leave first',
  'continue after i leave',
  'keep going even if i leave first',
  'keep going after i leave',
  "i'm going to set up the venue first",
  'i am going to set up the venue first',
  "i'm going to rehearsal first",
  'i am going to rehearsal first',
  "i'm going to rehearse first",
  'i am going to rehearse first',
  "i'll go eat first",
  'i will go eat first',
  "i'm going to eat first",
}.contains(clause) || clause.startsWith('continue after ') || clause.startsWith('keep going ');

bool _isHostPauseClause(String clause) =>
    const {'stop when i leave', 'stop when i go', 'stop after i leave'}.contains(clause);

bool _isHostOriginalClause(String clause) => const {
  'do not touch the original',
  'do not touch the originals',
  'do not change the original',
  'do not change the originals',
  'leave the original untouched',
  'leave the originals untouched',
  'do not touch either original file',
  'do not touch the original files',
  'do not touch any of the four originals',
}.contains(clause);

bool _isHostQueueClause(String clause) => const {
  'do it after the computer comes online',
  'do it after the computer is turned on',
  'do it after the computer is on',
  'do it once the computer comes online',
  'after the computer comes online',
  'wait for the computer to come online',
  'wait until the computer comes online',
  'wait until the computer is on',
  'wait until the computer is turned on',
}.contains(clause);

bool _isHostLookElsewhereClause(String clause) => const {
  'no need to look elsewhere',
  'do not look elsewhere',
  'only search this level',
}.contains(clause);

/// A deliberately finite, whole-clause command. The directory comes from the
/// real Host picker and a durable Host binding, never from model output.
MemoryRow? parseCompanionNotes(String raw) {
  final text = raw.trim().replaceFirst(RegExp(r'[.!]+$'), '');
  final lower = text.toLowerCase();
  if (_deniedHostCommand(text)) {
    return null;
  }
  final explicitCancel = const {
    'cancel this note organizing',
    'cancel note organizing',
    'cancel this note organization',
    'cancel note organization',
    'no need to organize notes anymore',
    'stop organizing notes',
  }.contains(lower);
  final cancel = RegExp(
    r'''^cancel\s+(?:this\s+|the\s+)?(?:note\s+)?organiz(?:e|ing|ation)(?:\s+notes?)?(?:\s*["“‘']([^"”’']+)["”’'])?$''',
    caseSensitive: false,
  ).firstMatch(text);
  if (explicitCancel || cancel != null) {
    return {'operation': 'cancel', 'outputName': cancel?.group(1)};
  }
  final clauses = text.split(RegExp(r';|,')).map((item) => item.trim()).where((item) => item.isNotEmpty).toList();
  final main = clauses.isEmpty
      ? null
      : RegExp(
          r"^(?:please\s+|help me\s+|ask\s+(?:the\s+)?computer\s+to\s+|have\s+(?:the\s+)?computer\s+)?"
          r"(?:save|organize|turn|write)\s+(today|yesterday|\d{4}-\d{2}-\d{2})['’]?s?\s+notes\s+"
          r"(?:as|into)\s+(?:a\s+)?(?:separate\s+)?(?:to-do|todo)(?:\s+(?:page|list))?$",
          caseSensitive: false,
        ).firstMatch(clauses.first.trim());
  if (main == null) {
    return lower.contains('computer') &&
            lower.contains('notes') &&
            (lower.contains('to-do') || lower.contains('todo'))
        ? {'operation': 'clarify'}
        : null;
  }
  String? afterExit;
  var allowQueue = false;
  String? deadlineTime;
  String? outputName;
  for (final rawClause in clauses.skip(1)) {
    final clause = _hostClause(rawClause);
    if (_isHostOriginalClause(clause)) {
      continue;
    }
    if (_isHostContinueClause(clause) || _isHostPauseClause(clause)) {
      final value = _isHostPauseClause(clause) ? 'pause' : 'continue';
      if (afterExit != null && afterExit != value) {
        return {'operation': 'clarify'};
      }
      afterExit = value;
      continue;
    }
    if (_isHostQueueClause(clause)) {
      allowQueue = true;
      continue;
    }
    final deadline = RegExp(
      r'^(?:(?:finish|do it|complete)\s+)?(?:before\s+((?:[01]\d|2[0-3]):[0-5]\d)|((?:[01]\d|2[0-3]):[0-5]\d)\s+before)$',
      caseSensitive: false,
    ).firstMatch(clause);
    if (deadline != null && deadlineTime == null) {
      deadlineTime = deadline.group(1) ?? deadline.group(2);
      continue;
    }
    final name = RegExp(
      r'''^(?:with\s+)?(?:the\s+)?(?:file\s*name(?:\s+is|\s*:)?|named)\s+["“‘]([^"”’]+)["”’]$''',
      caseSensitive: false,
    ).firstMatch(rawClause.trim());
    if (name != null && outputName == null) {
      outputName = name.group(1);
      continue;
    }
    // An unparsed condition may change the scope or deadline; it is not
    // permission to silently keep only the recognised first clause.
    return {'operation': 'clarify'};
  }
  return {
    'operation': 'create',
    'day': main.group(1)!.toLowerCase(),
    'afterExit': afterExit ?? 'continue',
    'allowQueue': allowQueue,
    'deadlineTime': deadlineTime,
    'outputName': outputName,
  };
}

/// Find commands name one directory and one civil day. The quoted label is
/// only a picker hint; a real Host binding supplies the directory reference.
MemoryRow? parseCompanionFind(String raw) {
  final text = raw.trim().replaceFirst(RegExp(r'[.!]+$'), '');
  const kind = 'host.find_draft';
  if (_deniedHostCommand(text)) {
    return null;
  }
  if (const {
    'cancel this manuscript search',
    'cancel manuscript search',
    'cancel this draft search',
    'cancel draft search',
    'no need to search for the manuscript anymore',
    'stop searching',
    'stop looking',
  }.contains(text.toLowerCase())) {
    return {'kind': kind, 'operation': 'cancel'};
  }
  const folder = r'''(?:“([^”]+)”|‘([^’]+)’|"([^"]+)"|'([^']+)')''';
  final main = RegExp(
    r'^(?:(?:when|once|after|wait until)\s+(?:the\s+)?(?:(?:home|this)\s+)?computer\s+'
        r'(?:is\s+on|is\s+turned\s+on|comes\s+online|is\s+online|is\s+open|opens)\s*,?\s*)?'
        r'(?:please\s+|help me\s+|ask\s+(?:the\s+)?computer\s+to\s+|have\s+(?:the\s+)?computer\s+)*'
        r'find\s+(?:the\s+|any\s+)?(?:(?:draft|drafts|manuscript|manuscripts|file|files|document|documents)\s+)?'
        r'(?:edited|modified|changed)\s+(?:on\s+)?(yesterday|today|\d{4}-\d{2}-\d{2})'
        r'\s+(?:at\s+this\s+level|on\s+this\s+level|in\s+this\s+folder)'
        r'\s+(?:in|inside|from)\s+(?:the\s+)?'
        '$folder'
        r'(?:\s+(?:folder|directory))?',
    caseSensitive: false,
  ).firstMatch(text);
  if (main == null) {
    final lower = text.toLowerCase();
    return lower.contains('computer') &&
            lower.contains('find') &&
            (lower.contains('draft') || lower.contains('manuscript') || lower.contains('folder'))
        ? {'kind': kind, 'operation': 'clarify'}
        : null;
  }
  final label = [for (var group = 2; group <= 5; group++) main.group(group)].whereType<String>().single;
  if (label.trim().isEmpty) {
    return {'kind': kind, 'operation': 'clarify'};
  }
  String? afterExit;
  var allowQueue = RegExp(r'^(?:when|once|after|wait until)\b', caseSensitive: false).hasMatch(text);
  String? deadlineTime;
  List<String>? extensions;
  List<String>? deadlineChoices;
  final clauses = text
      .substring(main.end)
      .split(RegExp(r';|,|\.(?=\s|$)'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty);
  for (final rawClause in clauses) {
    final clause = _hostClause(rawClause);
    if (_isHostLookElsewhereClause(clause) || _isHostOriginalClause(clause)) {
      continue;
    }
    if (_isHostContinueClause(clause) || _isHostPauseClause(clause)) {
      final value = _isHostPauseClause(clause) ? 'pause' : 'continue';
      if (afterExit != null && afterExit != value) {
        return {'kind': kind, 'operation': 'clarify'};
      }
      afterExit = value;
      continue;
    }
    if (_isHostQueueClause(clause)) {
      allowQueue = true;
      continue;
    }
    final format = switch (clause) {
      'only search md' || 'only search markdown' => <String>['md'],
      'only search txt' || 'only search plain text' => <String>['txt'],
      'only search md and txt' || 'only search markdown and plain text' => <String>['md', 'txt'],
      _ => null,
    };
    if (format != null && extensions == null) {
      extensions = format;
      continue;
    }
    final deadline = RegExp(
      r'^(?:leave the entry points that can be opened in the room\s+)?'
      r'before\s+((?:[01]\d|2[0-3]):[0-5]\d|seven(?:\s+in\s+the\s+evening)?|seven\s+o.?clock)$',
      caseSensitive: false,
    ).firstMatch(clause);
    if (deadline != null && deadlineTime == null && deadlineChoices == null) {
      final wording = deadline.group(1)!.toLowerCase();
      if (wording == 'seven') {
        deadlineChoices = ['07:00', '19:00'];
      } else if (wording.contains('seven')) {
        deadlineTime = '19:00';
      } else {
        deadlineTime = wording;
      }
      continue;
    }
    return {'kind': kind, 'operation': 'clarify'};
  }
  // An unspoken permission to keep working after exit is not inferred from
  // a date or a file name. The supported whole clauses above make it explicit.
  if (afterExit == null) {
    return {'kind': kind, 'operation': 'clarify'};
  }
  return {
    'kind': kind,
    'operation': 'create',
    'directory': label,
    'day': main.group(1)!.toLowerCase(),
    'afterExit': afterExit,
    'allowQueue': allowQueue,
    'deadlineTime': deadlineTime,
    'deadlineChoices': ?deadlineChoices,
    'extensions': extensions ?? ['md', 'txt'],
  };
}

/// Freeze the original source day and deadline once, before opening a picker.
/// A repeated accepted command uses its stored agreement instead of this path.
Future<MemoryRow?> companionHostAgreement(MemoryRow source, MemoryRow command, CompanionReminders clock) async {
  final zone = source['zone_id'];
  final offset = source['offset_seconds'];
  if (zone is! String || zone.isEmpty || offset is! int) {
    return null;
  }
  final local = DateTime.fromMillisecondsSinceEpoch((source['said_at_utc']! as int) + offset * 1000, isUtc: true);
  final today = DateTime.utc(local.year, local.month, local.day).toIso8601String().substring(0, 10);
  final day = (command['day'] as String?)?.toLowerCase();
  final date = switch (day) {
    'today' => today,
    'yesterday' => DateTime.utc(local.year, local.month, local.day - 1).toIso8601String().substring(0, 10),
    _ => command['day'] as String,
  };
  final parsed = DateTime.tryParse('${date}T00:00:00Z');
  if (parsed == null || parsed.toIso8601String().substring(0, 10) != date) {
    return null;
  }
  // No spoken deadline stays null. The Host's accumulated actual-work budget
  // is not a phone-side wall clock deadline, especially while awaiting approval.
  int? deadlineAt;
  if (command['deadlineTime'] case final String time) {
    final resolved = await clock.resolve(today, time, zone);
    if (resolved['kind'] != 'unique') {
      return null;
    }
    deadlineAt = ((resolved['moments']! as List).single as Map)['epochMs']! as int;
  }
  return {
    'localDate': date,
    'timeZone': zone,
    'deadlineAtMs': deadlineAt,
    'afterExit': command['afterExit'],
    'allowQueue': command['allowQueue'],
    if (command.containsKey('outputName')) 'outputName': command['outputName'] ?? '$date-todo.md',
  };
}

/// The first release accepts these complete clauses, not a bag of keywords.
/// A and B are selected in that order by the person before a task is stored.
MemoryRow? parseCompanionCompare(String raw) {
  final text = raw.trim().replaceFirst(RegExp(r'[.!]+$'), '');
  const kind = 'host.compare_drafts';
  if (_deniedHostCommand(text)) {
    return null;
  }
  if (const {
    'cancel the comparison',
    'cancel this comparison',
    'cancel this script check',
    'cancel script check',
    'no need to check the script anymore',
    'stop comparing',
    'stop the comparison',
  }.contains(text.toLowerCase())) {
    return {'kind': kind, 'operation': 'cancel'};
  }
  final clauses = text.split(RegExp(r'[;,.]')).map((part) => part.trim()).where((part) => part.isNotEmpty).toList();
  if (clauses.isEmpty ||
      !RegExp(r'^these two are my\s+draft\s+a\s+and\s+draft\s+b(?:\s+for\s+going\s+on\s+stage\s+tomorrow)?$', caseSensitive: false)
          .hasMatch(clauses.first)) {
    return text.toLowerCase().contains('computer') &&
            RegExp(r'\b(?:compare|comparison|check|check it through)\b', caseSensitive: false).hasMatch(text)
        ? {'kind': kind, 'operation': 'clarify'}
        : null;
  }
  bool? allowQueue;
  String? afterExit;
  String? deadlineTime;
  var requested = false;
  for (final rawClause in clauses.skip(1)) {
    final clause = _hostClause(rawClause);
    final queueRequest = RegExp(
      r'^(?:when|once|after)\s+(?:the\s+)?computer\s+'
      r'(?:comes\s+online|is\s+turned\s+on|is\s+on)\s+'
      r'(?:(?:please\s+|help\s+me\s+))?(?:compare|check)(?:\s+(?:it|them))?(?:\s+through)?(?:\s+for\s+me)?(?:\s+once)?$',
      caseSensitive: false,
    ).hasMatch(clause);
    final directRequest = RegExp(
      r'^(?:please\s+)?(?:ask\s+(?:the\s+)?computer\s+to\s+|have\s+(?:the\s+)?computer\s+|help\s+me\s+)'
      r'(?:compare|check)(?:\s+(?:it|them))?(?:\s+through)?(?:\s+for\s+me)?(?:\s+once)?$',
      caseSensitive: false,
    ).hasMatch(clause) ||
        RegExp(
          r'^(?:the\s+)?computer\s+(?:compares|checks)(?:\s+(?:it|them))?(?:\s+through)?(?:\s+for\s+me)?$',
          caseSensitive: false,
        ).hasMatch(clause);
    if (queueRequest || directRequest) {
      if (allowQueue != null) {
        return {'kind': kind, 'operation': 'clarify'};
      }
      allowQueue = queueRequest;
      continue;
    }
    final highlights = RegExp(
      r'^(?:before\s+((?:[01]\d|2[0-3]):[0-5]\d|eight\s+tonight|eight\s+in\s+the\s+evening)\s+)?'
      r'(?:list|pick|show)\s+at\s+most\s+three\s+changes\s+most\s+worth\s+rehearsing\s+again$',
      caseSensitive: false,
    ).firstMatch(clause);
    if (highlights != null && !requested) {
      requested = true;
      final deadline = highlights.group(1)?.toLowerCase();
      deadlineTime = deadline == null
          ? null
          : deadline.contains('eight')
          ? '20:00'
          : deadline;
      continue;
    }
    if (_isHostContinueClause(clause) || _isHostPauseClause(clause)) {
      final value = _isHostPauseClause(clause) ? 'pause' : 'continue';
      if (afterExit != null && afterExit != value) {
        return {'kind': kind, 'operation': 'clarify'};
      }
      afterExit = value;
      continue;
    }
    if (_isHostOriginalClause(clause)) {
      continue;
    }
    return {'kind': kind, 'operation': 'clarify'};
  }
  if (allowQueue == null || afterExit == null || !requested) {
    return {'kind': kind, 'operation': 'clarify'};
  }
  return {
    'kind': kind,
    'operation': 'create',
    'allowQueue': allowQueue,
    'afterExit': afterExit,
    'deadlineTime': deadlineTime,
  };
}

/// I/J have a deadline, not a file-modification date window. Resolve the spoken
/// time against the original source day; a later retry uses the saved terms.
Future<MemoryRow?> companionCompareAgreement(MemoryRow source, MemoryRow command, CompanionReminders clock) async {
  int? deadlineAt;
  if (command['deadlineTime'] case final String time) {
    final zone = source['zone_id'];
    final offset = source['offset_seconds'];
    if (zone is! String || zone.isEmpty || offset is! int) {
      return null;
    }
    final local = DateTime.fromMillisecondsSinceEpoch((source['said_at_utc']! as int) + offset * 1000, isUtc: true);
    final day = DateTime.utc(local.year, local.month, local.day).toIso8601String().substring(0, 10);
    final resolved = await clock.resolve(day, time, zone);
    if (resolved['kind'] != 'unique') {
      return null;
    }
    deadlineAt = ((resolved['moments']! as List<Object?>).single! as Map<Object?, Object?>)['epochMs']! as int;
  }
  return {'deadlineAtMs': deadlineAt, 'afterExit': command['afterExit'], 'allowQueue': command['allowQueue']};
}

/// Only complete supported clauses accept a receipt task. Selecting all four
/// originals and the output folder remains an explicit phone action.
MemoryRow? parseCompanionReceipts(String raw) {
  final text = raw.trim().replaceFirst(RegExp(r'[.!]+$'), '');
  const kind = 'host.receipts_to_sheet';
  if (_deniedHostCommand(text)) {
    return null;
  }
  if (const {
    'cancel organizing receipts',
    'cancel this receipt organizing',
    'cancel this receipt organization',
    'stop organizing receipts',
    'stop organizing tickets',
    'no need to organize receipts anymore',
  }.contains(text.toLowerCase())) {
    return {'kind': kind, 'operation': 'cancel'};
  }
  final clauses = text
      .split(RegExp(r';|\.(?=\s|$)'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  final firstClause = clauses.isEmpty ? '' : _hostClause(clauses.first);
  final queueFirst = const {
    'wait until the computer is on',
    'wait until the computer is turned on',
    'wait until the computer comes online',
    'when the computer is on',
    'when the computer comes online',
    'once the computer comes online',
  }.contains(firstClause);
  final directFirst = const {
    'ask the computer to handle it now',
    'please have the computer process it now',
    'please process it now',
  }.contains(firstClause);
  if (!queueFirst && !directFirst) {
    final lower = text.toLowerCase();
    final hasReceipts = RegExp(r'\b(?:four tickets|four receipts|tickets|receipts|organize receipts)\b').hasMatch(lower);
    final hasTable = RegExp(r'\b(?:new|create|overwrite|table|sheet|computer|folder)\b').hasMatch(lower);
    return hasReceipts && hasTable ? {'kind': kind, 'operation': 'clarify'} : null;
  }
  var originals = false;
  String? outputName;
  String? deadlineTime;
  String? afterExit;
  for (final rawClause in clauses.skip(1)) {
    final clause = _hostClause(rawClause);
    if (!originals &&
        RegExp(
          r'''^organize\s+(?:the\s+|these\s+)?four\s+(?:tickets|receipts)(?:\s+i\s+selected)?(?:\s+under\s+[‘“"'][^’”"']*[’”"'])?\s+into\s+date,?\s+item,?\s+and\s+amount$''',
          caseSensitive: false,
        ).hasMatch(rawClause.trim())) {
      originals = true;
      continue;
    }
    final output = RegExp(
      r'''^(?:before\s+((?:[01]\d|2[0-3]):[0-5]\d|eight\s+tonight|eight\s+in\s+the\s+evening)\s*,?\s*)?'''
      r'''(?:in\s+this\s+folder\s*,?\s*)?(?:create|make)\s+(?:a\s+)?(?:new\s+)?[‘“"']([^/\\\x00‘’"']+\.xlsx)[’”"'](?:\s+in\s+this\s+folder)?$''',
      caseSensitive: false,
    ).firstMatch(rawClause.trim());
    if (output != null && outputName == null) {
      if (output.group(1) != null) {
        if (deadlineTime != null) {
          return {'kind': kind, 'operation': 'clarify'};
        }
        final value = output.group(1)!.toLowerCase();
        deadlineTime = value.contains('eight') ? '20:00' : value;
      }
      outputName = output.group(2);
      continue;
    }
    if (_isHostContinueClause(clause) || _isHostPauseClause(clause)) {
      final value = _isHostPauseClause(clause) ? 'pause' : 'continue';
      if (afterExit != null && afterExit != value) {
        return {'kind': kind, 'operation': 'clarify'};
      }
      afterExit = value;
      continue;
    }
    if (_isHostOriginalClause(clause)) {
      continue;
    }
    return {'kind': kind, 'operation': 'clarify'};
  }
  if (!originals || outputName == null || afterExit == null) {
    return {'kind': kind, 'operation': 'clarify'};
  }
  return {
    'kind': kind,
    'operation': 'create',
    'allowQueue': queueFirst,
    'afterExit': afterExit,
    'deadlineTime': deadlineTime,
    'outputName': outputName,
  };
}
