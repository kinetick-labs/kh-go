import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('English UI copy contains no Chinese characters', () {
    final arb = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, dynamic>;
    final cjk = RegExp(r'[\u3400-\u4dbf\u4e00-\u9fff]');
    // Native language names in the language picker are the only intentional exceptions.
    const allowed = {'localeZh', 'localeJa'};
    final offenders = [
      for (final entry in arb.entries)
        if (entry.value is String && !allowed.contains(entry.key) && cjk.hasMatch(entry.value as String))
          '${entry.key}: ${entry.value}',
    ];
    expect(offenders, isEmpty);
  });
}
