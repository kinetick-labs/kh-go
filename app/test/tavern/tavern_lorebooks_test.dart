import 'dart:convert';
import 'dart:typed_data';

import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/tavern/tavern_chat_files.dart';
import 'package:dsh_app/ui/tavern/tavern_lorebooks_page.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_tavern/dsh_tavern.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

/// An ST world file: entries by uid.
final _world = jsonEncode({
  'entries': {
    '0': {
      'uid': 0,
      'key': ['Rain Town'],
      'content': 'It rained in town for three days.',
    },
    '1': {
      'uid': 1,
      'key': ['Basement'],
      'content': 'The basement is locked.',
    },
  },
});

TavernChatFile _file(String name, String text) =>
    TavernChatFile(fileName: name, bytes: Uint8List.fromList(utf8.encode(text)));

Future<List<List<TavernChatFile>>> _open(
  WidgetTester tester,
  PreviewTavern tavern, {
  List<TavernChatFile> picked = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final shared = <List<TavernChatFile>>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tavernProvider.overrideWith((ref) => tavern),
        tavernChatPickerProvider.overrideWithValue(() async => picked),
        tavernChatSinkProvider.overrideWithValue((files) async => shared.add(files)),
      ],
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
  return shared;
}

Future<void> _import(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('tavern-lorebook-import')));
  await tester.pumpAndSettle();
}

Future<void> _act(WidgetTester tester, String id, String action) async {
  await tester.tap(find.byKey(ValueKey('tavern-lorebook-$id')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(action));
  await tester.pumpAndSettle();
}

Future<List<Object?>?> _global(PreviewTavern tavern) async =>
    ((await tavern.readSettings())['lorebooks'] as Map<String, Object?>?)?['global'] as List<Object?>?;

void main() {
  testWidgets('with none yet, the page says what imports and where a card\'s own lives', (tester) async {
    await _open(tester, PreviewTavern(tick: Duration.zero));
    expect(find.byKey(const ValueKey('tavern-lorebooks-empty')), findsOneWidget);
  });

  testWidgets('an ST lorebook imports named after its file, with its entries counted', (tester) async {
    final tavern = PreviewTavern(tick: Duration.zero);
    await _open(tester, tavern, picked: [_file('Rain Town.json', _world)]);
    await _import(tester);
    final books = await tavern.listLorebooks();
    expect(books.single.name, 'Rain Town');
    expect(find.text('Imported "Rain Town", 2 items'), findsOneWidget);
    expect(find.text('2 items'), findsOneWidget);
  });

  testWidgets('a lorebook is used in every chat, then not; exported as it is', (tester) async {
    final tavern = PreviewTavern(tick: Duration.zero);
    final shared = await _open(tester, tavern, picked: [_file('Rain Town.json', _world)]);
    await _import(tester);
    final id = (await tavern.listLorebooks()).single.id;
    final row = find.byKey(ValueKey('tavern-lorebook-$id'));

    await _act(tester, id, 'Applies to all conversations');
    expect(await _global(tavern), [id]);
    expect(find.descendant(of: row, matching: find.text('Global')), findsOneWidget);

    await _act(tester, id, 'No longer applies to all conversations');
    expect(await _global(tavern), isEmpty);
    expect(find.descendant(of: row, matching: find.text('Global')), findsNothing);

    await _act(tester, id, 'Export world book');
    expect(shared.single.single.fileName, 'Rain Town.json');
    expect(utf8.decode(shared.single.single.bytes), contains('Basement is locked'));
  });

  testWidgets('deleting asks first, and takes it out of every chat too', (tester) async {
    final tavern = PreviewTavern(tick: Duration.zero);
    await _open(tester, tavern, picked: [_file('Rain Town.json', _world)]);
    await _import(tester);
    final id = (await tavern.listLorebooks()).single.id;
    await _act(tester, id, 'Applies to all conversations');

    await _act(tester, id, 'Delete world book');
    expect(find.text('Delete worldbook "Rain Town"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(await tavern.listLorebooks(), isEmpty);
    expect(await _global(tavern), isEmpty);
  });

  testWidgets('a file that is not a lorebook says it could not be imported', (tester) async {
    final tavern = PreviewTavern(tick: Duration.zero);
    await _open(tester, tavern, picked: [_file('Preset.json', '{"temperature": 1}')]);
    await _import(tester);
    expect(await tavern.listLorebooks(), isEmpty);
    expect(find.textContaining('Import failed'), findsOneWidget);
  });
}
