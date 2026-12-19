// Gallery of the chart kinds model cards gained after v1: scatter, bubble,
// radar, gauge, heatmap, stacked bars and areas, bars with a line on a second
// axis, in light and dark. Look at each image after regenerating
// (`--update-goldens`).

import 'dart:convert';
import 'dart:math' as math;

import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

String j(Object json) => jsonEncode(json);

final scatter = j({
  'type': 'chart',
  'title': 'Height & Weight',
  'kind': 'scatter',
  'xLabel': 'Height',
  'xUnit': 'cm',
  'yLabel': 'Weight',
  'unit': 'kg',
  'trend': true,
  'series': [
    {
      'name': 'male',
      'points': [
        for (var i = 0; i < 18; i++) [168 + (i * 7) % 20, 58 + ((i * 7) % 20) * 0.7 + (i * 13 % 9) - 4],
      ],
    },
    {
      'name': 'female',
      'points': [
        for (var i = 0; i < 18; i++) [154 + (i * 5) % 18, 46 + ((i * 5) % 18) * 0.55 + (i * 11 % 7) - 3],
      ],
    },
  ],
});

final bubble = j({
  'type': 'chart',
  'title': 'City: per capita income and housing prices',
  'kind': 'bubble',
  'xLabel': 'Per capita disposable income',
  'xUnit': '10k yuan',
  'yLabel': 'Housing price',
  'unit': '10k yuan/㎡',
  'series': [
    {
      'points': [
        {'x': 8.4, 'y': 6.6, 'size': 2185, 'label': 'Shanghai'},
        {'x': 8.1, 'y': 6.1, 'size': 2189, 'label': 'Beijing'},
        {'x': 7.6, 'y': 5.9, 'size': 1766, 'label': 'Shenzhen'},
        {'x': 7.2, 'y': 3.4, 'size': 1882, 'label': 'Guangzhou'},
        {'x': 7.0, 'y': 3.3, 'size': 1252, 'label': 'Hangzhou'},
        {'x': 6.0, 'y': 2.0, 'size': 1213, 'label': 'Chengdu'},
        {'x': 5.6, 'y': 1.6, 'size': 1374, 'label': 'Wuhan'},
      ],
    },
  ],
});

final radar = j({
  'type': 'chart',
  'title': 'Two phones',
  'kind': 'radar',
  'categories': ['Performance', 'Battery life', 'Camera', 'Screen', 'Weight', 'Price'],
  'max': 10,
  'series': [
    {
      'name': 'A',
      'values': [9, 6, 8.5, 8, 5, 4],
    },
    {
      'name': 'B',
      'values': [7, 9, 6.5, 7, 8, 8],
    },
  ],
});

final gauges = j({
  'type': 'row',
  'children': [
    {
      'type': 'chart',
      'kind': 'gauge',
      'value': 72,
      'unit': '%',
      'label': 'CPU',
      'target': 80,
      'bands': [
        {'to': 60, 'tone': 'good'},
        {'to': 85, 'tone': 'warn'},
        {'to': 100, 'tone': 'bad'},
      ],
    },
    {'type': 'chart', 'kind': 'gauge', 'value': 3260, 'max': 5000, 'unit': 'step', 'label': 'Steps today'},
  ],
});

final calendar = j({
  'type': 'chart',
  'title': 'Commits over the past year',
  'kind': 'heatmap',
  'x': [for (var w = 0; w < 53; w++) w % 9 == 0 ? '${(w ~/ 4.4) + 1}month' : ''],
  'y': ['', 'one', '', 'three', '', 'five', ''],
  'values': [
    for (var d = 0; d < 7; d++)
      [
        for (var w = 0; w < 53; w++)
          if (w == 52 && d > 3) null else ((math.sin(w * 0.37 + d) + 1) * 3 + (w * d % 5)).floor() % 11,
      ],
  ],
  'unit': 'times',
});

final matrix = j({
  'type': 'chart',
  'title': 'Correlation coefficient',
  'kind': 'heatmap',
  'x': ['Income', 'Expense', 'Savings', 'Age', 'Debt'],
  'y': ['Income', 'Expense', 'Savings', 'Age', 'Debt'],
  'values': [
    [1, 0.82, 0.64, 0.31, -0.42],
    [0.82, 1, 0.12, 0.18, 0.05],
    [0.64, 0.12, 1, 0.45, -0.71],
    [0.31, 0.18, 0.45, 1, -0.2],
    [-0.42, 0.05, -0.71, -0.2, 1],
  ],
});

final stacked = j({
  'type': 'chart',
  'title': 'Revenue by Channel',
  'kind': 'bar',
  'stacked': true,
  'categories': ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun'],
  'series': [
    {
      'name': 'Online',
      'values': [32, 38, 41, 45, 52, 58],
    },
    {
      'name': 'Store',
      'values': [24, 22, 26, 25, 27, 29],
    },
    {
      'name': 'Wholesale',
      'values': [12, 15, 11, 14, 16, 18],
    },
  ],
  'unit': '10k yuan',
});

final combo = j({
  'type': 'chart',
  'title': 'Revenue & Growth',
  'kind': 'bar',
  'categories': ['2020', '2021', '2022', '2023', '2024', '2025'],
  'series': [
    {
      'name': 'Revenue',
      'values': [120, 156, 171, 210, 268, 301],
    },
    {
      'name': 'Year-over-year growth',
      'kind': 'line',
      'axis': 'right',
      'values': [8, 30, 9.6, 22.8, 27.6, 12.3],
    },
  ],
  'unit': '100m yuan',
  'unitRight': '%',
});

final area = j({
  'type': 'chart',
  'title': 'Daily traffic breakdown',
  'kind': 'area',
  'stacked': true,
  'categories': ['0h', '4h', '8h', '12:00', '16:00', '20:00', '24:00'],
  'series': [
    {
      'name': 'Video',
      'values': [3.2, 1.1, 4.5, 6.8, 6.1, 9.4, 5.2],
    },
    {
      'name': 'Web',
      'values': [1.2, 0.4, 2.8, 3.1, 3.4, 2.6, 1.5],
    },
    {
      'name': 'Other',
      'values': [0.6, 0.3, 1.1, 1.4, 1.2, 1.3, 0.8],
    },
  ],
  'unit': 'GB',
});

final hbar = j({
  'type': 'chart',
  'title': 'Department Budgets',
  'kind': 'hbar',
  'stacked': true,
  'categories': ['R&D', 'Marketing', 'Sales', 'Operations'],
  'series': [
    {
      'name': 'HR',
      'values': [420, 160, 220, 120],
    },
    {
      'name': 'Other',
      'values': [130, 210, 90, 60],
    },
  ],
  'unit': '10k yuan',
});

Future<bool> _ok(String _) async => true;

Widget scoped(String source) => DshUiScope(
  sessionId: 's1',
  messageId: 'a1',
  state: DshUiState.live,
  onReply: _ok,
  onAskResend: _ok,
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

final _sheets = <String, (double, List<Widget> Function())>{
  'points': (1110, () => [scoped(scatter), scoped(bubble), scoped(radar)]),
  'grids': (1010, () => [scoped(gauges), scoped(calendar), scoped(matrix)]),
  'stacks': (1270, () => [scoped(stacked), scoped(combo), scoped(area), scoped(hbar)]),
};

void main() {
  setUpAll(loadTestFonts);

  for (final MapEntry(key: name, value: (height, build)) in _sheets.entries) {
    for (final brightness in Brightness.values) {
      final suffix = brightness == Brightness.dark ? 'dark' : 'light';
      testWidgets('dsh-ui charts $name ($suffix)', (tester) async {
        usePhoneView(tester);
        tester.view.physicalSize = Size(780, height * 2);
        await tester.pumpWidget(testApp(Scaffold(body: sheet(build())), brightness: brightness));
        await tester.pump(const Duration(milliseconds: 600));
        await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/dsh_ui_charts_${name}_$suffix.png'));
      });
    }
  }
}
