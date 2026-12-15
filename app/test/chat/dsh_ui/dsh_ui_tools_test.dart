// `timer`, `countdown` and `checklist` in a live card: how they are read, and
// on the phone a timer that starts, pauses, resets and says when the time is
// up, a countdown to a moment, and a checklist whose ticks outlive the card.

import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui.dart';
import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui_checklist.dart';
import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui_timer.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

DshUiNode root(Map<String, Object?> json) => (parseDshUiUncached(jsonEncode(json)) as DshUiParsed).view.root;

void main() {
  setUp(() {
    resetDshUiTimers();
    resetDshUiChecklists();
  });

  test('a timer, a stopwatch and a countdown', () {
    final tea = root({'type': 'timer', 'label': 'Brew tea', 'seconds': 90}) as DshUiTimer;
    expect((tea.mode, tea.seconds, tea.label), (DshUiTimerMode.down, 90, 'Brew tea'));
    expect((root({'type': 'timer', 'minutes': 25}) as DshUiTimer).seconds, 1500);
    expect((root({'type': 'timer', 'minutes': 1e308}) as DshUiTimer).seconds, dshUiTimerLongest);
    expect((root({'type': 'timer', 'seconds': 1e308}) as DshUiTimer).seconds, dshUiTimerLongest);
    expect((root({'type': 'timer', 'minutes': 1.0}) as DshUiTimer).seconds, 60);
    expect((root({'type': 'timer'}) as DshUiTimer).mode, DshUiTimerMode.up);
    final exam = root({'type': 'countdown', 'until': '2027-06-07T09:00:00+08:00'}) as DshUiTimer;
    expect(exam.mode, DshUiTimerMode.until);
    expect(exam.until, DateTime.utc(2027, 6, 7, 1));
    expect(parseDshUiUncached(jsonEncode({'type': 'countdown', 'until': 'soon'})), isA<DshUiInvalid>());
    expect(dshUiClockText(const Duration(seconds: 3909)), '1:05:09');
    expect(dshUiClockText(const Duration(seconds: 59)), '00:59');
  });

  testWidgets('a timer starts, pauses, resets and says when the time is up', (tester) async {
    var now = DateTime(2026, 12, 11, 20);
    await withClock(Clock(() => now), () async {
      usePhoneView(tester);
      await tester.pumpWidget(
        testApp(Scaffold(body: DshUiBlock(source: jsonEncode({'type': 'timer', 'label': 'Brew tea', 'seconds': 90})))),
      );
      await tester.pump();
      expect(find.text('01:30'), findsOneWidget);
      await tester.tap(find.text('Start'));
      now = now.add(const Duration(seconds: 30));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('01:00'), findsOneWidget);
      await tester.tap(find.text('Pause'));
      now = now.add(const Duration(seconds: 30));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('01:00'), findsOneWidget);
      expect(find.text('Paused'), findsOneWidget);
      await tester.tap(find.text('Resume'));
      now = now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text("Time's up"), findsOneWidget);
      expect(find.text('00:00'), findsOneWidget);
      await tester.tap(find.byIcon(AppIcons.restart));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('01:30'), findsOneWidget);
    });
  });

  testWidgets('a countdown says how long is left', (tester) async {
    final now = DateTime.utc(2026, 12, 30, 12);
    await withClock(Clock.fixed(now), () async {
      usePhoneView(tester);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: DshUiBlock(source: jsonEncode({'type': 'countdown', 'label': 'New Year countdown', 'until': '2027-01-01T00:00:00Z'})),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('New Year countdown'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('12:00:00'), findsOneWidget);
    });
  });

  test('a checklist keeps its lines and what is already done', () {
    final list = root({
      'type': 'checklist',
      'label': 'Going out',
      'items': [
        'Keys',
        {'label': 'Power bank', 'detail': 'Fully charged', 'done': true},
        '',
        {'text': 'Umbrella'},
      ],
    }) as DshUiChecklist;
    expect([for (final i in list.items) i.label], ['Keys', 'Power bank', 'Umbrella']);
    expect([for (final i in list.items) i.done], [false, true, false]);
    expect(list.items[1].detail, 'Fully charged');
    expect(parseDshUiUncached(jsonEncode({'type': 'checklist', 'items': []})), isA<DshUiInvalid>());
  });

  testWidgets('ticks count up, and stay when the card is built again', (tester) async {
    usePhoneView(tester);
    final source = jsonEncode({
      'type': 'checklist',
      'label': 'Going out',
      'items': [
        'Keys',
        {'label': 'Power bank', 'done': true},
      ],
    });
    Widget card(Key key) => testApp(
      Scaffold(
        body: DshUiScope(
          sessionId: 's1',
          messageId: 'a1',
          state: DshUiState.live,
          child: DshUiBlock(key: key, source: source),
        ),
      ),
    );
    await tester.pumpWidget(card(const ValueKey(1)));
    await tester.pump();
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(find.text('Keys'));
    await pumpFrames(tester, 20);
    expect(find.text('2/2'), findsOneWidget);
    // A new card for the same message (scrolled away and back).
    await tester.pumpWidget(card(const ValueKey(2)));
    await tester.pump();
    expect(find.text('2/2'), findsOneWidget);
    await tester.tap(find.text('Clear ticks'));
    await pumpFrames(tester, 20);
    expect(find.text('0/2'), findsOneWidget);
  });

  test('a mini app is one line when a reply is copied', () {
    const reply = 'Done:\n\n```dsh-app\n<!doctype html>\n<title> Snake </title>\n<canvas></canvas>\n```\n\nHave fun';
    expect(dshUiPlainText(reply), 'Done:\n\n[Mini app] Snake\n\nHave fun');
    expect(dshUiPlainText('```dsh-app\n<p>hi</p>\n```'), '[Mini app] Mini app');
    expect(dshUiPlainText('```dsh-app demo\n<TITLE>Timer</TITLE>\n```'), '[Mini app] Timer');
    final hostile = '```dsh-app\n${'<title' * 20000}\n```';
    final watch = Stopwatch()..start();
    dshUiPlainText(hostile);
    expect(watch.elapsedMilliseconds, lessThan(500));
  });

  testWidgets('two cards in one message keep their own timers', (tester) async {
    var now = DateTime(2026, 12, 11, 20);
    await withClock(Clock(() => now), () async {
      usePhoneView(tester);
      Widget card(int minutes) => DshUiBlock(
        source: jsonEncode({
          'v': 2,
          'type': 'stack',
          'title': '$minutes 分钟',
          'children': [
            {'type': 'timer', 'minutes': minutes},
          ],
        }),
      );
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: DshUiScope(
              sessionId: 's1',
              messageId: 'a1',
              state: DshUiState.live,
              child: Column(children: [card(25), card(5)]),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Start').last);
      now = now.add(const Duration(minutes: 6));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text("Time's up"), findsOneWidget);
      expect(find.text('25:00'), findsOneWidget);
    });
  });

  testWidgets('a countdown wakes once a second, not every frame', (tester) async {
    final now = DateTime.utc(2026, 12, 30, 12);
    await withClock(Clock.fixed(now), () async {
      usePhoneView(tester);
      await tester.pumpWidget(
        testApp(Scaffold(body: DshUiBlock(source: jsonEncode({'type': 'countdown', 'until': '2027-01-01T00:00:00Z'})))),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}
