import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/tavern/tavern_chat_page.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

/// The chat with the greeting and three lines of yours after it.
Future<(PreviewTavern, String)> _open(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final tavern = PreviewTavern(tick: Duration.zero);
  final chat = (await tester.runAsync(() async {
    final chat = await tavern.createChat('sample-innkeeper');
    for (final line in ['(I push the door open and come in.)', '(I sit by the stove.)', '(I look toward the stairs.)']) {
      await tavern.sendOnly(chat, line);
    }
    return chat;
  }))!;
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
        home: TavernChatPage(chatId: chat),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (tavern, chat);
}

Future<void> _menuOn(WidgetTester tester, String text) async {
  await tester.longPress(find.textContaining(text, findRichText: true).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Branch from here ends the story at that message and keeps the rest; Undo picks the old end', (tester) async {
    final (tavern, chat) = await _open(tester);
    await _menuOn(tester, 'I sit by the stove');
    await tester.tap(find.byKey(const ValueKey('tavern-menu-branchHere')));
    await tester.pumpAndSettle();

    final path = (await tester.runAsync(() => tavern.path(chat)))!;
    expect(path.last.text, '(I sit by the stove.)');
    expect(find.textContaining('I look toward the stairs', findRichText: true), findsNothing);
    // Nothing gone: the old end is still in the tree.
    final tree = (await tester.runAsync(() => tavern.tree(chat)))!;
    expect(tree.map((n) => n.preview), contains('(I look toward the stairs.)'));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((await tester.runAsync(() => tavern.path(chat)))!.last.text, '(I look toward the stairs.)');
    expect(find.textContaining('I look toward the stairs', findRichText: true), findsOneWidget);
  });

  testWidgets('the newest message has nothing after it to branch from', (tester) async {
    await _open(tester);
    await _menuOn(tester, 'I look toward the stairs');
    expect(find.byKey(const ValueKey('tavern-menu-branchHere')), findsNothing);
  });
}
