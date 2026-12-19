// Gallery of live dsh-ui cards (`"v": 2`): a calculator, a plot driven by
// sliders, an area chart, quizzes and a form, in light and dark. Look at
// each image after regenerating (`--update-goldens`).

import 'dart:convert';

import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui.dart';
import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui_live.dart' show resetDshUiLiveMemory;
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

String j(Object json) => jsonEncode(json);

final budget = j({
  'v': 2,
  'type': 'stack',
  'title': 'Shopping budget',
  'data': {'price': 5000, 'discount': 20, 'qty': 2},
  'calc': {'total': 'price*qty*(1-discount/100)', 'saved': 'price*qty-total'},
  'children': [
    {
      'type': 'row',
      'children': [
        {
          'type': 'metric',
          'label': 'Paid',
          'value': {'=': 'total', 'prefix': '¥', 'digits': 0},
        },
        {
          'type': 'metric',
          'label': 'Saved',
          'value': {'=': 'saved', 'prefix': '¥', 'digits': 0},
          'tone': 'good',
        },
      ],
    },
    {'type': 'slider', 'label': 'Unit price', 'bind': 'price', 'min': 500, 'max': 10000, 'step': 100, 'prefix': '¥'},
    {'type': 'slider', 'label': 'Discount', 'bind': 'discount', 'min': 0, 'max': 50, 'step': 5, 'unit': '%'},
    {'type': 'stepper', 'label': 'Quantity', 'bind': 'qty', 'min': 1, 'max': 10},
  ],
});

final projectile = j({
  'v': 2,
  'type': 'stack',
  'title': 'Projectile motion',
  'data': {'angle': 53, 'v': 14},
  'calc': {'rad': 'angle*pi/180', 'range': 'v^2*sin(2*rad)/9.8', 'height': '(v*sin(rad))^2/(2*9.8)'},
  'children': [
    {
      'type': 'plot',
      'x': [0, 22],
      'y': [0, 11],
      'fn': {
        'fn': 'x*tan(rad) - 9.8*x^2/(2*v^2*cos(rad)^2)',
        'x': [
          0,
          {'=': 'range'},
        ],
        'name': 'Route',
      },
      'marks': [
        {
          'x': {'=': 'range/2'},
          'y': {'=': 'height'},
          'label': 'Highest point',
        },
        {
          'x': {'=': 'range'},
          'y': 0,
          'label': {'=': 'range', 'digits': 1, 'suffix': ' m'},
        },
      ],
      'xLabel': 'Distance (m)',
      'yLabel': 'Height (m)',
    },
    {
      'type': 'row',
      'children': [
        {
          'type': 'metric',
          'label': 'Range',
          'value': {'=': 'range', 'digits': 1, 'suffix': ' m'},
        },
        {
          'type': 'metric',
          'label': 'Max height',
          'value': {'=': 'height', 'digits': 1, 'suffix': ' m'},
        },
      ],
    },
    {'type': 'slider', 'label': 'Launch angle', 'bind': 'angle', 'min': 15, 'max': 75, 'step': 1, 'unit': '°'},
    {'type': 'slider', 'label': 'Initial velocity', 'bind': 'v', 'min': 5, 'max': 20, 'step': 1, 'unit': 'm/s'},
  ],
});

final curves = j({
  'v': 2,
  'type': 'stack',
  'title': 'Quadratic function',
  'data': {'a': 1, 'b': 0},
  'children': [
    {
      'type': 'plot',
      'x': [-4, 4],
      'fn': [
        {'fn': 'a*x^2 + b', 'name': 'y = ax² + b'},
        {'fn': '2*a*x', 'name': 'Derivative'},
      ],
    },
    {
      'type': 'segmented',
      'label': 'a',
      'bind': 'a',
      'options': [
        {'label': '-1', 'value': '-1'},
        {'label': '0.5', 'value': '0.5'},
        {'label': '1', 'value': '1'},
        {'label': '2', 'value': '2'},
      ],
    },
  ],
});

final area = j({
  'type': 'chart',
  'title': 'Active this week',
  'kind': 'area',
  'categories': ['one', 'two', 'three', 'four', 'five', 'six', 'day'],
  'series': [
    {
      'name': 'This week',
      'values': [32, 41, 38, 52, 49, 66, 58],
    },
    {
      'name': 'Last week',
      'values': [28, 30, 35, 33, 40, 44, 47],
    },
  ],
  'unit': 'Minutes',
});

final quiz = j({
  'v': 2,
  'type': 'stack',
  'title': 'Quiz',
  'children': [
    {
      'type': 'quiz',
      'question': 'What is the approximate speed of light in a vacuum?',
      'options': ['30,000 km/s', '300,000 km/s', '3 million km/s'],
      'answer': 1,
      'explain': 'about **299,792 km/s**, usually written as 300,000 km/s.',
    },
    {
      'type': 'quiz',
      'question': 'Which of the following are prime numbers?',
      'options': ['2', '9', '11', '15'],
      'answer': [0, 2],
    },
  ],
});

final form = j({
  'v': 2,
  'type': 'form',
  'title': 'Travel preferences',
  'submitLabel': 'Generate itinerary',
  'children': [
    {
      'type': 'segmented',
      'label': 'Pace',
      'bind': 'pace',
      'value': 'easy',
      'options': [
        {'label': 'Relaxed', 'value': 'easy'},
        {'label': 'Moderate', 'value': 'mid'},
        {'label': 'Compact', 'value': 'tight'},
      ],
    },
    {
      'type': 'chips',
      'label': 'Want to go',
      'bind': 'likes',
      'multi': true,
      'value': ['food', 'museum'],
      'options': [
        {'label': 'Food', 'value': 'food'},
        {'label': 'Museum', 'value': 'museum'},
        {'label': 'Nature', 'value': 'nature'},
        {'label': 'Shopping', 'value': 'shop'},
      ],
    },
    {'type': 'stepper', 'label': 'Days', 'bind': 'days', 'value': 3, 'min': 1, 'max': 14},
    {'type': 'toggle', 'label': 'With kids', 'bind': 'kids'},
  ],
});

Future<bool> _ok(String _) async => true;

Widget scoped(String source, {DshUiState state = DshUiState.live}) => DshUiScope(
  sessionId: 's1',
  messageId: 'a1',
  state: state,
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
  'tools': (1500, () => [scoped(budget), scoped(projectile)]),
  'more': (1660, () => [scoped(curves), scoped(area), scoped(form)]),
  'quiz': (900, () => [KeyedSubtree(key: const ValueKey('quiz'), child: scoped(quiz))]),
};

void main() {
  setUpAll(loadTestFonts);
  setUp(resetDshUiLiveMemory);

  for (final MapEntry(key: name, value: (height, build)) in _sheets.entries) {
    for (final brightness in Brightness.values) {
      final suffix = brightness == Brightness.dark ? 'dark' : 'light';
      testWidgets('dsh-ui live $name ($suffix)', (tester) async {
        usePhoneView(tester);
        tester.view.physicalSize = Size(780, height * 2);
        await tester.pumpWidget(testApp(Scaffold(body: sheet(build())), brightness: brightness));
        await tester.pump(const Duration(milliseconds: 600));
        if (name == 'quiz') {
          // The first answered wrong (the right one shows); the second half picked.
          await tester.tap(find.text('30,000 km/s'));
          await tester.tap(find.text('11'));
          await pumpFrames(tester, 30);
        }
        await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/dsh_ui_live_${name}_$suffix.png'));
      });
    }
  }
}
