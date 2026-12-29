// 设置 › 能力 › 图像与视频 (media-generation §5.8, M6 first version): indexed
// with its synonyms, a hub row, the plugin's own form when the host has it,
// 「在此主机上安装」 when it doesn't.

import 'dart:convert';
import 'dart:io';

import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/state/media_generation.dart';
import 'package:kh_app/ui/engine_settings/engine_settings_page.dart' show curatedNamespaces;
import 'package:kh_app/ui/settings/index/spots.dart';
import 'package:kh_app/ui/settings/media_settings_page.dart';
import 'package:kh_app/ui/settings/search/settings_search.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine_settings/support.dart';

final _ja = lookupL10n(AppLocale.ja);
final _en = lookupL10n(AppLocale.en);

void main() {
  test('it sits in Capabilities, after Web search, and opens from dshgo://open/media', () {
    final page = SettingsIndex.page(SettingsPageId.media);
    expect(page.title(_en), 'Images and video');
    expect(page.group!(_en), 'Capabilities');
    expect(SettingsIndex.pageForLink('media')?.id, SettingsPageId.media);
    final hub = SettingsIndex.on(SettingsPageId.hub).where((s) => s.group?.call(_en) == 'Capabilities').map((s) => s.id).toList();
    expect(hub.indexOf('page:media'), hub.indexOf('page:webSearch') + 1);
  });

  for (final word in ['画像生成', 'テキストから画像', '動画生成', 'AIイラスト', '画像作成', '動画作成', 'image generation']) {
    test('search finds it by 「$word」', () {
      final hits = searchSettings(word, spots: SettingsIndex.spots, features: const [], active: _ja, en: _en);
      expect(hits.first.spot?.id, 'page:media', reason: word);
    });
  }

  testWidgets('no plugin on the host: 在此主机上安装', (tester) async {
    final client = await fakeClient(FakeSettingsHost());
    await pumpPage(
      tester,
      const MediaSettingsPage(),
      overrides: [...engineOverrides(client), mediaPluginProvider.overrideWithValue(MediaPluginState.absent)],
    );
    expect(find.text('This host has no image and video plugin yet'), findsOneWidget);
    expect(find.text('Install on this host'), findsOneWidget);
  });

  testWidgets('with the plugin: the curated page, with a word for a missing catalogue', (tester) async {
    final describe = recordedDescribe();
    final namespaces = [
      ...(describe['namespaces']! as List),
      {
        'ns': 'dsh-media',
        'schema': {
          'type': 'object',
          'meta': {},
          'dict': {
            'defaultImageModel': {
              'type': 'string',
              'meta': {'description': 'Default image model', 'default': 'doubao-seedream-5-0-pro'},
            },
          },
        },
        'value': {'defaultImageModel': 'doubao-seedream-5-0-pro', 'catalog': <Object?>[]},
        'revision': 1,
      },
    ];
    final client = await fakeClient(FakeSettingsHost(describe: {...describe, 'namespaces': namespaces}));
    await pumpPage(
      tester,
      const MediaSettingsPage(),
      overrides: [...engineOverrides(client), mediaPluginProvider.overrideWithValue(MediaPluginState.ready)],
    );
    // The plugin's namespace is there but its schema carries no catalogue:
    // the curated page still renders and says why nothing can be added.
    expect(find.text('Images and video'), findsWidgets);
    expect(find.text('Install on this host'), findsNothing);
    expect(find.text(_en.mediaSettingsCatalogMissing), findsOneWidget);
  });

  testWidgets('an instance the host renamed: found by its catalogue, the curated page shown', (tester) async {
    final describe = recordedDescribe();
    final m0 = jsonDecode(File('test/media/fixtures/settings_describe_media_m0.json').readAsStringSync()) as Map;
    final media = Map<String, Object?>.of(((m0['namespaces'] as List).single as Map).cast<String, Object?>())
      ..['ns'] = 'media-lab';
    final client = await fakeClient(
      FakeSettingsHost(
        describe: {
          ...describe,
          'namespaces': [...(describe['namespaces']! as List), media],
        },
      ),
    );
    await pumpPage(
      tester,
      const MediaSettingsPage(),
      overrides: [...engineOverrides(client), mediaPluginProvider.overrideWithValue(MediaPluginState.ready)],
    );
    // The host renamed the namespace; the catalogue finds it and the page
    // shows the service that catalogue carries (0.2.1, no video models).
    expect(find.text('办公室'), findsOneWidget);
    expect(find.text('Images and video'), findsWidgets);
    // The M0 schema has one general default pair, not the 0.3 image/video
    // pairs: the page offers the shape that host has.
    expect(find.text(_en.mediaSettingsDefaultModel), findsOneWidget);
    expect(find.text(_en.mediaSettingsDefaultFooterLegacy), findsOneWidget);
  });

  test('the plugin\'s namespace has this page, not a second generic one', () {
    expect(curatedNamespaces, containsAll(mediaSettingsNamespaces));
  });
}
