import 'dart:async';

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/state/easter_egg_state.dart';
import 'package:dsh_app/state/star_prompt.dart';
import 'package:dsh_app/state/update_state.dart';
import 'package:dsh_app/ui/settings/about_page.dart';
import 'package:dsh_app/ui/settings/stargazer_plaque.dart' show WhaleIslandSettingsBanner;
import 'package:dsh_app/ui/star/star_prompt_dialog.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_app/update/version.dart';
import 'package:dsh_app/whale_island/whale_island_client.dart';
import 'package:dsh_app/whale_island/whale_island_dna.dart';
import 'package:dsh_app/ui/whale_island/whale_island_stage_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

class _FixedUpdate extends AppUpdateController {
  @override
  AppUpdateState build() => const AppUpdateState(current: AppVersion(1, 0, 2, build: 42));
}

class _StarStore implements StarPromptStore {
  final writes = <StarPromptRecord>[];

  @override
  Future<StarPromptRecord?> read() async => const StarPromptRecord();

  @override
  Future<void> write(StarPromptRecord record) async => writes.add(record);
}

void main() {
  late List<Uri> opened;
  late _StarStore store;
  late Future<bool> Function(Uri) opener;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    opened = [];
    store = _StarStore();
    opener = (uri) async {
      opened.add(uri);
      return true;
    };
  });

  tearDown(() => AppLocale.use(AppLocale.zhCN));

  Future<void> pump(
    WidgetTester tester, {
    Locale locale = AppLocale.zhCN,
    Brightness brightness = Brightness.light,
    double scale = 1,
  }) async {
    AppLocale.use(locale);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appUpdateProvider.overrideWith(_FixedUpdate.new),
          starLinkOpenerProvider.overrideWithValue((uri) => opener(uri)),
          starPromptStoreProvider.overrideWithValue(store),
          starPromptGateProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          theme: withTestFonts(buildLightTheme()),
          darkTheme: withTestFonts(buildDarkTheme()),
          themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          locale: locale,
          supportedLocales: AppLocale.supported,
          localizationsDelegates: L10n.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const AboutPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> scrollIntoView(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(finder, 250, scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final row = find.byKey(ValueKey(key));
    await scrollIntoView(tester, row);
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  for (final locale in AppLocale.supported) {
    for (final brightness in Brightness.values) {
      testWidgets('About page fits 360dp at 1.3x in $locale $brightness', (tester) async {
        await pump(tester, locale: locale, brightness: brightness, scale: 1.3);
        final l10n = lookupL10n(locale);
        expect(find.text('1.0.2 (42)'), findsOneWidget);
        expect(find.byKey(const ValueKey('settings-star')), findsOneWidget);

        // The original author's section and personal profiles are gone.
        for (final key in const ['about-author-name', 'about-author-website', 'about-author-bilibili', 'about-author-x', 'about-author-github']) {
          expect(find.byKey(ValueKey(key)), findsNothing, reason: 'no $key on About');
        }
        expect(find.text('ccch1mneyyy'), findsNothing);
        expect(find.text('chimneys.ai'), findsNothing);

        final licenses = find.text(l10n.hubSettingsLicenses);
        await scrollIntoView(tester, licenses);
        expect(licenses, findsOneWidget);
        final disclaimer = find.text(l10n.stateAppDisclaimer);
        await scrollIntoView(tester, disclaimer);
        expect(disclaimer.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the project star still opens the repository', (tester) async {
    await pump(tester);
    await tap(tester, 'settings-star');
    expect(opened.map((uri) => uri.toString()), ['https://github.com/kinetick-labs/kh-go']);
    expect(store.writes.last.finished, isTrue);
  });

  testWidgets('WhaleIslandSettingsBanner renders unlit and lit states and opens 360° stage', (tester) async {
    AppLocale.use(AppLocale.zhCN);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        whaleIslandStageBuilderProvider.overrideWithValue((_, _, events) => _ReadyFakeStage(events: events)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: withTestFonts(buildLightTheme()),
          locale: AppLocale.zhCN,
          supportedLocales: AppLocale.supported,
          localizationsDelegates: L10n.localizationsDelegates,
          home: const Scaffold(body: SingleChildScrollView(child: WhaleIslandSettingsBanner())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-whale-island-banner')), findsOneWidget);
    expect(find.text('鲸屿 · 专属 3D 小屋'), findsOneWidget);
    expect(find.text('点 Star 领取'), findsOneWidget);

    // Tapping banner opens the 360° stage directly.
    await tester.tap(find.byKey(const ValueKey('settings-whale-island-banner')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('whale-island-stage-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('whale-island-stage-close')));
    await tester.pumpAndSettle();

    // Claiming an island updates the banner copy.
    container.read(easterEggProvider.notifier).recordWhaleIslandClaim(
      const WhaleIslandClaimResult(
        serialNo: 42,
        githubId: 4242,
        handle: 'flyingfish_dev',
        dna: WhaleIslandDna.defaultPreview,
        dnaHash: 'hash_42',
        claimedAt: '2026-12-01T08:00:00Z',
        totalClaimed: 42,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('NO. 00042'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('StarPromptDialog embeds Whale Island preview card and opens 360° stage on tap', (tester) async {
    AppLocale.use(AppLocale.zhCN);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.reset);

    StarPromptChoice? result;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          whaleIslandStageBuilderProvider.overrideWithValue((_, _, events) => _ReadyFakeStage(events: events)),
        ],
        child: MaterialApp(
          theme: withTestFonts(buildLightTheme()),
          locale: AppLocale.zhCN,
          supportedLocales: AppLocale.supported,
          localizationsDelegates: L10n.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    result = await showDialog<StarPromptChoice>(
                      context: context,
                      builder: (_) => const StarPromptDialog(hours: 0),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('star-whale-island-preview')), findsOneWidget);
    expect(find.byKey(const ValueKey('star-whale-island-preview-btn')), findsOneWidget);
    expect(find.text('点亮 Star，领走你的全球唯一 3D 小屋'), findsOneWidget);
    expect(find.text('先逛 3D 小屋'), findsOneWidget);

    // Tapping the invite preview card opens the 360° stage above the dialog.
    await tester.tap(find.byKey(const ValueKey('star-whale-island-preview')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('whale-island-stage-sheet')), findsOneWidget);

    // Closing the stage returns to the StarPromptDialog intact.
    await tester.tap(find.byKey(const ValueKey('whale-island-stage-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('star-go')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('star-go')));
    await tester.pumpAndSettle();
    expect(result, StarPromptChoice.star);
    expect(tester.takeException(), isNull);
  });
}

class _ReadyFakeStage extends StatefulWidget {
  const _ReadyFakeStage({required this.events});

  final WhaleIslandStageEvents events;

  @override
  State<_ReadyFakeStage> createState() => _ReadyFakeStageState();
}

class _ReadyFakeStageState extends State<_ReadyFakeStage> {
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(widget.events.onReady);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
