// After a fork (Regenerate, Resend after edit, Branch from here) the "Already in a new conversation..."
// toast with Back to original conversation floats above the composer — it neither covers it nor
// pushes the layout — and goes away on its own.

import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/ui/chat/chat_list.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/chat/composer.dart';
import 'package:dsh_app/ui/chat/composer_toast.dart';
import 'package:dsh_app/ui/settings/settings_widgets.dart' show SettingsTile;
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

const _question = 'Help me see why the test failed';
const _answer = 'It was **timeout retry** that sent one extra request.';

ChatState _state(String prompt) => ChatState(
  items: [
    UserChatItem(seq: 1, time: DateTime(2026, 10, 24, 9), text: prompt, images: const [], files: const []),
    AssistantChatItem(id: 'a2', seq: 2, time: DateTime(2026, 10, 24, 9), text: _answer, reasoning: ''),
  ],
  title: 'Test failed',
  loading: false,
);

Future<ChatHarness> _pump(
  WidgetTester tester, {
  String prompt = _question,
  Brightness brightness = Brightness.light,
}) async {
  usePhoneView(tester);
  mockClipboard(tester);
  final harness = ChatHarness(session: 's1', states: {'s1': _state(prompt)});
  await tester.pumpWidget(testApp(const ChatScreen(), brightness: brightness, overrides: harness.overrides));
  await pumpFrames(tester);
  final chat = harness.controllers['s1']!;
  chat.branchPoints[2] = 7;
  chat.emit(chat.state.copyWith());
  await pumpFrames(tester);
  return harness;
}

ProviderContainer _container(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(ChatScreen)));

Rect _toast(WidgetTester tester) =>
    tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);

double _gap(WidgetTester tester) => tester.getRect(find.byType(Composer)).top - _toast(tester).bottom;

void main() {
  setUpAll(loadTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Answer again: the toast floats above the composer and leaves on its own', (tester) async {
    await _pump(tester);
    final composer = tester.getRect(find.byType(Composer));
    await tester.tap(find.byTooltip('Regenerate'));
    await pumpFrames(tester);

    expect(_container(tester).read(currentSessionProvider), 'fork-session');
    expect(find.text('Regenerating reply'), findsOneWidget);
    expect(find.text('Back to original chat'), findsOneWidget);
    // Clear of the composer, which stays where it was.
    expect(_gap(tester), moreOrLessEquals(composerToastGap + 8, epsilon: 1));
    expect(tester.getRect(find.byType(Composer)), composer);
    expect(_toast(tester).left, moreOrLessEquals(16, epsilon: 0.5));
    expect(
      _toast(tester).right,
      moreOrLessEquals(tester.view.physicalSize.width / tester.view.devicePixelRatio - 16, epsilon: 0.5),
    );

    // It doesn't wait for Return to original conversation (persist: false).
    await tester.pump(composerToastActionDuration);
    await pumpFrames(tester, 8);
    expect(find.text('Back to original chat'), findsNothing);
    expect(_container(tester).read(currentSessionProvider), 'fork-session');
  });

  testWidgets('a conversation left before the toast shows takes the toast with it', (tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Regenerate'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_container(tester).read(currentSessionProvider), 'fork-session');
    expect(find.text('Regenerating reply'), findsNothing, reason: 'still waiting for the composer');

    _container(tester).read(currentSessionProvider.notifier).select('s1');
    await pumpFrames(tester);
    expect(find.text('Regenerating reply'), findsNothing);
  });

  testWidgets('Back to original conversation goes back to the source conversation', (tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Regenerate'));
    await pumpFrames(tester);
    await tester.tap(find.text('Back to original chat'));
    await pumpFrames(tester);
    expect(_container(tester).read(currentSessionProvider), 's1');
  });

  testWidgets('Edit and resend: measured after the text went into the composer', (tester) async {
    const prompt = 'First line: retry interval\nSecond line: timeout setting\nThird line: what you see in the logs';
    await _pump(tester, prompt: prompt);
    await tester.longPress(find.textContaining('First line'));
    await pumpFrames(tester);
    if (find.widgetWithText(TextSelectionToolbarTextButton, 'More').evaluate().isEmpty) {
      await tester.tap(
        find.descendant(of: find.byType(TextSelectionToolbar), matching: find.byTooltip('More')),
      );
      await pumpFrames(tester);
    }
    await tester.tap(find.widgetWithText(TextSelectionToolbarTextButton, 'More'));
    await pumpFrames(tester);
    await tester.tap(find.widgetWithText(SettingsTile, 'Edit and resend'));
    await pumpFrames(tester);

    expect(_container(tester).read(currentSessionProvider), 'fork-session');
    expect(find.text('Editing. Send to save a new version.'), findsOneWidget);
    // The three lines grew the composer; the toast still clears it.
    expect(_gap(tester), greaterThanOrEqualTo(composerToastGap - 0.5));
  });

  for (final brightness in Brightness.values) {
    final suffix = brightness == Brightness.dark ? 'dark' : 'light';
    testWidgets('golden: fork toast ($suffix)', (tester) async {
      await _pump(tester, brightness: brightness);
      await tester.tap(find.byTooltip('Regenerate'));
      await pumpFrames(tester);
      // Keep the long copy as a layout fixture; the live wording is asserted above.
      tester.widget<ChatList>(find.byType(ChatList)).onToast!('Answered again in a new conversation', actionLabel: 'Return to original conversation', onAction: () {});
      await pumpFrames(tester);
      await expectLater(find.byType(ChatScreen), matchesGoldenFile('goldens/fork_toast_$suffix.png'));
    });
  }
}
