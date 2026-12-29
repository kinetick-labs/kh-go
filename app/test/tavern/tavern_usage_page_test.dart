import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/tavern/tavern_preview.dart';
import 'package:kh_app/tavern/tavern_provider.dart';
import 'package:kh_app/tavern/tavern_storage.dart';
import 'package:kh_app/ui/tavern/tavern_settings_page.dart';
import 'package:kh_app/ui/tavern/tavern_usage_page.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:kh_tavern/kh_tavern.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

/// A reply, written on a Wednesday at peak (02:00 UTC); [model] priced or not.
TavernMessage _reply(String id, int prompt, int cache, int out, {String? model}) => TavernMessage(
  nodeId: id,
  role: TavernRole.character,
  speaker: '林晚',
  text: '答',
  at: DateTime.utc(2026, 11, 11, 2),
  reportedUsage: TavernUsage(promptTokens: prompt, cacheHitTokens: cache, completionTokens: out, model: model),
);

/// The preview with three chats: a long one, a short one, and one where the
/// model reported nothing.
class _Three extends PreviewTavern {
  _Three() : super(tick: Duration.zero);

  static final _at = DateTime(2026, 11, 11);
  final lines = {
    'long': [for (var i = 0; i < 4; i++) _reply('l$i', 20000, 10000, 1000, model: 'deepseek-v4-flash')],
    'short': [_reply('s0', 3000, 0, 500)],
    'quiet': [TavernMessage(nodeId: 'q0', role: TavernRole.character, speaker: '星图', text: '嗯', at: DateTime(2026))],
  };

  @override
  Stream<List<TavernChatSummary>> watchChats({String? characterId}) => Stream.value([
    TavernChatSummary(id: 'short', characterId: 'sample-innkeeper', title: '雨夜', updatedAt: _at),
    TavernChatSummary(id: 'long', characterId: 'sample-innkeeper', title: '旅店', updatedAt: _at),
    TavernChatSummary(id: 'quiet', characterId: 'sample-navigator', title: '', updatedAt: _at),
  ]);

  @override
  Future<List<TavernMessage>> path(String chatId, {int limit = 60, String? beforeNodeId}) async =>
      beforeNodeId == null ? lines[chatId]! : const [];
}

Future<void> _show(WidgetTester tester, Widget home) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tavernProvider.overrideWith((ref) => _Three()),
        tavernStorageProvider.overrideWith((ref) async => const TavernStorage()),
      ],
      child: MaterialApp(
        theme: withTestFonts(buildLightTheme()),
        locale: const Locale('en'),
        supportedLocales: const [Locale('en')],
        localizationsDelegates: const [L10n.delegate, ...GlobalMaterialLocalizations.delegates],
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('every chat added up, the one that took the most first; a quiet one left out', (tester) async {
    await _show(tester, const TavernUsagePage());
    final total = find.byKey(const ValueKey('tavern-usage-total'));
    // 4×20000+3000 in, 40000 of it cached, 4×1000+500 out.
    for (final text in ['83.0k', '48%', '4500']) {
      expect(
        find.descendant(of: total, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }
    final long = tester.getTopLeft(find.byKey(const ValueKey('tavern-usage-long'))).dy;
    final short = tester.getTopLeft(find.byKey(const ValueKey('tavern-usage-short'))).dy;
    expect(long, lessThan(short));
    expect(find.byKey(const ValueKey('tavern-usage-quiet')), findsNothing);
    expect(
      find.descendant(of: find.byKey(const ValueKey('tavern-usage-long')), matching: find.text('林晚 · 旅店')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const ValueKey('tavern-usage-long')), matching: find.text('84.0k')),
      findsOneWidget,
    );
  });

  testWidgets('what it cost: the priced replies, added up and by chat; the others counted apart', (tester) async {
    await _show(tester, const TavernUsagePage());
    // Each long reply: 10000 × 0.006 + 10000 × 0.3 + 1000 × 1.2 = 4260 per million, at peak; four of them.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tavern-usage-cost')),
        matching: find.textContaining('≈ US\$0.0170 at DeepSeek peak/off-peak rates'),
      ),
      findsOneWidget,
    );
    expect(find.text('1 reply used a model not on the price list and isn\'t in the cost'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tavern-usage-long')),
        matching: find.text('4 replies · 4000 out\nabout\u00a0US\$0.0170'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const ValueKey('tavern-usage-short')), matching: find.text('1 replies · 500 out')),
      findsOneWidget,
    );
  });

  testWidgets('酒馆设置 › 数据 opens it', (tester) async {
    await _show(tester, const TavernSettingsPage());
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('tavern-usage-stats')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tavern-usage-stats')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernUsagePage), findsOneWidget);
  });
}
