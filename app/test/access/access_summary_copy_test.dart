// The first-run summary names where things live in 设置; the names must be
// the way there as the settings hub has it, in English and Japanese.

import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/ui/settings/index/spots.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in [AppLocale.en, AppLocale.ja]) {
    test('summary paths follow the settings hub: ${locale.languageCode}', () {
      final l10n = lookupL10n(locale);
      String way(SettingsPageId id) => SettingsIndex.path(SettingsIndex.entry(id), l10n).join(' › ');
      final access = way(SettingsPageId.systemAccess);
      final voice = way(SettingsPageId.voice);
      expect(access, locale == AppLocale.en ? 'Settings › General › System permissions' : '設定 › 一般 › システム権限');
      expect(voice, locale == AppLocale.en ? 'Settings › General › Voice' : '設定 › 一般 › 音声');
      expect(l10n.accessSummaryMessage, contains(access));
      expect(l10n.accessVoiceDownload(241), contains(voice));
    });
  }
}
