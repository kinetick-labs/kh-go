// 模型渠道 list and 渠道详情: what each state shows, where taps go, delete
// with confirmation, the connection test, and measured row geometry.

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/state/models_state.dart';
import 'package:dsh_app/state/providers_state.dart';
import 'package:dsh_app/ui/common/list_page_row.dart';
import 'package:dsh_app/ui/common/page_hero.dart';
import 'package:dsh_app/ui/common/status_chip.dart';
import 'package:dsh_app/ui/providers/provider_detail_page.dart';
import 'package:dsh_app/ui/providers/provider_form_page.dart';
import 'package:dsh_app/ui/providers/provider_widgets.dart' show Monogram;
import 'package:dsh_app/ui/providers/providers_page.dart';
import 'package:dsh_app/ui/settings/settings_screen.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../shell/golden_harness.dart' show goldenApp, loadGoldenFonts;
import 'support.dart';

Future<void> _pump(WidgetTester tester, Widget home, List<Override> overrides) async {
  await tester.runAsync(loadGoldenFonts);
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(390 * 2, 1200 * 2);
  tester.view.padding = const FakeViewPadding(top: 64, bottom: 48);
  tester.view.viewPadding = const FakeViewPadding(top: 64, bottom: 48);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(goldenApp(home: home, brightness: Brightness.light, overrides: overrides));
  await settle(tester);
}

void main() {
  testWidgets('the settings hub has a Models row in AI', (tester) async {
    await _pump(tester, const SettingsScreen(), providerOverrides(sampleBackend()));
    await tester.scrollUntilVisible(find.text('Models'), 200);
    await settle(tester);
    final group = find.ancestor(of: find.text('Models'), matching: find.byType(Column));
    expect(find.descendant(of: group, matching: find.text('Permissions')), findsWidgets);
    await tester.tap(find.text('Models'));
    await settle(tester);
    expect(find.byType(ProvidersPage), findsOneWidget);
  });

  group('list', () {
    testWidgets('defaults first, then DeepSeek and each provider with its state, then Add provider', (tester) async {
      await _pump(tester, const ProvidersPage(), providerOverrides(sampleBackend(), account: signedInAccount));
      expect(find.text('4 providers · 2 ready'), findsOneWidget);
      expect(find.textContaining('new channel model'), findsNothing);
      expect(find.text('Account · Mist Blue'), findsOneWidget);
      expect(find.text('OpenAI compatible · 3 models'), findsOneWidget);
      expect(find.text('Missing API key'), findsOneWidget);
      expect(find.text('Invalid config'), findsOneWidget);
      final dots = tester.widgetList<AnimatedStatusDot>(find.byType(AnimatedStatusDot)).map((d) => d.tone).toList();
      expect(dots, [StatusTone.ok, StatusTone.ok, StatusTone.warn, StatusTone.error]);
      final titles = [
        for (final row in tester.widgetList<ListPageRow>(find.byType(ListPageRow)))
          row.title ?? row.spot?.title(appL10n),
      ];
      expect(titles, [appL10n.viewModelSelect, 'DeepSeek', 'My Gateway', 'Claude relay', 'Home vLLM', 'Add provider']);

      await tester.tap(find.text('Claude relay'));
      await settle(tester);
      expect(find.byType(ProviderDetailPage), findsOneWidget);
      expect(find.text('Not set'), findsWidgets);
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      await tester.tap(find.text('Add provider'));
      await settle(tester);
      expect(find.byType(ProviderFormPage), findsOneWidget);
    });

    testWidgets('a remote host: its own providers, DeepSeek from its catalog', (tester) async {
      await _pump(tester, const ProvidersPage(), [
        ...providerOverrides(sampleBackend(isLocal: false)),
        modelCatalogProvider.overrideWith(
          (ref) async => const ModelCatalog(
            defaultSelection: null,
            routableProviders: ['deepseek-official'],
            groups: [
              ProviderGroup('deepseek-official', 'DeepSeek', [
                ModelInfo(provider: 'deepseek-official', id: 'deepseek-v4-pro', name: 'DeepSeek-V4-Pro'),
              ]),
            ],
            failures: [],
          ),
        ),
      ]);
      expect(find.text('Computer · SSH · 4 providers · 2 ready'), findsOneWidget);
      expect(find.text('Configured'), findsOneWidget);
      expect(tester.widget<ListPageRow>(find.widgetWithText(ListPageRow, 'DeepSeek')).onTap, isNull);
    });

    testWidgets('not connected, unsupported, read-only', (tester) async {
      await _pump(tester, const ProvidersPage(), providerOverrides(null));
      expect(find.text('Not connected to the engine'), findsOneWidget);
      expect(find.text('DeepSeek'), findsWidgets, reason: 'the app-side DeepSeek row still shows');

      final missing = FakeProviderBackend(supported: false);
      await _pump(tester, const ProvidersPage(), providerOverrides(missing));
      expect(find.text('Custom providers aren’t available right now'), findsOneWidget);
      expect(find.textContaining('0.2.1'), findsOneWidget, reason: 'an old host is only one of the causes');
      missing.supported = true;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Custom providers aren’t available right now'), findsNothing);

      await _pump(tester, const ProvidersPage(), providerOverrides(FakeProviderBackend(writable: false)));
      expect(tester.widget<ListPageRow>(find.widgetWithText(ListPageRow, 'Add provider')).onTap, isNull);
      expect(find.text('Engine settings are read-only. Can’t add providers'), findsOneWidget);
    });

    testWidgets('geometry: both cards on one column, rows 52 / 64, dots aligned', (tester) async {
      await _pump(tester, const ProvidersPage(), providerOverrides(sampleBackend()));
      final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
      final cards = [
        for (final title in ['DeepSeek', 'My Gateway'])
          tester.getRect(find.ancestor(of: find.text(title), matching: find.byType(GlassSurface)).first),
      ];
      for (final card in cards) {
        expect(card.left, moreOrLessEquals(16, epsilon: 0.6));
        expect(width - card.right, moreOrLessEquals(16, epsilon: 0.6));
      }
      final rows = tester.widgetList<ListPageRow>(find.byType(ListPageRow)).toList();
      for (final row in rows) {
        final rect = tester.getRect(find.byWidget(row));
        final two = row.subtitle != null && row.subtitle!.isNotEmpty;
        if (row.subtitleMaxLines > 1) {
          // The new-defaults row explains disabled states on multiple lines;
          // provider rows below keep their existing 52/64dp anatomy.
          expect(rect.height, greaterThanOrEqualTo(64));
          continue;
        }
        expect(rect.height, moreOrLessEquals(two ? 64 : 52, epsilon: 0.6), reason: row.title);
      }
      final dots = [for (final e in find.byType(AnimatedStatusDot).evaluate()) tester.getRect(find.byWidget(e.widget))];
      for (final dot in dots.skip(1)) {
        expect(dot.right, moreOrLessEquals(dots.first.right, epsilon: 0.6));
      }
      // Every row leads with a 32 monogram tile 16 in; 「添加渠道」's glyph
      // shares the tiles' centre line.
      final tiles = [for (final e in find.byType(Monogram).evaluate()) tester.getRect(find.byWidget(e.widget))];
      expect(tiles, hasLength(4));
      for (final tile in tiles) {
        expect(tile.width, moreOrLessEquals(32, epsilon: 0.6));
        expect(tile.left - cards.first.left, moreOrLessEquals(16, epsilon: 0.6));
      }
      final add = tester.getRect(
        find.descendant(of: find.widgetWithText(ListPageRow, 'Add provider'), matching: find.byType(Icon)).first,
      );
      expect(add.center.dx, moreOrLessEquals(tiles.first.center.dx, epsilon: 0.6));
      expect(
        [for (final e in find.byType(Monogram).evaluate()) Monogram.letterOf((e.widget as Monogram).name)],
        ['D', 'M', 'C', 'H'],
      );
    });
  });

  group('detail', () {
    testWidgets('test connection: listed count, or the reason', (tester) async {
      final backend = sampleBackend()..discoverResult = discovered;
      await _pump(tester, const ProviderDetailPage(providerId: 'custom-mygw'), providerOverrides(backend));
      expect(find.text('Ready · gw.example.com'), findsOneWidget);
      await tester.tap(find.text('Test connection'));
      await settle(tester);
      expect(find.text('Connected · Listed 3 models'), findsOneWidget);

      backend.discoverError = DshRemoteException(
        'gateway/internal',
        'could not reach https://gw.example.com/v1/models',
      );
      await tester.tap(find.text('Test connection'));
      await settle(tester);
      expect(find.text('Can’t reach this address. Check the Base URL and network.'), findsOneWidget);
    });

    testWidgets('delete asks first, then removes the route and its key', (tester) async {
      final backend = sampleBackend();
      final vault = MemoryProviderKeyVault({'custom-mygw': 'sk-gw'});
      await _pump(
        tester,
        const ProviderDetailPage(providerId: 'custom-mygw'),
        providerOverrides(backend, vault: vault),
      );
      await tester.ensureVisible(find.text('Delete provider'));
      await tester.pump();
      await tester.tap(find.text('Delete provider'));
      await settle(tester);
      expect(find.text('Delete “My Gateway”?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(backend.callNames, isNot(contains('remove')));

      await tester.tap(find.text('Delete provider'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await settle(tester);
      expect(backend.callNames.where((c) => c != 'read'), ['remove', 'clearKey']);
      expect(vault.data, isEmpty);
    });

    testWidgets('a route set up in the web page: no edit, a note instead', (tester) async {
      await _pump(
        tester,
        const ProviderDetailPage(providerId: 'openai'),
        providerOverrides(
          FakeProviderBackend(
            profiles: const [ProviderProfile(route: 'openai', apiKeyEnv: 'OPENAI_API_KEY')],
          ),
        ),
      );
      expect(find.byTooltip('Edit'), findsNothing);
      expect(find.text('Configured in Web—view or delete only here'), findsOneWidget);
    });

    testWidgets('missing key offers one primary edit action only when writable', (tester) async {
      await _pump(
        tester,
        const ProviderDetailPage(providerId: 'custom-claude-relay'),
        providerOverrides(sampleBackend()),
      );
      expect(find.widgetWithText(FilledButton, 'Enter API key'), findsOneWidget);
      final primary = tester.getRect(find.widgetWithText(FilledButton, 'Enter API key'));
      // The theme's primary-button height, like every other primary action.
      final theme = Theme.of(tester.element(find.byType(ProviderDetailPage)));
      expect(primary.height, theme.filledButtonTheme.style!.minimumSize!.resolve({})!.height);
      expect(primary.left, 16);
      expect(primary.right, 390 - 16);
      await tester.tap(find.text('Enter API key'));
      await settle(tester);
      expect(find.byType(ProviderFormPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(
        tester,
        const ProviderDetailPage(providerId: 'custom-claude-relay'),
        providerOverrides(sampleBackend()..writable = false),
      );
      expect(find.byType(ProviderDetailPage), findsOneWidget);
      expect(find.byType(ProviderFormPage), findsNothing);
      expect(find.text('Enter API key'), findsNothing);
    });

    testWidgets('read failures are distinct from offline', (tester) async {
      await _pump(tester, const ProviderDetailPage(providerId: 'custom-mygw'), [
        ...providerOverrides(sampleBackend()),
        customProvidersProvider.overrideWith((ref) async => throw StateError('raw-secret')),
      ]);
      expect(find.text('Couldn’t load providers'), findsOneWidget);
      expect(find.text('Not connected to the engine'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.textContaining('raw-secret'), findsNothing);
    });

    testWidgets('delete confirms in the danger colours', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1200);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        goldenApp(
          home: const ProviderDetailPage(providerId: 'custom-mygw'),
          brightness: Brightness.dark,
          overrides: providerOverrides(sampleBackend()),
        ),
      );
      await settle(tester);
      await tester.ensureVisible(find.text('Delete provider'));
      await tester.tap(find.text('Delete provider'));
      await settle(tester);
      final finder = find.widgetWithText(FilledButton, 'Delete');
      final button = tester.widget<FilledButton>(finder);
      final colors = DshColors.of(tester.element(finder));
      expect(button.style!.backgroundColor!.resolve({}), colors.danger);
      expect(button.style!.foregroundColor!.resolve({}), colors.onDanger);
    });

    testWidgets('a provider that disappeared says so', (tester) async {
      await _pump(tester, const ProviderDetailPage(providerId: 'custom-gone'), providerOverrides(sampleBackend()));
      expect(find.text('This provider is gone'), findsOneWidget);
    });

    testWidgets('geometry: the two hero figures share the width', (tester) async {
      await _pump(tester, const ProviderDetailPage(providerId: 'custom-mygw'), providerOverrides(sampleBackend()));
      final stats = [for (final e in find.byType(HeroStat).evaluate()) tester.getRect(find.byWidget(e.widget))];
      expect(stats, hasLength(2));
      expect(stats[1].width, moreOrLessEquals(stats[0].width, epsilon: 0.6));
      expect(stats[0].center.dy, moreOrLessEquals(stats[1].center.dy, epsilon: 0.6));
    });
  });
}
