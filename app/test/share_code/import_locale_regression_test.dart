import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/share_code/share_code_state.dart';
import 'package:kh_app/share_code/share_import.dart';
import 'package:kh_app/share_code/share_models.dart';
import 'package:kh_app/share_code/share_net.dart';
import 'package:kh_app/state/connection_state.dart';
import 'package:kh_app/state/hosts_state.dart';
import 'package:kh_app/state/plugins_state.dart';
import 'package:kh_app/state/workshop_dependencies.dart';
import 'package:kh_app/workshop/workshop_models.dart';
import 'package:kh_client/kh_client.dart';
import 'package:kh_app/ui/share_code/import_sheet.dart';
import 'package:kh_app/ui/share_code/plugin_share_sheet.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';
import '../state/workshop_state_support.dart';
import 'support/fake_engine.dart';

const _official = SharedPlugin(name: 'official', source: PluginSourceKind.official);
const _profile = ProfileShare(settings: {'subagent': {'maxDepth': 3}});

HostConnection _host(DshClient client) => HostConnection(
  client: client,
  label: 'host',
  isLocal: true,
  kind: HostKind.local,
);

WorkshopEntry _entry() => WorkshopEntry.fromJson({
  'kind': 'pet',
  'id': 'cat',
  'version': '1.0.0',
  'minApp': '1.0.0',
  'title': {'zh': '小猫', 'en': 'Cat'},
  'author': 'Author',
  'license': 'CC0-1.0',
  'source': 'https://source.example/cat',
  'sha256': 'a' * 64,
  'size': 4,
  'url': '/market/workshop/pet/cat/1.0.0/${'a' * 64}.zip',
  'blockedVersions': <String>[],
});

Widget _japaneseApp(Widget home, {List<Override> overrides = const []}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    theme: withTestFonts(buildLightTheme()),
    locale: AppLocale.ja,
    supportedLocales: AppLocale.supported,
    localizationsDelegates: L10n.localizationsDelegates,
    home: home,
  ),
);

void main() {
  setUp(() => AppLocale.use(AppLocale.en));
  tearDown(() => AppLocale.use(AppLocale.en));

  test('source helper uses an explicit locale and retains the global fallback', () {
    final ja = lookupL10n(AppLocale.ja);

    expect(pluginSourceText(_official, l10n: ja), ja.pluginsDshOfficial);
    expect(pluginSourceText(_official), appL10n.pluginsDshOfficial);
    expect(appL10n.localeName, 'en');
  });

  testWidgets('plugin share sheet uses the context locale for the official source', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ja = lookupL10n(AppLocale.ja);

    await tester.pumpWidget(
      _japaneseApp(
        Scaffold(body: SingleChildScrollView(child: PluginShareSheet(plugin: _official))),
        overrides: [shareNetProvider.overrideWithValue(FakeShareNet())],
      ),
    );
    await tester.pump();

    expect(appL10n.localeName, 'en');
    expect(find.text(ja.pluginsDshOfficial), findsOneWidget);
    expect(find.text(appL10n.pluginsDshOfficial), findsNothing);
    expect(find.text(ja.pluginsSource), findsOneWidget);
    expect(find.text(appL10n.pluginsSource), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('import sheet uses the context locale for the profile summary', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ja = lookupL10n(AppLocale.ja);

    await tester.pumpWidget(
      _japaneseApp(
        Scaffold(body: ShareImportSheet(payload: _profile)),
        overrides: [importTargetsProvider.overrideWithValue(const [])],
      ),
    );
    await tester.pump();

    expect(appL10n.localeName, 'en');
    expect(find.text(ja.pluginsSettingsCount(1)), findsOneWidget);
    expect(find.text(appL10n.pluginsSettingsCount(1)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('import sheet uses the context locale for the official source', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ja = lookupL10n(AppLocale.ja);

    await tester.pumpWidget(
      _japaneseApp(
        Scaffold(body: ShareImportSheet(payload: PluginShare(_official))),
        overrides: [importTargetsProvider.overrideWithValue(const [])],
      ),
    );
    await tester.pump();

    expect(appL10n.localeName, 'en');
    expect(find.text(ja.pluginsDshOfficial), findsOneWidget);
    expect(find.text(appL10n.pluginsDshOfficial), findsNothing);
    expect(find.text(ja.pluginsSource), findsOneWidget);
    expect(find.text(appL10n.pluginsSource), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('import helpers use an explicit locale and retain the global fallback', () async {
    final ja = lookupL10n(AppLocale.ja);
    final payload = PluginShare(_official);
    final explicit = await planImport(payload, null, net: FakeShareNet(), locale: 'ja');
    final fallback = await planImport(payload, null, net: FakeShareNet());

    expect(explicit.changes.single.blocked, ja.pluginsWorkshopNeedHostForPlugins);
    expect(fallback.changes.single.blocked, appL10n.pluginsWorkshopNeedHostForPlugins);

    final plan = ImportPlan(
      payload: payload,
      target: null,
      changes: [
        ImportChange(
          id: 'plugin:official',
          section: ImportSection.plugins,
          title: 'official',
          kind: ChangeKind.install,
          plugin: _official,
        ),
      ],
    );
    final explicitResult = await applyImport(plan, {'plugin:official'}, locale: 'ja');
    final fallbackResult = await applyImport(plan, {'plugin:official'});

    expect(explicitResult.statuses['plugin:official']!.message, ja.pluginsWorkshopNeedHostForPlugins);
    expect(fallbackResult.statuses['plugin:official']!.message, appL10n.pluginsWorkshopNeedHostForPlugins);
    expect(appL10n.localeName, 'en');
  });

  test('DirectPluginRunner uses Japanese errors while appL10n stays English', () async {
    final engine = FakeEngine()..failInstall['cat@1.0.0'] = 'network';
    final client = DshClient.withCarrier(engine);
    addTearDown(client.close);
    final ja = lookupL10n(AppLocale.ja);
    final plan = ImportPlan(
      payload: PluginShare(const SharedPlugin(name: 'cat', source: PluginSourceKind.npm, spec: 'cat@1.0.0')),
      target: ImportTarget(_host(client), isActive: false),
      changes: [
        ImportChange(
          id: 'plugin:cat',
          section: ImportSection.plugins,
          title: 'cat',
          kind: ChangeKind.install,
          plugin: const SharedPlugin(name: 'cat', source: PluginSourceKind.npm, spec: 'cat@1.0.0'),
        ),
      ],
    );

    final result = await applyImport(
      plan,
      {'plugin:cat'},
      runner: DirectPluginRunner(client, isLocal: true),
      locale: 'ja',
    );

    expect(result.statuses['plugin:cat']!.state, ImportStepState.failed);
    expect(result.statuses['plugin:cat']!.message, ja.statePluginNetworkFailed);
    expect(appL10n.localeName, 'en');
  });

  test('QueuedPluginRunner uses Japanese errors while appL10n stays English', () async {
    final engine = FakeEngine()..failInstall['cat@1.0.0'] = 'network';
    final client = DshClient.withCarrier(engine);
    addTearDown(client.close);
    final container = ProviderContainer(overrides: [
      activeConnectionProvider.overrideWithValue(AsyncData(_host(client))),
      localSafeModeProvider.overrideWithValue(false),
    ]);
    addTearDown(container.dispose);
    final ja = lookupL10n(AppLocale.ja);
    final plan = ImportPlan(
      payload: PluginShare(const SharedPlugin(name: 'cat', source: PluginSourceKind.npm, spec: 'cat@1.0.0')),
      target: ImportTarget(_host(client), isActive: true),
      changes: [
        ImportChange(
          id: 'plugin:cat',
          section: ImportSection.plugins,
          title: 'cat',
          kind: ChangeKind.install,
          plugin: const SharedPlugin(name: 'cat', source: PluginSourceKind.npm, spec: 'cat@1.0.0'),
        ),
      ],
    );

    final result = await applyImport(
      plan,
      {'plugin:cat'},
      runner: QueuedPluginRunner(
        container.read(pluginInstallsProvider.notifier),
        client,
        isLocal: true,
      ),
      locale: 'ja',
    );

    expect(result.statuses['plugin:cat']!.state, ImportStepState.failed);
    expect(result.statuses['plugin:cat']!.message, ja.statePluginNetworkFailed);
    expect(appL10n.localeName, 'en');
  });

  test('DefaultWorkshopRunner uses Japanese errors while appL10n stays English', () async {
    final packages = StatePackages();
    final client = StateClient();
    final repository = StateRepository(client, packages);
    repository.installAction = (_) => throw const WorkshopException('workshop_network');
    final container = ProviderContainer(overrides: [
      workshopOriginProvider.overrideWithValue(stateOrigin),
      workshopRepositoryProvider.overrideWith((ref) async => repository),
    ]);
    addTearDown(container.dispose);
    final ja = lookupL10n(AppLocale.ja);

    final outcome = await DefaultWorkshopRunner(container).install(_entry(), locale: 'ja');

    expect(outcome.ok, isFalse);
    expect(outcome.error, ja.workshopErrorNetwork);
    expect(appL10n.localeName, 'en');
  });

  test('planImport copies Japanese Workshop unavailable errors', () async {
    final container = ProviderContainer(overrides: [workshopOriginProvider.overrideWithValue(null)]);
    addTearDown(container.dispose);
    final ja = lookupL10n(AppLocale.ja);
    final plan = await planImport(
      ProfileShare(workshop: [SharedWorkshopItem(kind: 'pet', id: 'cat')]),
      null,
      net: FakeShareNet(),
      workshopRunner: DefaultWorkshopRunner(container),
      locale: 'ja',
    );

    expect(plan.changes.single.blocked, ja.pluginsWorkshopUnavailable);
    expect(appL10n.localeName, 'en');
  });

  test('DirectPluginRunner retains English fallback when locale is omitted', () async {
    final engine = FakeEngine()..failInstall['cat@1.0.0'] = 'network';
    final client = DshClient.withCarrier(engine);
    addTearDown(client.close);
    final plan = ImportPlan(
      payload: PluginShare(const SharedPlugin(name: 'cat', source: PluginSourceKind.npm, spec: 'cat@1.0.0')),
      target: ImportTarget(_host(client), isActive: false),
      changes: [
        ImportChange(
          id: 'plugin:cat',
          section: ImportSection.plugins,
          title: 'cat',
          kind: ChangeKind.install,
          plugin: const SharedPlugin(name: 'cat', source: PluginSourceKind.npm, spec: 'cat@1.0.0'),
        ),
      ],
    );

    final result = await applyImport(
      plan,
      {'plugin:cat'},
      runner: DirectPluginRunner(client, isLocal: true),
    );

    expect(result.statuses['plugin:cat']!.message, appL10n.statePluginNetworkFailed);
    expect(appL10n.localeName, 'en');
  });

  test('planImport uses raw zh language for Workshop title with zh_CN', () async {
    final entry = _entry();
    final runner = _TitleWorkshopRunner(entry);
    final plan = await planImport(
      ProfileShare(workshop: [SharedWorkshopItem(kind: 'pet', id: 'cat', title: 'fallback')]),
      null,
      net: FakeShareNet(),
      workshopRunner: runner,
      locale: 'zh_CN',
    );

    expect(plan.changes.single.title, '小猫');
    expect(appL10n.localeName, 'en');
  });
}

class _TitleWorkshopRunner implements ImportWorkshopRunner {
  _TitleWorkshopRunner(this.entry);

  final WorkshopEntry entry;

  @override
  Future<Map<String, WorkshopImportItemState>> inspect(List<SharedWorkshopItem> items, {String? locale}) async => {
    for (final item in items) item.identity: WorkshopImportItemState(entry: entry),
  };

  @override
  Future<PluginStepOutcome> install(WorkshopEntry entry, {String? locale}) async => const PluginStepOutcome.ok();
}
