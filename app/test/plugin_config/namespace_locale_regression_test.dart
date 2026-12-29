import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/plugins/native/native_state.dart' show nativeLocaleProvider;
import 'package:kh_app/plugins/seams/seams.dart';
import 'package:kh_app/runtime/runtime_state.dart';
import 'package:kh_app/state/android_features.dart';
import 'package:kh_app/state/ask_ai.dart' show guidePageReaderProvider;
import 'package:kh_app/state/engine_settings_state.dart';
import 'package:kh_app/state/hosts_state.dart';
import 'package:kh_app/state/plugin_config/plugin_config_state.dart';
import 'package:kh_app/state/sessions_state.dart' show CurrentSessionController, currentSessionProvider;
import 'package:kh_app/state/settings_state.dart';
import 'package:kh_app/state/plugins_state.dart';
import 'package:kh_app/ui/common/list_page_row.dart';
import 'package:kh_app/ui/engine_settings/engine_settings_page.dart';
import 'package:kh_app/ui/engine_settings/schema_form.dart' show EngineFormScaffold;
import 'package:kh_app/ui/features/feature_catalog.dart' show featureSectionsProvider;
import 'package:kh_app/ui/settings/search/settings_search_page.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:kh_client/kh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../phone/support.dart' show FixedActiveHost, FixedHosts;
import '../shell/golden_harness.dart' show FakeRuntime, FakeSettings, runningStatus;

class _Installed extends InstalledPluginsController {
  _Installed(this.bundles);

  final List<PluginBundle> bundles;

  @override
  Future<List<PluginBundle>?> build() async => bundles;
}

class _Settings extends EngineSettingsController {
  _Settings(this.settings);

  final EngineSettings settings;

  @override
  Future<EngineSettings?> build() async => settings;
}

class _NoSettings extends EngineSettingsController {
  @override
  Future<EngineSettings?> build() async => null;
}

class _NoSession extends CurrentSessionController {
  @override
  String? build() => null;
}

SettingsNamespaceView _view(String ns) => SettingsNamespaceView.fromJson({
  'ns': ns,
  'schema': {
    'type': 'object',
    'dict': {
      'enabled': {'type': 'boolean'},
    },
  },
  'value': {'enabled': true},
  'revision': 1,
});

EngineSettings _settings(String ns) => EngineSettings(namespaces: {ns: _view(ns)});

PluginBundle _bundle(List<String> rows) => PluginBundle.fromJson({
  'name': 'plugin',
  'enabled': true,
  'installed': true,
  'source': 'plugin@1.0.0',
  'rows': [
    for (final row in rows) {'rowId': row, 'moduleName': 'plugin'},
  ],
});

Widget _japaneseApp(Widget home, {List<Override> overrides = const [], ProviderContainer? container}) {
  final app = MaterialApp(
    locale: AppLocale.ja,
    supportedLocales: AppLocale.supported,
    localizationsDelegates: L10n.localizationsDelegates,
    theme: buildLightTheme(),
    home: home,
  );
  return container == null
      ? ProviderScope(overrides: overrides, child: app)
      : UncontrolledProviderScope(container: container, child: app);
}

List<Override> _searchOverrides(PluginBundle bundle) => [
  activeHostProvider.overrideWith(() => FixedActiveHost(HostRef.local)),
  hostsProvider.overrideWith(FixedHosts.new),
  localRuntimeProvider.overrideWith(() => FakeRuntime(const LocalRuntimeState(loaded: true, status: runningStatus))),
  settingsProvider.overrideWith(() => FakeSettings(const AppSettings(loaded: true))),
  guidePageReaderProvider.overrideWithValue((asset) async => '# 設定'),
  featureSectionsProvider.overrideWithValue(const []),
  currentSessionProvider.overrideWith(_NoSession.new),
  androidSystemFeaturesProvider.overrideWithValue(true),
  operatingSystemProvider.overrideWithValue('android'),
  engineSettingsProvider.overrideWith(() => _Settings(_settings('plugin-market'))),
  installedPluginsProvider.overrideWith(() => _Installed([bundle])),
  pluginConfigScopeProvider.overrideWithValue(PluginConfigScope.of([bundle])),
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('SchemaConfigSeat uses the native locale when a row has no title', (tester) async {
    AppLocale.use(AppLocale.en);
    addTearDown(() => AppLocale.use(AppLocale.en));
    final inventory = SeatInventory(
      packages: {
        'plugin': const PluginClientInfo(
          package: 'plugin',
          rowIds: ['web', 'ui-settings'],
          configNamespaces: ['web', 'ui-settings'],
        ),
      },
    );

    await tester.pumpWidget(
      _japaneseApp(
        Scaffold(
          body: SchemaConfigSeat(
            occupant: const SlotOccupant(slot: Slots.bundleConfig, package: 'plugin', cell: 'plugin'),
            placement: SeatPlacement.row,
          ),
        ),
        overrides: [
          seatInventoryProvider.overrideWithValue(inventory),
          installedPluginsProvider.overrideWith(
            () => _Installed([
              _bundle(['web', 'ui-settings']),
            ]),
          ),
          nativeLocaleProvider.overrideWithValue('ja'),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ウェブ検索'), findsOneWidget);
    expect(find.text('一般設定'), findsOneWidget);
    expect(find.text('Web search'), findsNothing);
    expect(find.text('General'), findsNothing);
  });

  testWidgets('settings search uses active and English catalogs for plugin forms', (tester) async {
    AppLocale.use(AppLocale.en);
    addTearDown(() => AppLocale.use(AppLocale.en));
    final bundle = _bundle(['plugin-market']);
    final container = ProviderContainer(overrides: _searchOverrides(bundle));
    addTearDown(container.dispose);
    await container.read(engineSettingsProvider.future);
    await container.read(installedPluginsProvider.future);
    await tester.pumpWidget(_japaneseApp(const SettingsSearchPage(), container: container));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'プラグインマーケット索引');
    await tester.pumpAndSettle();
    final rows = find.descendant(of: find.byType(ListPageCard), matching: find.byType(ListPageRow));
    expect(rows, findsOneWidget);
    expect(find.descendant(of: rows, matching: find.text('プラグインマーケット索引')), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Plugin market indexes');
    await tester.pumpAndSettle();
    expect(rows, findsOneWidget);
    expect(find.descendant(of: rows, matching: find.text('プラグインマーケット索引')), findsOneWidget);
  });

  testWidgets('EngineSettingsPage uses the context locale for its fallback title', (tester) async {
    AppLocale.use(AppLocale.en);
    addTearDown(() => AppLocale.use(AppLocale.en));
    await tester.pumpWidget(
      _japaneseApp(
        const EngineSettingsPage(ns: 'web'),
        overrides: [engineSettingsProvider.overrideWith(_NoSettings.new)],
      ),
    );
    await tester.pump();

    expect(tester.widget<EngineFormScaffold>(find.byType(EngineFormScaffold)).title, 'ウェブ検索');
  });
}
