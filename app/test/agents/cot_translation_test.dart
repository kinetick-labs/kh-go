// The reasoning translation controller: one fragment at a time, cached by
// text, the streaming tail left alone, failures keep the original.

import 'dart:async';

import 'package:dsh_app/state/cot_translation_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('translates complete paragraphs in order, reuses the cache', () async {
    final asked = <String>[];
    final translation = ReasoningTranslation(
      maxTextChars: 4000,
      translate: (text) async {
        asked.add(text);
        return '【$text】';
      },
    );
    addTearDown(translation.dispose);
    translation.update('One.\n\nTwo.\n\nThr', running: true);
    await pumpEventQueue();
    expect(asked, ['One.', 'Two.']);
    expect(translation.text, '【One.】\n\n【Two.】\n\nThr');
    expect(translation.pending, isFalse);
    // The tail completes: only it goes out.
    translation.update('One.\n\nTwo.\n\nThree.', running: false);
    await pumpEventQueue();
    expect(asked, ['One.', 'Two.', 'Three.']);
    expect(translation.text, '【One.】\n\n【Two.】\n\n【Three.】');
    expect(translation.hasTranslation, isTrue);
  });

  test('a failure keeps the original until retry', () async {
    var fail = true;
    final translation = ReasoningTranslation(
      maxTextChars: 4000,
      translate: (text) async {
        if (fail) throw StateError('offline');
        return 'ok:$text';
      },
    );
    addTearDown(translation.dispose);
    translation.update('Alpha.\n\nBeta.', running: false);
    await pumpEventQueue();
    expect(translation.failed, isTrue);
    expect(translation.text, 'Alpha.\n\nBeta.');
    // Updates don't hammer a failing service.
    translation.update('Alpha.\n\nBeta.', running: false);
    await pumpEventQueue();
    expect(translation.failed, isTrue);
    fail = false;
    translation.retry();
    await pumpEventQueue();
    expect(translation.failed, isFalse);
    expect(translation.text, 'ok:Alpha.\n\nok:Beta.');
  });

  test('dispose stops publishing', () async {
    final gate = Completer<String>();
    final translation = ReasoningTranslation(maxTextChars: 4000, translate: (_) => gate.future);
    var notified = 0;
    translation.addListener(() => notified++);
    translation.update('Gamma.', running: false);
    final before = notified;
    translation.dispose();
    gate.complete('done');
    await pumpEventQueue();
    expect(notified, before);
  });

  test('only reasoning outside the target script is worth translating', () {
    expect(reasoningNeedsTranslation('Let me check the pubspec first.', 'zh'), isTrue);
    expect(reasoningNeedsTranslation('First check the locked version in pubspec, then decide how to change it.', 'zh'), isFalse);
    expect(reasoningNeedsTranslation('Look at the implementation of `ProviderScope.containerOf` in `flutter_riverpod`', 'zh-CN'), isFalse);
    expect(reasoningNeedsTranslation('Take a look at the version first.', 'en'), isTrue);
    expect(reasoningNeedsTranslation('Let me check the pubspec first.', 'en'), isFalse);
    expect(reasoningNeedsTranslation('The button says Log in here.', 'en'), isFalse);
  });

  test('a Chinese summary does not hide an English reasoning paragraph', () {
    const english = 'I will check how the settings are saved.';
    const chinese = 'First sort out the settings save flow, then confirm whether the language and configuration used by each step are correct.';
    expect(reasoningNeedsTranslation('$english\n\n$chinese', 'zh-CN'), isTrue);
    expect(reasoningNeedsTranslation('$chinese\n$english', 'zh'), isTrue);
    expect(reasoningNeedsTranslation('$chinese\n\n`ProviderScope.containerOf`', 'zh'), isFalse);
    expect(reasoningNeedsTranslation('$chinese\n\nx y z', 'zh'), isFalse);
  });

  test('short English words still form sentences before a Chinese summary', () {
    const mixed = 'I see a bug. I have a fix. I need a test.\n\nFirst confirm the program startup and configuration saving flow, then check each step for omissions.';
    expect(reasoningNeedsTranslation(mixed, 'zh'), isTrue);
  });

  test('Chinese reasoning with quoted code keeps its original offer policy', () {
    const chinese = 'Below are the commands and sample code to check; first confirm what results they return.';
    for (final code in ['`git status`', '```dart\nreturn false;\n```', '~~~shell\ngit status\n~~~']) {
      expect(reasoningNeedsTranslation('$chinese\n\n$code', 'zh'), isFalse, reason: code);
    }
    expect(reasoningNeedsTranslation('$chinese\n\nI will check `git status` again.', 'zh'), isTrue);
  });

  test('math notation in Chinese reasoning is not a foreign script', () {
    for (final text in ['Let θ be the angle of incidence; first calculate the value of sin θ.', 'Learning rate α is 0.001, taking 300µs.', 'Take a continuous function on ℝ.']) {
      expect(reasoningNeedsTranslation(text, 'zh'), isFalse, reason: text);
    }
    expect(reasoningNeedsTranslation('Θα ελέγξω πρώτα τις ρυθμίσεις.', 'zh'), isTrue);
    expect(reasoningNeedsTranslation('Θα ελέγξω πρώτα τις ρυθμίσεις.', 'en'), isTrue);
  });

  test('display math in Chinese reasoning does not count as English prose', () {
    const chinese = 'First compute the objective function for each input, then choose the parameter that maximizes the result.';
    const operator = r'\operatorname{arg max}_{x} f(x)';
    for (final delimiters in [(r'$$', r'$$'), (r'\[', r'\]')]) {
      final (open, close) = delimiters;
      for (final formula in ['$open$operator$close', '$open\n$operator\n$close']) {
        expect(reasoningNeedsTranslation('$chinese\n\n$formula', 'zh'), isFalse, reason: formula);
        expect(reasoningNeedsTranslation('$chinese\n\n$formula\nI will check again.', 'zh'), isTrue);
      }
    }
  });

  test('offers Chinese translation for non-Latin source scripts', () {
    for (final text in [
      'Сначала проверю настройки.',
      'First, check the settings.',
      '먼저 설정을 확인하겠습니다.',
      'سأتحقق من الإعدادات أولاً.',
      'ตรวจสอบการตั้งค่าก่อน',
    ]) {
      expect(reasoningNeedsTranslation(text, 'zh'), isTrue, reason: text);
      expect(reasoningNeedsTranslation(text, 'zh-CN'), isTrue, reason: text);
    }
  });

  test('foreign script is not hidden by nearby Han characters', () {
    expect(reasoningNeedsTranslation('I will check the settings before making changes.', 'zh'), isTrue);
    expect(reasoningNeedsTranslation('Проверю настройки configuration', 'zh'), isTrue);
    expect(reasoningNeedsTranslation('설정을 확인합니다 Settings', 'zh'), isTrue);
  });

  test('preserves Chinese with technical identifiers and neutral text', () {
    expect(reasoningNeedsTranslation('Look at the ProviderScope implementation in flutter_riverpod.', 'zh'), isFalse);
    expect(reasoningNeedsTranslation('Please confirm the current settings first, then start editing.', 'zh'), isFalse);
    for (final text in ['', '  ', '123 + 456', '… ✅']) {
      expect(reasoningNeedsTranslation(text, 'zh'), isFalse, reason: text);
    }
  });

  test('counts accented Latin words and supplementary Han by Unicode script', () {
    expect(reasoningNeedsTranslation('Sí, revisaré la configuración.', 'zh'), isTrue);
    expect(reasoningNeedsTranslation('é', 'zh'), isTrue);
    expect(reasoningNeedsTranslation('𠀀𠀁𠀂 id', 'zh'), isFalse);
  });

  test('non-Chinese targets retain the existing offer policy', () {
    for (final target in ['en', 'ru', 'ja', 'ko', 'es']) {
      expect(reasoningNeedsTranslation('Check settings first.', target), isTrue);
    }
  });
}
