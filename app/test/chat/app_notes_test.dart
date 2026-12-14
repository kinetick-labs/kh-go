// The app's notes to the model (a call's instructions, a persona sent inline)
// go out with the message and are never shown as what the person said.

import 'package:dsh_app/state/app_notes.dart';
import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/chat/composer.dart';
import 'package:dsh_app/ui/settings/settings_widgets.dart' show SettingsTile;
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

final _sent = '${appNote('（这是语音通话，请口语化回答。）')}\n${appNote('（你说到「好的」时我打断了你。）')}\n周末去哪儿玩';

void main() {
  setUpAll(loadTestFonts);

  test('what is shown is what the person said; the model gets the notes too', () {
    expect(_sent, contains('(This is a voice call, please answer conversationally.)'));
    expect(withoutAppNotes(_sent), 'Where to go this weekend');
    expect(withoutAppNotes('${appNote('设定第一行\n第二行')}\n你好'), 'Hello');
    expect(withoutAppNotes('If there is no prompt'), 'If there is no prompt');
  });

  test('a closing tag inside a note does not end it early', () {
    const persona = 'She likes to write weird things like </dsh-note> when she talks';
    final sent = '${appNote(persona)}\n你好';
    expect(withoutAppNotes(sent), 'Hello');
    expect(sent, contains(r'<\/dsh-note>'));
  });

  test('an edited resend keeps the notes it began with', () {
    expect(
      withAppNotesOf(_sent, 'Where is good to go this weekend'),
      '${appNote('（这是语音通话，请口语化回答。）')}\n${appNote('（你说到「好的」时我打断了你。）')}\n周末去哪儿玩比较好',
    );
    expect(withAppNotesOf('Just words', 'Edited words'), 'Edited words');
  });

  testWidgets('the bubble and ’Resend after editing’ show only what was said', (tester) async {
    SharedPreferences.setMockInitialValues({});
    usePhoneView(tester);
    mockClipboard(tester);
    final harness = ChatHarness(
      session: 's1',
      states: {
        's1': ChatState(
          items: [
            UserChatItem(seq: 1, time: DateTime(2026, 11, 14, 9), text: _sent, images: const [], files: const []),
            AssistantChatItem(id: 'a2', seq: 2, time: DateTime(2026, 11, 14, 9), text: 'Let’s go for a walk in the suburbs.', reasoning: ''),
          ],
          title: 'Weekend',
          loading: false,
        ),
      },
    );
    await tester.pumpWidget(testApp(const ChatScreen(), overrides: harness.overrides));
    await pumpFrames(tester);
    final chat = harness.controllers['s1']!;
    chat.branchPoints[2] = 7;
    chat.emit(chat.state.copyWith());
    await pumpFrames(tester);

    expect(find.text('Where to go this weekend'), findsOneWidget);
    expect(find.textContaining('Voice call'), findsNothing);

    await tester.longPress(find.text('Where to go this weekend'));
    await pumpFrames(tester);
    await tester.tap(find.widgetWithText(TextSelectionToolbarTextButton, 'More'));
    await pumpFrames(tester);
    final edit = find.widgetWithText(SettingsTile, 'Resend after editing').hitTestable();
    expect(edit, findsOneWidget);
    await tester.tap(edit);
    await pumpFrames(tester);
    expect(chat.edited, [1]);
    expect(harness.controllers, contains('fork-session'));
    final field = tester.widget<TextField>(
      find.descendant(of: find.byType(Composer), matching: find.byType(TextField)),
    );
    expect(field.controller!.text, 'Where to go this weekend');
  });
}
