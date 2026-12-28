// Switching Settings → Language in the running app: everything on screen
// follows at once, also text read through appL10n (no BuildContext
// dependency), and the choice is stored for the next launch and for the
// native side.

import 'package:kh_app/app.dart';
import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/state/appearance_state.dart';
import 'package:kh_app/state/locale_state.dart';
import 'package:kh_app/state/settings_state.dart';
import 'package:kh_app/ui/settings/language_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/golden_harness.dart' show FakeSettings;

class _NoWallpaper extends DynamicColorChannel {
  const _NoWallpaper();

  @override
  Future<Color?> wallpaperAccent() async => null;
}

/// Reads appL10n in build: nothing tells it the language changed.
class _Plain extends StatelessWidget {
  const _Plain();

  @override
  Widget build(BuildContext context) => Text('plain ${appL10n.commonCancel}');
}

class _Page extends StatelessWidget {
  const _Page();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(children: [Text('ctx ${context.l10n.commonCancel}'), const _Plain(), const LanguageSettingsTile()]),
  );
}

void main() {
  tearDown(() {
    AppLanguageController.initial = AppLanguage.en;
    AppLocale.use(AppLocale.en);
  });

  Future<ProviderContainer> pump(WidgetTester tester) async {
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(() => FakeSettings(const AppSettings(loaded: true))),
        dynamicColorChannelProvider.overrideWithValue(const _NoWallpaper()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const DshApp(home: _Page()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> choose(WidgetTester tester, AppLanguage language) async {
    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('language-option-${language.name}')));
    await tester.pumpAndSettle();
  }

  testWidgets('Japanese takes over the whole screen at once and is stored', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pump(tester);
    expect(find.text('ctx Cancel'), findsOneWidget);
    expect(find.text('plain Cancel'), findsOneWidget);

    await choose(tester, AppLanguage.ja);
    final ja = lookupL10n(AppLocale.ja);
    expect(find.text('ctx ${ja.commonCancel}'), findsOneWidget);
    expect(find.text('plain ${ja.commonCancel}'), findsOneWidget);
    expect(AppLocale.current, AppLocale.ja);
    expect(Localizations.localeOf(tester.element(find.byType(_Page))), AppLocale.ja);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppLanguageController.prefsKey), 'ja');

    await choose(tester, AppLanguage.en);
    expect(find.text('plain Cancel'), findsOneWidget);
    expect(AppLocale.current, AppLocale.en);
  });

  testWidgets('switching to Japanese pins ja_JP glyphs and avoids falling back to English', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pump(tester);

    await choose(tester, AppLanguage.ja);
    expect(AppLocale.current, AppLocale.ja);
    expect(find.text('日本語'), findsOneWidget);
    expect(find.text('plain Cancel'), findsNothing);
    final theme = Theme.of(tester.element(find.byType(_Page)));
    expect(theme.textTheme.bodyMedium?.locale, const Locale('ja', 'JP'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppLanguageController.prefsKey), 'ja');
  });

  testWidgets('a stored choice is there from the first frame', (tester) async {
    SharedPreferences.setMockInitialValues({AppLanguageController.prefsKey: 'en'});
    await AppLanguageController.load();
    expect(AppLanguageController.initial, AppLanguage.en);
    await pump(tester);
    expect(find.text('ctx Cancel'), findsOneWidget);
  });
}
