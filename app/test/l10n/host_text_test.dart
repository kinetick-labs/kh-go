import 'package:dsh_app/l10n/host_text.dart';
import 'package:dsh_app/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const reasons = {'zh-CN': 'Internet required', 'zh-Hans': 'Simplified Chinese fallback description', 'zh': 'Chinese fallback description', 'en': 'Network access is required'};

  test('English approval prefers the host English reason over Chinese', () {
    expect(localizedHostText(reasons, locale: 'en'), 'Network access is required');
    expect(localizedHostText(reasons, locale: 'en_US'), 'Network access is required');
  });

  test('Chinese approval retains the existing Chinese fallback order', () {
    expect(localizedHostText(reasons, locale: 'zh'), 'Internet required');
    expect(localizedHostText(reasons, locale: 'zh_CN'), 'Internet required');
    expect(localizedHostText({'zh-Hans': 'Simplified', 'zh': 'Chinese', 'en': 'English'}, locale: 'zh_CN'), 'Simplified');
    expect(localizedHostText({'zh': 'Chinese', 'en': 'English'}, locale: 'zh_CN'), 'Chinese');
  });

  test('the generated instance and app locale select the same reason', () {
    final generatedLocale = lookupL10n(AppLocale.en).localeName;
    expect(generatedLocale, 'en');
    expect(localizedHostText(reasons, locale: generatedLocale), 'Network access is required');
    expect(
      localizedHostText(reasons, locale: generatedLocale),
      localizedHostText(reasons, locale: AppLocale.en.toLanguageTag()),
    );
  });

  test('a blank preferred value does not suppress another host reason', () {
    expect(localizedHostText({'en': ' \n ', 'zh-CN': 'Chinese'}, locale: 'en'), 'Chinese');
    expect(localizedHostText({'en': null}, locale: 'en', fallback: ' original '), 'original');
  });

  test('missing translations preserve the original host reason', () {
    expect(localizedHostText({}, locale: 'en', fallback: ' original '), 'original');
    expect(localizedHostText({}, locale: 'zh_CN'), isNull);
    expect(localizedHostText({}, locale: 'en', fallback: '  '), isNull);
  });

  test('exact locale precedes its language without changing stored messages', () {
    final text = {'es-MX': 'Variante', 'es': 'General', 'en': 'Fallback'};
    expect(localizedHostText(text, locale: 'es_MX'), 'Variante');
    expect(localizedHostText(text, locale: 'es_AR'), 'General');
    expect(text, {'es-MX': 'Variante', 'es': 'General', 'en': 'Fallback'});
  });

  test('unknown locales fall back to English, then Chinese, then original', () {
    expect(localizedHostText(reasons, locale: 'ru'), 'Network access is required');
    expect(localizedHostText({'zh': 'Chinese'}, locale: 'ru', fallback: 'original'), 'Chinese');
  });
}
