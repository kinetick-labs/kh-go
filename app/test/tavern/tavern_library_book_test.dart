import 'dart:async';
import 'dart:convert';

import 'package:dsh_app/tavern/tavern_book_entry.dart';
import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/tavern/tavern_library_book_page.dart';
import 'package:dsh_app/ui/tavern/tavern_lorebook_page.dart';
import 'package:dsh_app/ui/tavern/tavern_lorebooks_page.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

/// An ST world file: entries by uid, in ST's own field names.
final _world = jsonEncode({
  'entries': {
    '0': {
      'uid': 0,
      'comment': 'Pier',
      'key': ['Pier'],
      'content': 'There is a small dock east of town.',
      'order': 50,
      'position': 0,
      'disable': false,
    },
    '1': {
      'uid': 1,
      'comment': 'Lighthouse',
      'key': ['Lighthouse'],
      'content': 'The lighthouse has been out for ten years.',
      'order': 100,
      'position': 4,
      'depth': 2,
      'role': 0,
      'probability': 60,
      'useProbability': true,
      'caseSensitive': true,
      'disable': false,
    },
  },
});

Future<(PreviewTavern, String)> _openBook(WidgetTester tester, String text, {String name = 'Rain Town.json'}) async {
  SharedPreferences.setMockInitialValues({});
  final tavern = PreviewTavern(tick: Duration.zero);
  final id = (await tester.runAsync(() => tavern.importLorebook(text, fileName: name)))!.book.id;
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
        home: const TavernLorebooksPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // Library › World book › the book › view entries, edit entries.
  await tester.tap(find.byKey(ValueKey('tavern-lorebook-$id')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('View and edit entries'));
  await tester.pumpAndSettle();
  expect(find.byType(TavernLibraryBookPage), findsOneWidget);
  return (tavern, id);
}

Future<Map<String, Object?>> _raw(WidgetTester tester, PreviewTavern tavern, String id) async =>
    (await tester.runAsync(() => tavern.lorebook(id)))!;

Finder _row(int i) => find.byKey(ValueKey('tavern-library-entry-$i'));

Future<void> _center(WidgetTester tester, Finder target) async {
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.5));
  await tester.pumpAndSettle();
}

void main() {
  group("ST's own entry and the editor's", () {
    test('turn into each other, enabled the other way round from disable', () {
      final card = tavernNativeToCard((jsonDecode(_world) as Map)['entries']['1'] as Map<String, Object?>);
      expect(card['keys'], ['Lighthouse']);
      expect((card['insertion_order'], card['enabled'], card['position']), (100, true, 'after_char'));
      expect(card['extensions'], {
        'position': 4,
        'depth': 2,
        'role': 0,
        'probability': 60,
        'useProbability': true,
        'case_sensitive': true,
      });
      expect(
        tavernCardToNative({
          'keys': ['Boat'],
          'enabled': false,
          'position': 'after_char', // the word goes: the number says it
          'extensions': {'position': 1, 'match_whole_words': false, 'unknown': 1},
        }),
        {
          'key': ['Boat'],
          'disable': true,
          'position': 1,
          'matchWholeWords': false,
        },
      );
      expect(
        tavernMergeEntry(
          {
            'a': 1,
            'extensions': {'x': 1, 'y': 2},
          },
          {
            'extensions': {'y': 3},
          },
        ),
        {
          'a': 1,
          'extensions': {'x': 1, 'y': 3},
        },
      );
    });
  });

  test('entries with equal insertion order keep their source indices in a large book', () async {
    final tavern = PreviewTavern();
    final entries = {
      for (var i = 0; i < 64; i++) 'uid-$i': {'uid': i, 'order': i % 4},
    };
    final imported = await tavern.importLorebook(jsonEncode({'entries': entries}));
    final container = ProviderContainer(overrides: [tavernProvider.overrideWithValue(tavern)]);
    addTearDown(container.dispose);
    final provider = tavernLibraryBookProvider(imported.book.id);
    final sub = container.listen(provider.future, (_, _) {});
    final book = (await sub.read())!;
    expect(book.entries.map((entry) => entry.index), [
      for (final priority in [3, 2, 1, 0])
        for (var i = priority; i < 64; i += 4) i,
    ]);
  });

  testWidgets("a library book in ST's own shape lists, switches, edits and adds entries in that shape", (tester) async {
    final (tavern, id) = await _openBook(tester, _world);
    // Highest order first.
    expect(find.descendant(of: _row(0), matching: find.text('Lighthouse')), findsOneWidget);
    expect(find.descendant(of: _row(1), matching: find.text('Pier')), findsOneWidget);

    // The switch: ST's disable, turned over.
    await tester.tap(find.descendant(of: _row(1), matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect(((await _raw(tester, tavern, id))['entries']! as Map)['0'], containsPair('disable', true));

    // The editor shows ST's own fields as it does a card's, and writes them back in ST's names.
    await tester.tap(find.descendant(of: _row(0), matching: find.text('Lighthouse')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernLorebookEntryPage), findsOneWidget);
    await _center(tester, find.byKey(const ValueKey('tavern-lore-depth')));
    expect(tester.widget<Text>(find.byKey(const ValueKey('tavern-lore-depth-value'))).data, '2');
    await _center(tester, find.byKey(const ValueKey('tavern-lore-chance')));
    expect(tester.widget<Text>(find.byKey(const ValueKey('tavern-lore-chance-value'))).data, '60%');
    await tester.tap(find.byKey(const ValueKey('tavern-lore-chance-up')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('tavern-lore-keys')), matching: find.byType(TextField)),
      'Lighthouse, lighthouse keeper',
    );
    await tester.tap(find.byKey(const ValueKey('tavern-lore-save')));
    await tester.pumpAndSettle();
    final lighthouse = ((await _raw(tester, tavern, id))['entries']! as Map)['1'] as Map<String, Object?>;
    expect(lighthouse['key'], ['Lighthouse', 'Tower keeper']);
    expect((lighthouse['probability'], lighthouse['useProbability'], lighthouse['depth']), (65, true, 2));
    expect(lighthouse.keys, isNot(contains('keys'))); // no card names left behind
    expect(lighthouse.keys, isNot(contains('extensions')));
    expect(lighthouse['content'], 'The lighthouse has been out for ten years.'); // the rest kept

    // A new one: the next uid, in ST's names.
    await tester.tap(find.byKey(const ValueKey('tavern-library-book-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('tavern-lore-keys')), matching: find.byType(TextField)),
      'Inn',
    );
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('tavern-lore-content')), matching: find.byType(TextField)),
      'The inn has only three rooms.',
    );
    await tester.tap(find.byKey(const ValueKey('tavern-lore-save')));
    await tester.pumpAndSettle();
    final added = ((await _raw(tester, tavern, id))['entries']! as Map)['2'] as Map<String, Object?>;
    expect(added['key'], ['Inn']);
    expect((added['uid'], added['disable'], added['content']), (2, false, 'The inn has only three rooms.'));
    expect(find.text('3 items'), findsOneWidget);
  });

  testWidgets('a library book kept as a list edits in place; delete asks, then it goes', (tester) async {
    final (tavern, id) = await _openBook(
      tester,
      jsonEncode({
        'entries': [
          {
            'keys': ['Rain'],
            'content': 'It rained for three days.',
            'insertion_order': 10,
            'enabled': true,
          },
          {
            'keys': ['Wind'],
            'content': 'The wind comes from the sea.',
            'insertion_order': 5,
            'enabled': true,
          },
        ],
      }),
    );
    await tester.tap(find.descendant(of: _row(0), matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    final entries = (await _raw(tester, tavern, id))['entries']! as List;
    expect((entries.first as Map)['enabled'], isFalse);

    await tester.tap(find.descendant(of: _row(1), matching: find.text('Wind')));
    await tester.pumpAndSettle();
    final delete = find.byKey(const ValueKey('tavern-lore-delete'));
    await _center(tester, delete);
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect((await _raw(tester, tavern, id))['entries'], hasLength(1));
    expect(find.text('1 item'), findsOneWidget);
  });
}
