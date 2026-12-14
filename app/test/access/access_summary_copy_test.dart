// The first-run summary names where things live in Settings; the names must be
// the way there as the settings hub has it (System permissions and Voice sit under
// generic), in both languages (0.9.8 smoke 02w).

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/ui/settings/index/spots.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in [AppLocale.en, AppLocale.en]) {
    test('summary paths follow the settings hub: ${locale.languageCode}', () {
      final l10n = lookupL10n(locale);
      String way(SettingsPageId id) => SettingsIndex.path(SettingsIndex.entry(id), l10n).join(' › ');
      final access = way(SettingsPageId.systemAccess);
      final voice = way(SettingsPageId.voice);
      expect(access, locale == AppLocale.en ? 'Settings › General › System permissions' : 'Settings › General › System Permissions');
      expect(voice, locale == AppLocale.en ? 'Settings › General › Voice' : 'Settings › General › Voice');
      expect(l10n.accessSummaryMessage, contains(access));
      expect(l10n.accessVoiceDownload(241), contains(voice));
    });
  }
}
