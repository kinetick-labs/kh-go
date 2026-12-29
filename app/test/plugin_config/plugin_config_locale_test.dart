import 'package:kh_app/l10n/gen/app_localizations_ja.dart';
import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/plugins/seams/seams.dart';
import 'package:kh_app/state/engine_settings/namespace_copy.dart';
import 'package:kh_app/state/hosts_state.dart';
import 'package:kh_app/state/plugin_config/plugin_config_state.dart';
import 'package:kh_app/state/plugins_state.dart';
import 'package:kh_app/ui/plugins/config/plugin_config_entries.dart';
import 'package:kh_app/ui/plugins/config/plugin_config_page.dart';
import 'package:kh_app/ui/plugins/seats/plugin_settings_tiles.dart';
import 'package:kh_app/ui/plugins/seats/seat_links.dart';
import 'package:kh_app/ui/engine_settings/schema_form.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:kh_client/kh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

final _ja = L10nJa();

class _EmptyInstalled extends InstalledPluginsController {
  @override
  Future<List<PluginBundle>?> build() async => const [];
}

class _UntitledRowInstalled extends InstalledPluginsController {
  @override
  Future<List<PluginBundle>?> build() async => [
    PluginBundle.fromJson({
      'name': 'plugin',
      'rows': [
        {'rowId': 'web', 'moduleName': 'plugin'},
      ],
    }),
  ];
}

class _Config extends PluginConfigController {
  @override
  Future<PluginConfigState?> build() async =>
      PluginConfigState(forms: const {}, entries: {'web': const PluginConfigEntry('web')});
}

Widget _japaneseApp(Widget home, {List<Override> overrides = const []}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    locale: AppLocale.ja,
    supportedLocales: AppLocale.supported,
    localizationsDelegates: L10n.localizationsDelegates,
    theme: buildLightTheme(),
    home: home,
  ),
);

const _seat = SeatContext(host: HostRef.local, placement: SeatPlacement.row);
const _item = SeatItem.schemaFallback(
  SlotOccupant(slot: Slots.settingsSection, package: 'plugin', cell: 'cell'),
  'web',
);

void main() {
  test('legacy titles use the requested locale instead of the active locale', () {
    final previous = AppLocale.current;
    AppLocale.use(AppLocale.en);
    addTearDown(() => AppLocale.use(previous));

    final bundles = [
      PluginBundle.fromJson({
        'name': 'bundle',
        'rows': [
          {
            'rowId': 'row',
            'moduleName': 'module',
            'meta': {
              'title': {'en': 'English row', 'ja': '日本語の行'},
            },
          },
        ],
      }),
    ];
    final rowState = PluginConfigState(forms: const {}, entries: {'row': const PluginConfigEntry('row')});
    expect(pluginConfigTitle('row', bundles, state: rowState, l10n: _ja), '日本語の行');

    final labelState = PluginConfigState(
      forms: const {},
      entries: {
        'label': PluginConfigEntry('label', label: LocalizedText({'en': 'Host label', 'ja': 'ホストのラベル'})),
      },
    );
    expect(pluginConfigTitle('label', null, state: labelState, l10n: _ja), 'ホストのラベル');

    final namespaceState = PluginConfigState(forms: const {}, entries: {'web': const PluginConfigEntry('web')});
    expect(pluginConfigTitle('web', null, state: namespaceState, l10n: _ja), 'ウェブ検索');
    expect(namespaceTitleFor('web', l10n: _ja), 'ウェブ検索');
    expect(namespaceTitleFor('web'), 'Web search');
  });

  test('owner metadata without a bundle or label uses the requested locale', () {
    final previous = AppLocale.current;
    AppLocale.use(AppLocale.en);
    addTearDown(() => AppLocale.use(previous));

    final state = PluginConfigState(
      forms: const {},
      entries: {'locale': const PluginConfigEntry('locale', owner: 'core')},
    );

    expect(pluginConfigTitle('locale', null, state: state, l10n: _ja), '言語');
    expect(pluginConfigIdName('locale', l10n: _ja), '言語');
    expect(pluginConfigEntryName('locale', null, state: state, l10n: _ja), '言語');
  });

  testWidgets('configNamespace fallbacks use the context locale in both seat widgets', (tester) async {
    final previous = AppLocale.current;
    AppLocale.use(AppLocale.en);
    addTearDown(() => AppLocale.use(previous));
    final overrides = [installedPluginsProvider.overrideWith(() => _UntitledRowInstalled())];

    await tester.pumpWidget(
      _japaneseApp(
        const Scaffold(
          body: PluginSettingsTile(seat: _seat, item: _item),
        ),
        overrides: overrides,
      ),
    );
    expect(tester.widget<SchemaUnsupportedField>(find.byType(SchemaUnsupportedField)).title, 'ウェブ検索');

    await tester.pumpWidget(
      _japaneseApp(
        const Scaffold(
          body: SeatWebLink(seat: _seat, item: _item),
        ),
        overrides: overrides,
      ),
    );
    expect(tester.widget<SchemaUnsupportedField>(find.byType(SchemaUnsupportedField)).title, 'ウェブ検索');
  });

  testWidgets('the legacy page title uses the context locale', (tester) async {
    final previous = AppLocale.current;
    AppLocale.use(AppLocale.en);
    addTearDown(() => AppLocale.use(previous));

    await tester.pumpWidget(
      _japaneseApp(
        const PluginConfigPage(ns: 'web'),
        overrides: [
          installedPluginsProvider.overrideWith(() => _EmptyInstalled()),
          pluginConfigProvider.overrideWith(() => _Config()),
        ],
      ),
    );
    await tester.pump();

    expect(find.text('ウェブ検索'), findsWidgets);
    expect(find.text('Web search'), findsNothing);
  });
}
