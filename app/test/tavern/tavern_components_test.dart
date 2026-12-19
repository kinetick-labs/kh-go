import 'package:dsh_app/tavern/tavern_components.dart';
import 'package:dsh_app/tavern/tavern_islands.dart';
import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/tavern/tavern_settings.dart';
import 'package:dsh_app/ui/chat/render/markdown_body.dart';
import 'package:dsh_app/ui/tavern/tavern_chat_page.dart';
import 'package:dsh_app/ui/tavern/tavern_component_view.dart';
import 'package:dsh_app/ui/tavern/tavern_island.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

const _letter = '<dsh-letter from="Lin" date="March 7th">It is like seeing you. A &amp; B<br>Do not worry.</dsh-letter>';

Widget _fakeIsland(String html) => SizedBox(key: ValueKey('island:$html'), height: 40);

Widget _app(Widget child, {Brightness brightness = Brightness.light}) => MaterialApp(
  theme: withTestFonts(brightness == Brightness.light ? buildLightTheme() : buildDarkTheme()),
  locale: const Locale('zh', 'CN'),
  supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(16), child: child),
  ),
);

Future<void> _chat(WidgetTester tester, String narration, {Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues({...prefs});
  final tavern = PreviewTavern(tick: Duration.zero);
  final chat = (await tester.runAsync(() => tavern.createChat('sample-innkeeper')))!;
  await tester.runAsync(() => tavern.narrate(chat, narration));
  tester.view.physicalSize = const Size(390, 844) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tavernProvider.overrideWith((ref) => tavern),
        tavernIslandBuilderProvider.overrideWithValue(_fakeIsland),
      ],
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
}

void main() {
  test('component tags are read with their attributes and plain words', () {
    final pieces = tavernSplitComponents('她把信递过来。\n\n$_letter\n\n「收好。」');
    expect(pieces, hasLength(3));
    expect(pieces.first, '她把信递过来。\n\n');
    final letter = pieces[1] as TavernComponent;
    expect(letter.kind, TavernComponentKind.letter);
    expect(letter.attribute(const ['from']), 'Lin');
    expect(letter.attribute(const ['date']), 'March 7th');
    expect(letter.body, 'It is like seeing you. A & B\nDo not worry.');
    expect(pieces.last, '\n\n「收好。」');

    // A bare attribute is there; a self-closing tag has no words.
    final item = tavernSplitComponents('<dsh-item name="bronze key" take>Rusty all over, with deep teeth.</dsh-item>').single as TavernComponent;
    expect(item.kind, TavernComponentKind.item);
    expect(item.has('take'), isTrue);
    expect(item.has('given'), isFalse);
    expect(item.attribute(const ['name']), 'bronze key');
    final game = tavernSplitComponents("<dsh-game id='lockpick' difficulty=3/>").single as TavernComponent;
    expect(game.kind, TavernComponentKind.game);
    expect(game.attributes, {'id': 'lockpick', 'difficulty': '3'});
    expect(game.body, '');

    // A kind not drawn here reads as its words; a tag never closed stays as written.
    expect(tavernSplitComponents('Go<dsh-map> to the northern forest</dsh-map> and take a look'), ['Goto the northern forest and take a look']);
    expect(tavernSplitComponents('<dsh-letter from="Lin">not finished'), ['<dsh-letter from="Lin">not finished']);
    // Blank attributes don't count; the first one with a value does.
    final roll =
        tavernSplitComponents('<dsh-roll skill="" check="Stealth" value="14" target="12" result="success"/>').single
            as TavernComponent;
    expect(roll.attribute(const ['skill', 'check']), 'Stealth');
  });

  test('outside an HTML block a component is a part of its own; inside it, the island keeps it', () {
    final parts = tavernParts('She hands the letter over.\n\n$_letter\n\n「收好。」');
    expect(parts.map((p) => p.runtimeType), [TavernTextPart, TavernComponentPart, TavernTextPart]);
    expect((parts[0] as TavernTextPart).markdown, 'She hands the letter over.');
    expect((parts[2] as TavernTextPart).markdown, '「收好。」');

    // The 。 after a card in the middle of a sentence ends the sentence before it.
    final inline = tavernParts('She hands you <dsh-item name="bronze key">a rusty thing</dsh-item>.');
    expect(inline.map((p) => p.runtimeType), [TavernTextPart, TavernComponentPart]);
    expect((inline.first as TavernTextPart).markdown, 'She hands you.');

    final fenced = tavernParts('```html\n<div>$_letter</div>\n```');
    expect(fenced.single, isA<TavernIslandPart>());
    expect((fenced.single as TavernIslandPart).html, contains('<dsh-letter'));

    // With islands off, components are still cards and the HTML block is text.
    final off = tavernParts('```html\n<div>x</div>\n```\n\n$_letter', islands: false);
    expect(off.map((p) => p.runtimeType), [TavernTextPart, TavernComponentPart]);
    // Nothing to draw: the text as it is, one part.
    expect(tavernParts('She smiled.', islands: false).single, isA<TavernTextPart>());
  });

  test('while a reply is written, its component tags give only their words', () {
    expect(tavernComponentTagsOut('She wrote: $_letter'), 'She wrote: It is like seeing you. A &amp; B<br>Do not worry.');
    expect(tavernComponentTagsOut('She wrote: <dsh-letter from="Lin">seeing your writing'), 'She wrote: seeing your writing');
    expect(tavernComponentTagsOut('She wrote: <dsh-let'), 'She wrote: ');
    expect(tavernComponentTagsOut('She wrote: <dsh-letter from="Lin'), 'She wrote: ');
    expect(tavernComponentTagsOut('a < b, <b>bold</b>'), 'a < b, <b>bold</b>');
  });

  testWidgets('each kind draws as its card', (tester) async {
    Future<void> show(String tag) async {
      final component = tavernSplitComponents(tag).single as TavernComponent;
      await tester.pumpWidget(_app(TavernComponentView(component: component)));
      await tester.pumpAndSettle();
    }

    await show(_letter);
    expect(find.text('A letter from Lin'), findsOneWidget);
    expect(find.text('March 7th'), findsOneWidget);
    expect(find.text('It is like seeing you. A & B\nDo not worry.'), findsOneWidget);
    // Short: nothing to fold.
    expect(find.byKey(const ValueKey('tavern-component-fold')), findsNothing);

    await show('<dsh-item name="bronze key" take>Rusty all over, with deep teeth.</dsh-item>');
    expect(find.text('bronze key'), findsOneWidget);
    expect(find.text('Got'), findsOneWidget);
    expect(find.text('Rusty all over, with deep teeth.'), findsOneWidget);
    await show('<dsh-item name="old map">One corner is burnt.</dsh-item>');
    expect(find.text('Got'), findsNothing);

    await show('<dsh-clue title="footprints">The footprints in the mud point north.</dsh-clue>');
    expect(find.text('footprints'), findsOneWidget);
    await show('<dsh-clue>There are scratches on the windowsill.</dsh-clue>');
    expect(find.text('Clue'), findsOneWidget);

    await show('<dsh-phone from="Lin" time="21:04">Are you there?</dsh-phone>');
    expect(find.text('Message from Lin'), findsOneWidget);
    expect(find.text('21:04'), findsOneWidget);
    expect(find.text('Are you there?'), findsOneWidget);

    await show('<dsh-roll skill="Stealth" value="14" target="12" result="failure">1d20+3</dsh-roll>');
    expect(find.text('Check: Stealth'), findsOneWidget);
    expect(find.text('14 / 12'), findsOneWidget);
    final failed = tester.widget<Text>(find.text('Failure'));
    expect(failed.style?.color, DshColors.of(tester.element(find.text('Failure'))).danger);
    expect(find.text('1d20+3'), findsOneWidget);
    // A result we don't know is shown as written, uncoloured.
    await show('<dsh-roll skill="Persuasion" result="barely passed"/>');
    expect(find.text('barely passed'), findsOneWidget);

    await show('<dsh-notice>Affection +5</dsh-notice>');
    expect(find.text('Affection +5'), findsOneWidget);
    await show('<dsh-game id="lockpick"/>');
    expect(find.textContaining('mini-game'), findsOneWidget);
  });

  testWidgets('a long letter folds past four lines and opens on Expand', (tester) async {
    final long = List.filled(12, 'It is sunny today, the crabapple in the yard has bloomed, and I remembered you said you would come back to see it.').join();
    final component = tavernSplitComponents('<dsh-letter from="林">$long</dsh-letter>').single as TavernComponent;
    await tester.pumpWidget(_app(TavernComponentView(component: component)));
    await tester.pumpAndSettle();
    final folded = tester.getSize(find.text(long)).height;
    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.text(long)).height, greaterThan(folded * 1.4));
    expect(find.text('Show less'), findsOneWidget);
  });

  testWidgets('in the story, a component is a card between the words around it', (tester) async {
    await _chat(tester, 'She hands the letter over.\n\n$_letter\n\n「收好。」');
    expect(find.byKey(const ValueKey('tavern-component-letter')), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is MarkdownBody && w.text.trim() == 'She hands the letter over.'), findsWidgets);
    expect(find.byWidgetPredicate((w) => w is MarkdownBody && w.text.contains('dsh-letter')), findsNothing);
  });

  testWidgets('with web pages in messages off, components still draw', (tester) async {
    await _chat(tester, _letter, prefs: {TavernSettingsController.islandsKey: false});
    expect(find.byKey(const ValueKey('tavern-component-letter')), findsOneWidget);
  });
}
