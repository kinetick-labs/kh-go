import 'dart:convert';
import 'dart:io';

import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui_model.dart';
import 'package:dsh_app/ui/plugins/view/plugin_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final kit = Directory('../sdk/plugin-kit');
  test('App and SDK agree on v2 diagnostics and 256 quantised colour corrections', () {
    final kitPath = jsonEncode(kit.absolute.path);
    // The SDK defaults to Chinese diagnostics; the App is English-only, so ask
    // the SDK for its English catalogue while keeping the same batch inputs.
    final script =
        '''
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
const kit = $kitPath;
const { checkView } = await import(pathToFileURL(kit + '/lib/view-check.js').href);
const { readableColor } = await import(pathToFileURL(kit + '/lib/style-check.js').href);
const cases = JSON.parse(readFileSync(kit + '/test/parity/style-inputs.json', 'utf8'));
const results = cases.map(c => {
  const parsed = checkView(c.view, { budget: c.budget, data: c.data, lang: 'en' });
  return { name: c.name, fatal: parsed.fatal, title: parsed.title,
    issues: parsed.issues.map(({ path, message }) => ({ path, message })) };
});
let seed = 0x125678;
const colors = [];
for (let i = 0; i < 256; i++) {
  seed = (Math.imul(seed, 1664525) + 1013904223) & 0xffffff;
  const background = (seed * 31 + i * 997) & 0xffffff;
  colors.push({ input: seed, background, corrected: readableColor(seed, background) });
}
process.stdout.write(JSON.stringify({ cases: results, colors }));
''';
    final process = Process.runSync('node', ['--input-type=module', '-e', script]);
    expect(process.exitCode, 0, reason: '${process.stderr}');
    final expected = jsonDecode(process.stdout as String) as Map;
    final inputs = jsonDecode(File('${kit.path}/test/parity/style-inputs.json').readAsStringSync()) as List;
    final results = <Map<String, Object?>>[];
    for (final c in inputs.cast<Map>()) {
      final budget = PluginViewBudget.values.byName(c['budget'] as String);
      final parsed = parsePluginView(c['view'], data: c['data'], budget: budget);
      results.add(switch (parsed) {
        DshUiInvalid(:final error) => {
          'name': c['name'],
          'fatal': true,
          'title': null,
          'issues': [
            {'path': error.path, 'message': error.message},
          ],
        },
        DshUiParsed(:final view) => {
          'name': c['name'],
          'fatal': false,
          'title': view.title,
          'issues': [
            for (final issue in view.issues) {'path': issue.path, 'message': issue.message},
          ],
        },
      });
    }
    expect(results, expected['cases']);
    for (final c in (expected['colors'] as List).cast<Map>()) {
      expect(dshUiReadableColor(c['input'] as int, c['background'] as int), c['corrected']);
    }
  }, skip: kit.existsSync() ? null : 'Requires the SDK checkout and Node.js.');
}
