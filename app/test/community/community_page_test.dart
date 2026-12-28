import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/ui/community/community_page.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('community page shows curated content without forum or plugin market entries', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildLightTheme(),
          locale: AppLocale.en,
          supportedLocales: AppLocale.supported,
          localizationsDelegates: L10n.localizationsDelegates,
          home: const Scaffold(body: CommunityPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CommunityPage), findsOneWidget);
    expect(find.textContaining('Forum'), findsNothing);
    expect(find.textContaining('Plugin market'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
