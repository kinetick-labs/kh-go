import 'dart:async';

import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/tavern/tavern_character_page.dart';
import 'package:dsh_app/ui/tavern/tavern_lorebook_page.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

Future<PreviewTavern> _open(WidgetTester tester, String characterId) async {
  final tavern = PreviewTavern(tick: const Duration(milliseconds: 1));
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [tavernProvider.overrideWith((ref) => tavern)],
      child: MaterialApp(
        theme: withTestFonts(buildLightTheme()),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: TavernCharacterPage(characterId: characterId),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // On the Config tab.
  await tester.tap(find.descendant(of: find.byKey(const ValueKey('tavern-character-tabs')), matching: find.text('Settings')));
  await tester.pumpAndSettle();
  final row = find.byKey(const ValueKey('tavern-lorebook'));
  await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
  await _center(tester, row);
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(find.byType(TavernLorebookPage), findsOneWidget);
  return tavern;
}

/// Brings [target] to the middle of the page, clear of the glass header.
Future<void> _center(WidgetTester tester, Finder target) async {
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.5));
  await tester.pumpAndSettle();
}

/// The card's book entries as stored, in their own order.
Future<List<Map<String, Object?>>> _entries(PreviewTavern tavern, String id) async => [
  for (final e in (((await tavern.characterFields(id))!['character_book'] as Map?)?['entries'] as List?) ?? const [])
    e as Map<String, Object?>,
];

Finder _input(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField));

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('tavern-lore-save')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the book lists its entries highest order first, each with its keys and a switch', (tester) async {
    await _open(tester, 'sample-innkeeper');
    expect(find.text('Rain Town'), findsWidgets); // the book's own name is the title
    expect(find.text('2 entries'), findsOneWidget);
    // insertion_order 100 before 90.
    expect(
      find.descendant(of: find.byKey(const ValueKey('tavern-lore-0')), matching: find.text('Basement')),
      findsOneWidget,
    );
    expect(find.text('Keywords: basement, wine cellar'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('tavern-lore-1')), matching: find.text('Constant')), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(2));
  });

  testWidgets('a switch turns an entry off in the card', (tester) async {
    final tavern = await _open(tester, 'sample-innkeeper');
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('tavern-lore-0')), matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    final cellar = (await _entries(tavern, 'sample-innkeeper')).firstWhere((e) => '${e['keys']}'.contains('Basement'));
    expect(cellar['enabled'], isFalse);
    expect(cellar['content'], 'The inn’s basement is nominally a wine cellar; only Lin Wan has the key.'); // the rest kept
  });

  testWidgets('an entry opens to edit; only what changed is written', (tester) async {
    final tavern = await _open(tester, 'sample-innkeeper');
    await tester.tap(find.text('Basement').first);
    await tester.pumpAndSettle();
    expect(find.byType(TavernLorebookEntryPage), findsOneWidget);
    expect(find.text('Edit entry'), findsWidgets);

    await tester.enterText(_input('tavern-lore-keys'), 'basement, wine cellar, key');
    await tester.enterText(_input('tavern-lore-content'), 'The basement is locked; the key hangs at Lin Wan’s waist.');
    await _save(tester);
    expect(find.byType(TavernLorebookEntryPage), findsNothing);
    final cellar = (await _entries(tavern, 'sample-innkeeper')).firstWhere((e) => '${e['keys']}'.contains('Key'));
    expect(cellar['keys'], ['Basement', 'Wine cellar', 'Key']);
    expect(cellar['content'], 'The basement is locked; the key hangs at Lin Wan’s waist.');
    expect(cellar['insertion_order'], 100); // untouched
    expect(find.text('Keywords: basement, wine cellar, key'), findsOneWidget);
  });

  testWidgets("an entry’s place goes where the engine reads it, and More holds ST’s other fields", (tester) async {
    final tavern = await _open(tester, 'sample-innkeeper');
    await tester.tap(find.text('Basement').first);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byKey(const ValueKey('tavern-lore-common')), matching: find.text('Common')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('tavern-lore-depth')), findsNothing);

    // At a depth: how far up the chat, and as whom.
    final position = find.byKey(const ValueKey('tavern-lore-position'));
    await _center(tester, position);
    await tester.tap(find.descendant(of: position, matching: find.text('By depth')));
    await tester.pumpAndSettle();
    await _center(tester, find.byKey(const ValueKey('tavern-lore-depth')));
    expect(tester.widget<Text>(find.byKey(const ValueKey('tavern-lore-depth-value'))).data, '4');
    await tester.tap(find.byKey(const ValueKey('tavern-lore-depth-up')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('tavern-lore-role')), matching: find.text('User')));
    await tester.pumpAndSettle();

    // More: how the secondary keys count, the chance, case.
    final logic = find.byKey(const ValueKey('tavern-lore-logic'));
    await _center(tester, logic);
    await tester.tap(find.descendant(of: logic, matching: find.text('Neither')));
    await tester.pumpAndSettle();
    final chance = find.byKey(const ValueKey('tavern-lore-chance'));
    await _center(tester, chance);
    expect(tester.widget<Text>(find.byKey(const ValueKey('tavern-lore-chance-value'))).data, '100%');
    await tester.tap(find.byKey(const ValueKey('tavern-lore-chance-down')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('tavern-lore-chance-value'))).data, '95%');
    final kase = find.byKey(const ValueKey('tavern-lore-case'));
    await _center(tester, kase);
    await tester.tap(find.descendant(of: kase, matching: find.text('Yes')));
    await tester.pumpAndSettle();
    await _save(tester);

    final cellar = (await _entries(tavern, 'sample-innkeeper')).firstWhere((e) => '${e['keys']}'.contains('Basement'));
    final ext = cellar['extensions']! as Map<String, Object?>;
    expect(cellar['position'], 'after_char'); // as ST writes a depth entry
    expect(
      (ext['position'], ext['depth'], ext['role'], ext['selectiveLogic'], ext['probability'], ext['useProbability']),
      (4, 5, 1, 2, 95, true),
    );
    expect(ext['case_sensitive'], isTrue);
    expect(ext.containsKey('match_whole_words'), isFalse); // untouched: not written
    expect(cellar['content'], 'The inn’s basement is nominally a wine cellar; only Lin Wan has the key.');
  });

  testWidgets("a card whose entry keeps ST’s own place moves when Before/After character definition is chosen", (tester) async {
    final tavern = await _open(tester, 'sample-innkeeper');
    // As an ST-made card has it: the place in extensions, at Before examples.
    final index = (await _entries(tavern, 'sample-innkeeper')).indexWhere((e) => '${e['keys']}'.contains('Basement'));
    await tester.runAsync(
      () => tavern.updateCharacterBookEntry('sample-innkeeper', index, {
        'extensions': {'position': 5},
      }),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Basement').first);
    await tester.pumpAndSettle();
    final position = find.byKey(const ValueKey('tavern-lore-position'));
    await _center(tester, position);
    expect(find.descendant(of: position, matching: find.text('Before examples')), findsOneWidget); // its own, shown
    await tester.tap(find.descendant(of: position, matching: find.text('After character definition')));
    await tester.pumpAndSettle();
    await _save(tester);
    final cellar = (await _entries(tavern, 'sample-innkeeper'))[index];
    expect((cellar['extensions']! as Map)['position'], 1);
    expect(cellar.containsKey('position'), isFalse); // the card's own field: after_char before and after, so untouched
  });

  testWidgets('+ adds an entry from an empty form; delete asks, then it goes', (tester) async {
    final tavern = await _open(tester, 'sample-innkeeper');
    await tester.tap(find.byKey(const ValueKey('tavern-lore-add')));
    await tester.pumpAndSettle();
    expect(find.text('New entry'), findsWidgets);
    expect(find.byKey(const ValueKey('tavern-lore-delete')), findsNothing);
    await tester.enterText(_input('tavern-lore-name'), 'Dock');
    await tester.enterText(_input('tavern-lore-keys'), 'dock, boat');
    await tester.enterText(_input('tavern-lore-content'), 'There is a small dock east of town; boats do not run on rainy days.');
    await _save(tester);
    final entries = await _entries(tavern, 'sample-innkeeper');
    expect(entries, hasLength(3));
    expect(entries.last['keys'], ['Dock', 'Boat']);
    expect(entries.last['enabled'], isTrue);
    expect(find.text('3 entries'), findsOneWidget);

    await tester.tap(find.text('Dock').first);
    await tester.pumpAndSettle();
    final delete = find.byKey(const ValueKey('tavern-lore-delete'));
    await _center(tester, delete);
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('Delete entry ’Dock’?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(await _entries(tavern, 'sample-innkeeper'), hasLength(2));
    expect(find.text('2 entries'), findsOneWidget);
  });

  testWidgets('a card without a book starts one here', (tester) async {
    final tavern = await _open(tester, 'sample-navigator');
    expect(find.byKey(const ValueKey('tavern-lore-empty')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tavern-lore-add')));
    await tester.pumpAndSettle();
    await tester.enterText(_input('tavern-lore-keys'), 'Star chart');
    await tester.enterText(_input('tavern-lore-content'), 'Only the navigator can read the star chart on the ship.');
    await _save(tester);
    expect(await _entries(tavern, 'sample-navigator'), hasLength(1));
    expect(find.byKey(const ValueKey('tavern-lore-empty')), findsNothing);
    expect(find.text('1 entry'), findsOneWidget);
  });
}
