// Wording of the header clock and its sheet: run times on the phone's clock,
// distances in the official rounding, when each next reads differently, the
// next runs a rule gives, and the rule line with a foreign zone.

import 'package:dsh_app/ui/chat/header_schedule_format.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Saturday afternoon, on this machine's clock.
final _now = DateTime(2026, 10, 24, 15, 20);

ScheduleTask _task(
  String kind, {
  String title = 'Daily report reminder',
  DateTime? next,
  String? time,
  String? zone,
  List<int> weekdays = const [],
  int? every,
  String? expression,
}) => ScheduleTask(
  id: 'sch-$kind',
  sessionId: 's1',
  kind: kind,
  title: title,
  prompt: 'Organize it',
  active: true,
  record: {'id': 'sch-$kind', 'kind': kind},
  scheduledAt: next,
  time: time,
  timeZone: zone,
  weekdays: weekdays,
  everySeconds: every,
  expression: expression,
);

void main() {
  group('scheduleStamp', () {
    final cases = {
      DateTime(2026, 10, 24, 21, 30): 'Today 21:30',
      DateTime(2026, 10, 25, 9): 'Tomorrow 09:00',
      DateTime(2026, 10, 23, 21, 15): 'Yesterday 21:15',
      DateTime(2026, 10, 27, 9): 'Tuesday 09:00',
      DateTime(2026, 10, 30, 9): 'Friday 09:00',
      DateTime(2026, 10, 31, 9): 'October 31, 09:00',
      DateTime(2026, 10, 20, 9): 'October 20, 09:00',
      DateTime(2027, 1, 4, 9): 'January 4, 2027 09:00',
    };
    for (final MapEntry(key: at, value: text) in cases.entries) {
      test(text, () => expect(scheduleStamp(at, _now), text));
    }

    test('a UTC instant reads on the local clock', () {
      final at = DateTime(2026, 10, 24, 21, 30);
      expect(scheduleStamp(at.toUtc(), _now), 'Today 21:30');
    });

    test('the day turns at local midnight', () {
      expect(untilNextDay(_now), const Duration(hours: 8, minutes: 40));
      final lastSecond = DateTime(2026, 10, 24, 23, 59, 59);
      expect(untilNextDay(lastSecond), const Duration(seconds: 1));
    });
  });

  group('scheduleRelative', () {
    final cases = {
      const Duration(hours: 3): 'In 3 hours',
      const Duration(hours: 2, minutes: 30): 'In 3 hours',
      const Duration(hours: 1): 'In 1 hour',
      const Duration(minutes: 59): 'In 59 minutes',
      const Duration(hours: 23, minutes: 30): 'In 24 hours',
      // From a day on: calendar days, agreeing with "Tomorrow / Tuesday".
      const Duration(days: 1, seconds: 1): 'In 1 day',
      const Duration(hours: 30): 'In 1 day',
      const Duration(days: 2, hours: 17, minutes: 40): 'In 3 days',
      const Duration(seconds: 10): 'In 10 seconds',
      const Duration(milliseconds: 300): 'In 1 second',
      const Duration(minutes: -5): '5 minutes overdue',
      const Duration(minutes: -5, seconds: -59): '5 minutes overdue',
      const Duration(hours: -26): 'Overdue by 1 day',
      const Duration(milliseconds: -500): 'Overdue by 1 second',
      Duration.zero: 'Running soon',
    };
    for (final MapEntry(key: offset, value: text) in cases.entries) {
      test('$offset → $text', () {
        expect(scheduleRelative(_now.add(offset), _now), text);
      });
    }
  });

  group('scheduleRelativeChangesIn', () {
    test('lands exactly on the next change', () {
      final offsets = [
        const Duration(hours: 2, minutes: 30),
        const Duration(hours: 1),
        const Duration(hours: 1, seconds: 1),
        const Duration(minutes: 59, seconds: 30),
        const Duration(seconds: 30),
        const Duration(milliseconds: 400),
        const Duration(days: 3, hours: 4),
        const Duration(hours: 24, minutes: 30),
        const Duration(hours: 23, minutes: 30),
        Duration.zero,
        const Duration(milliseconds: -500),
        const Duration(minutes: -5, seconds: -30),
        const Duration(minutes: -59),
        const Duration(hours: -23, minutes: -59),
      ];
      for (final offset in offsets) {
        final at = _now.add(offset);
        final wait = scheduleRelativeChangesIn(at, _now);
        expect(wait, greaterThan(Duration.zero), reason: '$offset');
        final before = _now.add(wait - const Duration(milliseconds: 1));
        expect(scheduleRelative(at, before), scheduleRelative(at, _now), reason: '$offset: still the same just before');
        expect(
          scheduleRelative(at, _now.add(wait)),
          isNot(scheduleRelative(at, _now)),
          reason: '$offset: changed at the boundary',
        );
      }
    });

    test('hours ahead wait for the hour, not a second', () {
      final at = _now.add(const Duration(hours: 2, minutes: 30));
      expect(scheduleRelativeChangesIn(at, _now), const Duration(minutes: 30));
    });

    test('days ahead wait for midnight', () {
      final at = DateTime(2026, 10, 27, 9);
      expect(scheduleRelativeChangesIn(at, _now), const Duration(hours: 8, minutes: 40));
    });
  });

  group('scheduleNextRuns', () {
    test('a custom rule has only the Host\'s committed run and reads Custom', () {
      final task = ScheduleTask.fromJson({
        'id': 'r',
        'kind': 'rrule',
        'title': 'r',
        'prompt': 'r',
        'rrule': 'DTSTART;TZID=Asia/Shanghai:20261025T090000\nRRULE:FREQ=DAILY;COUNT=3',
        'scheduledAt': '2026-10-25T01:00:00.000Z',
        'target': {'kind': 'new'},
        'status': 'active',
      })!;
      expect(task.recurring, isTrue);
      expect(scheduleNextRuns(task, deviceZone: 'Asia/Shanghai'), [DateTime.parse('2026-10-25T01:00:00.000Z')]);
      expect(scheduleRuleLine(task), 'Custom');
    });

    test('daily: the committed target, then the next days', () {
      final runs = scheduleNextRuns(
        _task('daily', time: '21:30:00.000', zone: 'Asia/Shanghai', next: DateTime.utc(2026, 10, 24, 13, 30)),
        deviceZone: 'Asia/Shanghai',
      );
      expect(runs, [
        DateTime.utc(2026, 10, 24, 13, 30),
        DateTime.utc(2026, 10, 25, 13, 30),
        DateTime.utc(2026, 10, 26, 13, 30),
      ]);
    });

    test('weekly: only the chosen days', () {
      final runs = scheduleNextRuns(
        _task('weekly', time: '09:00', zone: 'Asia/Shanghai', weekdays: [1, 3, 5], next: DateTime.utc(2026, 10, 26, 1)),
        deviceZone: 'Asia/Shanghai',
      );
      expect(runs, [DateTime.utc(2026, 10, 26, 1), DateTime.utc(2026, 10, 28, 1), DateTime.utc(2026, 10, 30, 1)]);
    });

    test('every: steps from the committed target', () {
      final runs = scheduleNextRuns(
        _task('every', every: 7200, next: DateTime.utc(2026, 10, 24, 8)),
        deviceZone: 'Asia/Shanghai',
      );
      expect(runs, [DateTime.utc(2026, 10, 24, 8), DateTime.utc(2026, 10, 24, 10), DateTime.utc(2026, 10, 24, 12)]);
    });

    test('cron: weekdays and monthly days', () {
      final weekdays = scheduleNextRuns(
        _task('cron', expression: '0 9 * * 1-5', zone: 'Asia/Shanghai', next: DateTime.utc(2026, 10, 30, 1)),
        deviceZone: 'Asia/Shanghai',
      );
      expect(weekdays, [DateTime.utc(2026, 10, 30, 1), DateTime.utc(2026, 11, 2, 1), DateTime.utc(2026, 11, 3, 1)]);
      final monthly = scheduleNextRuns(
        _task('cron', expression: '0 9 1,15 * *', zone: 'Asia/Shanghai', next: DateTime.utc(2026, 11, 1, 1)),
        deviceZone: 'Asia/Shanghai',
      );
      expect(monthly, [DateTime.utc(2026, 11, 1, 1), DateTime.utc(2026, 11, 15, 1), DateTime.utc(2026, 12, 1, 1)]);
    });

    test('a one-shot has its one run; no target, none', () {
      final at = DateTime.utc(2026, 10, 25, 2);
      expect(scheduleNextRuns(_task('at', next: at), deviceZone: 'Asia/Shanghai'), [at]);
      expect(scheduleNextRuns(_task('daily', time: '09:00'), deviceZone: 'UTC'), isEmpty);
    });
  });

  group('scheduleRuleLine', () {
    test('names a zone only when its clock differs from the phone', () {
      final shanghai = _task('daily', time: '21:30', zone: 'Asia/Shanghai');
      expect(scheduleRuleLine(shanghai, deviceZone: 'Asia/Shanghai'), 'Every day 21:30');
      // Same offset, another name: the same clock.
      expect(scheduleRuleLine(shanghai, deviceZone: 'Asia/Hong_Kong', at: _now), 'Every day 21:30');
      final tokyo = _task('daily', time: '09:00', zone: 'Asia/Tokyo');
      expect(scheduleRuleLine(tokyo, deviceZone: 'Asia/Shanghai', at: _now), 'Every day at 09:00 (Tokyo · UTC+09:00)');
      expect(scheduleRuleLine(tokyo), 'Every day 09:00');
    });

    test('interval and one-shot rules carry no zone', () {
      expect(scheduleRuleLine(_task('every', every: 7200), deviceZone: 'UTC'), 'Every 2 hours');
      expect(scheduleRuleLine(_task('at', next: DateTime.utc(2026, 10, 25)), deviceZone: 'UTC'), 'Once only');
    });
  });

  test('headerScheduleLabel names one task, counts more', () {
    final one = _task('daily', next: DateTime(2026, 10, 24, 21, 30));
    expect(headerScheduleLabel([one], _now), 'Automation task: daily report reminder, next today at 21:30');
    final other = _task('every', title: 'Check build');
    expect(headerScheduleLabel([one, other], _now), '2 automation tasks, next at today 21:30');
    expect(headerScheduleLabel([_task('daily', title: '')], _now), 'Automation task: unnamed task');
  });
}
