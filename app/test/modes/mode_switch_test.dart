import 'package:dsh_app/state/app_mode_state.dart';
import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/modes/mode_switch.dart';
import 'package:dsh_app/ui/tavern/tavern_home_page.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

Widget _app(Widget home) => ProviderScope(
  overrides: [tavernProvider.overrideWith((ref) => PreviewTavern(tick: const Duration(milliseconds: 1)))],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: withTestFonts(buildLightTheme()),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  ),
);

void main() {
  testWidgets('a launch opens straight into the startup mode, and back lands in Work', (tester) async {
    SharedPreferences.setMockInitialValues({AppModeController.key: 'tavern'});
    await tester.pumpWidget(_app(const ModeLaunch(child: Text('Work homepage'))));
    await tester.pumpAndSettle();

    expect(find.byType(TavernHomePage), findsOneWidget);
    expect(find.text('Lin Wan'), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byType(TavernHomePage), findsNothing);
    expect(find.text('Work homepage'), findsOneWidget);
  });

  testWidgets('Work as the startup mode shows the home and opens nothing', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(_app(const ModeLaunch(child: Text('Work homepage'))));
    await tester.pumpAndSettle();

    expect(find.text('Work homepage'), findsOneWidget);
    expect(find.byType(TavernHomePage), findsNothing);
  });

  testWidgets('the Mode sheet opens a mode and keeps the startup choice', (tester) async {
    SharedPreferences.setMockInitialValues({});
    AppMode? opened;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ModeSheet(current: AppMode.work, onOpen: (mode) => opened = mode),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Work'), findsWidgets);
    expect(find.text('Companion Cottage'), findsOneWidget);
    expect(find.text('Tavern'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('mode-row-tavern')));
    expect(opened, AppMode.tavern);

    // On startup enter › Tavern.
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('mode-startup')), matching: find.text('Tavern')));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppModeController.key), 'tavern');
  });
}
