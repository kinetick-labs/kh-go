import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/state/voice_scribe_settings.dart';
import 'package:kh_app/ui/plugins/voice_scribe_settings_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'voice_scribe_settings_test.dart' show MemoryVoiceTransport;

void main() {
  test('voice titles, count and failed-read state follow the generated app locale', () async {
    addTearDown(() => AppLocale.use(AppLocale.en));
    final transport = MemoryVoiceTransport()..readHook = () async => throw StateError('injected read failure');
    final controller = VoiceScribeSettingsController(transport, () => true);
    addTearDown(controller.dispose);
    AppLocale.use(const Locale('en'));
    expect(voiceScribePageTitle, 'Voice settings');
    expect(appL10n.voiceScribeHotwordRules(3), '3 rules');
    await controller.refresh();
    expect(controller.error, 'Could not read voice settings. Retry.');
    AppLocale.use(AppLocale.ja);
    expect(voiceScribePageTitle, '音声設定');
    expect(appL10n.voiceScribeHotwordRules(3), '3件のルール');
    await controller.refresh();
    expect(controller.error, '音声設定を読み込めませんでした。もう一度お試しください。');
  });
}
