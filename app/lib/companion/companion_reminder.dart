import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef CompanionReminderClock = ({int utcMs, String zoneId, int offsetSeconds});
typedef CompanionReminderCommand = ({String operation, String? text, String? when, String? target});
typedef CompanionReminderPart = ({int itemNo, String raw, CompanionReminderCommand? command});
typedef CompanionReminderResult = ({MemoryRow task, int acceptedRev, String executorId});

final companionRemindersProvider = Provider((_) => const CompanionReminders());

// These complete command forms are deliberately small. Unparsed clauses are
// retained for clarification; a word such as “reminder” alone grants no action.
List<CompanionReminderPart> parseCompanionReminders(String input) {
  // A separator inside quoted dialogue is not a new instruction to the phone.
  // An unfinished quote stays one clause; do not guess where it ends.
  const quotes = {'“': '”', '‘': '’', '"': '"', "'": "'"};
  final separator = RegExp(r'[;\n]+|,\s*then\b', caseSensitive: false);
  final clauses = <String>[];
  var start = 0;
  String? closeQuote;
  for (var index = 0; index < input.length; index++) {
    final character = input[index];
    if (character == "'" &&
        index > 0 &&
        index + 1 < input.length &&
        RegExp(r'[A-Za-z]').hasMatch(input[index - 1]) &&
        RegExp(r'[A-Za-z]').hasMatch(input[index + 1])) {
      continue;
    }
    if (closeQuote != null) {
      if (character == r'\' && (closeQuote == '"' || closeQuote == "'")) {
        index++;
      } else if (character == closeQuote) {
        closeQuote = null;
      }
      continue;
    }
    closeQuote = quotes[character];
    if (closeQuote != null) {
      continue;
    }
    final match = separator.matchAsPrefix(input, index);
    if (match == null) {
      continue;
    }
    clauses.add(input.substring(start, index));
    start = match.end;
    index = match.end - 1;
  }
  clauses.add(input.substring(start));
  final parts = <CompanionReminderPart>[];
  for (var index = 0; index < clauses.length; index++) {
    final raw = clauses[index].trim();
    final text = raw
        .replaceFirst(RegExp(r'[.!]+$'), '')
        .replaceFirst(
          RegExp(
            r'^(?:(?:please(?:\s+help\s+me)?|in\s+real\s+life|in\s+reality|on\s+my\s+phone)[,:]?\s*)+',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    CompanionReminderCommand? command;
    var clarify = false;

    final cancel = RegExp(r'^cancel\s+(?:the\s+)?(.+?)\s+reminder$', caseSensitive: false).firstMatch(text);
    final cancelSource = RegExp(r'^cancel\s+the\s+reminder\s+to\s+(.+)$', caseSensitive: false).firstMatch(text);
    final cancelExact = RegExp(
      r'^(?:no\s+need\s+to\s+remind\s+me\s+(?:any\s*more|anymore)|cancel\s+(?:that|the|this)\s+reminder|stop\s+reminding\s+me)$',
      caseSensitive: false,
    ).hasMatch(text);
    final amendPlain = RegExp(r'^change\s+the\s+reminder\s+to\s+(.+)$', caseSensitive: false).firstMatch(text);
    final amendAfterTarget = RegExp(
      r'^change\s+the\s+reminder\s+(.+?)\s+to\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    final amendBeforeTarget = RegExp(
      r'^change\s+(?:the\s+)?(.+?)\s+reminder\s+to\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    final amendShort = RegExp(r'^(?:change|move)\s+(?:it\s+)?to\s+(.+)$', caseSensitive: false).firstMatch(text);
    final amendMatch = amendPlain ?? amendAfterTarget ?? amendBeforeTarget ?? amendShort;
    final timeBefore = RegExp(
      r'^(.+?)\s+remind\s+me(?:\s+(?:to\s+)?(.+))?$',
      caseSensitive: false,
    ).firstMatch(text);
    final atTimeTo = RegExp(r'^remind\s+me\s+at\s+(.+?)\s+to\s+(.+)$', caseSensitive: false).firstMatch(text);
    final atTimeBare = RegExp(r'^remind\s+me\s+at\s+(.+)$', caseSensitive: false).firstMatch(text);
    final remindBase = RegExp(r'^remind\s+me\s+(?:to\s+)?', caseSensitive: false).firstMatch(text);
    final bareRemind = RegExp(
      r'^remind\s+me(?:\s+(?:to\s+)?(.+))?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (cancelExact) {
      command = (operation: 'cancel', text: null, when: null, target: null);
    } else if (cancel != null) {
      command = (operation: 'cancel', text: null, when: null, target: cancel.group(1));
    } else if (cancelSource != null) {
      command = (operation: 'cancel', text: null, when: null, target: cancelSource.group(1));
    } else if (amendMatch != null) {
      String? time;
      String? target;
      if (amendPlain != null) {
        time = amendPlain.group(1);
      } else if (amendShort != null) {
        time = amendShort.group(1);
      } else if (amendAfterTarget != null) {
        time = amendAfterTarget.group(2);
        target = amendAfterTarget.group(1)!.replaceFirst(RegExp(r'^for\s+', caseSensitive: false), '');
      } else if (amendBeforeTarget != null) {
        time = amendBeforeTarget.group(2);
        target = amendBeforeTarget.group(1);
      }
      if (time != null && _reminderTime(time) != null) {
        command = (operation: 'amend', text: null, when: time, target: target);
      } else {
        clarify = true;
      }
    } else if (atTimeTo != null) {
      if (_reminderTime(atTimeTo.group(1)!) != null) {
        command = (operation: 'create', text: atTimeTo.group(2)!.trim(), when: atTimeTo.group(1), target: null);
      } else {
        clarify = true;
      }
    } else if (remindBase != null) {
      final rest = text.substring(remindBase.end);
      final separators = RegExp(r'\s+at\s+', caseSensitive: false).allMatches(rest).toList();
      for (final split in separators.reversed) {
        final wording = rest.substring(0, split.start).trim();
        final time = rest.substring(split.end).trim();
        if (_reminderTime(time) != null) {
          command = (
            operation: 'create',
            text: wording,
            when: time,
            target: null,
          );
          break;
        }
      }
      if (command == null && atTimeBare != null) {
        if (_reminderTime(atTimeBare.group(1)!) != null) {
          // A bare explicit request is saved as waiting for its wording.
          command = (operation: 'create', text: '', when: atTimeBare.group(1), target: null);
        } else {
          clarify = true;
        }
      } else if (command == null) {
        clarify = true;
      }
    } else if (timeBefore != null) {
      final time = timeBefore.group(1)!;
      final wording = timeBefore.group(2);
      if (_reminderTime(time) != null) {
        // A bare explicit request is saved as waiting for its date/time. It is
        // never scheduled using a default hour or a time guessed from its text.
        command = (
          operation: 'create',
          text: (wording ?? '').trim(),
          when: time,
          target: null,
        );
      } else if (RegExp(
        r'^(?:today|tomorrow|tonight|the\s+day\s+after\s+tomorrow|this\s+|next\s+|monday|tuesday|wednesday|thursday|friday|saturday|sunday|\d{4}-)',
        caseSensitive: false,
      ).hasMatch(time)) {
        clarify = true;
      }
    } else if (bareRemind != null && (bareRemind.group(1)?.trim().isNotEmpty ?? false)) {
      command = (
        operation: 'create',
        text: bareRemind.group(1)!.trim(),
        when: '',
        target: null,
      );
    } else if (RegExp(r'^change\s+(?:that|the)\s+reminder\b', caseSensitive: false).hasMatch(text)) {
      clarify = true;
    }
    if (clarify && command == null) {
      command = (operation: 'clarify', text: null, when: null, target: null);
    }
    parts.add((itemNo: index, raw: raw, command: command));
  }
  return parts;
}

typedef _ReminderTime = ({String? date, String? time, String? zone});

_ReminderTime? _reminderTime(String value) {
  var text = value.trim().replaceAll('’', "'");
  if (text.isEmpty) {
    return (date: null, time: null, zone: null);
  }
  String? zone;
  final zoneMatch = RegExp(
    r'(?:^|\s)(UTC|[A-Za-z_]+(?:/[A-Za-z0-9_+\-]+)+|[+\-]\d{2}:\d{2})$',
  ).firstMatch(text);
  if (zoneMatch != null) {
    zone = zoneMatch.group(1);
    text = text.substring(0, zoneMatch.start).trim();
  }
  String? date;
  final isoDate = RegExp(r'\b\d{4}-\d{2}-\d{2}\b').firstMatch(text);
  if (isoDate != null) {
    date = isoDate.group(0);
    text = '${text.substring(0, isoDate.start)} ${text.substring(isoDate.end)}'.trim();
  } else {
    final dayAfter = RegExp(r'\bthe\s+day\s+after\s+tomorrow\b', caseSensitive: false).firstMatch(text);
    final relative = RegExp(r'\b(tomorrow|today|tonight)\b', caseSensitive: false).firstMatch(text);
    if (dayAfter != null) {
      date = 'the day after tomorrow';
      text = '${text.substring(0, dayAfter.start)} ${text.substring(dayAfter.end)}'.trim();
    } else if (relative != null) {
      date = relative.group(1)!.toLowerCase();
      text = '${text.substring(0, relative.start)} ${text.substring(relative.end)}'.trim();
    }
  }
  var rest = text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  rest = rest.replaceFirst(RegExp(r'^(?:at|by|on)\s+'), '').trim();
  String? period;
  final wordPeriod = RegExp(
    r'\b(?:in\s+the\s+|this\s+)?(morning|afternoon|evening|night)\b',
    caseSensitive: false,
  ).firstMatch(rest);
  if (wordPeriod != null) {
    period = wordPeriod.group(1)!.toLowerCase();
    rest = '${rest.substring(0, wordPeriod.start)} ${rest.substring(wordPeriod.end)}'.trim();
  } else {
    final specialty = RegExp(r'\b(noon|midnight)\b', caseSensitive: false).firstMatch(rest);
    if (specialty != null) {
      period = specialty.group(1)!.toLowerCase();
      rest = '${rest.substring(0, specialty.start)} ${rest.substring(specialty.end)}'.trim();
    } else {
      final meridiem = RegExp(r'(?<![A-Za-z])(a\.?m\.?|p\.?m\.?)(?![A-Za-z])').firstMatch(rest);
      if (meridiem != null) {
        final marker = meridiem.group(1)!.replaceAll('.', '');
        period = marker == 'am' ? 'am' : 'pm';
        rest = '${rest.substring(0, meridiem.start)} ${rest.substring(meridiem.end)}'.trim();
      }
    }
  }
  rest = rest.replaceAll(RegExp(r'\s+'), ' ').trim();
  String? hourText;
  String? minuteText;
  String? secondText;
  var hasClockDelimiter = false;
  final colon = RegExp(r'^(\d{1,2}|[a-z]+)\s*:\s*(\d{2})(?::\s*(\d{2}))?$').firstMatch(rest);
  if (colon != null) {
    hourText = colon.group(1);
    minuteText = colon.group(2);
    secondText = colon.group(3);
    hasClockDelimiter = true;
  } else {
    final oclock = RegExp(r"^(\d{1,2}|[a-z]+)\s*o'?clock$").firstMatch(rest);
    if (oclock != null) {
      hourText = oclock.group(1);
      hasClockDelimiter = true;
    } else if (RegExp(r'^(\d{1,2}|[a-z]+)$').hasMatch(rest)) {
      hourText = rest;
    } else if (rest.isEmpty && period != null && (period == 'noon' || period == 'midnight')) {
      hourText = null;
    } else if (rest.isNotEmpty) {
      return null;
    }
  }
  var hour = _clockNumber(hourText);
  if (hourText != null && hour == null) {
    return null;
  }
  final minute = minuteText == null ? 0 : int.tryParse(minuteText);
  final second = int.tryParse(secondText ?? '0')!;
  if ((minuteText != null && minute == null) || second < 0) {
    return null;
  }
  if (hour == null) {
    if (period == 'noon' || period == 'midnight') {
      hour = period == 'noon' ? 12 : 0;
    } else {
      return date == null ? null : (date: date, time: null, zone: zone);
    }
  }
  // Clock numbers need an actual clock delimiter: a colon, o'clock, am/pm,
  // a period of day, or noon/midnight.
  if (!hasClockDelimiter && period == null) {
    return null;
  }
  if (period == 'afternoon' || period == 'evening' || period == 'night' || period == 'pm') {
    if (hour < 1 || hour > 12) {
      return null;
    }
    if ((period == 'evening' || period == 'night') && hour == 12) {
      return null;
    }
    if (hour < 12) {
      hour += 12;
    }
  } else if (period == 'noon') {
    if (hour == 1) {
      hour = 13;
    }
    if (hour < 11 || hour > 13) {
      return null;
    }
  } else if (period == 'midnight') {
    if (hour == 12) {
      hour = 0;
    }
  } else if (period == 'am') {
    if (hour < 1 || hour > 12) {
      return null;
    }
    if (hour == 12) {
      hour = 0;
    }
  } else if (period == 'morning') {
    if (hour < 1 || hour > 11) {
      return null;
    }
  }
  if (hour > 23 || minute! > 59 || second > 59) {
    return null;
  }
  final time =
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}'
      '${second == 0 ? '' : ':${second.toString().padLeft(2, '0')}'}';
  return (date: date, time: time, zone: zone);
}

int? _clockNumber(String? text) {
  if (text == null) {
    return null;
  }
  final value = text.trim().toLowerCase();
  final digits = int.tryParse(value);
  if (digits != null) {
    return digits;
  }
  const numbers = {
    'zero': 0,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
  };
  return numbers[value];
}

bool _relativeDateInAnotherZone(String? date, Object? zone, Object? phoneZone) =>
    date != null && !date.startsWith(RegExp(r'\d')) && zone != phoneZone;

bool companionReminderEditNeedsDate(String when, MemoryRow previous, String phoneZone) {
  final parsed = _reminderTime(when)!;
  if (parsed.date == null) return previous['local_date'] == null;
  return _relativeDateInAnotherZone(parsed.date, parsed.zone ?? previous['zone_id'] ?? phoneZone, phoneZone);
}

String? _reminderDate(String? word, MemoryRow source) {
  if (word == null) {
    return null;
  }
  final days = switch (word) {
    'today' || 'tonight' => 0,
    'tomorrow' || 'tomorrow morning' || 'tomorrow evening' => 1,
    'the day after tomorrow' => 2,
    _ => null,
  };
  if (days != null) {
    final seconds = source['offset_seconds'] as int?;
    if (seconds == null) {
      return null;
    }
    final local = DateTime.fromMillisecondsSinceEpoch((source['said_at_utc']! as int) + seconds * 1000, isUtc: true);
    return DateTime.utc(local.year, local.month, local.day + days).toIso8601String().substring(0, 10);
  }
  final date = DateTime.tryParse('${word}T00:00:00Z');
  return date != null && date.toIso8601String().startsWith(word) ? word : null;
}

/// The phone stores the contract first. Only the private native executor may
/// register/cancel an alarm and write its receipt; a wake acknowledgement is
/// never a receipt for the action itself.
class CompanionReminders {
  const CompanionReminders({this.channel = const MethodChannel('dsh/companion_reminders')});
  final MethodChannel channel;

  Future<String> executorId() async =>
      (await channel.invokeMapMethod<String, Object?>('capabilities'))!['executorId']! as String;

  Future<CompanionReminderClock> clock() async {
    final value = (await channel.invokeMapMethod<String, Object?>('clock'))!;
    return (
      utcMs: value['utcMs']! as int,
      zoneId: value['zoneId']! as String,
      offsetSeconds: value['offsetSeconds']! as int,
    );
  }

  Future<Map<String, Object?>> resolve(String date, String time, String zone, {int? selectedOffsetSeconds}) async =>
      (await channel.invokeMapMethod<String, Object?>('resolve', {
        'localDate': date,
        'localTime': time,
        'zoneId': zone,
        'selectedOffsetSeconds': ?selectedOffsetSeconds,
      }))!;

  Future<CompanionReminderSpec> specification(
    MemoryRow source,
    CompanionReminderCommand command, {
    MemoryRow? previous,
    int? selectedOffsetSeconds,
  }) async {
    final parsed = _reminderTime(command.when ?? '')!;
    final wording = command.text ?? (previous?['reminder_text'] as String?);
    final text = wording == '' ? null : wording;
    final date = parsed.date == null ? (previous?['local_date'] as String?) : _reminderDate(parsed.date, source);
    final time = parsed.time ?? (previous?['local_time'] as String?);
    final zone = parsed.zone ?? (previous?['zone_id'] as String?) ?? (source['zone_id'] as String?);
    String? missing;
    if (text == null || text.isEmpty) {
      missing = 'text_missing';
    } else if (date == null) {
      missing = 'date_missing';
    } else if (time == null) {
      missing = 'time_missing';
    } else if (zone == null) {
      missing = 'zone_missing';
    }
    if (missing != null) {
      return CompanionReminderSpec(text: text, localDate: date, localTime: time, zoneId: zone, waitReason: missing);
    }
    // Relative dates belong to the phone that captured the command. The target
    // zone may be written in the command or inherited from the existing reminder.
    if (_relativeDateInAnotherZone(parsed.date, zone, source['zone_id'])) {
      return CompanionReminderSpec(text: text, localTime: time, zoneId: zone, waitReason: 'date_missing');
    }
    if (previous != null &&
        date == previous['local_date'] &&
        time == previous['local_time'] &&
        zone == previous['zone_id'] &&
        (selectedOffsetSeconds == null || selectedOffsetSeconds == previous['offset_seconds']) &&
        previous['epoch_ms'] is int &&
        previous['offset_seconds'] is int) {
      // A wording edit keeps the already chosen occurrence of a repeated time.
      return CompanionReminderSpec(
        text: text,
        localDate: date,
        localTime: time,
        zoneId: zone,
        epochMs: previous['epoch_ms']! as int,
        offsetSeconds: previous['offset_seconds']! as int,
      );
    }
    final resolved = await resolve(date!, time!, zone!, selectedOffsetSeconds: selectedOffsetSeconds);
    final moments = resolved['moments']! as List;
    if (resolved['kind'] != 'unique') {
      return CompanionReminderSpec(
        text: text,
        localDate: date,
        localTime: time,
        zoneId: zone,
        waitReason: resolved['kind'] == 'gap' ? 'time_gap' : 'time_overlap',
      );
    }
    final moment = moments.single as Map;
    return CompanionReminderSpec(
      text: text,
      localDate: date,
      localTime: time,
      zoneId: zone,
      epochMs: moment['epochMs']! as int,
      offsetSeconds: moment['offsetSeconds']! as int,
    );
  }

  MemoryRow? target(CompanionMemoryStore store, String sourceSession, CompanionReminderCommand command) {
    final candidates = store.reminderTargets(sourceSessionId: sourceSession, text: command.target);
    return candidates.length == 1 ? candidates.single : null;
  }

  Future<CompanionReminderResult> submit({
    required CompanionMemoryStore store,
    required MemoryRow source,
    required CompanionReminderPart part,
    required String roomMode,
    required bool Function() isCurrent,
    String? hostKey,
    String? hostSessionId,
    MemoryRow? previous,
    int? selectedOffsetSeconds,
  }) async {
    final command = part.command!;
    final id = source['id']! as String;
    final sourceRev = source['source_rev']! as int;
    final accepted = store.taskForCommand(id, part.itemNo);
    if (accepted == null && !isCurrent()) {
      throw const DshClosedException('Reminder command is no longer current');
    }
    final executor = await executorId();
    if (accepted == null && !isCurrent()) {
      throw const DshClosedException('Reminder command is no longer current');
    }
    if (accepted == null && previous != null && previous['executor_id'] != executor) {
      throw PlatformException(code: 'reminder_executor_changed');
    }
    MemoryRow task;
    if (accepted != null) {
      // A receipt may have been lost, or a later instruction may have revised
      // the contract. This old command must not be interpreted a second time.
      task = accepted;
    } else if (command.operation == 'cancel') {
      task = store.cancelReminder(
        taskId: previous!['task_id']! as String,
        expectedTaskRev: previous['task_rev']! as int,
        messageId: id,
        expectedSourceRev: sourceRev,
        itemNo: part.itemNo,
      );
    } else {
      final spec = await specification(
        source,
        command,
        previous: previous,
        selectedOffsetSeconds: selectedOffsetSeconds,
      );
      if (!isCurrent()) {
        throw const DshClosedException('Reminder command is no longer current');
      }
      if (command.operation == 'amend') {
        task = store.amendReminder(
          taskId: previous!['task_id']! as String,
          expectedTaskRev: previous['task_rev']! as int,
          messageId: id,
          expectedSourceRev: sourceRev,
          itemNo: part.itemNo,
          reminder: spec,
        );
      } else {
        task = store.createReminderFromMessage(
          messageId: id,
          expectedSourceRev: sourceRev,
          itemNo: part.itemNo,
          roomMode: roomMode,
          hostKey: hostKey,
          hostSessionId: hostSessionId,
          executorId: executor,
          reminder: spec,
        );
      }
    }
    final acceptedRev = task['task_rev']! as int;
    if (task['executor_id'] == executor &&
        task['state'] != 'done' &&
        task['state'] != 'cancelled' &&
        (task['epoch_ms'] != null || task['operation'] == 'amend' || task['cancel_requested'] == 1)) {
      await wake(task['task_id']! as String);
    }
    return (task: store.task(task['task_id']! as String)!, acceptedRev: acceptedRev, executorId: executor);
  }

  Future<void> wake(String taskId) async {
    try {
      await channel.invokeMethod<Object?>('wake', {'taskId': taskId}).timeout(const Duration(seconds: 3));
    } on TimeoutException {
      // The executor may still be working. The original task is queried later.
    } on PlatformException {
      // Nothing in a channel error proves whether a physical action happened.
    } on MissingPluginException {
      // An unavailable executor leaves the accepted task visible, never done.
    }
  }

  Future<void> openSettings(String kind) => channel.invokeMethod<void>('openSettings', {'kind': kind});

  Future<void> recover() async {
    try {
      // A queued recovery job is only a future opportunity, not an alarm receipt.
      await channel.invokeMethod<Object?>('recover');
    } on PlatformException {
      // Existing task records remain queryable when the executor is unavailable.
    } on MissingPluginException {
      // Other platforms still use ordinary companion chat.
    }
  }
}
