// Flows of the Bot pages against a scripted DS Bot: the home opens chats,
// a message goes out and comes back, the @ picker writes a member's name,
// the new Bot form and the new group sheet create, memory is edited in place,
// a member's work is stopped.

import 'package:dsh_app/state/models_state.dart';
import 'package:dsh_app/ui/bots/bot_chat_kit.dart' show BotReplyText;
import 'package:dsh_app/ui/bots/bot_chat_page.dart';
import 'package:dsh_app/ui/bots/bot_details_page.dart';
import 'package:dsh_app/ui/bots/bots_page.dart';
import 'package:dsh_app/ui/bots/new_bot_page.dart';
import 'package:dsh_app/ui/bots/new_room_sheet.dart';
import 'package:dsh_app/ui/bots/room_chat_page.dart';
import 'package:dsh_app/ui/bots/room_details_page.dart';
import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui.dart';
import 'package:dsh_app/ui/shell/page_frame.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';
import '../shell/golden_harness.dart' show goldenApp;
import 'support.dart';

Future<void> frames(WidgetTester tester, [int count = 8]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(loadTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<FakeDsBotTransport> open(WidgetTester tester, Widget page, {FakeDsBotTransport? transport}) async {
    final fake = transport ?? FakeDsBotTransport();
    usePhoneView(tester);
    await tester.pumpWidget(goldenApp(home: page, brightness: Brightness.light, overrides: dsBotOverrides(fake)));
    await frames(tester);
    return fake;
  }

  testWidgets('the home lists the Main Bot first, then the others and the group; a row opens its chat', (tester) async {
    await open(tester, const BotsPage());
    expect(tester.widget<AppPage>(find.byType(AppPage)).title, 'DS Bot');
    expect(find.text('This phone · 3 bots · 1 group chat'), findsOneWidget);
    final chief = tester.getTopLeft(find.text('Chief'));
    final writer = tester.getTopLeft(find.text('Writer'));
    final room = tester.getTopLeft(find.text('Launch event'));
    expect(chief.dy, lessThan(writer.dy));
    expect(writer.dy, lessThan(room.dy));
    expect(find.text('Main'), findsOneWidget);
    expect(find.text('Running commands'), findsOneWidget);
    expect(find.text('Writer: First draft is ready, placed in docs/launch.md'), findsOneWidget);

    await tester.tap(find.text('Launch event'));
    await frames(tester);
    expect(find.byType(RoomChatPage), findsOneWidget);
    expect(find.text('Got it. I will make an outline first.'), findsOneWidget);
  });

  testWidgets('Bot and group rows expose a semantic tap action', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, const BotsPage());
    for (final prefix in ['Chief,', 'Launch event,']) {
      final node = tester.getSemantics(find.bySemanticsLabel(RegExp('^$prefix')));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(node.getSemanticsData().flagsCollection.isButton, isTrue);
    }
    handle.dispose();
  });

  testWidgets('a message to a Bot shows at once and settles when the chat echoes it', (tester) async {
    final fake = await open(tester, const BotChatPage(botId: 'b2'));
    expect(find.text('Writer says the poster copy can be ready tonight. Do you want me to give the demo script to Coder first?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Give me the poster copy tonight');
    await tester.pump();
    await tester.tap(find.byIcon(AppIcons.send));
    await tester.pump();
    expect(fake.calls.last.$1, 'send');
    expect(fake.calls.last.$2, {'sessionId': 'b2', 'text': 'Give me the poster copy tonight'});
    expect(find.text('Sending'), findsOneWidget);

    fake.emit('message', {
      'botId': 'b2',
      'sessionId': 'b2-c',
      'item': {'kind': 'user', 'text': 'Give me the poster copy tonight', 'time': DateTime.now().millisecondsSinceEpoch},
    });
    await frames(tester, 3);
    expect(find.text('Sending'), findsNothing);
    expect(find.text('Give me the poster copy tonight'), findsOneWidget);
  });

  testWidgets('streaming updates the Bot reply without rebuilding the chat page', (tester) async {
    final fake = await open(tester, const BotChatPage(botId: 'm1'));
    void send(Map<String, Object?> data) =>
        fake.emit('stream', {'botId': 'm1', 'sessionId': 'm1-c', 'attemptId': 'writing', ...data});
    send({'phase': 'start'});
    await frames(tester, 2);
    var pageBuilds = 0;
    final previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      previous?.call(element, builtOnce);
      if (element.widget is BotChatPage) pageBuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = previous);
    var words = '';
    for (final chunk in ['This', 'is', 'a', 'reply']) {
      words += chunk;
      send({'text': chunk});
      await frames(tester, 2);
      final reply = tester.widgetList<BotReplyText>(find.byType(BotReplyText)).singleWhere((row) => row.streaming);
      expect(reply.text, words);
    }
    expect(pageBuilds, 0);
    send({'phase': 'end'});
    await frames(tester, 2);
    expect(tester.widgetList<BotReplyText>(find.byType(BotReplyText)).where((row) => row.streaming), isEmpty);
  });

  // #1395: a card in a Bot's reply answers like one in a chat, and the answer reads as a tag.
  const card = '''Pick one:

```dsh-ui
{"type":"stack","title":"Pick an option","children":[
 {"type":"options","id":"plan","options":[{"label":"Plan A"},{"label":"Plan B"}]}]}
```''';

  testWidgets('a card in a Bot reply answers through the Bot', (tester) async {
    final fake = FakeDsBotTransport()
      ..chatItems = [
        {'id': 'v1', 'kind': 'bot', 'botId': 'b2', 'text': card, 'time': DateTime.now().millisecondsSinceEpoch},
      ];
    await open(tester, const BotChatPage(botId: 'b2'), transport: fake);
    expect(find.byType(DshUiBlock), findsOneWidget);
    await tester.tap(find.text('Plan B'));
    await frames(tester);
    expect(fake.calls.last.$1, 'send');
    final sent = (fake.calls.last.$2 as Map)['text'] as String;
    expect(parseDshUiReply(sent)?.chipLabel, contains('Plan B'));
    expect(find.byType(DshUiReplyChip), findsOneWidget);
    expect(find.textContaining('[dsh-ui reply]'), findsNothing);
  });

  testWidgets('an answer from elsewhere reads as a tag, and the card is done', (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final fake = FakeDsBotTransport()
      ..chatItems = [
        {'id': 'v1', 'kind': 'bot', 'botId': 'b2', 'text': card, 'time': now - 2000},
        {'kind': 'user', 'text': '[dsh-ui reply] Pick an option\nSelect: Plan B', 'time': now - 1000},
      ];
    await open(tester, const BotChatPage(botId: 'b2'), transport: fake);
    expect(find.byType(DshUiReplyChip), findsOneWidget);
    expect(find.textContaining('[dsh-ui reply]'), findsNothing);
    final sends = fake.calls.where((c) => c.$1 == 'send').length;
    await tester.tap(find.text('Plan A').first);
    await frames(tester);
    expect(fake.calls.where((c) => c.$1 == 'send').length, sends);
  });

  testWidgets('choosing a model without thinking levels clears the old Bot effort', (tester) async {
    final fake = FakeDsBotTransport();
    fake.handlers['update-bot'] = (_) => true;
    usePhoneView(tester);
    await tester.pumpWidget(
      goldenApp(
        home: const BotDetailsPage(botId: 'm1'),
        brightness: Brightness.light,
        overrides: [
          ...dsBotOverrides(fake),
          modelCatalogProvider.overrideWith(
            (_) async => const ModelCatalog(
              defaultSelection: null,
              groups: [
                ProviderGroup('deepseek', 'DeepSeek', [
                  ModelInfo(provider: 'deepseek', id: 'plain-model', name: 'Plain model'),
                ]),
              ],
              routableProviders: ['deepseek'],
              failures: [],
            ),
          ),
        ],
      ),
    );
    await frames(tester);
    await tester.tap(find.text('Model'));
    await frames(tester);
    await tester.tap(find.text('Plain Model'));
    await frames(tester);
    expect(fake.calls.lastWhere((call) => call.$1 == 'update-bot').$2, {
      'id': 'm1',
      'model': 'deepseek/plain-model',
      'effort': '',
    });
  });

  testWidgets('a question card answers through DS Bot', (tester) async {
    final fake = FakeDsBotTransport(
      team: sampleTeam(
        working: false,
        questions: {
          'm1c': {
            'id': 'q1',
            'question': 'Should the demo script go to Coder?',
            'options': [
              {'label': 'Give it to Coder'},
              {'label': 'I will write it myself'},
            ],
          },
        },
      ),
    );
    fake.handlers['answer-question'] = (_) => true;
    await open(tester, const BotChatPage(botId: 'm1'), transport: fake);
    expect(find.text('Needs your answer'), findsOneWidget);
    await tester.tap(find.text('Give it to Coder'));
    await tester.pump();
    await tester.tap(find.text('Send'));
    await frames(tester, 3);
    final call = fake.calls.lastWhere((c) => c.$1 == 'answer-question');
    expect(call.$2, {
      'sessionId': 'm1c',
      'questionId': 'q1',
      'answer': {
        'selected': ['Give it to Coder'],
      },
    });
  });

  testWidgets('in a group, @ lists the members and a pick writes the name', (tester) async {
    final fake = await open(tester, const RoomChatPage(roomId: 'r1'));
    expect(find.text('Admin'), findsWidgets);
    await tester.enterText(find.byType(TextField), '@Co');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('mention-Coder')), findsOneWidget);
    expect(find.byKey(const ValueKey('mention-Writer')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('mention-Coder')));
    await tester.pump(const Duration(milliseconds: 300));
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '@Coder ');
    expect(find.byKey(const ValueKey('mention-Coder')), findsNothing);

    await tester.enterText(find.byType(TextField), '@Coder is the demo environment ready');
    await tester.pump();
    await tester.tap(find.byIcon(AppIcons.send));
    await tester.pump();
    expect(fake.calls.last.$2, {'sessionId': 'r1', 'text': '@Coder is the demo environment ready'});
  });

  testWidgets('the new Bot form asks for a name, then creates and opens the chat', (tester) async {
    final fake = FakeDsBotTransport();
    fake.handlers['create-bot'] = (payload) => {'id': 'b9', 'name': payload['name'], 'sessionId': 'b9'};
    await open(tester, const NewBotPage(), transport: fake);
    await tester.tap(find.byKey(const ValueKey('bot-create')));
    await tester.pump();
    expect(find.text('Enter a name'), findsOneWidget);
    expect(fake.endpoints, isNot(contains('create-bot')));

    await tester.enterText(find.byKey(const ValueKey('bot-name')), 'Designer');
    await tester.enterText(find.byKey(const ValueKey('bot-role')), 'Make a poster');
    await tester.tap(find.byKey(const ValueKey('color-green')));
    await tester.tap(find.byKey(const ValueKey('bot-create')));
    await frames(tester);
    final call = fake.calls.firstWhere((c) => c.$1 == 'create-bot');
    expect(call.$2, {'name': 'Designer', 'role': 'Make a poster', 'color': 'green', 'model': 'deepseek/deepseek-v4-flash'});
    expect(find.byType(BotChatPage), findsOneWidget);
  });

  testWidgets('a new group needs two Bots and opens when made', (tester) async {
    final fake = FakeDsBotTransport();
    fake.handlers['create-room'] = (payload) => {'id': 'r1', 'name': 'New group', 'members': payload['members']};
    await open(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(onPressed: () => showNewRoomSheet(context), child: const Text('open')),
          ),
        ),
      ),
      transport: fake,
    );
    await tester.tap(find.text('open'));
    await frames(tester);
    expect(find.text('Pick at least two bots'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('member-b2')));
    await tester.tap(find.byKey(const ValueKey('member-b3')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('room-create')));
    await frames(tester);
    final call = fake.calls.firstWhere((c) => c.$1 == 'create-room');
    expect(call.$2['members'], ['b2', 'b3']);
    expect(call.$2['greet'], isTrue);
    expect(find.byType(RoomChatPage), findsOneWidget);
  });

  testWidgets('a memory entry is edited in place', (tester) async {
    final fake = await open(tester, const BotDetailsPage(botId: 'm1'));
    await tester.scrollUntilVisible(find.text('The launch event is set for Friday at 3 p.m.'), 200);
    await tester.ensureVisible(find.text('The launch event is set for Friday at 3 p.m.'));
    await tester.pump();
    await tester.tap(find.text('The launch event is set for Friday at 3 p.m.'));
    await frames(tester, 4);
    await tester.tap(find.text('Edit'));
    await frames(tester, 4);
    await tester.enterText(find.byType(TextField).last, 'Move the launch event to Saturday morning');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await frames(tester, 4);
    final call = fake.calls.lastWhere((c) => c.$1 == 'memory-edit');
    expect(call.$2, {'botId': 'm1', 'scope': 'own', 'topic': null, 'text': 'The launch event is set for Friday at 3 p.m.', 'next': 'Move the launch event to Saturday morning'});
  });

  testWidgets('a member at work in a group can be stopped from the group\'s details', (tester) async {
    final team = sampleTeam(working: false);
    final now = DateTime.now().millisecondsSinceEpoch;
    (team['work']! as Map<String, Object?>)['rooms'] = {
      'r1': [
        {'botId': 'b3', 'since': now - 20000, 'tool': 'bash'},
      ],
    };
    final fake = FakeDsBotTransport(team: team);
    fake.handlers['stop-member-work'] = (_) => true;
    // Every read answers the whole team, so the work stays listed.
    fake.handlers['state'] = (_) => team;
    await open(tester, const RoomDetailsPage(roomId: 'r1'), transport: fake);
    expect(find.text('Running commands'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await frames(tester, 3);
    expect(fake.calls.lastWhere((c) => c.$1 == 'stop-member-work').$2, {'roomId': 'r1', 'botId': 'b3'});
  });

  testWidgets('a host without DS Bot offers to install it', (tester) async {
    final fake = FakeDsBotTransport();
    fake.handlers['hello'] = (_) => throw const DshHttpException(404, 'missing');
    await open(tester, const BotsPage(), transport: fake);
    expect(find.text('Install DS Bot'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Install'), findsOneWidget);
  });
}
