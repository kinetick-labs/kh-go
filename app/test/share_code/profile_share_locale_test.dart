import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/plugins/native/native_state.dart' show nativeLocaleProvider;
import 'package:kh_app/share_code/share_code_state.dart';
import 'package:kh_app/share_code/share_models.dart';
import 'package:kh_app/ui/share_code/profile_share_sheet.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

const _share = ProfileShare(
  settings: {
    'subagent': {'maxDepth': 3},
  },
  plugins: [SharedPlugin(name: 'notes', source: PluginSourceKind.official)],
  presets: [SharedPreset(id: 'writer')],
  skills: [
    SharedSkill(name: 'skill', files: {'SKILL.md': 'x'}),
  ],
  workshop: [SharedWorkshopItem(kind: 'pet', id: 'dafeiyu', version: '1.0.0')],
  agentsMd: 'x',
);

Widget _japaneseApp(Widget home, {List<Override> overrides = const []}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    theme: withTestFonts(buildLightTheme()),
    locale: AppLocale.ja,
    supportedLocales: AppLocale.supported,
    localizationsDelegates: const [L10n.delegate, ...GlobalMaterialLocalizations.delegates],
    home: home,
  ),
);

void main() {
  setUp(() => AppLocale.use(AppLocale.en));
  tearDown(() => AppLocale.use(AppLocale.en));

  test('profileSummary uses an explicit locale without changing appL10n', () {
    final ja = lookupL10n(AppLocale.ja);
    final expected = [
      ja.pluginsPluginCount(1),
      ja.pluginsWorkshopCount(1),
      ja.pluginsSettingsCount(1),
      ja.pluginsPresetCount(1),
      ja.pluginsSkillCount(1),
      'AGENTS.md',
    ].join(' · ');

    expect(profileSummary(_share, l10n: ja), expected);
    expect(appL10n.localeName, 'en');
  });

  testWidgets('profile preview uses the context locale instead of appL10n', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ja = lookupL10n(AppLocale.ja);
    const share = ProfileShare(
      settings: {
        'subagent': {'maxDepth': 3},
      },
      workshop: [SharedWorkshopItem(kind: 'pet', id: 'dafeiyu', version: '1.0.0')],
    );

    await tester.pumpWidget(_japaneseApp(Scaffold(body: ProfileSharePreview(share: share))));
    await tester.pump();

    expect(appL10n.localeName, 'en');
    expect(find.text(ja.pluginsNamespaceSubagent), findsOneWidget);
    expect(find.text(ja.pluginsWorkshopSection), findsOneWidget);
    expect(find.text('${ja.pluginsWorkshopKindPet} · 1.0.0'), findsOneWidget);
    expect(find.text('${ja.pluginsWorkshopCount(1)} · ${ja.pluginsSettingsCount(1)}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('workshop checklist uses the native locale for source labels', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ja = lookupL10n(AppLocale.ja);

    await tester.pumpWidget(
      _japaneseApp(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showWorkshopSetupShareSheet(
                context,
                preselected: const [SharedWorkshopItem(kind: 'theme', id: 'claude-paper')],
              ),
              child: const Text('open'),
            ),
          ),
        ),
        overrides: [
          profileExportProvider.overrideWith((ref) async => null),
          nativeLocaleProvider.overrideWithValue('ja'),
        ],
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(appL10n.localeName, 'en');
    expect(find.text(ja.pluginsWorkshopSection), findsOneWidget);
    expect(find.text(ja.pluginsWorkshopKindTheme), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
