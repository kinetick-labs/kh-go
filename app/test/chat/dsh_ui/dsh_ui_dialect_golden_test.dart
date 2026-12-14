// genui blocks (docs/design/plugin-seams.md) as the chat draws them, in
// light and dark. Look at each image after regenerating (`--update-goldens`).

import 'dart:convert';

import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

String j(Object json) => jsonEncode(json);

/// A build report: figures, a table, progress, a warning, and two parts the
/// app leaves to KH Go Web.
final report = j({
  'title': 'Builds this week',
  'items': [
    {
      'type': 'grid',
      'cols': 3,
      'items': [
        {'type': 'stat', 'label': 'Passed', 'value': '26', 'delta': '+4'},
        {'type': 'stat', 'label': 'Failed', 'value': '2', 'delta': '-1'},
        {'type': 'stat', 'label': 'Average latency', 'value': '6.2 points'},
      ],
    },
    {
      'type': 'table',
      'columns': ['Task', 'Status', 'Time (s)'],
      'rows': [
        ['lint', 'Passed', 42],
        ['unit', 'Passed', 318],
        ['e2e', 'Failed', 905],
      ],
    },
    {
      'type': 'steps',
      'current': 1,
      'steps': [
        {'title': 'Pull code'},
        {'title': 'Run tests', 'desc': 'e2e shard 2 timed out'},
        {'title': 'Release'},
      ],
    },
    {'type': 'callout', 'tone': 'warning', 'title': 'Note', 'content': 'The e2e [logs](https://ci.example/1) show ==timeout==; rerun once first'},
    {'type': 'echart', 'preset': 'line', 'data': []},
    {'type': 'button', 'label': 'Rerun', 'action': 'rerun'},
  ],
});

/// An explainer: a card with an eyebrow, a list, a timeline and code.
final explainer = j({
  'items': [
    {'type': 'text', 'size': 'h1', 'content': 'Release process'},
    {
      'type': 'card',
      'tone': 'info',
      'eyebrow': 'Chapter 1',
      'title': 'Prepared',
      'items': [
        {
          'type': 'list',
          'items': [
            {'title': 'Code freeze', 'desc': 'After Thursday 18:00, only merge fixes'},
            {'title': 'Run full suite', 'desc': 'Over 6,000 tests, about 25 minutes'},
          ],
        },
      ],
    },
    {
      'type': 'timeline',
      'items': [
        {'time': '10-29', 'title': 'Candidate version', 'desc': 'Internal trial'},
        {'time': '10-30', 'title': 'Beta'},
      ],
    },
    {
      'type': 'keyvalue',
      'pairs': [
        {'key': 'Version', 'value': '0.10.0'},
        {'key': 'Engine', 'value': 'KH Go 0.2.1-rc.4'},
      ],
    },
    {'type': 'code', 'lang': 'sh', 'code': 'flutter build apk --release'},
  ],
});

Widget block(String source) => DshUiScope(
  sessionId: 's1',
  messageId: 'a1',
  state: DshUiState.live,
  onReply: (_) async => true,
  onAskResend: (_) async => true,
  child: DshUiBlock(source: source),
);

Widget sheet(List<Widget> children) => AppBackdrop(
  child: SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 56, 16, 40),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 24), children[i]],
      ],
    ),
  ),
);

void main() {
  setUpAll(loadTestFonts);

  for (final brightness in Brightness.values) {
    final suffix = brightness == Brightness.dark ? 'dark' : 'light';
    testWidgets('genui dialect ($suffix)', (tester) async {
      usePhoneView(tester);
      tester.view.physicalSize = const Size(780, 1960 * 2);
      await tester.pumpWidget(testApp(Scaffold(body: sheet([block(report), block(explainer)])), brightness: brightness));
      await tester.pump(const Duration(milliseconds: 400));
      await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/dsh_ui_dialect_$suffix.png'));
    });
  }
}
