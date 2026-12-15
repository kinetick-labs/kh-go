import 'dart:convert';

import 'package:dsh_app/tavern/tavern_card_sites.dart';
import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/tavern/tavern_character_page.dart';
import 'package:dsh_app/ui/tavern/tavern_home_page.dart';
import 'package:dsh_app/ui/tavern/tavern_widgets.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_tavern/dsh_tavern.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

/// The preview, accepting a card import.
class _Importing extends PreviewTavern {
  _Importing() : super(tick: const Duration(milliseconds: 1));

  final imported = <({String? fileName, Uint8List bytes})>[];

  @override
  Future<TavernCharacter> importCard(Uint8List bytes, {String? fileName}) async {
    imported.add((fileName: fileName, bytes: bytes));
    return TavernCharacter(id: 'sample-innkeeper', name: 'Lin Wan', importedAt: DateTime.now());
  }
}

Future<List<Uri>> _importLink(
  WidgetTester tester,
  _Importing tavern,
  String link,
  http.Response Function(Uri url) answer,
) async {
  final asked = <Uri>[];
  // An empty clipboard, answered at once.
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => call.method == 'Clipboard.getData' ? <String, Object?>{'text': ''} : null,
  );
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tavernProvider.overrideWith((ref) => tavern),
        tavernHttpClientProvider.overrideWithValue(
          MockClient((request) async {
            asked.add(request.url);
            return answer(request.url);
          }),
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
  await tester.tap(find.byKey(const ValueKey('tavern-import')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('tavern-import-link')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('tavern-link-field')), link);
  await tester.tap(find.byKey(const ValueKey('tavern-link-go')));
  await tester.pumpAndSettle();
  return asked;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final card = utf8.encode(
    jsonEncode({
      'spec': 'chara_card_v3',
      'data': {'name': 'Lin Wan'},
    }),
  );

  testWidgets('a link to a card file downloads, imports and opens the card', (tester) async {
    final tavern = _Importing();
    final asked = await _importLink(
      tester,
      tavern,
      'https://example.com/cards/innkeeper.json',
      (_) => http.Response.bytes(card, 200, headers: {'content-type': 'application/json'}),
    );

    expect(asked.single.toString(), 'https://example.com/cards/innkeeper.json');
    expect(tavern.imported.single.fileName, 'innkeeper.json');
    expect(tavern.imported.single.bytes, card);
    expect(find.byType(TavernCharacterPage), findsOneWidget);
  });

  testWidgets('a web page instead of a card file says how to get the file', (tester) async {
    final tavern = _Importing();
    await _importLink(
      tester,
      tavern,
      'https://example.com/characters/innkeeper',
      (_) => http.Response('<html></html>', 200, headers: {'content-type': 'text/html; charset=utf-8'}),
    );
    expect(tavern.imported, isEmpty);
    expect(find.textContaining('That’s a web page, not a card file'), findsOneWidget);
  });

  testWidgets('a failed download says the status', (tester) async {
    final tavern = _Importing();
    await _importLink(tester, tavern, 'https://example.com/missing.png', (_) => http.Response('', 404));
    expect(tavern.imported, isEmpty);
    expect(find.text("Couldn't download it (HTTP 404)"), findsOneWidget);
  });

  testWidgets('something that is not a web address is not fetched', (tester) async {
    final tavern = _Importing();
    final asked = await _importLink(tester, tavern, 'Lin Wan’s card', (_) => http.Response('', 200));
    expect(asked, isEmpty);
    expect(find.text("That isn't a web address"), findsOneWidget);
  });

  test('character pages on Chub and RisuRealm are known; other pages are not', () {
    for (final (link, id) in [
      ('https://chub.ai/characters/someone/lin-wan-1a2b', 'someone/lin-wan-1a2b'),
      ('https://www.chub.ai/characters/someone/lin-wan-1a2b?tab=main', 'someone/lin-wan-1a2b'),
      ('https://venus.chub.ai/characters/someone/lin-wan/', 'someone/lin-wan'),
      ('https://characterhub.org/characters/someone/lin-wan', 'someone/lin-wan'),
      ('https://chub.ai/someone/lin-wan', 'someone/lin-wan'),
    ]) {
      expect(tavernCardSiteOf(Uri.parse(link)), (site: TavernCardSite.chub, id: id), reason: link);
    }
    const risu = '7adb0ed8d81855c820b3506980fb40f054ceef010ff0c4bab73730c0ebe92279';
    expect(tavernCardSiteOf(Uri.parse('https://realm.risuai.net/character/$risu')), (
      site: TavernCardSite.risu,
      id: risu,
    ));
    for (final link in [
      'https://chub.ai/lorebooks/someone/a-book',
      'https://chub.ai/characters/someone',
      'https://chub.ai/search',
      'https://chub.ai/a/b/c',
      'https://realm.risuai.net/',
      'https://realm.risuai.net/character/not-hex!',
      'https://example.com/characters/someone/lin-wan',
      'https://avatars.charhub.io/avatars/someone/lin-wan/chara_card_v2.png',
    ]) {
      expect(tavernCardSiteOf(Uri.parse(link)), isNull, reason: link);
    }
  });

  test("Chub's description of a character becomes a V2 card, fields crossed over", () {
    final card = chubCardOf({
      'name': 'Lin Wan (project name)',
      'topics': ['Inn', 3, 'Rainy Night'],
      'definition': {
        'name': 'Lin Wan',
        'personality': 'Innkeeper, speaks slowly.',
        'tavern_personality': 'Gentle',
        'description': 'Author’s note: slow burn.',
        'first_message': 'The rain is heavy, come in and sit.',
        'example_dialogs': '<START>',
        'scenario': 'The Inn on a Rainy Night',
        'system_prompt': '',
        'post_history_instructions': '',
        'alternate_greetings': ['It’s you again.'],
        'embedded_lorebook': {'entries': <Object?>[]},
        'extensions': {
          'chub': {'id': 1},
        },
      },
    }, creator: 'someone');
    final data = card['data']! as Map<String, Object?>;
    expect(card['spec'], 'chara_card_v2');
    expect(data['name'], 'Lin Wan');
    expect(data['description'], 'Innkeeper, speaks slowly.');
    expect(data['personality'], 'Gentle');
    expect(data['creator_notes'], 'Author’s note: slow burn.');
    expect(data['first_mes'], 'The rain is heavy, come in and sit.');
    expect(data['alternate_greetings'], ['It’s you again.']);
    expect(data['tags'], ['Inn', 'Rainy Night']);
    expect(data['creator'], 'someone');
    expect(data['character_book'], {'entries': <Object?>[]});
  });

  final chubNode = {
    'node': {
      'name': 'Lin Wan',
      'topics': ['Inn'],
      'max_res_url': 'https://avatars.charhub.io/avatars/someone/lin-wan/chara_card_v2.png',
      'definition': {'name': 'Lin Wan', 'personality': 'Innkeeper.', 'first_message': 'Come in and sit.'},
    },
  };
  // 1×1 PNG.
  final picture = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  testWidgets("a Chub page reads the site's card and puts it in the site's picture", (tester) async {
    final tavern = _Importing();
    final asked = await _importLink(
      tester,
      tavern,
      'https://chub.ai/characters/someone/lin-wan',
      (url) => url.host == 'api.chub.ai'
          ? http.Response(jsonEncode(chubNode), 200, headers: {'content-type': 'application/json; charset=utf-8'})
          : http.Response.bytes(picture, 200, headers: {'content-type': 'image/png'}),
    );
    expect(asked.map((u) => u.toString()), [
      'https://api.chub.ai/api/characters/someone/lin-wan?full=true',
      'https://avatars.charhub.io/avatars/someone/lin-wan/chara_card_v2.png',
    ]);
    final imported = tavern.imported.single;
    expect(imported.fileName, 'Lin Wan.png');
    final card = const CardCodec().decode(imported.bytes);
    expect(card.name, 'Lin Wan');
    expect(card.data['description'], 'Innkeeper.');
    expect(card.data['first_mes'], 'Come in and sit.');
    expect(card.png, isNotNull);
    expect(find.byType(TavernCharacterPage), findsOneWidget);
  });

  testWidgets('without its picture the Chub card still comes, as JSON', (tester) async {
    final tavern = _Importing();
    await _importLink(
      tester,
      tavern,
      'https://chub.ai/someone/lin-wan',
      (url) => url.host == 'api.chub.ai'
          ? http.Response.bytes(utf8.encode(jsonEncode(chubNode)), 200)
          : http.Response('', 403),
    );
    expect(tavern.imported.single.fileName, 'Lin Wan.json');
    expect(const CardCodec().decode(tavern.imported.single.bytes).data['description'], 'Innkeeper.');
  });

  testWidgets('a character the site does not have says so; the address may come without https', (tester) async {
    final tavern = _Importing();
    final asked = await _importLink(tester, tavern, 'chub.ai/characters/someone/gone', (_) => http.Response('{}', 404));
    expect(asked.single.toString(), 'https://api.chub.ai/api/characters/someone/gone?full=true');
    expect(tavern.imported, isEmpty);
    expect(find.text('The site has no such character; it may be deleted or private'), findsOneWidget);
  });

  testWidgets("a RisuRealm page downloads the site's PNG card", (tester) async {
    final tavern = _Importing();
    final asked = await _importLink(
      tester,
      tavern,
      'https://realm.risuai.net/character/7adb0ed8-d818-55c8-20b3-506980fb40f0',
      (_) => http.Response.bytes(picture, 200, headers: {'content-type': 'image/png'}),
    );
    expect(
      asked.single.toString(),
      'https://realm.risuai.net/api/v1/download/png-v3/7adb0ed8-d818-55c8-20b3-506980fb40f0?non_commercial=true',
    );
    expect(tavern.imported.single.bytes, picture);
    expect(tavern.imported.single.fileName, '7adb0ed8-d818-55c8-20b3-506980fb40f0.png');
  });
}
