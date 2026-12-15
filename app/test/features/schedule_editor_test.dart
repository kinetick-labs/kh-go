// New / Edit automated task: the run-time builder, the requests behind saving
// (`schedule/update` with `change`; creation through the conversation's
// `schedule_create`), Run now, symmetry of the weekday keys, and goldens
// (light + dark). Regenerate the goldens with
// `flutter test --update-goldens test/features/schedule_editor_test.dart`.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/chat/widgets/question_card.dart';
import 'package:dsh_app/ui/chat/widgets/schedule_question_body.dart';
import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/state/models_state.dart';
import 'package:dsh_app/state/schedule_editor_state.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/ui/common/search_capsule.dart';
import 'package:dsh_app/ui/features/schedule_editor/schedule_draft.dart';
import 'package:dsh_app/ui/features/schedule_editor/schedule_editor_page.dart';
import 'package:dsh_app/ui/features/schedule_editor/schedule_pickers.dart';
import 'package:dsh_app/ui/features/schedules_page.dart';
import 'package:dsh_app/ui/settings/settings_widgets.dart' show SegmentedPill;
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../chat/support/harness.dart';
import '../plugins/support/fake_plugin_host.dart';
import '../notify/schedule_authorization_checks.dart';

/// Saturday 2026-10-24 15:20 in Shanghai.
final _now = DateTime.utc(2026, 10, 24, 7, 20);

SessionSummary _session(String id, String title) => SessionSummary(
  sessionId: id,
  updatedAt: _now,
  running: false,
  blank: false,
  agentAvailable: false,
  cwd: '/root/workspace',
  projections: SessionProjections(1, {'title': title}),
);

class _Sessions extends SessionsController {
  int creates = 0;

  @override
  Future<List<SessionSummary>> build() async => [_session('s1', 'Fix duplicate submission on login button'), _session('s2', 'Daily build check')];

  @override
  Future<String> create({
    bool autoApprove = true,
    String? agentPreset,
    void Function(String?, String)? onPresetFallback,
  }) async {
    creates++;
    return 'new-1';
  }

  @override
  Future<void> refresh() async {}
}

class _ActiveHost extends ActiveHostController {
  @override
  HostRef build() => HostRef.local;

  void switchHost() => state = const HostRef.ssh('next-host');
}

class _Settings extends SettingsController {
  @override
  AppSettings build() => const AppSettings(loaded: true);
}

Map<String, Object?> _entry(String id, String kind, Map<String, Object?> fields, {String session = 's1'}) => {
  'id': id,
  'kind': kind,
  'title': 'Daily report reminder',
  'prompt': 'Summarize yesterday’s commits and send me a summary.',
  'scheduledAt': '2026-10-25T01:00:00.000Z',
  ...fields,
  'sessionId': session,
  'status': 'active',
};

final _daily = _entry('sch-1', 'daily', {'time': '09:00:00.000', 'timeZone': 'Asia/Shanghai'});

final _rrule = {
  ..._entry('sch-2', 'rrule', {'rrule': 'DTSTART;TZID=Asia/Shanghai:20261025T090000\nRRULE:FREQ=DAILY;COUNT=3'}),
  'target': {'kind': 'new'},
  'involvedSessionIds': ['s1'],
  'updatedAt': '2026-10-24T00:00:00.000Z',
};

ScheduleTask _task(Map<String, Object?> entry) => ScheduleTask.fromJson(entry)!;

void main() {
  setUpAll(loadTestFonts);

  late FakePluginCarrier carrier;
  late DshClient client;
  late _Sessions sessions;

  setUp(() {
    carrier = FakePluginCarrier();
    client = DshClient.withCarrier(carrier);
    sessions = _Sessions();
  });
  tearDown(() => client.close());

  List<Override> overrides({String deviceZone = 'Asia/Shanghai'}) => [
    activeConnectionProvider.overrideWithValue(AsyncData(fakeHost(client))),
    activeHostProvider.overrideWith(_ActiveHost.new),
    sessionsProvider.overrideWith(() => sessions),
    settingsProvider.overrideWith(_Settings.new),
    localRuntimeProvider.overrideWith(StaticRuntime.new),
    deviceTimeZoneProvider.overrideWith((ref) async => deviceZone),
    hostWorkspacesProvider.overrideWith(
      (ref) async => const [
        Workspace(workspaceId: 'w1', path: '/root/workspace', title: 'workspace', sessionIds: []),
        Workspace(workspaceId: 'w2', path: '/root/blog', title: 'blog', sessionIds: []),
      ],
    ),
    modelCatalogProvider.overrideWith((ref) async => testCatalog),
  ];

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    Brightness brightness = Brightness.light,
    String deviceZone = 'Asia/Shanghai',
  }) async {
    usePhoneView(tester);
    await tester.pumpWidget(
      testApp(
        page,
        brightness: brightness,
        overrides: overrides(deviceZone: deviceZone),
      ),
    );
    await pumpFrames(tester, 6);
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.4);
    await pumpFrames(tester);
  }

  test('schedule authorization uses real mux replay and scoped human responses', runScheduleAuthorizationChecks);

  group('authorization', () {
    testWidgets('complete Host task is readable and can be explicitly authorized from the editor', (tester) async {
      final result = Completer<Object?>();
      final payload =
          jsonDecode(File('test/chat/fixtures/schedule_authorization_request.json').readAsStringSync())
              as Map<String, Object?>;
      // The Host sends these wire option labels; the UI shows them verbatim.
      ((payload['questions']! as List).cast<Map<String, Object?>>().single)['options'] = [
        {'label': '授权 / Authorize'},
        {'label': '拒绝 / Reject'},
      ];
      carrier.handlers[r'$events/result'] = (_) => null;
      carrier.handlers['schedule/update'] = (_) {
        carrier.link!.push({
          'type': 'waterfall',
          'event': 'user-questions/request',
          'eventId': 'complete-question',
          'agentId': 's1',
          'request': payload,
        });
        return result.future;
      };
      await pump(tester, ScheduleEditorPage(task: _task(_daily), now: _now));
      await tester.enterText(find.widgetWithText(TextField, 'Daily report reminder'), 'New name');
      await tester.tap(find.text('Save'));
      await pumpFrames(tester);
      expect(find.text('Synthetic daily check'), findsOneWidget);
      expect(find.textContaining('1. Check the synthetic project, preserving the full result and line breaks.\n2.'), findsOneWidget);
      final submit = find.widgetWithText(FilledButton, 'Submit');
      await tester.ensureVisible(submit);
      await pumpFrames(tester);
      expect(submit.hitTestable(), findsOneWidget);
      expect(find.text('授权 / Authorize').hitTestable(), findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      final scroll = find.descendant(of: find.byType(ScheduleQuestionBody), matching: find.byType(Scrollable));
      await tester.scrollUntilVisible(find.text('null'), 220, scrollable: scroll, maxScrolls: 40);
      expect(find.text('null').hitTestable(), findsOneWidget);
      expect(carrier.argsOf(r'$events/result'), isEmpty);
      await tester.tap(find.text('授权 / Authorize'));
      await tester.pump();
      expect(carrier.argsOf(r'$events/result'), isEmpty);
      await tester.tap(submit);
      await pumpFrames(tester);
      expect(carrier.argsOf(r'$events/result').single, {
        'clientId': 'client-1',
        'eventId': 'complete-question',
        'outcome': {
          'kind': 'result',
          'value': {
            'answers': [
              {
                'id': 'dsh-go-schedule-authorization-synthetic',
                'selected': ['授权 / Authorize'],
              },
            ],
          },
        },
      });
      expect(find.byType(QuestionCard), findsNothing);
      result.complete({'id': 'sch-1', 'updated': false, 'code': 'schedule_conflict'});
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    Future<Completer<Object?>> pendingEdit(WidgetTester tester) async {
      final result = Completer<Object?>();
      carrier.handlers[r'$events/result'] = (_) => null;
      carrier.handlers['schedule/update'] = (_) {
        carrier.link!.push(scheduleQuestionFrame('edit-question'));
        return result.future;
      };
      await pump(tester, ScheduleEditorPage(task: _task(_daily), now: _now));
      await tester.enterText(find.widgetWithText(TextField, 'Daily report reminder'), 'New name');
      await tester.tap(find.text('Save'));
      await pumpFrames(tester);
      return result;
    }

    testWidgets('fast edit request is visible in full and waits for explicit selection and submit', (tester) async {
      final result = await pendingEdit(tester);
      expect(find.byType(QuestionCard), findsOneWidget);
      final card = tester.widget<QuestionCard>(find.byType(QuestionCard));
      expect(find.text(card.request.questions.single.question), findsOneWidget);
      expect(card.request.questions.single.question, contains('complete instruction'));
      expect(find.text('授权 / Authorize'), findsOneWidget);
      expect(find.text('拒绝 / Reject'), findsOneWidget);
      expect(carrier.argsOf(r'$events/result'), isEmpty);
      final submit = find.widgetWithText(FilledButton, 'Submit');
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.tap(find.text('授权 / Authorize'));
      await tester.pump();
      expect(carrier.argsOf(r'$events/result'), isEmpty, reason: 'selection alone is not consent');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await pumpFrames(tester);
      final response = carrier.argsOf(r'$events/result').single;
      expect(response['eventId'], 'edit-question');
      expect(response['outcome'], {
        'kind': 'result',
        'value': {
          'answers': [
            {
              'id': 'dsh-go-schedule-authorization-edit-question',
              'selected': ['授权 / Authorize'],
            },
          ],
        },
      });
      expect(find.byType(QuestionCard), findsNothing);
      result.complete({'id': 'sch-1', 'updated': false, 'code': 'schedule_conflict'});
      await tester.pumpAndSettle();
    });

    testWidgets('withdrawal removes the card and its held callback cannot answer', (tester) async {
      final result = await pendingEdit(tester);
      final card = tester.widget<QuestionCard>(find.byType(QuestionCard));
      carrier.link!.push({'type': 'cancel', 'eventId': 'edit-question'});
      await card.onAnswer(card.request, [
        QuestionAnswer(card.request.questions.single.id, selected: ['授权 / Authorize']),
      ]);
      await pumpFrames(tester);
      expect(find.byType(QuestionCard), findsNothing);
      expect(carrier.argsOf(r'$events/result'), isEmpty);
      result.complete({'id': 'sch-1', 'updated': false, 'code': 'schedule_conflict'});
      await tester.pumpAndSettle();
    });

    testWidgets('leaving the editor rejects only the old pending request', (tester) async {
      final result = await pendingEdit(tester);
      final card = tester.widget<QuestionCard>(find.byType(QuestionCard));
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpFrames(tester);
      await card.onAnswer(card.request, [
        QuestionAnswer(card.request.questions.single.id, selected: ['授权 / Authorize']),
      ]);
      expect(carrier.argsOf(r'$events/result').single['outcome'], {
        'kind': 'rejected',
        'error': {'name': 'UserQuestionError', 'message': 'declined'},
      });
      result.complete({'id': 'sch-1', 'updated': false, 'code': 'authorization_required'});
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Host selection retires the old card before the replacement connection resolves', (tester) async {
      final result = await pendingEdit(tester);
      final card = tester.widget<QuestionCard>(find.byType(QuestionCard));
      final container = ProviderScope.containerOf(tester.element(find.byType(ScheduleEditorPage)));
      (container.read(activeHostProvider.notifier) as _ActiveHost).switchHost();
      await pumpFrames(tester);
      expect(find.byType(QuestionCard), findsNothing);
      expect((carrier.argsOf(r'$events/result').single['outcome']! as Map)['kind'], 'rejected');
      await card.onAnswer(card.request, [
        QuestionAnswer(card.request.questions.single.id, selected: ['授权 / Authorize']),
      ]);
      expect(carrier.argsOf(r'$events/result'), hasLength(1));
      result.complete({'id': 'sch-1', 'updated': true, 'record': _daily});
      await tester.pumpAndSettle();
      expect(
        find.byType(ScheduleEditorPage),
        findsOneWidget,
        reason: 'old RPC completion cannot pop the new Host page',
      );
    });

    testWidgets('creation observes its new session before the prompt can emit a question', (tester) async {
      carrier.handlers['schedule/catalog'] = (_) => <Object?>[];
      carrier.handlers[r'$events/result'] = (_) => null;
      carrier.handlers['session/prompt'] = (_) {
        carrier.link!.push(scheduleQuestionFrame('create-question', session: 'new-1'));
        return {'accepted': true};
      };
      await pump(tester, ScheduleEditorPage(now: _now));
      await tester.enterText(find.widgetWithText(TextField, 'For example: Daily standup reminder'), 'Daily report');
      await tester.enterText(find.byType(TextField).at(1), 'Write daily report');
      await tester.tap(find.text('Create'));
      await pumpFrames(tester);
      expect(find.byType(QuestionCard), findsOneWidget);
      expect(tester.widget<QuestionCard>(find.byType(QuestionCard)).request.sessionId, 'new-1');
      expect(carrier.argsOf(r'$events/result'), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpFrames(tester);
      expect((carrier.argsOf(r'$events/result').single['outcome']! as Map)['kind'], 'rejected');
      // Let the existing creation wait release its timers after leaving.
      await tester.pump(const Duration(minutes: 2, seconds: 1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('edit', () {
    testWidgets('a custom rule is shown as such and a new name leaves it alone', (tester) async {
      carrier.handlers['schedule/edit'] = (args) {
        final request = args['request']! as Map<String, Object?>;
        return {..._rrule, ...(request['patch']! as Map<String, Object?>)};
      };
      usePhoneView(tester);
      await tester.pumpWidget(
        testApp(
          ScheduleEditorPage(task: _task(_rrule), now: _now),
          overrides: overrides(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Custom'), findsOneWidget);
      expect(find.text('Once'), findsNothing, reason: 'not the one-shot the builder would read it as');

      await tester.enterText(find.widgetWithText(TextField, 'Daily report reminder'), 'Weekly report reminder');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      final request = carrier.argsOf('schedule/edit').single['request']! as Map<String, Object?>;
      expect(request['expectedUpdatedAt'], _rrule['updatedAt']);
      expect(request['patch'], {'title': 'Weekly report reminder'}, reason: 'the rule is not sent back');
    });

    testWidgets('switching to Weekdays sends a weekly change with the new name', (tester) async {
      carrier.handlers['schedule/update'] = (args) {
        final request = args['request']! as Map<String, Object?>;
        return {
          'id': 'sch-1',
          'updated': true,
          'record': {
            ...(request['expected']! as Map<String, Object?>),
            'kind': 'weekly',
            'title': request['title'],
            'weekdays': [1, 2, 3, 4, 5],
          },
        };
      };
      ScheduleTask? saved;
      usePhoneView(tester);
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async => saved = await Navigator.of(context).push<ScheduleTask>(
                  MaterialPageRoute(
                    builder: (_) => ScheduleEditorPage(task: _task(_daily), now: _now),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
          overrides: overrides(),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Edit automation'), findsWidgets);
      expect(find.text('Daily at 09:00'), findsOneWidget, reason: 'preview');
      expect(find.text('Tomorrow 09:00'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Daily report reminder'), 'Stand-up reminder');
      await tester.tap(find.text('Repeat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekdays').last);
      await tester.pumpAndSettle();
      expect(find.text('Weekdays at 09:00'), findsOneWidget);
      expect(find.text('Mon, Oct 26 09:00'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(carrier.argsOf('schedule/update').single, {
        'request': {
          'sessionId': 's1',
          'id': 'sch-1',
          'expected': {
            'id': 'sch-1',
            'kind': 'daily',
            'title': 'Daily report reminder',
            'prompt': 'Summarize yesterday’s commits and send me a summary.',
            'scheduledAt': '2026-10-25T01:00:00.000Z',
            'time': '09:00:00.000',
            'timeZone': 'Asia/Shanghai',
          },
          'title': 'Stand-up reminder',
          'change': {
            'kind': 'weekly',
            'weekly': {
              'time': '09:00:00',
              'time_zone': 'Asia/Shanghai',
              'weekdays': [1, 2, 3, 4, 5],
            },
          },
        },
      });
      expect(saved?.kind, 'weekly');
      expect(saved?.title, 'Stand-up reminder');
    });

    testWidgets('only the name changed: no run-time change is sent', (tester) async {
      carrier.handlers['schedule/update'] = (args) => {
        'id': 'sch-1',
        'updated': true,
        'record': {...(_daily..remove('status')), 'title': 'New name'},
      };
      await pump(tester, ScheduleEditorPage(task: _task(_daily), now: _now));
      await tester.enterText(find.widgetWithText(TextField, 'Daily report reminder'), 'New name');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final request = carrier.argsOf('schedule/update').single['request']! as Map;
      expect(request.containsKey('change'), isFalse);
      expect(request['title'], 'New name');
      expect(request.containsKey('prompt'), isFalse);
    });

    for (final editPrompt in [false, true]) {
      testWidgets('editing only ${editPrompt ? 'prompt' : 'name'} keeps a stored later overlap', (tester) async {
        final at = DateTime.utc(2026, 10, 25, 1, 30);
        final now = DateTime.utc(2026, 10, 25, 0, 45);
        final entry = _entry('sch-overlap', 'at', {'scheduledAt': at.toIso8601String()});
        carrier.handlers['schedule/update'] = (_) => {
          'id': 'sch-overlap',
          'updated': false,
          'code': 'schedule_conflict',
        };
        await pump(
          tester,
          ScheduleEditorPage(task: _task(entry), now: now),
          deviceZone: 'Europe/Berlin',
        );
        final preview = tester.widget<SchedulePreview>(find.byType(SchedulePreview));
        expect(preview.draft.nextRuns(now, anchor: preview.anchor), [at]);
        expect(find.text('Choose a future time'), findsNothing);
        await tester.enterText(find.byType(TextField).at(editPrompt ? 1 : 0), 'Updated content');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        final request = carrier.argsOf('schedule/update').single['request']! as Map;
        expect(request['expected'], containsPair('scheduledAt', at.toIso8601String()));
        expect(request[editPrompt ? 'prompt' : 'title'], 'Updated content');
        expect(request.containsKey('change'), isFalse);
      });
    }

    testWidgets('a refused update shows a short reason and stays', (tester) async {
      carrier.handlers['schedule/update'] = (_) => {'id': 'sch-1', 'updated': false, 'code': 'schedule_conflict'};
      await pump(tester, ScheduleEditorPage(task: _task(_daily), now: _now));
      await tester.enterText(find.widgetWithText(TextField, 'Daily report reminder'), 'New name');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('This automation just changed. Go back and try again.'), findsOneWidget);
      expect(find.byType(ScheduleEditorPage), findsOneWidget);
    });

    testWidgets('Advanced: cron is checked as it is typed and described', (tester) async {
      await pump(tester, ScheduleEditorPage(task: _task(_daily), now: _now));
      await tester.tap(find.text('Repeat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Advanced'));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextField, '0 9 * * *');
      expect(field, findsOneWidget, reason: 'the daily rule as an expression');
      await tester.enterText(field, '0 9 * *');
      await pumpFrames(tester);
      expect(find.text('Expected 5 fields, got 4'), findsWidgets);
      await tester.enterText(find.byType(TextField).last, '30 8 * * 1-5');
      await pumpFrames(tester);
      expect(find.text('Mon–Fri 08:30'), findsOneWidget);
      expect(find.text('Mon, Oct 26 08:30'), findsOneWidget);
    });

    testWidgets('Interval and Monthly save as every_seconds and cron', (tester) async {
      final sent = <Object?>[];
      carrier.handlers['schedule/update'] = (args) {
        sent.add((args['request']! as Map)['change']);
        return {'id': 'sch-1', 'updated': false, 'code': 'schedule_conflict'};
      };
      await pump(tester, ScheduleEditorPage(task: _task(_daily), now: _now));
      Future<void> repeat(String label) async {
        await reveal(tester, find.text('Repeat'));
        await tester.tap(find.text('Repeat'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await repeat('Interval');
      expect(find.byType(IntervalRow), findsOneWidget);
      expect(find.text('Time zone'), findsNothing, reason: 'a fixed rate has no zone');
      await tester.enterText(find.descendant(of: find.byType(IntervalRow), matching: find.byType(TextField)), '30');
      await tester.tap(find.text('Minutes'));
      await pumpFrames(tester);
      expect(find.text('Every 30 minutes'), findsOneWidget);
      expect(find.text('Today 15:50'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      await repeat('Monthly');
      await tester.tap(find.text('Date'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Day 15'));
      await pumpFrames(tester);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Monthly on 15, 24 at 09:00'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(sent, [
        {'kind': 'every', 'every_seconds': 1800},
        {
          'kind': 'cron',
          'cron': {'expression': '0 9 15,24 * *', 'time_zone': 'Asia/Shanghai'},
        },
      ]);
    });

    testWidgets('fields left empty are flagged in place', (tester) async {
      await pump(tester, ScheduleEditorPage(task: _task(_daily), now: _now));
      await tester.enterText(find.widgetWithText(TextField, 'Daily report reminder'), '');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a name'), findsOneWidget);
      expect(carrier.argsOf('schedule/update'), isEmpty);
    });
  });

  group('create', () {
    testWidgets('asks a new conversation to schedule_create, waits for the task, opens it', (tester) async {
      var created = false;
      carrier.handlers['schedule/catalog'] = (_) => [
        if (created)
          _entry('sch-new', 'weekly', {
            'time': '09:00:00.000',
            'timeZone': 'Asia/Shanghai',
            'weekdays': [1, 2, 3, 4, 5],
          }, session: 'new-1')..['title'] = 'Stand-up reminder',
      ];
      carrier.handlers['schedule/history'] = (_) => {
        'id': 'sch-new',
        'records': <Object?>[],
        'earlierRecordsUnavailable': false,
        'earlierRecordsPruned': false,
        'retention': {'days': 30, 'records': 200},
      };
      carrier.handlers['session/selectModel'] = (args) => {
        'provider': 'deepseek-official',
        'model': 'deepseek-flash',
        'reasoningEffort': 'high',
      };
      carrier.handlers['session/prompt'] = (args) {
        created = true;
        return {'accepted': true};
      };
      await pump(tester, SchedulesPage(now: _now));
      await tester.tap(find.byTooltip('New'));
      await tester.pumpAndSettle();
      expect(find.text('New automation'), findsWidgets);

      await tester.enterText(find.widgetWithText(TextField, 'For example: Daily standup reminder'), 'Stand-up reminder');
      await tester.enterText(find.byType(TextField).at(1), 'Summarize yesterday’s commits and send me a summary');
      await tester.tap(find.text('Repeat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekdays').last);
      await tester.pumpAndSettle();

      await reveal(tester, find.text('Model'));
      expect(find.text('New chat'), findsOneWidget);
      expect(find.text('Default'), findsOneWidget, reason: 'workspace');
      await tester.tap(find.text('Model'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('V41 Flash'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SheetDragHandle));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create'));
      await tester.pump();
      expect(find.text('Creating in chat'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(sessions.creates, 1);
      expect(carrier.argsOf('session/selectModel').single['request'], containsPair('model', 'deepseek-flash'));
      final prompt = carrier.argsOf('session/prompt').single['request']! as Map;
      expect(prompt['sessionId'], 'new-1');
      expect(prompt['clientTimeZone'], 'Asia/Shanghai');
      final text = ((prompt['content']! as List).single as Map)['text']! as String;
      expect(text, startsWith('Create automation “Stand-up reminder”: Weekdays at 09:00.\nCall schedule_create exactly once'));
      final json = text.substring(text.indexOf('{'), text.lastIndexOf('}') + 1);
      expect(jsonDecode(json), {
        'title': 'Stand-up reminder',
        'prompt': 'Summarize yesterday’s commits and send me a summary',
        'weekly': {
          'time': '09:00:00',
          'time_zone': 'Asia/Shanghai',
          'weekdays': [1, 2, 3, 4, 5],
        },
      });
      expect(find.byType(ScheduleDetailPage), findsOneWidget);
      expect(find.text('Created'), findsOneWidget);
    });

    testWidgets('another workspace: the conversation is created in it; a retry reuses it', (tester) async {
      carrier.handlers['schedule/catalog'] = (_) => <Object?>[];
      carrier.handlers['session/create'] = (_) => {'sessionId': 'ws-1', 'agentPreset': 'standard'};
      carrier.handlers['session/prompt'] = (_) => throw const DshRemoteException('gateway/bad-request', 'nope');
      await pump(tester, ScheduleEditorPage(now: _now));
      await tester.enterText(find.widgetWithText(TextField, 'For example: Daily standup reminder'), 'Daily report');
      await tester.enterText(find.byType(TextField).at(1), 'Write daily report');
      await reveal(tester, find.text('Workspace'));
      await tester.tap(find.text('Workspace'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('blog'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(carrier.argsOf('session/create').single, {
        'request': {'workspaceId': 'w2'},
      });
      expect(sessions.creates, 0);
      expect(find.text('Couldn’t create: The engine didn’t accept this request'), findsOneWidget);
      expect(find.text('Just-created chat'), findsOneWidget);

      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(carrier.argsOf('session/create'), hasLength(1), reason: 'the retry reuses the conversation');
      expect(carrier.argsOf('session/prompt'), hasLength(2));
    });

    testWidgets('an existing conversation gets the request; a turn without a task fails softly', (tester) async {
      carrier.handlers['schedule/catalog'] = (_) => <Object?>[];
      carrier.handlers['session/prompt'] = (_) => {'accepted': true};
      await pump(tester, ScheduleEditorPage(now: _now));
      await tester.enterText(find.widgetWithText(TextField, 'For example: Daily standup reminder'), 'Daily report');
      await tester.enterText(find.byType(TextField).at(1), 'Write daily report');
      await reveal(tester, find.text('Chat'));
      await tester.tap(find.text('Chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Daily build check'));
      await tester.pumpAndSettle();
      expect(find.text('Model'), findsNothing, reason: 'the conversation keeps its own model');

      await tester.tap(find.text('Create'));
      await tester.pump();
      await tester.pump(const Duration(minutes: 2, seconds: 5));
      await tester.pumpAndSettle();
      expect(sessions.creates, 0);
      expect((carrier.argsOf('session/prompt').single['request']! as Map)['sessionId'], 's2');
      expect(find.text('Couldn’t create: Still waiting for a result'), findsOneWidget);
      expect(find.text('View chat'), findsOneWidget);
    });
  });

  group('detail', () {
    testWidgets('Run now sends the instruction into its conversation', (tester) async {
      carrier.handlers['schedule/catalog'] = (_) => [_daily];
      carrier.handlers['schedule/history'] = (_) => {
        'id': 'sch-1',
        'records': <Object?>[],
        'earlierRecordsUnavailable': false,
        'earlierRecordsPruned': false,
        'retention': {'days': 30, 'records': 200},
      };
      carrier.handlers['session/prompt'] = (_) => {'accepted': true};
      await pump(tester, ScheduleDetailPage(task: _task(_daily), now: _now));
      await reveal(tester, find.text('Run now'));
      await tester.tap(find.text('Run now'));
      await tester.pumpAndSettle();
      final request = carrier.argsOf('session/prompt').single['request']! as Map;
      expect(request['sessionId'], 's1');
      expect(request['mode'], 'queue');
      expect(((request['content']! as List).single as Map)['text'], 'Summarize yesterday’s commits and send me a summary.');
      expect(find.text('Sent to chat'), findsOneWidget);
      expect(find.text('Edit automation'), findsOneWidget);
    });
  });

  group('list search', () {
    testWidgets('filters by name, instruction and rule; clears', (tester) async {
      carrier.handlers['schedule/catalog'] = (_) => [
        _daily,
        _entry('sch-2', 'weekly', {
          'title': 'Weekly report draft',
          'prompt': 'Summarize this week’s merged PRs',
          'time': '18:30:00.000',
          'timeZone': 'Asia/Shanghai',
          'weekdays': [1, 2, 3, 4, 5],
        }),
        _entry('sch-3', 'every', {'title': 'Check nightly build', 'prompt': 'Check whether the build passed', 'everySeconds': 7200}),
      ];
      await pump(tester, SchedulesPage(now: _now));
      expect(find.text('Daily report reminder'), findsOneWidget);

      Future<void> search(String q) async {
        await tester.enterText(find.byType(SearchCapsule), q);
        await tester.pumpAndSettle();
      }

      await search('Build');
      expect(find.text('Check nightly build'), findsOneWidget);
      expect(find.text('Daily report reminder'), findsNothing);
      await search('Merged PRs');
      expect(find.text('Weekly report draft'), findsOneWidget);
      expect(find.text('Check nightly build'), findsNothing);
      await search('Weekdays');
      expect(find.text('Weekly report draft'), findsOneWidget, reason: 'matches the rule Every weekday at 18:30');
      expect(find.text('Daily report reminder'), findsNothing);
      await search('Not found');
      expect(find.text('No matching automations'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('Daily report reminder'), findsOneWidget);
      expect(find.text('Check nightly build'), findsOneWidget);
    });

    testWidgets('geometry: the search capsule lines up with the filter pill, 16 from the screen edges', (tester) async {
      carrier.handlers['schedule/catalog'] = (_) => [_daily];
      await pump(tester, SchedulesPage(now: _now));
      final field = tester.getRect(find.byType(SearchCapsule));
      final pill = tester.getRect(find.byType(SegmentedPill<ScheduleFilter>));
      expect(field.left, moreOrLessEquals(16, epsilon: 0.01));
      expect(390 - field.right, moreOrLessEquals(16, epsilon: 0.01));
      expect(field.left, moreOrLessEquals(pill.left, epsilon: 0.01));
      expect(field.right, moreOrLessEquals(pill.right, epsilon: 0.01));
      expect(field.height, 44);
      final glass = tester.getRect(
        find.descendant(of: find.byType(SearchCapsule), matching: find.byIcon(AppIcons.search)),
      );
      expect(glass.center.dx - field.left, moreOrLessEquals(22, epsilon: 0.01), reason: 'centred in its 44 slot');
      expect(glass.center.dy, moreOrLessEquals(field.center.dy, epsilon: 0.01));
    });
  });

  group('geometry', () {
    testWidgets('weekday keys: equal gaps, equal insets from the card edges', (tester) async {
      await pump(
        tester,
        ScheduleEditorPage(
          task: _task(
            _entry('sch-2', 'weekly', {
              'time': '18:30:00.000',
              'timeZone': 'Asia/Shanghai',
              'weekdays': [1, 3, 5],
            }),
          ),
          now: _now,
        ),
      );
      final picker = find.byType(WeekdayPicker);
      await reveal(tester, picker);
      final card = tester.getRect(find.ancestor(of: picker, matching: find.byType(Material)).first);
      final keys = [
        for (final e in find.descendant(of: picker, matching: find.byType(DayKey)).evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ];
      expect(keys, hasLength(7));
      expect(keys.first.left - card.left, moreOrLessEquals(card.right - keys.last.right, epsilon: 0.01));
      expect(keys.first.left - card.left, moreOrLessEquals(16, epsilon: 0.01));
      final gaps = [for (var i = 1; i < 7; i++) keys[i].left - keys[i - 1].right];
      for (final g in gaps) {
        expect(g, moreOrLessEquals(gaps.first, epsilon: 0.01));
      }
      for (final k in keys) {
        expect(k.width, moreOrLessEquals(k.height, epsilon: 0.01));
        expect(k.center.dy, moreOrLessEquals(keys.first.center.dy, epsilon: 0.01));
      }
    });
  });

  testWidgets('geometry: Interval field and unit pill share height and centre, 16 from the card edges', (tester) async {
    await pump(tester, ScheduleEditorPage(task: _task(_entry('sch-3', 'every', {'everySeconds': 7200})), now: _now));
    final row = find.byType(IntervalRow);
    await reveal(tester, row);
    final card = tester.getRect(find.ancestor(of: row, matching: find.byType(Material)).first);
    final field = tester.getRect(find.descendant(of: row, matching: find.byType(TextField)));
    final pill = tester.getRect(find.descendant(of: row, matching: find.byType(SegmentedPill<IntervalUnit>)));
    expect(field.height, moreOrLessEquals(pill.height, epsilon: 0.01));
    expect(field.center.dy, moreOrLessEquals(pill.center.dy, epsilon: 0.01));
    expect(card.right - pill.right, moreOrLessEquals(16, epsilon: 0.01));
    final label = tester.getRect(find.descendant(of: row, matching: find.text('Every')));
    expect(label.left - card.left, moreOrLessEquals(16, epsilon: 0.01));
  });

  testWidgets('time-zone sheet: the shared search capsule filters and clears', (tester) async {
    await pump(tester, ScheduleEditorPage(task: _task(_daily), now: _now));
    await reveal(tester, find.text('Time zone'));
    await tester.tap(find.text('Time zone'));
    await tester.pumpAndSettle();
    final search = find.byType(SearchCapsule);
    expect(search, findsOneWidget);
    expect(find.text('Common'), findsOneWidget);
    await tester.enterText(find.descendant(of: search, matching: find.byType(TextField)), 'New York');
    await tester.pump();
    expect(find.text('Common'), findsNothing);
    expect(find.text('New York'), findsWidgets);
    await tester.tap(find.byIcon(AppIcons.clear));
    await tester.pump();
    expect(find.text('Common'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    final mode = brightness == Brightness.dark ? 'dark' : 'light';
    group('goldens ($mode)', () {
      testWidgets('new task', (tester) async {
        await pump(tester, ScheduleEditorPage(now: _now), brightness: brightness);
        await tester.enterText(find.widgetWithText(TextField, 'For example: Daily standup reminder'), 'Stand-up reminder');
        await tester.enterText(find.byType(TextField).at(1), 'Summarize yesterday’s commits and send me a summary');
        FocusManager.instance.primaryFocus?.unfocus();
        await pumpFrames(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/schedule_editor_new_$mode.png'));
      });

      testWidgets('edit, weekly in another zone', (tester) async {
        await pump(
          tester,
          ScheduleEditorPage(
            task: _task(
              _entry('sch-2', 'weekly', {
                'time': '09:00:00.000',
                'timeZone': 'America/New_York',
                'weekdays': [1, 3, 5],
              }),
            ),
            now: _now,
          ),
          brightness: brightness,
        );
        await reveal(tester, find.byType(SchedulePreview));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/schedule_editor_edit_$mode.png'));
      });

      testWidgets('time-zone sheet', (tester) async {
        await pump(
          tester,
          ScheduleEditorPage(task: _task(_daily), now: _now),
          brightness: brightness,
        );
        await reveal(tester, find.text('Time zone'));
        await tester.tap(find.text('Time zone'));
        await tester.pumpAndSettle();
        expect(find.textContaining('This phone'), findsOneWidget);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/schedule_zone_sheet_$mode.png'));
      });
    });
  }

  test('labels', () {
    expect(repeatLabels.values, ['Daily', 'Weekdays', 'Weekly', 'Monthly', 'Interval', 'Once', 'Advanced']);
    expect(zoneLabel('Asia/Shanghai', at: _now), 'Shanghai · UTC+08:00');
  });
}
