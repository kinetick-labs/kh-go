// Gallery of dsh-ui views: every component, the skeleton, the fallbacks, and
// the answer states, in light and dark. Look at each image after
// regenerating (`--update-goldens`).

import 'dart:convert';

import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

String j(Object json) => jsonEncode(json);

final spending = j({
  'type': 'stack',
  'title': 'Spending over the last 6 months',
  'children': [
    {
      'type': 'row',
      'children': [
        {'type': 'metric', 'label': 'Monthly avg', 'value': '¥4,180'},
        {'type': 'metric', 'label': 'Max', 'value': '¥5,920', 'tone': 'warn', 'caption': 'August, including airfare'},
      ],
    },
    {
      'type': 'chart',
      'kind': 'bar',
      'categories': ['May', 'Jun', 'Jul', 'Aug', 'Sep', 'October'],
      'series': [
        {
          'name': 'Expense',
          'values': [3800, 4100, 3650, 5920, 4010, 3600],
        },
      ],
      'unit': 'yuan',
    },
  ],
});

final trend = j({
  'type': 'stack',
  'title': 'Income & Expenses',
  'children': [
    {
      'type': 'chart',
      'kind': 'line',
      'categories': [for (var m = 1; m <= 12; m++) '$m month'],
      'series': [
        {
          'name': 'Income',
          'values': [8.2, 8.4, 8.1, 9.0, 9.3, 9.1, 9.8, 10.2, 9.9, 10.6, 10.4, 11.2],
        },
        {
          'name': 'Expense',
          'values': [6.1, 5.8, 6.4, 6.0, 7.2, 6.8, 7.1, 8.4, 6.9, 7.3, 7.0, 7.6],
        },
      ],
      'unit': 'Thousand yuan',
      'caption': 'Sample data, not your actual bill',
    },
    {
      'type': 'row',
      'children': [
        {'type': 'metric', 'label': 'Annual income', 'value': '¥114k', 'tone': 'good'},
        {'type': 'metric', 'label': 'Annual expenses', 'value': '¥82k'},
        {'type': 'metric', 'label': 'Savings rate', 'value': '28%', 'caption': '4 points higher than last year'},
      ],
    },
  ],
});

final shares = j({
  'type': 'stack',
  'title': 'Repository language',
  'children': [
    {
      'type': 'chart',
      'kind': 'hbar',
      'categories': ['Dart', 'Kotlin', 'Shell', 'TypeScript', 'C'],
      'series': [
        {
          'values': [68.4, 17.2, 7.9, 4.6, 1.9],
        },
      ],
      'unit': '%',
    },
    {
      'type': 'chart',
      'kind': 'donut',
      'categories': ['Rent', 'Dining', 'Transport', 'Entertainment', 'Other'],
      'series': [
        {
          'values': [3200, 1450, 420, 600, 380],
        },
      ],
      'unit': 'yuan',
    },
  ],
});

final plan = j({
  'type': 'stack',
  'title': 'Migration plan',
  'children': [
    {'type': 'text', 'text': 'First migrate the **database** to the new cluster, then switch read traffic. The whole process is expected to take `2` days.'},
    {
      'type': 'steps',
      'items': [
        {'label': 'Back up old database', 'status': 'done'},
        {'label': 'Dual-write for 24 hours', 'status': 'current', 'detail': 'Ran for 9 hours, no differences'},
        {'label': 'Switch read traffic', 'status': 'todo'},
        {'label': 'Take old database offline', 'status': 'failed', 'detail': '2 more services are connecting directly'},
      ],
    },
    {'type': 'callout', 'tone': 'warn', 'text': 'Before switching read traffic, first change the 2 services that connect directly to the old database.'},
    {'type': 'callout', 'text': 'Write latency increases by about 3 ms during dual writes.'},
  ],
});

final choose = j({
  'type': 'stack',
  'title': 'Choose an option',
  'children': [
    {
      'type': 'compare',
      'items': [
        {
          'title': 'Option A',
          'badge': 'Recommended',
          'rows': [
            ['Monthly payment', '¥4,200'],
            ['Total interest', '¥312k'],
            ['Term', '30 years'],
          ],
        },
        {
          'title': 'Option B',
          'rows': [
            ['Monthly payment', '¥5,100'],
            ['Total interest', '¥228k'],
            ['Term', '20 years'],
          ],
        },
      ],
    },
    {
      'type': 'options',
      'id': 'plan',
      'options': [
        {'label': 'Option A'},
        {'label': 'Option B'},
        {'label': 'None of them, calculate again', 'description': 'Change the down payment ratio and recalculate'},
      ],
    },
  ],
});

final toppings = j({
  'type': 'stack',
  'title': 'Which components to install',
  'children': [
    {
      'type': 'options',
      'id': 'parts',
      'multi': true,
      'options': [
        {'label': 'Node.js 22', 'description': 'About 60 MB'},
        {'label': 'Python 3.12'},
        {'label': 'Rust toolchain', 'description': 'About 400 MB, slower to download'},
      ],
    },
  ],
});

final deploy = j({
  'type': 'stack',
  'title': 'Deploy to production',
  'children': [
    {'type': 'text', 'tone': 'muted', 'text': 'Will restart 3 instances; about 30 seconds of unavailability during that time.'},
    {'type': 'confirm', 'id': 'go', 'confirmLabel': 'Start deployment', 'cancelLabel': 'Wait a bit'},
  ],
});

final quick = j({
  'type': 'options',
  'id': 'q',
  'options': [
    {'label': 'Continue'},
    {'label': 'Try another way'},
  ],
});

/// options + "Other (fill in your own)": the appearance when one item is selected, a sentence is filled in, and the send button lights up.
final free = j({
  'type': 'stack',
  'title': 'Should we calculate it first?',
  'children': [
    {
      'type': 'options',
      'id': 'f',
      'freetext': true,
      'options': [
        {'label': 'Start directly'},
        {'label': 'Calculate cost first'},
      ],
    },
  ],
});

final wide = j({
  'type': 'stack',
  'title': 'Daily active',
  'children': [
    {
      'type': 'chart',
      'kind': 'line',
      'categories': [for (var d = 1; d <= 70; d++) '$d day'],
      'series': [
        {
          'values': [for (var d = 1; d <= 70; d++) 1200 + (d * 37 % 400) + d * 6],
        },
      ],
    },
    {'type': 'gauge', 'value': 3},
  ],
});

final four = j({
  'type': 'compare',
  'items': [
    for (final (name, price) in [('Starter', '¥0'), ('Standard', '¥30'), ('Pro', '¥98'), ('Team', '¥298')])
      {
        'title': name,
        if (name == 'Pro') 'badge': 'Popular',
        'rows': [
          ['Monthly fee', price],
          ['Storage', name == 'Starter' ? '5 GB' : '100 GB'],
        ],
      },
  ],
});

final three = j({
  'type': 'compare',
  'items': [
    {
      'title': 'Self-hosted',
      'rows': [
        ['First-year cost', '¥24k'],
        ['Launch time', '6 weeks'],
      ],
    },
    {
      'title': 'Cloud hosting',
      'badge': 'Recommended',
      'rows': [
        ['First-year cost', '¥11k'],
        ['Launch time', '1 week'],
      ],
    },
    {
      'title': 'Outsourced',
      'rows': [
        ['First-year cost', '¥50k'],
        ['Launch time', '3 weeks'],
      ],
    },
  ],
});

final slices = j({
  'type': 'chart',
  'kind': 'donut',
  'categories': ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'],
  'series': [
    {
      'values': [30, 22, 15, 11, 8, 6, 5, 3],
    },
  ],
});

const partial =
    '{"type":"stack","title":"Spending over the past 6 months","children":[\n'
    ' {"type":"row","children":[\n'
    '  {"type":"metric","label":"Monthly average","value":"¥4,180"},\n'
    '  {"type":"metric","label":"Highest","value":"¥5,920"}]},\n'
    ' {"type":"chart","kind":"bar","categories":["May","June"';

Future<bool> _ok(String _) async => true;

Widget scoped(String source, {DshUiState state = DshUiState.live, bool streaming = false, bool closed = true}) =>
    DshUiScope(
      sessionId: 's1',
      messageId: 'a1',
      state: state,
      onReply: _ok,
      onAskResend: _ok,
      child: DshUiBlock(source: source, streaming: streaming, closed: closed),
    );

DshUiState answered(String text) => DshUiState(DshUiInteraction.answered, reply: parseDshUiReply(text));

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

final _sheets = <String, (double, List<Widget> Function())>{
  'display': (1640, () => [scoped(spending), scoped(trend), scoped(shares)]),
  'content': (1380, () => [scoped(plan), scoped(three), scoped(four)]),
  'answers': (
    2680,
    () => [
      KeyedSubtree(key: const ValueKey('live'), child: scoped(choose)),
      scoped(choose, state: answered('[dsh-ui reply] Choose a plan\nChoice: Plan A')),
      KeyedSubtree(key: const ValueKey('multi'), child: scoped(toppings)),
      KeyedSubtree(key: const ValueKey('free'), child: scoped(free)),
      scoped(free, state: answered('[dsh-ui reply] Do you want to calculate it first?\nChoice: Calculate cost first\nOther: Calculate total interest once first')),
      scoped(deploy),
      scoped(deploy, state: answered('[dsh-ui reply] Deploy to production\nConfirm: start deployment')),
      scoped(quick, state: DshUiState.running),
      scoped(quick, state: DshUiState.expired),
    ],
  ),
  'states': (
    1900,
    () => [
      scoped(partial, streaming: true, closed: false),
      scoped('{"type":"chart","categories":["a"], "series": [}'),
      scoped(partial, closed: false),
      KeyedSubtree(key: const ValueKey('wide'), child: scoped(wide)),
      scoped(slices),
    ],
  ),
};

Finder _painter(String name, {Finder? within}) {
  final match = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == name);
  return within == null ? match : find.descendant(of: within, matching: match);
}

void main() {
  setUpAll(loadTestFonts);

  for (final MapEntry(key: name, value: (height, build)) in _sheets.entries) {
    for (final brightness in Brightness.values) {
      final suffix = brightness == Brightness.dark ? 'dark' : 'light';
      testWidgets('dsh-ui $name ($suffix)', (tester) async {
        usePhoneView(tester);
        tester.view.physicalSize = Size(780, height * 2);
        await tester.pumpWidget(testApp(Scaffold(body: sheet(build())), brightness: brightness));
        await tester.pump(const Duration(milliseconds: 400));
        if (name == 'answers') {
          // Multi-select: tick two, so the send button is live.
          final multi = find.byKey(const ValueKey('multi'));
          await tester.tap(find.descendant(of: multi, matching: find.text('Node.js 22')));
          await tester.tap(find.descendant(of: multi, matching: find.text('Rust toolchain')));
          // options + custom input: choose one, write a sentence, and the send button lights up.
          final free = find.byKey(const ValueKey('free'));
          await tester.tap(find.descendant(of: free, matching: find.text('Calculate cost first')));
          await tester.enterText(
            find.descendant(of: free, matching: find.byType(TextField)),
            'Calculate total interest first',
          );
          await pumpFrames(tester, 12);
        }
        if (name == 'states') {
          // Touch the long line chart: the guide and the tooltip.
          final chart = _painter('_XYPainter', within: find.byKey(const ValueKey('wide')));
          final box = tester.getRect(chart);
          await tester.tapAt(Offset(box.left + box.width * 0.62, box.center.dy));
          await tester.pump(const Duration(milliseconds: 400));
        }
        await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/dsh_ui_${name}_$suffix.png'));
      });
    }
  }
}
