// Settings search: what a query finds and in what order, in Spanish and
// English alike; the page around it (common words, recent searches, a result
// opening its page at the row, a row that isn't there right now, Ask AI when
// nothing matched and not in web mode, what only Android has on HarmonyOS); and
// the two ways in (the hub's capsule, ⚙ held down in the drawer).

import 'package:kh_app/l10n/gen/app_localizations_es.dart';
import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/runtime/runtime_state.dart';
import 'package:kh_app/state/android_features.dart';
import 'package:kh_app/state/ask_ai.dart';
import 'package:kh_app/state/compose_inbox.dart';
import 'package:kh_app/state/hosts_state.dart';
import 'package:kh_app/state/settings_state.dart';
import 'package:kh_app/ui/features/feature_catalog.dart';
import 'package:kh_app/ui/settings/index/spot_anchor.dart';
import 'package:kh_app/ui/settings/index/spots.dart';
import 'package:kh_app/ui/settings/search/settings_search.dart';
import 'package:kh_app/ui/settings/search/settings_search_page.dart';
import 'package:kh_app/ui/settings/settings_screen.dart';
import 'package:kh_app/ui/shell/sessions_drawer.dart' show IdentityBar;
import 'package:kh_app/ui/common/list_page_row.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../phone/support.dart' show FixedActiveHost, FixedHosts;
import '../../shell/golden_harness.dart';

final _es = lookupL10n(AppLocale.es);
final _en = lookupL10n(AppLocale.en);

List<SearchHit> _search(String q) =>
    searchSettings(q, spots: SettingsIndex.spots, features: featureSections, active: _es, en: _en);

List<String> _ids(String q) => [for (final h in _search(q)) h.spot?.id ?? 'feature:${h.feature!.id}'];

List<Override> _overrides({HostRef host = HostRef.local}) => [
  activeHostProvider.overrideWith(() => FixedActiveHost(host)),
  hostsProvider.overrideWith(FixedHosts.new),
  localRuntimeProvider.overrideWith(() => FakeRuntime(const LocalRuntimeState(loaded: true, status: runningStatus))),
  settingsProvider.overrideWith(() => FakeSettings(const AppSettings(loaded: true))),
  guidePageReaderProvider.overrideWithValue((asset) async => '# 设置'),
];

Future<void> _pumpSearch(WidgetTester tester, {List<Override>? overrides}) async {
  usePhoneSurface(tester);
  await tester.pumpWidget(
    goldenApp(home: const SettingsSearchPage(), brightness: Brightness.light, overrides: overrides ?? _overrides()),
  );
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('matching', () {
    test('a catalog resolves its words once across query edits', () {
      var titles = 0;
      var keywords = 0;
      final spot = SettingSpot(
        'counted',
        page: SettingsPageId.about,
        title: (_) {
          titles++;
          return 'Alpha';
        },
        keywords: (_) {
          keywords++;
          return 'First, primero';
        },
      );
      final index = SettingsSearchIndex(spots: [spot], features: const [], active: _es, en: _en);
      expect((titles, keywords), (2, 2));
      for (final query in ['a', 'al', 'alpha', 'first', 'primero']) {
        expect(index.search(query).single.spot, same(spot));
      }
      expect(index.search('missing'), isEmpty);
      expect((titles, keywords), (2, 2));
      expect(index.search('First').single.synonym, 'First');
    });

    test('iOS search keeps the available PiP setting and filters unsupported renderer controls', () {
      List<String?> ids(String query) => [
        for (final hit in searchSettings(
          query,
          spots: SettingsIndex.spots,
          features: const [],
          en: _en,
          androidFeatures: false,
          ios: true,
        ))
          hit.spot?.id,
      ];
      expect(ids('floating pet'), contains(Spots.petOutsideApp.id));
      expect(ids('when to show'), contains(Spots.petDisplayWhen.id));
      expect(ids('fade'), isNot(contains(Spots.petOverlayFade.id)));
    });

    test('Android system commands find the phone page, not the engine shell', () {
      final androidShell = SettingsIndex.entry(SettingsPageId.phoneAndroidShell);
      for (final query in ['Android Shell', 'system-command', 'Separate system-command channel']) {
        expect(_search(query).first.spot, androidShell, reason: query);
      }
      expect(_search('bash').first.spot, SettingsIndex.entry(SettingsPageId.shell));
    });

    test('always allow finds the always-allow page', () {
      final alwaysAllow = SettingsIndex.entry(SettingsPageId.phoneAlwaysAllow);
      for (final query in ['Permitir siempre', 'Send content to the apps you pick without asking']) {
        expect(_ids(query).first, alwaysAllow.id, reason: query);
      }
      final synonymHit = _search('sin preguntar').singleWhere((hit) => hit.spot == alwaysAllow);
      expect(synonymHit.match.bySynonym, isTrue);
      expect(synonymHit.synonym, _es.phoneAlwaysAllowSwitchHint);
      expect(_ids('sin preguntar'), isNot(contains(SettingsIndex.entry(SettingsPageId.permission).id)));
      expect(_ids('no preguntar'), contains(SettingsIndex.entry(SettingsPageId.permission).id));
    });

    test('lower case, full width folded, diacritics folded, spaces dropped', () {
      expect(normalizeQuery('ＡＰＩ　Key'), 'apikey');
      expect(normalizeQuery(' Dark  Mode '), 'darkmode');
      expect(normalizeQuery('深 色'), '深色');
      expect(normalizeQuery('Configuración'), 'configuracion');
      expect(normalizeQuery('Español'), 'espanol');
      expect(normalizeQuery('Búsqueda'), 'busqueda');
      expect(normalizeQuery('Pingüino'), 'pinguino');
      expect(normalizeQuery('Configuracio\u0301n'), 'configuracion');
      expect(normalizeQuery('Ещё'), 'еще');
    });

    test('diacritic-folded search matches accented Spanish titles and active catalog', () {
      final spot = SettingSpot(
        'es-spot',
        page: SettingsPageId.about,
        title: (l) => l.localeName == 'es' ? 'Configuración en Español' : 'Settings',
        keywords: (l) => l.localeName == 'es' ? 'Búsqueda, Idioma' : 'Search',
      );
      final fakeEs = _FakeEsL10n();
      final index = SettingsSearchIndex(spots: [spot], features: const [], active: fakeEs, en: _en);
      expect(index.search('configuracion').single.spot, same(spot));
      expect(index.search('espanol').single.spot, same(spot));
      expect(index.search('busqueda').single.spot, same(spot));
      expect(index.search('settings').single.spot, same(spot));
    });

    test('Spanish and English dark-mode queries both find Appearance first', () {
      expect(_ids('oscuro').first, Spots.darkMode.id);
      expect(_ids('dark').first, Spots.darkMode.id);
      expect(_ids('Dark mode').first, Spots.darkMode.id);
    });

    test('usage-stats and analytics no longer lead to a settings row', () {
      expect(SettingsIndex.spots.map((s) => s.id), isNot(contains('usage-stats')));
      for (final q in ['estadísticas', 'datos de uso', 'analytics', 'usage stats', 'telemetry']) {
        expect(_ids(q), isNot(contains('usage-stats')), reason: q);
      }
      for (final q in ['privacidad', 'privacy']) {
        expect(_ids(q), contains('page:privacy'), reason: q);
      }
    });

    test('Spanish and English background queries find Background running', () {
      final hit = _search('mantener activo').first;
      expect(hit.spot, SettingsIndex.entry(SettingsPageId.background));
      expect(hit.synonym, 'mantener activo');
      expect(_search('segundo plano').first.spot, SettingsIndex.entry(SettingsPageId.background));
      final title = _search('Ejecución en segundo plano').first;
      expect(title.spot, SettingsIndex.entry(SettingsPageId.background));
      expect(title.synonym, isNull);
    });

    test('renamed pages answer to their old names', () {
      for (final (old, page) in [
        ('proveedores de modelos', SettingsPageId.models),
        ('ajustes del motor', SettingsPageId.engineParams),
        ('dictado', SettingsPageId.voice),
        ('modo web', SettingsPageId.interface),
      ]) {
        final hit = _search(old).singleWhere((hit) => hit.spot == SettingsIndex.entry(page));
        expect(hit.match.bySynonym, isTrue, reason: old);
        expect(hit.synonym, isNotNull, reason: old);
      }
      expect(_ids('engine'), contains(SettingsIndex.entry(SettingsPageId.engine).id));
    });

    test('Spanish and English permission queries find Permissions', () {
      final permission = SettingsIndex.entry(SettingsPageId.permission).id;
      expect(_ids('no preguntar'), contains(permission));
      expect(_ids('Auto-run commands'), contains(permission));
      expect(_ids('ejecutar comandos automáticamente').first, permission);
    });

    test('「api key」 finds the account and web search', () {
      final ids = _ids('api key');
      expect(ids, contains(SettingsIndex.entry(SettingsPageId.account).id));
      expect(ids, contains(Spots.webSearchKey.id));
    });

    test('Spanish and English pet queries find the pets page first', () {
      expect(_ids('mascota').first, SettingsIndex.entry(SettingsPageId.pets).id);
      expect(_ids('pets').first, SettingsIndex.entry(SettingsPageId.pets).id);
    });

    test('a title beats a synonym, a synonym the path; frequent wins a tie', () {
      final hits = _search('notificaciones');
      expect(hits.first.match, SearchMatch.titleExact);
      for (final (a, b) in [for (var i = 1; i < hits.length; i++) (hits[i - 1], hits[i])]) {
        expect(a.score, greaterThanOrEqualTo(b.score));
      }
    });

    test('全部功能 cards are searched too, but not the ones that open a settings page', () {
      expect(_ids('Automation'), contains('feature:schedules'));
      expect(_ids('Automations'), contains('feature:schedules'));
      expect(_ids('Permission').where((id) => id.startsWith('feature:')), isEmpty);
    });

    test('at most twenty, none for an empty query', () {
      expect(_search('Ajustes').length, lessThanOrEqualTo(searchLimit));
      expect(_search('  '), isEmpty);
    });
  });

  group('the page', () {
    testWidgets('feature rows use the context locale for feature and section titles', (tester) async {
      AppLocale.use(AppLocale.en);
      addTearDown(() => AppLocale.use(AppLocale.en));
      usePhoneSurface(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [..._overrides(), featureSectionsProvider.overrideWithValue(featureSections)],
          child: MaterialApp(
            locale: AppLocale.ja,
            supportedLocales: AppLocale.supported,
            localizationsDelegates: L10n.localizationsDelegates,
            theme: buildLightTheme(),
            home: const SettingsSearchPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _type(tester, 'チャットの詳細');

      expect(appL10n.localeName, 'en');
      final row = find.descendant(of: find.byType(ListPageRow), matching: find.text('チャットの詳細'));
      expect(row, findsOneWidget);
      expect(find.text('すべての機能 › 現在のチャット'), findsOneWidget);
      expect(find.text('Chat details'), findsNothing);
      expect(find.text('All features › Current chat'), findsNothing);
    });

    testWidgets('before typing: common words fill the field', (tester) async {
      await _pumpSearch(tester);
      for (final word in SettingsSearchPage.suggestions(_en)) {
        expect(find.text(word), findsOneWidget);
      }
      await tester.tap(find.text('Dark mode'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Appearance'), findsWidgets);
      expect(find.text('Settings › Appearance › Theme'), findsOneWidget);
    });

    testWidgets('a synonym hit names the synonym after the title', (tester) async {
      await _pumpSearch(tester);
      await _type(tester, 'don\'t ask');
      expect(find.textContaining(' · don\'t ask'), findsWidgets);
    });

    testWidgets('a result opens its page at the row, back comes here, and the search is remembered', (tester) async {
      await _pumpSearch(tester);
      await _type(tester, 'Text size');
      await tester.tap(find.text('Chat text size'));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(SpotFocus), findsOneWidget);
      final row = tester.getRect(find.byKey(SpotKey(Spots.chatTextSize.id)));
      expect(row.top, greaterThan(0));
      expect(row.bottom, lessThan(844));
      await tester.pump(const Duration(seconds: 2));

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsSearchPage), findsOneWidget);
      expect(_container(tester).read(recentSearchesProvider), ['Text size']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(RecentSearches.key), ['Text size']);
    });

    testWidgets('recent searches show before typing and fill the field', (tester) async {
      SharedPreferences.setMockInitialValues({
        RecentSearches.key: ['keep alive', 'api key'],
      });
      await _pumpSearch(tester);
      expect(find.text('Recent'), findsOneWidget);
      await tester.tap(find.text('keep alive'));
      await tester.pumpAndSettle();
      expect(find.text('Background running · keep alive'), findsOneWidget);
    });

    testWidgets('a row that isn\'t there right now says why', (tester) async {
      await _pumpSearch(tester, overrides: _overrides(host: const HostRef.ssh('lab')));
      await _type(tester, 'Personal preferences');
      expect(find.text('Available on this phone\'s engine'), findsOneWidget);
    });

    testWidgets('nothing found: 问 AI with the question as typed, into a new chat', (tester) async {
      await _pumpSearch(tester);
      await _type(tester, 'export conversation to PDF');
      expect(find.text('No matching settings'), findsOneWidget);
      await tester.tap(find.text('Ask AI: “export conversation to PDF”'));
      await tester.pumpAndSettle();
      expect(_container(tester).read(composeInboxProvider).single.text, '/dsh-go-guide export conversation to PDF');
    });

    testWidgets('no 问 AI in 网页模式', (tester) async {
      await _pumpSearch(tester, overrides: [..._overrides(), askAiAvailableProvider.overrideWithValue(false)]);
      await _type(tester, 'export conversation to PDF');
      expect(find.text('No matching settings'), findsOneWidget);
      expect(find.textContaining('Ask AI'), findsNothing);
    });

    testWidgets('on HarmonyOS: the launcher icon, launch screen and picture shortcut are all there', (tester) async {
      await _pumpSearch(tester, overrides: [..._overrides(), operatingSystemProvider.overrideWithValue('ohos')]);
      for (final q in [_en.pluginsAppIcon, _en.launchScreenTitle, _en.iconShortcutRow]) {
        await _type(tester, q);
        expect(find.text(q), findsWidgets, reason: q);
        expect(find.text(_en.harmonySearchUnavailable), findsNothing, reason: q);
      }
    });

    testWidgets('on HarmonyOS: what only Android has says so, a typo stays a typo', (tester) async {
      await _pumpSearch(tester, overrides: [..._overrides(), operatingSystemProvider.overrideWithValue('ohos')]);
      for (final q in ['storage', 'accessibility', 'battery optimization']) {
        await _type(tester, q);
        expect(find.text(_en.harmonySearchUnavailable), findsOneWidget, reason: q);
        expect(find.text('No matching settings'), findsNothing, reason: q);
      }
      // 手机操控 by its old name finds what stands in for it there.
      for (final q in ['phone control', 'control phone']) {
        await _type(tester, q);
        expect(find.text(_en.harmonySearchUnavailable), findsNothing, reason: q);
        expect(find.textContaining(_en.systemActionsTitle, findRichText: true), findsWidgets, reason: q);
      }
      await _type(tester, 'export conversation to PDF');
      expect(find.text('No matching settings'), findsOneWidget);
      expect(find.text(_en.harmonySearchUnavailable), findsNothing);
      await _type(tester, 'Background');
      expect(find.text('No matching settings'), findsNothing);
      expect(find.text(_en.harmonySearchUnavailable), findsNothing);
    });

    testWidgets('on HarmonyOS: the progress notification is listed by its own name', (tester) async {
      await _pumpSearch(tester, overrides: [..._overrides(), operatingSystemProvider.overrideWithValue('ohos')]);
      await _type(tester, 'Progress notification');
      expect(find.text(_en.harmonyLiveSwitch), findsOneWidget);
      expect(find.text(_en.liveSettingsSwitch), findsNothing);
    });

    testWidgets('on Android: those words find their pages, and it never says so', (tester) async {
      await _pumpSearch(tester, overrides: [..._overrides(), operatingSystemProvider.overrideWithValue('android')]);
      for (final q in ['storage', 'phone control', 'accessibility', 'battery optimization']) {
        await _type(tester, q);
        expect(find.text('No matching settings'), findsNothing, reason: q);
        expect(find.text(_en.harmonySearchUnavailable), findsNothing, reason: q);
      }
      await _type(tester, 'export conversation to PDF');
      expect(find.text('No matching settings'), findsOneWidget);
      expect(find.text(_en.harmonySearchUnavailable), findsNothing);
    });
  });

  group('ways in', () {
    testWidgets('the hub\'s capsule opens search', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        goldenApp(home: const SettingsScreen(), brightness: Brightness.light, overrides: _overrides()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-search')));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsSearchPage), findsOneWidget);
    });

    testWidgets('⚙ held down in the drawer goes to search; a tap still opens settings', (tester) async {
      var held = 0;
      var tapped = 0;
      await tester.pumpWidget(
        goldenApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: IdentityBar(
                onHost: () {},
                onFeatures: () {},
                onSettings: () => tapped++,
                onSettingsHold: () => held++,
              ),
            ),
          ),
          brightness: Brightness.light,
          overrides: _overrides(),
        ),
      );
      await tester.pumpAndSettle();
      final gear = find.bySemanticsLabel('Settings');
      await tester.longPress(gear);
      await tester.pumpAndSettle();
      expect((held, tapped), (1, 0));
      await tester.tap(gear);
      await tester.pumpAndSettle();
      expect((held, tapped), (1, 1));
    });
  });
}

class _FakeEsL10n extends L10nEs {
  _FakeEsL10n() : super('es');
}
