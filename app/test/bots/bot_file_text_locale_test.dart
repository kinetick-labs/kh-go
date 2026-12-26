import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/ui/bots/bot_file_text_body.dart';
import 'package:kh_client/kh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../chat/support/harness.dart';
import '../shell/golden_harness.dart' show goldenApp;

void main() {
  setUpAll(loadTestFonts);
  testWidgets('English renders the grouped partial text count', (tester) async {
    const locale = Locale('en');
      final text = 'x' * 200000;
      final value = DsBotFileText.fromJson({'text': text, 'whole': false});
      await tester.pumpWidget(
        goldenApp(
          brightness: Brightness.light,
          home: Localizations(
            locale: locale,
            delegates: L10n.localizationsDelegates,
            child: Scaffold(
              body: SingleChildScrollView(child: BotFileTextBody(value: value)),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.text('Showing the first 200,000 characters'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
  });
}
