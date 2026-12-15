import 'dart:async';

import 'package:dsh_app/tavern/tavern_jump.dart';
import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/tavern/tavern_chat_page.dart';
import 'package:dsh_app/ui/tavern/tavern_search_page.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

class _DelayedSelection extends PreviewTavern {
  final selected = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> selectSibling(String chatId, String nodeId, [int? index]) async {
    selected.complete();
    await release.future;
    await super.selectSibling(chatId, nodeId, index);
  }
}

Future<(PreviewTavern, String)> _chat(WidgetTester tester) async {
  final tavern = PreviewTavern(tick: Duration.zero);
  final chat = (await tester.runAsync(() async {
    final chat = await tavern.createChat('sample-innkeeper');
    await tavern.send(chat, '外面怎么了?').drain<void>();
    await tavern.send(chat, '地下室在哪?').drain<void>();
    return chat;
  }))!;
  return (tavern, chat);
}

Future<void> _pump(WidgetTester tester, PreviewTavern tavern, Widget home) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [tavernProvider.overrideWith((ref) => tavern)],
      child: MaterialApp(
        theme: withTestFonts(buildLightTheme()),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

void main() {
  test('a hit shows the words around the match, cut before it', () {
    expect(tavernSearchSnippet('She says: go\nThe cellar have a look.', 'The cellar'), ('She says: go ', 'The cellar', ' have a look.'));
    final (before, match, after) = tavernSearchSnippet('${'rain' * 30}The cellar', 'The cellar');
    expect(before, '…${'rain' * 5}');
    expect((match, after), ('The cellar', ''));
    // Letters regardless of case; the match as written.
    expect(tavernSearchSnippet('Go to the Cellar.', 'cellar').$2, 'Cellar');
    // Matched by the speaker's name: the start of the text.
    expect(tavernSearchSnippet('「进来吧。」', 'Lin Wan'), ('「进来吧。」', '', ''));
  });

  test('a body hit keeps its highlight when repeated spaces are shown on one line', () {
    expect(tavernSearchSnippet('The showA Bthe curtain falls', 'A B'), ('The show', 'A B', 'the curtain falls'));
    expect(tavernSearchSnippet('  The show\nA   B\tthe curtain falls  ', 'A   B'), ('The show ', 'A B', ' the curtain falls'));
  });

  test('only the literal occurrence is highlighted across lines', () {
    expect(tavernSearchSnippet('A City\nDistrict B is on the left; should go to A City District B on the right', 'A City District B'), ('… left; should go to ', 'A City District B', ' on the right'));
  });

  test('a speaker-only hit does not highlight a Unicode case variant in the body', () {
    expect(tavernSearchSnippet('MÖWE flies past the window.', 'möwe'), ('MÖWE flies past the window.', '', ''));
    expect(tavernSearchSnippet('MÖWE flies past the window.', 'mÖwe'), ('', 'MÖWE', ' flies past the window.'));
  });

  test('cutting the lead-in keeps a whole emoji at the boundary', () {
    final tail = 'r' * 19;
    expect(tavernSearchSnippet('Before🌊$tail🌟arrived', '🌟'), ('…🌊$tail', '🌟', 'arrived'));
  });

  testWidgets('a word finds every message with it, newest first, and says how many', (tester) async {
    final (tavern, chat) = await _chat(tester);
    await _pump(tester, tavern, TavernSearchPage(chatId: chat));
    expect(find.textContaining('all branches'), findsOneWidget);

    await _type(tester, '地下室');
    expect(find.text('3 found, newest first'), findsOneWidget);
    final hits = find.byWidgetPredicate((w) => '${w.key}'.contains('tavern-chat-search-hit-'));
    expect(hits, findsNWidgets(3));
    // Your question, second newest, with the match marked in it.
    expect(find.descendant(of: hits.at(1), matching: find.textContaining('在哪', findRichText: true)), findsOneWidget);
  });

  testWidgets('nothing found says so; cleared, the page is as it opened', (tester) async {
    final (tavern, chat) = await _chat(tester);
    await _pump(tester, tavern, TavernSearchPage(chatId: chat));
    await _type(tester, '码头');
    expect(find.text('Nothing found for “码头”'), findsOneWidget);
    await _type(tester, '');
    expect(find.textContaining('all branches'), findsOneWidget);
  });

  testWidgets('a hit opens whole, and copies', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final (tavern, chat) = await _chat(tester);
    await _pump(tester, tavern, TavernSearchPage(chatId: chat));
    await _type(tester, '地下室');
    await tester.tap(find.byWidgetPredicate((w) => '${w.key}'.contains('tavern-chat-search-hit-')).at(1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-chat-search-whole')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tavern-chat-search-copy')));
    await tester.pumpAndSettle();
    expect(copied, ['地下室在哪?']);
    expect(find.text('Copied'), findsOneWidget);
  });

  testWidgets('a hit opens the same message after a preceding alternative is removed', (tester) async {
    final tavern = PreviewTavern(tick: Duration.zero);
    final chat = (await tester.runAsync(() => tavern.createChat('sample-innkeeper')))!;
    final root = (await tavern.path(chat)).last.nodeId;
    final previous = await tavern.sendOnly(chat, 'older alternative');
    await tavern.selectNode(chat, root);
    final target = await tavern.sendOnly(chat, 'search target');
    await tavern.selectNode(chat, root);
    await tavern.sendOnly(chat, 'later alternative');

    const home = SizedBox(key: ValueKey('search-home'));
    await _pump(tester, tavern, home);
    unawaited(Navigator.of(tester.element(find.byWidget(home))).push(TavernSearchPage.route(chat)));
    await tester.pumpAndSettle();
    await _type(tester, 'search target');
    await tester.tap(find.byKey(ValueKey('tavern-chat-search-hit-${target.nodeId}')));
    await tester.pumpAndSettle();
    await tavern.deleteMessage(chat, previous.nodeId);
    await tester.tap(find.byKey(const ValueKey('tavern-chat-search-go')));
    await tester.pumpAndSettle();
    expect((await tavern.path(chat)).last.nodeId, target.nodeId);
  });

  for (final action in ['back', 'cover', 'stay']) {
    testWidgets('a delayed search jump respects navigation: $action', (tester) async {
      final tavern = _DelayedSelection();
      final chat = await tavern.createChat('sample-innkeeper');
      final hit = await tavern.sendOnly(chat, 'search target');
      const home = SizedBox(key: ValueKey('lobby'));
      await _pump(tester, tavern, home);
      final context = tester.element(find.byWidget(home));
      final navigator = Navigator.of(context);
      final container = ProviderScope.containerOf(context, listen: false);
      final chatRoute = MaterialPageRoute<void>(builder: (_) => const Scaffold());
      final searchRoute = TavernSearchPage.route(chat);
      unawaited(navigator.push(chatRoute));
      unawaited(navigator.push(searchRoute));
      await tester.pumpAndSettle();
      await _type(tester, 'search target');
      await tester.tap(find.byKey(ValueKey('tavern-chat-search-hit-${hit.nodeId}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tavern-chat-search-go')));
      await tester.pumpAndSettle();
      expect(tavern.selected.isCompleted, isTrue);
      expect(searchRoute.isCurrent, isTrue);

      var visible = chatRoute;
      if (action == 'back') navigator.pop();
      if (action == 'cover') {
        visible = MaterialPageRoute<void>(builder: (_) => const Scaffold());
        unawaited(navigator.push(visible));
      }
      await tester.pumpAndSettle();
      tavern.release.complete();
      await tester.pumpAndSettle();
      expect((visible.isCurrent, container.read(tavernJumpProvider(chat))),
          (true, action == 'stay' ? hit.nodeId : null));
    });
  }

  testWidgets('Stage › This session opens the search', (tester) async {
    final (tavern, chat) = await _chat(tester);
    await _pump(tester, tavern, TavernChatPage(chatId: chat));
    await tester.tap(find.byKey(const ValueKey('bot-action')));
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('tavern-chat-search'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(TavernSearchPage), findsOneWidget);
  });
}
