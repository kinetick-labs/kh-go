// All features logic: deep-link targets (what the KH Go Web bridge receives), the
// feature catalog's invariants, and the Chinese wording of schedule rules,
// job states and presets.

import 'dart:convert';
import 'dart:io';

import 'package:dsh_app/state/commands_state.dart';
import 'package:dsh_app/ui/chat/slash_palette.dart';
import 'package:dsh_app/ui/engine_settings/runtime_settings_pages.dart';
import 'package:dsh_app/links/page_links.dart';
import 'package:dsh_app/ui/features/feature_catalog.dart';
import 'package:dsh_app/ui/features/feature_format.dart';
import 'package:dsh_app/ui/settings/index/spots.dart';
import 'package:dsh_app/ui/terminal/terminal_page.dart';
import 'package:dsh_app/ui/web/web_target.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

ScheduleTask task(
  String kind, {
  bool active = true,
  int? everySeconds,
  String? time,
  List<int> weekdays = const [],
  String? expression,
  DateTime? scheduledAt,
  DateTime? lastDeliveredAt,
}) => ScheduleTask(
  id: 'sch-$kind',
  sessionId: 's1',
  kind: kind,
  title: kind,
  prompt: 'p',
  active: active,
  record: const {},
  everySeconds: everySeconds,
  time: time,
  timeZone: 'Asia/Shanghai',
  weekdays: weekdays,
  expression: expression,
  scheduledAt: scheduledAt,
  lastDeliveredAt: lastDeliveredAt,
);

void main() {
  group('DshWebTarget', () {
    test('serializes only what is set, as the bridge reads it', () {
      expect(const DshWebTarget().toJson(), isEmpty);
      expect(const DshWebTarget().isHome, isTrue);
      expect(const DshWebTarget(panel: DshWebPanel.schedules).toJson(), {'panel': 'schedules'});
      expect(const DshWebTarget(settings: DshWebSettings.agentPresets).toJson(), {'settings': 'agent-presets'});
      expect(const DshWebTarget(pluginItem: ['Agent loop', 'Agent loop']).toJson(), {
        'pluginItem': ['Agent loop', 'Agent loop'],
      });
      expect(const DshWebTarget(sessionId: 'session-1', rightbar: DshWebRightbar.terminal).toJson(), {
        'session': 'session-1',
        'rightbar': 'terminal',
      });
      expect(const DshWebTarget(sidebar: true).toJson(), {'sidebar': true});
    });

    test('openScript is a guarded call with JSON-escaped data', () {
      const target = DshWebTarget(pluginItem: ["it's \"quoted\"</script>"]);
      final script = target.openScript;
      expect(script, startsWith('window.__dshAppOpen && window.__dshAppOpen('));
      final json = script.substring(script.indexOf('(', 'window.__dshAppOpen && '.length) + 1, script.lastIndexOf(')'));
      expect(jsonDecode(json), {
        'pluginItem': ["it's \"quoted\"</script>"],
      });
    });

    test('inSession keeps the destination and swaps the session', () {
      const files = DshWebTarget(rightbar: DshWebRightbar.files);
      expect(files.inSession('s9'), const DshWebTarget(sessionId: 's9', rightbar: DshWebRightbar.files));
      expect(files.inSession(null), files);
    });

    test('bridge results become a short Chinese line on a miss', () {
      expect(DshWebOpenResult.parse('{"ok":true,"step":null}')!.problem, isNull);
      expect(DshWebOpenResult.parse('{"ok":false,"step":"pluginItem"}')!.problem, contains('Plugin not found'));
      expect(DshWebOpenResult.parse('{"ok":false}')!.problem, isNotNull);
      expect(DshWebOpenResult.parse('not json'), isNull);
    });

    test('the bridge script knows every key the app sends', () {
      final js = File('assets/web/dsh_web_open.js').readAsStringSync();
      for (final p in DshWebPanel.values) {
        expect(js, contains("${p.key}: ["), reason: 'panel ${p.key}');
      }
      for (final s in DshWebSettings.values) {
        expect(js, contains(RegExp("'?${RegExp.escape(s.key)}'?: \\[")), reason: 'settings ${s.key}');
      }
      for (final r in DshWebRightbar.values) {
        expect(js, contains("${r.key}: ["), reason: 'rightbar ${r.key}');
      }
      expect(js, contains('window.__dshAppOpen = function'));
      expect(js, contains("'dsh.sessions.current'"));
    });
  });

  group('feature catalog', () {
    final items = [for (final s in featureSections) ...s.items];

    test('ids are unique and every item has a way in', () {
      expect(items.map((i) => i.id).toSet(), hasLength(items.length));
      for (final item in items) {
        expect(item.native != null || item.action != null || item.web != null, isTrue, reason: item.id);
        expect(item.summary, isNotEmpty, reason: item.id);
      }
    });

    test('native terminal and global settings have no redundant web fallback', () {
      final terminal = items.firstWhere((i) => i.id == 'terminal');
      expect(terminal.needsSession, isTrue);
      expect(terminal.webOnly, isFalse);
      final page = terminal.native!('s1');
      expect(page, isA<TerminalPage>());
      expect((page as TerminalPage).sessionId, 's1');
      expect(terminal.webFor(null), isNull);
      expect(terminal.webFor('s1'), isNull);
      // Settings left All features for Settings; their links still open the page.
      expect(pageForId('agent-loop', null), isA<AgentLoopSettingsPage>());
    });

    test('official surfaces named in the parity table are all present', () {
      // In All features, or (settings) in Settings by the same link id.
      final ids = {...items.map((i) => i.id), ...SettingsIndex.linkIds};
      expect(
        ids,
        containsAll([
          'schedules',
          'jobs',
          'plan-goal',
          'skills',
          'subagents',
          'agent-team',
          'permission',
          'agent-presets',
          'workspaces',
          'terminal',
          'files',
          'models',
          'agent-loop',
          'web-search',
          'shell-settings',
          'subagent-settings',
          'general',
          'plugin-inventory',
          'cordis',
          'reference',
          'cot-translation',
          'voice-input',
          'account',
          'community',
          'ds-bot',
          'share-profile',
        ]),
      );
    });

    test('only the web itself is web-only now', () {
      expect(
        [
          for (final i in items)
            if (i.webOnly) i.id,
        ],
        ['web'],
      );
    });
  });

  group('wording', () {
    test('schedule rules', () {
      expect(scheduleRule(task('daily', time: '09:00')), 'Every day at 09:00');
      expect(scheduleRule(task('daily', time: '09:00:30.000')), 'Every day at 09:00:30');
      expect(scheduleRule(task('weekly', time: '09:00', weekdays: [1, 2, 3, 4, 5])), 'Every weekday at 09:00');
      expect(scheduleRule(task('weekly', time: '18:30', weekdays: [3, 1])), 'Every Monday and Wednesday at 18:30');
      expect(scheduleRule(task('weekly', time: '10:00', weekdays: [6, 7])), 'Every weekend at 10:00');
      expect(scheduleRule(task('every', everySeconds: 7200)), 'Every 2 hours');
      expect(scheduleRule(task('every', everySeconds: 60)), 'Every minute');
      expect(scheduleRule(task('every', everySeconds: 90)), 'Every 90 seconds');
      // Cron reads like the builder rule it states, else the official sentence.
      expect(scheduleRule(task('cron', expression: '0 9 * * 1')), 'Every Monday at 09:00');
      expect(scheduleRule(task('cron', expression: '*/15 9-17 * * 1-5')), 'Every 15 minutes from 09:00 to 17:00, Monday to Friday');
      expect(scheduleRule(task('at')), 'Once');
    });

    test('relative times and summaries', () {
      final now = DateTime(2026, 10, 24, 15);
      expect(formatWhen(DateTime(2026, 10, 24, 9, 5), now: now), 'Today at 09:05');
      expect(formatWhen(DateTime(2026, 10, 25, 9), now: now), 'Tomorrow at 09:00');
      expect(formatWhen(DateTime(2026, 10, 23, 21, 15), now: now), 'Yesterday at 21:15');
      expect(formatWhen(DateTime(2026, 11, 2, 8), now: now), 'November 2 at 08:00');
      expect(formatWhen(DateTime(2025, 1, 3, 8), now: now), 'January 3, 2025 at 08:00');
      expect(
        scheduleSummary(
          task('daily', time: '09:00', scheduledAt: DateTime(2026, 10, 25, 9)),
          now: now,
        ),
        'Every day at 09:00 · Next: tomorrow at 09:00',
      );
      expect(
        scheduleSummary(task('at', active: false, lastDeliveredAt: DateTime(2026, 10, 24, 8)), now: now),
        'Finished · Ran today at 08:00',
      );
    });

    test('relative times follow calendar dates across daylight saving changes', () {
      if (!tz.timeZoneDatabase.isInitialized) tzdata.initializeTimeZones();
      final previous = tz.local;
      addTearDown(() => tz.setLocalLocation(previous));
      final zone = tz.getLocation('America/New_York');
      tz.setLocalLocation(zone);
      DateTime at(int year, int month, int day, [int hour = 9, int minute = 5]) =>
          tz.TZDateTime(zone, year, month, day, hour, minute);

      expect(at(2026, 3, 9, 0, 0).difference(at(2026, 3, 8, 0, 0)).inHours, 23);
      expect(at(2026, 11, 2, 0, 0).difference(at(2026, 11, 1, 0, 0)).inHours, 25);
      for (final (now, value, expected) in [
        (at(2026, 3, 9), at(2026, 3, 8), 'Yesterday at 09:05'),
        (at(2026, 3, 9), at(2026, 3, 7), 'March 7 at 09:05'),
        (at(2026, 3, 8), at(2026, 3, 9), 'Tomorrow at 09:05'),
        (at(2026, 3, 7), at(2026, 3, 9), 'March 9 at 09:05'),
        (at(2026, 11, 2), at(2026, 11, 1), 'Yesterday at 09:05'),
        (at(2026, 11, 1), at(2026, 11, 2), 'Tomorrow at 09:05'),
        (at(2026, 1, 1), at(2025, 12, 31), 'Yesterday at 09:05'),
        (at(2028, 3, 1), at(2028, 2, 29), 'Yesterday at 09:05'),
      ]) {
        expect(value.toLocal(), same(value));
        expect(formatWhen(value, now: now), expected, reason: '$now / $value');
      }
    });

    test('job states', () {
      final now = DateTime(2026, 10, 24, 15);
      final running = JobInfo(
        id: 'j1',
        kind: 'bash',
        label: 'npm run dev',
        status: 'running',
        startedAt: now.subtract(const Duration(minutes: 3, seconds: 5)),
        progress: 'ready on :5173',
      );
      expect(jobSummary(running, now: now), 'Running · Running for 3 min 05 sec · ready on :5173');
      final done = JobInfo(
        id: 'j2',
        kind: 'bash',
        label: 'make',
        status: 'failed',
        startedAt: now.subtract(const Duration(seconds: 40)),
        finishedAt: now.subtract(const Duration(seconds: 28)),
      );
      expect(jobSummary(done, now: now), 'Failed · Took 12 seconds');
    });

    test('preset names follow the official copy', () {
      expect(permissionName('workspace-write'), 'Changes in workspace');
      expect(permissionName('my-preset', 'My presets'), 'My presets');
      expect(agentPresetName(const AgentPresetInfo(id: 'cordis')), 'Creator mode');
      expect(agentPresetName(const AgentPresetInfo(id: 'mine', name: 'Mine')), 'Mine');
      expect(agentPresetName(const AgentPresetInfo(id: 'mine')), 'mine');
    });
  });

  group('slash palette', () {
    const skill = SlashCommand(
      name: 'code-review',
      label: 'code-review',
      description: 'Review changes',
      hint: '',
      kind: SlashCommandKind.skill,
    );
    const clash = SlashCommand(
      name: 'compact',
      label: 'compact',
      description: 'a skill named like a command',
      hint: '',
      kind: SlashCommandKind.skill,
    );
    final host = parseCommandList([
      {'name': 'compact', 'definitionId': '@deepseek-ai/dsh-command-compact'},
      {'name': 'deploy', 'description': 'Ship it'},
    ]);

    test('skills come last and never shadow app or host commands', () {
      final all = mergeSlashCommands(host, skills: const [skill, clash]);
      expect(all.map((c) => c.name), ['new', 'model', 'compact', 'export', 'features', 'deploy', 'code-review']);
      expect(all.firstWhere((c) => c.name == 'compact').kind, SlashCommandKind.host);
      expect(all.firstWhere((c) => c.name == 'features').label, 'All features');
    });

    test('a skill takes free text and gets its own icon', () {
      final all = mergeSlashCommands(host, skills: const [skill]);
      expect(resolveSlashCommand(all, 'code-review')?.kind, SlashCommandKind.skill);
      expect(PaletteContent.of(all, '/code-review check the auth module'), isNull, reason: 'the argument is already there');
      expect(slashIcon(skill), isNot(slashIconFor('code-review')));
      expect(resolveSlashCommand(all, 'All features')?.name, 'features');
    });
  });
}
