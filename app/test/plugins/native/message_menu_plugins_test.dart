// A reply's long-press menu with plugins: one group per plugin under its
// name, after the menu's own; a tap goes to the plugin with the reply's id
// (and its text, only after the one-time "Allow reading this reply").

import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/ui/chat/widgets/assistant_message.dart';
import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/plugins/native/native_composer_bar.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../chat/support/harness.dart';
import 'support.dart';

const _reply = AssistantChatItem(id: 'a18', seq: 18, text: 'This is the **reply** body.', reasoning: '');

Future<FakeComposer> pumpReply(WidgetTester tester, FakeBridge bridge, {bool inChat = true}) async {
  usePhoneView(tester);
  final composer = FakeComposer();
  const body = SingleChildScrollView(
    padding: EdgeInsets.all(16),
    child: AssistantMessage(item: _reply, showActions: true),
  );
  // As on the chat screen, the bar above the composer keeps the plugins read.
  final chat = Column(
    children: [
      Expanded(child: body),
      const NativeComposerBar(sessionId: 's1', visible: true),
    ],
  );
  await tester.pumpWidget(
    testApp(
      Scaffold(body: SafeArea(child: inChat ? withComposer(composer, chat) : body)),
      overrides: [
        ...nativeOverrides(bridge),
        chatProvider.overrideWith2(
          (id) => FakeChatController(id, const ChatState(loading: false))..replyIds[18] = 'm18',
        ),
      ],
    ),
  );
  await pumpFrames(tester);
  return composer;
}

Future<void> openMenu(WidgetTester tester) async {
  await tester.longPress(find.textContaining('body'));
  await tester.pumpAndSettle();
  // The English labels fill the toolbar on a phone: the app's own More item
  // moves into the toolbar's overflow menu.
  if (find.widgetWithText(TextSelectionToolbarTextButton, 'More').evaluate().isEmpty) {
    await tester.tap(
      find.descendant(of: find.byType(TextSelectionToolbar), matching: find.byIcon(Icons.more_vert)),
    );
    await tester.pumpAndSettle();
  }
  await tester.tap(find.widgetWithText(TextSelectionToolbarTextButton, 'More'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('each plugin is a group under its name, after the menu\'s own cards', (tester) async {
    final bridge = FakeBridge(
      contributions([
        quickPlugin(),
        plugin(
          'reader',
          title: 'Read-aloud assistant',
          menu: [
            {'id': 'read', 'label': 'Read aloud'},
          ],
        ),
      ]),
    );
    await pumpReply(tester, bridge);
    await openMenu(tester);
    final groups = tester.widgetList<SheetGroup>(find.byType(SheetGroup)).toList();
    expect(groups.map((g) => g.title), [null, 'Shortcuts', 'Read-aloud assistant']);
    // The app's own Read Aloud and each plugin's.
    expect(find.text('Read aloud'), findsNWidgets(3));
    expect(find.text('Key points'), findsOneWidget);
    // The plugin groups come after Copy.
    expect(tester.getTopLeft(find.text('Key points')).dy, greaterThan(tester.getTopLeft(find.text('Copy')).dy));
  });

  testWidgets('a tap sends the reply id; the plugin answer runs in the chat', (tester) async {
    final bridge = FakeBridge(contributions([quickPlugin()]))
      ..answer = (_) => DshGoInvokeResult.fromJson({
        'effects': [
          {'type': 'insert', 'text': 'Key points: one, two, three'},
        ],
      });
    final composer = await pumpReply(tester, bridge);
    await openMenu(tester);
    await tester.tap(find.text('Key points'));
    await tester.pumpAndSettle();
    final call = bridge.invocations.single;
    expect((call.pkg, call.id, call.surface), ('dsh-go-example-quick', 'summary', 'message.actions'));
    expect(call.scope, const DshGoScope(sessionId: 's1', messageId: 'm18'));
    expect(call.message, isNull, reason: 'the text only for a plugin that wants it');
    expect(composer.inserted, ['Key points: one, two, three']);
  });

  testWidgets('wants: message — asks once, then sends the reply text', (tester) async {
    final bridge = FakeBridge(
      contributions([
        plugin(
          'reader',
          title: 'Read-aloud assistant',
          wants: ['message'],
          menu: [
            {'id': 'read', 'label': 'Read aloud'},
          ],
        ),
      ]),
    );
    await pumpReply(tester, bridge);
    await openMenu(tester);
    // The plugin's, under its name (after the app's own Read Aloud).
    await tester.tap(find.text('Read aloud').last);
    await tester.pumpAndSettle();
    expect(find.text('Read-aloud assistant wants to read this reply'), findsOneWidget);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(bridge.invocations.single.message, 'This is the **reply** body.');

    await openMenu(tester);
    // The plugin's, under its name (after the app's own Read Aloud).
    await tester.tap(find.text('Read aloud').last);
    await tester.pumpAndSettle();
    expect(find.text('Read-aloud assistant wants to read this reply'), findsNothing);
    expect(bridge.invocations, hasLength(2));
  });

  testWidgets('outside the chat (no composer lent) or without plugins: the menu is as before', (tester) async {
    await pumpReply(tester, FakeBridge(contributions([quickPlugin()])), inChat: false);
    await openMenu(tester);
    expect(find.text('Key points'), findsNothing);
    expect(tester.widgetList<SheetGroup>(find.byType(SheetGroup)).map((g) => g.title), [null]);
  });
}
