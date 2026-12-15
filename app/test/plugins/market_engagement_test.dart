import 'dart:convert';

import 'package:dsh_app/state/market_stats.dart';
import 'package:dsh_app/ui/plugins/engagement_widgets.dart';
import 'package:dsh_app/ui/plugins/market_tab.dart';
import 'package:dsh_app/ui/plugins/plugin_detail_sheet.dart';
import 'package:dsh_app/ui/plugins/plugins_screen.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';
import 'support/fake_plugin_host.dart';

final _fixtureStats = MarketStatsSnapshot(
  generatedAt: DateTime.utc(2026, 12, 10, 8, 0),
  plugins: const {
    '@dsh-go/media': ItemEngagementStats(
      downloads: 1280,
      likes: 312,
      recentScore: 95,
      reactions: {'useful': 120, 'adapted': 88, 'stable': 42},
    ),
    '@someone/dsh-weather': ItemEngagementStats(
      downloads: 15200,
      likes: 85,
      recentScore: 180,
      reactions: {'stable': 64},
    ),
    '@dsh-go/translate': ItemEngagementStats(
      downloads: 420,
      likes: 510,
      recentScore: 70,
      reactions: {'polished': 19},
    ),
  },
);

void main() {
  late FakePluginCarrier carrier;
  late DshClient client;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    carrier = FakePluginCarrier();
    client = DshClient.withCarrier(carrier);
    carrier.handlers['pluginManager/listBundles'] = (_) => sampleBundles;
  });
  tearDown(() => client.close());

  test('formatCompactCount formats zh and en counts concisely', () {
    expect(formatCompactCount(0, locale: 'zh'), '0');
    expect(formatCompactCount(999, locale: 'zh'), '999');
    expect(formatCompactCount(1000, locale: 'zh'), '1k');
    expect(formatCompactCount(1200, locale: 'zh'), '1.2k');
    expect(formatCompactCount(15000, locale: 'zh'), '1.5w');
    expect(formatCompactCount(120000, locale: 'zh'), '12w');

    expect(formatCompactCount(999, locale: 'en'), '999');
    expect(formatCompactCount(1200, locale: 'en'), '1.2k');
    expect(formatCompactCount(15000, locale: 'en'), '15k');
    expect(formatCompactCount(1200000, locale: 'en'), '1.2M');
  });

  testWidgets('MarketCard hides counts on cold start and displays them when stats exist', (tester) async {
    usePhoneView(tester);

    // Cold start (empty stats): zero EngagementInlineRow counts rendered.
    await tester.pumpWidget(
      testApp(
        const PluginsScreen(initialTab: PluginsTab.market),
        overrides: pluginOverrides(fakeHost(client), official: () async => officialFixtureMarket()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(EngagementInlineRow), findsNothing);

    // Populated stats: cards display compact downloads & likes.
    await tester.pumpWidget(
      testApp(
        const PluginsScreen(initialTab: PluginsTab.market),
        overrides: pluginOverrides(
          fakeHost(client),
          official: () async => officialFixtureMarket(),
          marketStats: _fixtureStats,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mediaCard = find.widgetWithText(MarketCard, 'Images & video');
    expect(find.descendant(of: mediaCard, matching: find.text('1.3k')), findsOneWidget);
    expect(find.descendant(of: mediaCard, matching: find.text('312')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.widgetWithText(MarketCard, 'Weather'),
      200,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    await tester.pumpAndSettle();
    final weatherCard = find.widgetWithText(MarketCard, 'Weather');
    expect(find.descendant(of: weatherCard, matching: find.text('1.5w')), findsOneWidget);
    expect(find.descendant(of: weatherCard, matching: find.text('85')), findsOneWidget);
  });

  testWidgets('MarketSortBar reorders plugin cards by trending, downloads, likes, and newest', (tester) async {
    usePhoneView(tester);
    await tester.pumpWidget(
      testApp(
        const PluginsScreen(initialTab: PluginsTab.market),
        overrides: pluginOverrides(
          fakeHost(client),
          official: () async => officialFixtureMarket(),
          marketStats: _fixtureStats,
        ),
      ),
    );
    await tester.pumpAndSettle();

    String topCardTitle() {
      final cards = tester.widgetList<MarketCard>(find.byType(MarketCard)).toList();
      return cards.first.entry.title('zh');
    }

    // Default index order starts with image generation and video generation.
    expect(topCardTitle(), 'Images & video');

    // Trending: Weather has recentScore 180 > Image/Video Generation 95.
    await tester.tap(find.byType(MarketSortBar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trending').last);
    await tester.pumpAndSettle();
    expect(topCardTitle(), 'Weather');

    // Most liked: Simultaneous interpretation has likes 510 > Image/video generation 312.
    await tester.tap(find.byType(MarketSortBar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Most liked').last);
    await tester.pumpAndSettle();
    expect(topCardTitle(), 'Live translate');

    // Most installed: Weather has 15200 downloads.
    await tester.tap(find.byType(MarketSortBar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Most installed').last);
    await tester.pumpAndSettle();
    expect(topCardTitle(), 'Weather');
  });

  testWidgets('MarketPluginSheet supports like toggle, 429 rollback, and 2-tag reaction limit', (tester) async {
    usePhoneView(tester);
    var rateLimitLikes = false;
    var serverLikes = 312;
    var serverReactions = <String, int>{'useful': 120, 'adapted': 88, 'stable': 42};
    var userTags = <String>[];

    final mockHttp = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, Object?>;
      if (request.url.path == '/api/market/v1/like') {
        if (rateLimitLikes) return http.Response('{"error":"rate_limited"}', 429);
        final liked = body['liked']! as bool;
        serverLikes += liked ? 1 : -1;
        return http.Response(
          jsonEncode({'target': body['target'], 'liked': liked, 'downloads': 1280, 'likes': serverLikes}),
          200,
        );
      }
      if (request.url.path == '/api/market/v1/reactions') {
        final next = (body['tags']! as List<Object?>).cast<String>();
        for (final removed in userTags) {
          if (!next.contains(removed)) {
            serverReactions[removed] = (serverReactions[removed] ?? 1) - 1;
          }
        }
        for (final added in next) {
          if (!userTags.contains(added)) {
            serverReactions[added] = (serverReactions[added] ?? 0) + 1;
          }
        }
        userTags = next;
        return http.Response(
          jsonEncode({'target': body['target'], 'tags': next, 'reactions': serverReactions}),
          200,
        );
      }
      return http.Response('{}', 200);
    });

    await tester.pumpWidget(
      testApp(
        const PluginsScreen(initialTab: PluginsTab.market),
        overrides: pluginOverrides(
          fakeHost(client),
          official: () async => officialFixtureMarket(),
          marketStats: _fixtureStats,
          marketApiHttp: mockHttp,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(MarketCard, 'Images & video'));
    await tester.pumpAndSettle();
    final sheet = find.byType(MarketPluginSheet);
    expect(sheet, findsOneWidget);

    // Like button shows 312 and increments to 313 on tap; PluginStats shows 1.3k installs.
    final likeButton = find.descendant(of: sheet, matching: find.byType(EngagementLikeButton));
    expect(find.descendant(of: likeButton, matching: find.text('312')), findsOneWidget);
    final statsRow = find.descendant(of: sheet, matching: find.byType(PluginStats));
    expect(find.descendant(of: statsRow, matching: find.text('1.3k')), findsOneWidget);
    expect(find.descendant(of: statsRow, matching: find.text('Installs')), findsOneWidget);

    await tester.tap(likeButton);
    await tester.pumpAndSettle();
    expect(find.descendant(of: likeButton, matching: find.text('313')), findsOneWidget);

    // Trigger 429 on unlike -> rolls back to 313 and shows brief rate-limit notice.
    rateLimitLikes = true;
    await tester.tap(likeButton);
    await tester.pumpAndSettle();
    expect(find.descendant(of: likeButton, matching: find.text('313')), findsOneWidget);
    expect(find.text('Too many requests. Try again shortly.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Reactions section: pick 2 tags, 3rd tag shows max-2 notice, tapping selected tag deselects.
    final sheetScroll = find.descendant(of: sheet, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('Community impressions'), 180, scrollable: sheetScroll);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reliable'));
    await tester.pumpAndSettle();
    expect(find.text('43'), findsOneWidget);

    await tester.tap(find.text('Useful'));
    await tester.pumpAndSettle();
    expect(find.text('121'), findsOneWidget);

    // 3rd tag blocked with gentle notice.
    await tester.tap(find.text('Fun'));
    await tester.pumpAndSettle();
    expect(find.text('You can choose up to 2 tags'), findsOneWidget);
    expect(userTags, ['stable', 'useful']);

    // Deselecting Stable & simple drops count back to 42.
    await tester.tap(find.text('Reliable'));
    await tester.pumpAndSettle();
    expect(userTags, ['useful']);
    expect(find.text('42'), findsOneWidget);
  });
}
