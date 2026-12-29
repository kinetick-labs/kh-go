import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/state/locale_state.dart';
import 'package:kh_app/ui/settings/language_tile.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:kh_app/ui/workshop/workshop_text.dart';
import 'package:kh_app/workshop/workshop_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() {
    AppLanguageController.initial = AppLanguage.en;
    AppLocale.use(AppLocale.en);
  });

  group('AppLocale.resolve', () {
    test('a fixed choice wins over the system for all 5 locales', () {
      expect(AppLocale.resolve(AppLocale.en, const [Locale('ja', 'JP')]), AppLocale.en);
      expect(AppLocale.resolve(AppLocale.ja, const [Locale('en', 'US')]), AppLocale.ja);
      expect(AppLocale.resolve(AppLocale.ru, const [Locale('en', 'US')]), AppLocale.ru);
      expect(AppLocale.resolve(AppLocale.es, const [Locale('en', 'US')]), AppLocale.es);
      expect(AppLocale.resolve(AppLocale.ko, const [Locale('en', 'US')]), AppLocale.ko);
    });

    test('chosen Chinese maps to English: Chinese is no longer an app language', () {
      expect(AppLocale.resolve(const Locale('zh', 'CN'), const [Locale('en', 'US')]), AppLocale.en);
      expect(AppLocale.resolve(const Locale('zh', 'TW'), null), AppLocale.en);
    });

    test('Chinese system languages fall back to English', () {
      for (final l in const [
        Locale('zh'),
        Locale('zh', 'TW'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ]) {
        expect(AppLocale.resolve(null, [l]), AppLocale.en, reason: '$l');
      }
    });

    test('the first matching system language decides; unsupported languages fall back to English', () {
      expect(AppLocale.resolve(null, const [Locale('ja', 'JP'), Locale('en')]), AppLocale.ja);
      expect(AppLocale.resolve(null, const [Locale('ru', 'RU'), Locale('en')]), AppLocale.ru);
      expect(AppLocale.resolve(null, const [Locale('es', 'MX')]), AppLocale.es);
      expect(AppLocale.resolve(null, const [Locale('ko', 'KR')]), AppLocale.ko);
      expect(AppLocale.resolve(null, const [Locale('fr'), Locale('ja')]), AppLocale.ja);
      expect(AppLocale.resolve(null, const [Locale('fr'), Locale('en')]), AppLocale.en);
      expect(AppLocale.resolve(null, const [Locale('fr'), Locale('de')]), AppLocale.en);
      expect(AppLocale.resolve(null, const []), AppLocale.en);
    });
  });

  group('AppLanguage', () {
    test('parses all 6 options and defaults unknown values to system', () {
      expect(AppLanguage.parse('system'), AppLanguage.system);
      expect(AppLanguage.parse('en'), AppLanguage.en);
      expect(AppLanguage.parse('ja'), AppLanguage.ja);
      expect(AppLanguage.parse('ru'), AppLanguage.ru);
      expect(AppLanguage.parse('es'), AppLanguage.es);
      expect(AppLanguage.parse('ko'), AppLanguage.ko);
      expect(AppLanguage.parse('zh'), AppLanguage.system);
      expect(AppLanguage.parse('fr'), AppLanguage.system);
      expect(AppLanguage.parse(null), AppLanguage.system);

      expect(AppLanguage.system.locale, isNull);
      expect(AppLanguage.en.locale, AppLocale.en);
      expect(AppLanguage.ja.locale, AppLocale.ja);
      expect(AppLanguage.ru.locale, AppLocale.ru);
      expect(AppLanguage.es.locale, AppLocale.es);
      expect(AppLanguage.ko.locale, AppLocale.ko);
    });
  });

  test('appL10n follows AppLocale.use and never falls back to Chinese for non-zh locales', () {
    expect(appL10n.commonCancel, 'Cancel');
    expect(AppLocale.current, AppLocale.en);

    AppLocale.use(AppLocale.en);
    expect(appL10n.commonCancel, 'Cancel');
    expect(appL10n.commonItemCount(1), '1 item');
    expect(appL10n.commonItemCount(3), '3 items');
    expect(appL10n.monthDay(DateTime(2026, 3, 5)), 'Mar 5');

    for (final locale in const [AppLocale.ja, AppLocale.ru, AppLocale.es, AppLocale.ko]) {
      AppLocale.use(locale);
      expect(AppLocale.current, locale);
      expect(appL10n.commonCancel, isNot('Cancel'), reason: '$locale');
    }

    AppLocale.use(const Locale('zh'));
    expect(AppLocale.current, AppLocale.en);
    expect(appL10n.monthDay(DateTime(2026, 3, 5)), 'Mar 5');
  });

  test('CJK glyph locale and desktop fonts follow active locale', () {
    expect(AppLocale.glyphLocaleFor(AppLocale.en), const Locale('zh', 'CN'));
    expect(AppLocale.glyphLocaleFor(AppLocale.ja), const Locale('ja', 'JP'));
    expect(AppLocale.glyphLocaleFor(AppLocale.ko), const Locale('ko', 'KR'));
    expect(AppLocale.glyphLocaleFor(AppLocale.ru), isNull);
    expect(AppLocale.glyphLocaleFor(AppLocale.es), isNull);
    expect(AppLocale.glyphLocaleFor(const Locale('fr')), isNull);
    expect(AppLocale.glyphLocaleFor(AppLocale.canonicalize(const Locale('fr'))), const Locale('zh', 'CN'));

    expect(AppType.desktopFamily('windows', locale: AppLocale.en), 'Noto Sans SC');
    expect(AppType.desktopFamily('windows', locale: AppLocale.ja), 'Yu Gothic UI');
    expect(AppType.desktopFamily('windows', locale: AppLocale.ko), 'Malgun Gothic');
    expect(AppType.desktopFamily('windows', locale: AppLocale.ru), 'Segoe UI');
    expect(AppType.desktopFamily('windows', locale: AppLocale.es), 'Segoe UI');
    expect(AppType.desktopFallback('macos', locale: AppLocale.ja), contains('Hiragino Sans'));
    expect(AppType.desktopFallback('macos', locale: AppLocale.ko), contains('Apple SD Gothic Neo'));
    expect(AppType.desktopFallback('linux', locale: AppLocale.ja), contains('Noto Sans CJK JP'));
    expect(AppType.desktopFallback('linux', locale: AppLocale.ko), contains('Noto Sans CJK KR'));
  });

  test('workshopTitleOf prefers exact locale, then English', () {
    final meta = WorkshopMetadata.fromJson({
      'kind': 'theme',
      'id': 'rain',
      'version': '1.0.0',
      'minApp': '1.0.0',
      'title': {'zh': '雨声', 'en': 'Rain'},
      'description': '',
      'author': 'tester',
      'license': 'MIT',
      'source': 'https://example.com/rain',
      'sha256': 'a' * 64,
      'size': 128,
      'tags': const <String>[],
    }, submission: false);
    expect(workshopTitleOf(meta, 'en'), 'Rain');
    expect(workshopTitleOf(meta, 'ja'), 'Rain');
    expect(workshopTitleOf(meta, 'ru'), 'Rain');
    expect(workshopTitleOf(meta, 'es'), 'Rain');
    expect(workshopTitleOf(meta, 'ko'), 'Rain');
  });

  testWidgets('context.l10n falls back to appL10n without the delegate', (tester) async {
    late String text;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            text = context.l10n.commonCancel;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(text, 'Cancel');
  });

  testWidgets('the language picker lists all 6 options and stores the choice', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildLightTheme(),
          home: const Scaffold(body: LanguageSettingsTile()),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('settings-language')), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();

    for (final label in const ['System', 'English', '日本語', 'Русский', 'Español', '한국어']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('简体中文'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('language-option-ja')));
    await tester.pumpAndSettle();
    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppLanguageController.prefsKey), 'ja');

    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('language-option-en')));
    await tester.pumpAndSettle();
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppLanguageController.prefsKey), 'en');
  });
}
