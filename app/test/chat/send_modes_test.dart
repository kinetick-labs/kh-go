import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/chat/empty_state.dart';
import 'package:dsh_app/ui/chat/widgets/user_bubble.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

Future<void> pumpScreen(WidgetTester tester, ChatHarness harness) async {
  usePhoneView(tester);
  mockClipboard(tester);
  await tester.pumpWidget(testApp(const ChatScreen(), overrides: harness.overrides));
  await pumpFrames(tester);
}

ChatState runningWith(List<PendingPrompt> pending) => ChatState(loading: false, running: true, pending: pending);

PendingPrompt prompt(
  String id,
  String text, {
  InboxSlot? slot,
  SendMode mode = SendMode.now,
  String? inboxId,
  bool resendable = true,
}) => PendingPrompt(
  requestId: id,
  text: text,
  time: DateTime(2026, 10, 23, 9),
  mode: mode,
  slot: slot,
  inboxId: inboxId,
  resendable: resendable,
);

/// The pending line's text actions, left to right.
List<String> pendingActions(WidgetTester tester) {
  final buttons = find.descendant(of: find.byType(UserBubble), matching: find.byType(TextButton)).evaluate().toList()
    ..sort(
      (a, b) => tester.getTopLeft(find.byWidget(a.widget)).dx.compareTo(tester.getTopLeft(find.byWidget(b.widget)).dx),
    );
  return [for (final b in buttons) ((b.widget as TextButton).child! as Text).data!];
}

void main() {
  setUpAll(() => chatClock = () => DateTime(2026, 10, 23, 9));

  testWidgets('while generating, typing and tapping send goes out right away', (tester) async {
    final harness = ChatHarness(session: 's1', states: {'s1': runningWith(const [])});
    await pumpScreen(tester, harness);
    expect(find.text('Generating · you can interject'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Use pnpm not npm');
    // Let the stop key finish turning into ↑ before tapping it.
    await pumpFrames(tester, 2);
    await tester.tap(find.byIcon(AppIcons.send));
    await pumpFrames(tester);

    final c = harness.controllers['s1']!;
    expect(c.sent, ['Use pnpm not npm']);
    // The controller turns "now" into steering while a turn runs.
    expect(c.sentModes, [SendMode.now]);
  });

  testWidgets('long-press send offers Interject / Stop and send / Queue', (tester) async {
    final harness = ChatHarness(session: 's1', states: {'s1': runningWith(const [])});
    await pumpScreen(tester, harness);
    await tester.enterText(find.byType(TextField), 'Hold on a moment');
    await pumpFrames(tester, 2);

    await tester.longPress(find.byIcon(AppIcons.send));
    await pumpFrames(tester);
    expect(find.text('Send mode'), findsOneWidget);
    expect(find.text('Interject'), findsOneWidget);
    expect(find.text('Queue'), findsOneWidget);

    await tester.tap(find.text('Stop and send'));
    await pumpFrames(tester);
    final c = harness.controllers['s1']!;
    expect(c.sent, ['Hold on a moment']);
    expect(c.sentModes, [SendMode.interrupt]);
  });

  testWidgets('idle: long-press just sends', (tester) async {
    final harness = ChatHarness(session: 's1', states: {'s1': const ChatState(loading: false)});
    await pumpScreen(tester, harness);
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.longPress(find.byIcon(AppIcons.send));
    await pumpFrames(tester);
    expect(find.text('Send mode'), findsNothing);
    expect(harness.controllers['s1']!.sent, ['Hello']);
  });

  testWidgets('a queued message can be moved into the turn or withdrawn', (tester) async {
    final harness = ChatHarness(
      session: 's1',
      states: {
        's1': runningWith([
          prompt('r1', 'Also update the README', slot: InboxSlot.nextTurn, inboxId: 'q1', mode: SendMode.queue),
        ]),
      },
    );
    await pumpScreen(tester, harness);
    expect(find.text('Queued · sends after this turn'), findsOneWidget);
    expect(pendingActions(tester), ['Send now', 'Switch to interject', 'Withdraw']);

    await tester.tap(find.text('Switch to interject'));
    await pumpFrames(tester);
    final c = harness.controllers['s1']!;
    expect(c.steered, ['r1']);

    await tester.tap(find.text('Withdraw'));
    await pumpFrames(tester);
    expect(c.withdrawn, ['r1']);
    // Back in the composer for editing.
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Also update the README');
    expect(find.text('Withdrawn; you can edit it and send again'), findsOneWidget);
  });

  testWidgets('a steering message says the agent will see it next, no Switch to interject', (tester) async {
    final harness = ChatHarness(
      session: 's1',
      states: {
        's1': runningWith([prompt('r2', 'Answer in Chinese', slot: InboxSlot.nextStep, inboxId: 's1', mode: SendMode.steer)]),
      },
    );
    await pumpScreen(tester, harness);
    expect(find.text('Interject · takes effect next step'), findsOneWidget);
    expect(pendingActions(tester), ['Send now', 'Withdraw']);

    await tester.tap(find.text('Send now'));
    await pumpFrames(tester);
    expect(harness.controllers['s1']!.sentNow, ['r2']);
  });

  testWidgets('left in the inbox with no turn running: Not sent, Send / Withdraw', (tester) async {
    final harness = ChatHarness(
      session: 's1',
      states: {
        's1': ChatState(
          loading: false,
          pending: [prompt('r4', 'Stop the earlier send', slot: InboxSlot.nextStep, inboxId: 'q4', mode: SendMode.steer)],
        ),
      },
    );
    await pumpScreen(tester, harness);
    expect(find.text('Not sent'), findsOneWidget);
    expect(find.text('Interject · takes effect next step'), findsNothing);
    expect(pendingActions(tester), ['Send', 'Withdraw']);

    await tester.tap(find.text('Send'));
    await pumpFrames(tester);
    expect(harness.controllers['s1']!.sentNow, ['r4']);
  });

  testWidgets('sent elsewhere with attachments: no Send now', (tester) async {
    final harness = ChatHarness(
      session: 's1',
      states: {
        's1': runningWith([
          prompt('r5', 'Sent from the computer', slot: InboxSlot.nextTurn, inboxId: 'q5', mode: SendMode.queue, resendable: false),
        ]),
      },
    );
    await pumpScreen(tester, harness);
    expect(pendingActions(tester), ['Switch to interject', 'Withdraw']);
  });

  testWidgets('before the Host reports it, a bubble has no actions', (tester) async {
    final harness = ChatHarness(
      session: 's1',
      states: {
        's1': runningWith([prompt('r3', 'Stop', mode: SendMode.interrupt)]),
      },
    );
    await pumpScreen(tester, harness);
    expect(find.text('Stopping this turn'), findsOneWidget);
    expect(find.text('Withdraw'), findsNothing);
  });

  testWidgets('a notice shows in info colours and can be dismissed', (tester) async {
    final harness = ChatHarness(
      session: 's1',
      states: {'s1': const ChatState(loading: false, notice: 'The current model can only read text, so the image was sent to the AI as a file')},
    );
    await pumpScreen(tester, harness);
    expect(find.textContaining('Text only'), findsOneWidget);
    expect(find.byIcon(AppIcons.info), findsOneWidget);
    expect(find.byIcon(AppIcons.error), findsNothing);

    await tester.tap(find.byTooltip('Close'));
    await pumpFrames(tester);
    expect(find.textContaining('Text only'), findsNothing);
  });
}
