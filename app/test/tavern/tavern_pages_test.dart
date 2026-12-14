import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dsh_app/tavern/deferred_tavern.dart';
import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/tavern/tavern_character_page.dart';
import 'package:dsh_app/ui/tavern/tavern_chat_page.dart';
import 'package:dsh_app/ui/tavern/tavern_home_page.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_tavern/dsh_tavern.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

Widget _app() => ProviderScope(
  overrides: [tavernProvider.overrideWith((ref) => PreviewTavern(tick: const Duration(milliseconds: 1)))],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: withTestFonts(buildLightTheme()),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const TavernHomePage(),
  ),
);

/// Lets a preview reply stream to the end.
Future<void> _finishReply(WidgetTester tester) async {
  for (var i = 0; i < 200; i++) {
    await tester.pump(const Duration(milliseconds: 5));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the home lists the characters', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Tavern'), findsWidgets);
    expect(find.text('Lin Wan'), findsOneWidget);
    expect(find.text('Star chart'), findsOneWidget);
    expect(find.byKey(const ValueKey('tavern-continue')), findsNothing);
  });

  testWidgets('start a chat, send a line, swipe to a new reply', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tavern-character-sample-innkeeper')));
    await tester.pumpAndSettle();
    expect(find.text('Opening 1/2'), findsOneWidget);

    // To the middle: scrolled to the top it would sit under the glass header.
    unawaited(Scrollable.ensureVisible(tester.element(find.byKey(const ValueKey('tavern-start'))), alignment: 0.5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tavern-start')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernChatPage), findsOneWidget);
    expect(find.textContaining('The stove is still warm'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'What’s happening outside?');
    await tester.pump();
    await tester.tap(find.byIcon(AppIcons.send));
    await _finishReply(tester);

    expect(find.text('What’s happening outside?'), findsOneWidget);
    expect(find.textContaining('Basement'), findsOneWidget);
    expect(find.text('1/1'), findsNothing); // one version: only ↻

    // Past the last alternative, › writes a new one.
    await tester.tap(find.byKey(const ValueKey('tavern-next')).first);
    await _finishReply(tester);
    expect(find.text('2/2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tavern-prev')).first);
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsNWidgets(2)); // the greeting and the reply
    expect(find.textContaining('Basement'), findsOneWidget);
  });

  testWidgets('swiping the reply sideways steps through its alternatives', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tavern-character-sample-innkeeper')));
    await tester.pumpAndSettle();
    // To the middle: scrolled to the top it would sit under the glass header.
    unawaited(Scrollable.ensureVisible(tester.element(find.byKey(const ValueKey('tavern-start'))), alignment: 0.5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tavern-start')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'What’s happening outside?');
    await tester.pump();
    await tester.tap(find.byIcon(AppIcons.send));
    await _finishReply(tester);
    expect(find.text('1/1'), findsNothing); // one version: only ↻

    // Left past the last alternative writes a new one.
    await tester.drag(find.textContaining('Basement'), const Offset(-200, 0));
    await _finishReply(tester);
    expect(find.text('2/2'), findsOneWidget);

    // Right goes back to the first. The list is newest first: .first is the reply.
    final swipes = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('tavern-swipe-'),
    );
    await tester.drag(swipes.first, const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('Basement'), findsOneWidget);
    expect(find.text('1/2'), findsNWidgets(2)); // the greeting and the reply
  });

  testWidgets('long-press a character to delete it', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.longPress(find.byKey(const ValueKey('tavern-character-sample-navigator')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete character'));
    await tester.pumpAndSettle();
    expect(find.text('Delete ’Star chart’?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Star chart'), findsNothing);
    expect(find.text('Lin Wan'), findsOneWidget);
  });

  testWidgets('search and tags narrow the characters', (tester) async {
    TavernHomePage.searchFrom = 2;
    addTearDown(() => TavernHomePage.searchFrom = 6);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Star');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-character-sample-navigator')), findsOneWidget);
    expect(find.byKey(const ValueKey('tavern-character-sample-innkeeper')), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mystery'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-character-sample-innkeeper')), findsOneWidget);
    expect(find.byKey(const ValueKey('tavern-character-sample-navigator')), findsNothing);

    await tester.enterText(find.byType(TextField), 'No such person');
    await tester.pumpAndSettle();
    expect(find.text('No matching characters'), findsOneWidget);
  });

  testWidgets('tags show on a small shelf, without one every card has', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    // Two characters: no search yet, but the tags that split them.
    expect(find.byKey(const ValueKey('tavern-search')), findsNothing);
    final tags = find.byKey(const ValueKey('tavern-tags'));
    expect(find.descendant(of: tags, matching: find.text('Mystery')), findsOneWidget);
    expect(find.descendant(of: tags, matching: find.text('Sci-fi')), findsOneWidget);
    // Both are Example: choosing it would narrow nothing.
    expect(find.descendant(of: tags, matching: find.text('Example')), findsNothing);

    await tester.tap(find.descendant(of: tags, matching: find.text('Sci-fi')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-character-sample-navigator')), findsOneWidget);
    expect(find.byKey(const ValueKey('tavern-character-sample-innkeeper')), findsNothing);
    await tester.tap(find.descendant(of: tags, matching: find.text('All')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-character-sample-innkeeper')), findsOneWidget);
  });

  testWidgets('a chat to continue shows when it was last touched', (tester) async {
    final tavern = PreviewTavern(tick: const Duration(milliseconds: 1));
    await tavern.createChat('sample-navigator');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tavernProvider.overrideWith((ref) => tavern)],
        child: MaterialApp(
          theme: withTestFonts(buildLightTheme()),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const TavernHomePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-continue')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('tavern-continue')), matching: find.text('Just now')),
      findsOneWidget,
    );
  });

  testWidgets('a tavern that could not open says so, and retry opens it again', (tester) async {
    var opens = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tavernProvider.overrideWith(
            (ref) => ++opens == 1
                ? DeferredTavern(Future<Tavern>.error(StateError('no sqlite')))
                : PreviewTavern(tick: const Duration(milliseconds: 1)),
          ),
        ],
        child: MaterialApp(
          theme: withTestFonts(buildLightTheme()),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const TavernHomePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('tavern-open-failed')), findsOneWidget);
    expect(find.text('Tavern could not open'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(opens, 2);
    expect(find.byKey(const ValueKey('tavern-open-failed')), findsNothing);
    expect(find.text('Lin Wan'), findsOneWidget);
  });

  testWidgets('an empty tavern offers the sample card, and trying it opens the card', (tester) async {
    final tavern = _Importing();
    await tavern.deleteCharacter('sample-innkeeper');
    await tavern.deleteCharacter('sample-navigator');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tavernProvider.overrideWith((ref) => tavern)],
        child: MaterialApp(
          theme: withTestFonts(buildLightTheme()),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const TavernHomePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No characters yet'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tavern-try-sample')));
    await tester.pumpAndSettle();

    expect(tavern.imported.single.fileName, 'sample_innkeeper.json');
    final card = jsonDecode(utf8.decode(tavern.imported.single.bytes)) as Map<String, Object?>;
    expect(card['spec'], 'chara_card_v3');
    expect((card['data']! as Map)['name'], 'Lin Wan');
    expect(find.byType(TavernCharacterPage), findsOneWidget);
  });
}

/// The preview, accepting a card import.
class _Importing extends PreviewTavern {
  _Importing() : super(tick: const Duration(milliseconds: 1));

  final imported = <({String? fileName, Uint8List bytes})>[];

  @override
  Future<TavernCharacter> importCard(Uint8List bytes, {String? fileName}) async {
    imported.add((fileName: fileName, bytes: bytes));
    return TavernCharacter(id: 'imported', name: 'Lin Wan', greetings: const [], importedAt: DateTime.now());
  }
}
