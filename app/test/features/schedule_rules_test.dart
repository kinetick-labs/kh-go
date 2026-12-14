// The run-time builder's logic: the Host's cron dialect, the official zh
// descriptions, builder shapes, drafts read from stored tasks, the rules a
// save sends, validation and the next runs (in real IANA zones).

import 'package:dsh_app/ui/features/schedule_editor/cron.dart';
import 'package:dsh_app/ui/features/schedule_editor/schedule_draft.dart';
import 'package:dsh_app/ui/features/schedule_editor/time_zones.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// Saturday 2026-10-24 15:20 in Shanghai.
final _now = DateTime.utc(2026, 10, 24, 7, 20);
const _sh = 'Asia/Shanghai';

ScheduleTask _task(String kind, Map<String, Object?> fields) => ScheduleTask.fromJson({
  'id': 'sch-1',
  'sessionId': 's1',
  'kind': kind,
  'title': 'Daily report',
  'prompt': 'Write daily report',
  'status': 'active',
  'scheduledAt': '2026-10-25T01:00:00.000Z',
  ...fields,
})!;

void main() {
  setUpAll(ensureTimeZones);

  group('cron dialect', () {
    test('accepts what the Host accepts', () {
      for (final ok in [
        '* * * * *',
        '0 9 * * 1-5',
        '*/15 * * * *',
        '0 9 1,15 * *',
        '30 8-18/2 * 1-6 0,7',
        '0 0 * * 7',
      ]) {
        expect(parseCron(ok), isA<ParsedCron>(), reason: ok);
      }
    });

    test('refuses names, out-of-range values, wrong field counts, padding', () {
      final cases = {
        '0 9 * * MON': 'Segment 5 (weekday) is formatted incorrectly',
        '0 9 32 * *': 'Segment 3 (date) is formatted incorrectly',
        '60 * * * *': 'Segment 1 (minute) is formatted incorrectly',
        '0 9 * *': '5 paragraphs required; currently 4',
        ' 0 9 * * *': 'No leading or trailing spaces',
        '0 9 5-1 * *': 'Segment 3 (date) is formatted incorrectly',
        '*/0 * * * *': 'Segment 1 (minute) is formatted incorrectly',
        '': 'Enter a 5-field Cron expression',
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        final result = parseCron(key);
        expect(result, isA<CronError>(), reason: key);
        expect((result as CronError).message, value, reason: key);
      }
    });

    test('folds Sunday 7 onto 0', () {
      expect(tryParseCron('0 9 * * 7')!.daysOfWeek.values, [0]);
    });

    test('describes with the official zh sentences', () {
      final cases = {
        '0 9 * * 1-5': 'Monday to Friday 09:00',
        '*/15 * * * *': 'Every 15 minutes',
        '* * * * *': 'Every minute',
        '0 * * * *': 'Every hour',
        '0 */2 * * *': 'Every 2 hours',
        '5 * * * *': 'Every day at minute 5 of every hour',
        '0 9 1 * *': '09:00 on the 1st of every month',
        '0 9 1 * 1': 'Every month on the 1st or Monday 09:00',
        '30 8 * * 1,3': 'Monday, Wednesday 08:30',
        '0 9 * 1,7 *': 'Every day (January, July) 09:00',
        '0 9-17 * * *': 'At minute 0 every day from 09 to 17',
        '0 9,18 * * *': 'Every day at 09:00 and 18:00',
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        expect(cronPreview(tryParseCron(key)!), value, reason: key);
      }
    });

    test('shapes round-trip through their expression', () {
      final shapes = <CronShape>[
        const MinutelyShape(15),
        const HourlyShape(2, 30),
        const DailyShape(9, 0),
        const WeeklyShape([1, 2, 3, 4, 5], 9, 0),
        const WeeklyShape([6, 7], 10, 30),
        const MonthlyShape([1, 2, 3, 15], 8, 0),
      ];
      final expressions = [for (final s in shapes) cronShapeExpression(s)];
      expect(expressions, [
        '*/15 * * * *',
        '30 */2 * * *',
        '0 9 * * *',
        '0 9 * * 1-5',
        '30 10 * * 0,6',
        '0 8 1-3,15 * *',
      ]);
      for (final (i, e) in expressions.indexed) {
        final back = recognizeCronShape(tryParseCron(e)!);
        expect(back.runtimeType, shapes[i].runtimeType, reason: e);
      }
      expect(recognizeCronShape(tryParseCron('0 9 1 * 1')!), isNull, reason: 'both day fields restrict');
    });
  });

  group('drafts from stored tasks', () {
    test('daily keeps its zone and seconds', () {
      final d = ScheduleDraft.fromTask(
        _task('daily', {'time': '07:15:30.000', 'timeZone': 'Europe/Berlin'}),
        deviceZone: _sh,
        now: _now,
      );
      expect(d.kind, RepeatKind.daily);
      expect(d.clock, '07:15:30');
      expect(d.timeZone, 'Europe/Berlin');
      expect(d.describe(), 'Every day 07:15:30');
    });

    test('weekly Mon–Fri opens as Weekdays; other sets as Weekly', () {
      final workdays = ScheduleDraft.fromTask(
        _task('weekly', {
          'time': '09:00:00.000',
          'timeZone': _sh,
          'weekdays': [1, 2, 3, 4, 5],
        }),
        deviceZone: _sh,
        now: _now,
      );
      expect(workdays.kind, RepeatKind.weekdays);
      expect(workdays.describe(), 'Every workday 09:00');
      final some = ScheduleDraft.fromTask(
        _task('weekly', {
          'time': '18:30:00.000',
          'timeZone': _sh,
          'weekdays': [1, 3, 5],
        }),
        deviceZone: _sh,
        now: _now,
      );
      expect(some.kind, RepeatKind.weekly);
      expect(some.describe(), 'Every Monday, Wednesday, and Friday at 18:30');
    });

    test('cron opens as the shape it states, else stays Advanced', () {
      ScheduleDraft cron(String e) =>
          ScheduleDraft.fromTask(_task('cron', {'expression': e, 'timeZone': _sh}), deviceZone: _sh, now: _now);
      expect(cron('0 9 1,15 * *').kind, RepeatKind.monthly);
      expect(cron('0 9 1,15 * *').monthDays, {1, 15});
      expect(cron('30 8 * * 1-5').kind, RepeatKind.weekdays);
      expect(cron('*/30 * * * *').kind, RepeatKind.cron, reason: 'aligned, not a fixed rate');
      expect(cron('0 9 1 * 1').kind, RepeatKind.cron);
    });

    test('fixed rate picks its unit', () {
      ScheduleDraft every(int s) =>
          ScheduleDraft.fromTask(_task('every', {'everySeconds': s}), deviceZone: _sh, now: _now);
      expect((every(7200).interval, every(7200).unit), (2, IntervalUnit.hour));
      expect((every(1800).interval, every(1800).unit), (30, IntervalUnit.minute));
      expect((every(90).interval, every(90).unit), (90, IntervalUnit.second));
      expect(every(3600).describe(), 'Every hour');
    });

    test('one-shot reads its instant in the device zone', () {
      final d = ScheduleDraft.fromTask(
        _task('at', {'scheduledAt': '2026-12-01T02:00:00.000Z'}),
        deviceZone: _sh,
        now: _now,
      );
      expect(d.kind, RepeatKind.once);
      expect((d.date, d.hour, d.minute), (DateTime.utc(2026, 12, 1), 10, 0));
      expect(d.describe(now: _now), 'Once only · Dec 1, 10:00');
    });
  });

  group('what a save sends', () {
    final base = ScheduleDraft.initial(timeZone: _sh, now: _now);

    test('each repeat choice maps to a Host rule', () {
      expect(base.toTiming()!.toChange(), {
        'kind': 'daily',
        'daily': {'time': '09:00:00', 'time_zone': _sh},
      });
      expect(base.withKind(RepeatKind.weekdays).toTiming()!.toChange(), {
        'kind': 'weekly',
        'weekly': {
          'time': '09:00:00',
          'time_zone': _sh,
          'weekdays': [1, 2, 3, 4, 5],
        },
      });
      expect(base.copyWith(kind: RepeatKind.monthly, monthDays: {15, 1}).toTiming()!.toChange(), {
        'kind': 'cron',
        'cron': {'expression': '0 9 1,15 * *', 'time_zone': _sh},
      });
      expect(base.copyWith(kind: RepeatKind.interval, interval: 30, unit: IntervalUnit.minute).toTiming()!.toChange(), {
        'kind': 'every',
        'every_seconds': 1800,
      });
      expect(
        base
            .copyWith(kind: RepeatKind.once, date: DateTime.utc(2026, 10, 26), hour: 8, minute: 5)
            .toTiming()!
            .toChange(),
        {
          'kind': 'at',
          'at': {'date': '2026-10-26', 'time': '08:05:00', 'time_zone': _sh},
        },
      );
      expect(base.copyWith(kind: RepeatKind.cron, expression: '0 9 * * MON').toTiming(), isNull);
      expect(base.copyWith(kind: RepeatKind.cron, expression: ' 0  9 * * 1-5 ').toTiming()!.toChange(), {
        'kind': 'cron',
        'cron': {'expression': '0 9 * * 1-5', 'time_zone': _sh},
      });
    });

    test('create arguments carry exactly one selector', () {
      expect(scheduleCreateArguments(title: 'Daily report', prompt: 'Write daily report', timing: const EveryTiming(3600)), {
        'title': 'Daily report',
        'prompt': 'Write daily report',
        'every_seconds': 3600,
      });
    });

    test('entering Advanced writes the rule; leaving reads it back', () {
      final weekly = base.copyWith(kind: RepeatKind.weekly, weekdays: {1, 3}, hour: 8, minute: 30);
      final cron = weekly.withKind(RepeatKind.cron);
      expect(cron.expression, '30 8 * * 1,3');
      final back = cron.copyWith(expression: '45 7 * * 2,4').withKind(RepeatKind.weekly);
      expect((back.hour, back.minute), (7, 45));
      expect(back.weekdays, {2, 4});
    });
  });

  group('validation', () {
    final base = ScheduleDraft.initial(timeZone: _sh, now: _now);

    test('short reasons', () {
      expect(base.validate(_now), isNull);
      expect(base.copyWith(kind: RepeatKind.weekly, weekdays: {}).validate(_now), 'Select at least one day');
      expect(
        base.copyWith(kind: RepeatKind.interval, interval: 30, unit: IntervalUnit.second).validate(_now),
        'At least 1 minute',
      );
      expect(
        base.copyWith(kind: RepeatKind.once, date: DateTime.utc(2026, 10, 24), hour: 9, minute: 0).validate(_now),
        'Choose a future time',
      );
      expect(base.copyWith(kind: RepeatKind.cron, expression: '0 0 31 2 *').validate(_now), 'This expression will not run');
      expect(base.copyWith(kind: RepeatKind.cron, expression: '0 9 * *').validate(_now), '5 paragraphs required; currently 4');
      expect(base.copyWith(timeZone: 'Mars/Base').validate(_now), 'Time zone unavailable');
    });
  });

  group('next runs', () {
    final base = ScheduleDraft.initial(timeZone: _sh, now: _now);
    String fmt(List<DateTime> runs, [String zone = _sh]) => runs.map((r) => formatRun(r, zone, _now)).join(' / ');

    test('weekdays skip the weekend', () {
      expect(
        fmt(base.withKind(RepeatKind.weekdays).nextRuns(_now)),
        'Oct 26 Mon 09:00 / Oct 27 Tue 09:00 / Oct 28 Wed 09:00',
      );
    });

    test('daily starts tomorrow once today has passed', () {
      expect(fmt(base.nextRuns(_now)), 'Tomorrow 09:00 / Oct 26 Mon 09:00 / Oct 27 Tue 09:00');
      expect(fmt(base.copyWith(hour: 18).nextRuns(_now)), 'Today 18:00 / Tomorrow 18:00 / Oct 26 Mon 18:00');
    });

    test('monthly skips months without the day', () {
      final d = base.copyWith(kind: RepeatKind.monthly, monthDays: {31});
      expect(fmt(d.nextRuns(_now)), 'Oct 31 Sat 09:00 / Dec 31 Thu 09:00 / Jan 31, 2027 Sun 09:00');
    });

    test('other zones resolve through their own rules', () {
      // 09:00 in New York is 21:00 in Shanghai until 1 November, then 22:00.
      final ny = base.copyWith(timeZone: 'America/New_York');
      expect(fmt(ny.nextRuns(_now, count: 3)), 'Today 21:00 / Tomorrow 21:00 / Oct 26 Mon 21:00');
      final later = DateTime.utc(2026, 11, 2);
      expect(ny.nextRuns(later, count: 1).single, DateTime.utc(2026, 11, 2, 14));
    });

    test('fixed rate counts from the save, or from the committed target', () {
      final every = base.copyWith(kind: RepeatKind.interval, interval: 2, unit: IntervalUnit.hour);
      expect(every.nextRuns(_now), [
        _now.add(const Duration(hours: 2)),
        _now.add(const Duration(hours: 4)),
        _now.add(const Duration(hours: 6)),
      ]);
      final anchor = DateTime.utc(2026, 10, 24, 8);
      expect(every.nextRuns(_now, anchor: anchor).first, anchor);
    });

    test('cron in a zone', () {
      final d = base.copyWith(kind: RepeatKind.cron, expression: '30 8 * * 1-5');
      expect(fmt(d.nextRuns(_now)), 'Oct 26 Mon 08:30 / Oct 27 Tue 08:30 / Oct 28 Wed 08:30');
    });

    test('one-shot runs once', () {
      final d = base.copyWith(kind: RepeatKind.once, date: DateTime.utc(2026, 10, 25), hour: 10, minute: 0);
      expect(fmt(d.nextRuns(_now)), 'Tomorrow 10:00');
    });
  });

  group('wall-clock transitions', () {
    for (final hour in [0, 1]) {
      test('an unchanged stored occurrence at $hour:30 UTC keeps its committed instant', () {
        final at = DateTime.utc(2026, 10, 25, hour, 30);
        final now = at.subtract(const Duration(minutes: 15));
        final draft = ScheduleDraft.fromTask(
          _task('at', {'scheduledAt': at.toIso8601String()}),
          deviceZone: 'Europe/Berlin',
          now: now,
        );
        expect((draft.hour, draft.minute), (2, 30));
        expect(draft.nextRuns(now, anchor: at), [at]);
        expect(draft.nextRuns(at, anchor: at), isEmpty);
      });
    }

    for (final (zone, local, earlier) in [
      ('Europe/Berlin', [2026, 10, 25, 2, 30], '2026-10-25T00:30:00.000Z'),
      ('Europe/London', [2026, 10, 25, 1, 30], '2026-10-25T00:30:00.000Z'),
      ('America/New_York', [2026, 11, 1, 1, 30], '2026-11-01T05:30:00.000Z'),
      ('Australia/Sydney', [2026, 4, 5, 2, 30], '2026-04-04T15:30:00.000Z'),
      ('Australia/Sydney', [2031, 4, 6, 2, 30], '2031-04-05T15:30:00.000Z'),
      ('Australia/Lord_Howe', [2026, 4, 5, 1, 45], '2026-04-04T14:45:00.000Z'),
      ('Antarctica/Troll', [2026, 10, 25, 2, 30], '2026-10-25T00:30:00.000Z'),
    ]) {
      test('$zone ${local[0]} resolves an overlap to the earlier Host occurrence', () {
        expect(zonedInstant(zone, local[0], local[1], local[2], local[3], local[4]), DateTime.parse(earlier));
      });
    }

    test('spring gaps stay unavailable, including a half-hour transition', () {
      expect(zonedInstant('Europe/Berlin', 2026, 3, 29, 2, 30), isNull);
      expect(zonedInstant('America/New_York', 2026, 3, 8, 2, 30), isNull);
      expect(zonedInstant('Australia/Lord_Howe', 2026, 10, 4, 2, 15), isNull);
    });

    test('an elapsed earlier occurrence is not offered again during the overlap', () {
      final now = DateTime.utc(2026, 10, 25, 0, 45);
      final once = ScheduleDraft.initial(
        timeZone: 'Europe/Berlin',
        now: now,
      ).copyWith(kind: RepeatKind.once, date: DateTime.utc(2026, 10, 25), hour: 2, minute: 30);
      expect(once.validate(now), isNotNull);
      expect(once.nextRuns(now), isEmpty);
      expect(once.copyWith(kind: RepeatKind.daily).nextRuns(now).first, DateTime.utc(2026, 10, 26, 1, 30));
      expect(
        once.copyWith(kind: RepeatKind.cron, expression: '30 2 * * *').nextRuns(now).first,
        DateTime.utc(2026, 10, 26, 1, 30),
      );
    });
  });

  group('time zones', () {
    test('offset labels and city names', () {
      expect(formatUtcOffset(const Duration(hours: 8)), 'UTC+08:00');
      expect(formatUtcOffset(const Duration(hours: -3, minutes: -30)), 'UTC−03:30');
      expect(zoneCity('Asia/Shanghai'), 'Shanghai');
      expect(zoneCity('Asia/Kathmandu'), 'Kathmandu');
      final zones = allZones(at: _now);
      expect(zones.any((z) => z.name == 'UTC'), isTrue);
      expect(zones.any((z) => z.name.startsWith('Etc/')), isFalse);
      final sh = zones.firstWhere((z) => z.name == _sh);
      expect(sh.offsetLabel, 'UTC+08:00');
      expect(sh.matches('Shanghai'), isTrue);
      expect(sh.matches('shanghai'), isTrue);
      expect(sh.matches('+08'), isTrue);
    });
  });
}
