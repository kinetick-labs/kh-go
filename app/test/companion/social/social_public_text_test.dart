import 'package:dsh_app/companion/social/social_public_text.dart';
import 'package:dsh_app/companion/social/social_types.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('public text preserves single word slashes and rejects redacted path shapes', () {
    final samples = {
      for (final text in [
        'Hot tea/Cold tea',
        'A pinch of salt/sugar each',
        'km/h',
        'yuan/cup',
        'December/9th',
        'café/thé',
        'e\u0301/a',
        'Tea/Water',
        for (final separator in [';', '?', '!', '、', ' ']) 'Hot tea/Cold tea${separator}Sunny/Rainy',
        'tea/coffee',
        '2026/12/09',
        'https://example.org/a',
        'View/Ledger',
      ])
        text: text,
      for (final path in [
        '/home/Fern/report.md',
        '/tmp/tea.txt',
        '/Ledger/Memo.txt',
        r'C:\Notes\tea.txt',
        r'\\host\share\tea.txt',
        '~/Notes/tea.txt',
        './Notes/tea.txt',
        '../Notes/tea.txt',
        'file:///leaf/tea.txt',
      ])
        'The file is at $path': 'The file is at •••',
      'Look at /home.': 'Look at •••',
      'Look at /tmp.': 'Look at •••',
      'The file is at /secret.txt': 'The file is at •••',
      'View /secret.txt': 'View •••',
      'Path: /memo': 'Path: •••',
      'Hot tea / cold tea': 'Hot tea / cold tea',
      'Red/Blue/Green': 'Red/Blue/Green',
      'Hot tea/cold tea; sunny/rainy': 'Hot tea/cold tea; sunny/rainy',
      'Hot tea/cold tea, sunny/rainy': 'Hot tea/cold tea, sunny/rainy',
    };
    final rejected = throwsA(
      isA<SocialException>().having((error) => error.failure, 'failure', SocialFailure.privateText),
    );
    for (final entry in samples.entries) {
      expect(socialPublicText(entry.key), entry.value, reason: entry.key);
      expect(
        () => requirePublicText([entry.key]),
        entry.key == entry.value ? returnsNormally : rejected,
        reason: entry.key,
      );
    }
  });
}
