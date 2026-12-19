// SPDX-FileCopyrightText: 2026 Fei2411 and the DS Bot contributors
// SPDX-License-Identifier: Apache-2.0
// See THIRD_PARTY_NOTICES.md.
// Modified: cases from `ds-bot/test/views.test.js` translated to Dart;
// expectations follow the app's lenient rules (unknown properties ignored, a
// broken child becomes a placeholder, limits truncate, only a broken root
// fails), its smaller catalog and limits; Chinese messages.

import 'dart:convert';

import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> text([String value = 'hello']) => {'type': 'text', 'text': value};
Map<String, Object?> metric([String label = 'Progress', Object value = '70%']) => {
  'type': 'metric',
  'label': label,
  'value': value,
};
Map<String, Object?> options([String id = 'pick', Map<String, Object?> extra = const {}]) => {
  'type': 'options',
  'id': id,
  'options': [
    {'label': 'A'},
    {'label': 'B'},
    {'label': 'C', 'description': 'third'},
  ],
  ...extra,
};
Map<String, Object?> confirm([String id = 'go']) => {
  'type': 'confirm',
  'id': id,
  'confirmLabel': 'Ship',
  'cancelLabel': 'Wait',
};
Map<String, Object?> chart() => {
  'type': 'chart',
  'kind': 'bar',
  'categories': ['May', 'June', 'July'],
  'series': [
    {
      'name': 'Expenses',
      'values': [3800, 4100, 3650],
    },
  ],
  'unit': 'yuan',
};
Map<String, Object?> stack(List<Object?> children) => {'type': 'stack', 'children': children};

DshUiParse parse(Object? json) => parseDshUiUncached(jsonEncode(json));

DshUiView ok(Object? json) {
  final parsed = parse(json);
  if (parsed is DshUiInvalid) fail('expected a view, got ${parsed.error}');
  return (parsed as DshUiParsed).view;
}

DshUiIssue invalid(Object? json) {
  final parsed = parse(json);
  if (parsed is DshUiParsed) fail('expected invalid, got a view');
  return (parsed as DshUiInvalid).error;
}

List<DshUiNode> children(DshUiView view) => (view.root as DshUiLayout).children;

/// `count` component nodes, packed under the 16-child cap.
Map<String, Object?> nodes(int count) {
  if (count == 1) return text('x');
  final rest = count - 1;
  final width = rest < 16 ? rest : 16;
  final base = rest ~/ width;
  final extra = rest % width;
  return stack([for (var i = 0; i < width; i++) nodes(base + (i < extra ? 1 : 0))]);
}

void main() {
  group('ported from views.test.js', () {
    test('accepts every component and reports whether the card can be answered', () {
      for (final json in [text(), metric(), chart()]) {
        expect(ok(json).interactive, isFalse, reason: '${json['type']}');
      }
      for (final json in [options(), confirm()]) {
        expect(ok(json).interactive, isTrue, reason: '${json['type']}');
      }
      final card = ok(stack([text(), metric('Progress', 70), chart(), options(), confirm('ship')]));
      expect(card.interactive, isTrue);
      expect(card.issues, isEmpty);
      final metricNode = children(card)[1] as DshUiMetric;
      expect(metricNode.value, '70');
      final toned = ok({'type': 'metric', 'label': 'n', 'value': 70, 'tone': 'good'});
      expect((toned.root as DshUiMetric).tone, DshUiTone.good);
    });

    test('normalize unwraps XML-style arrays and coerces numeric strings', () {
      final wrapped = {
        'type': 'stack',
        'children': {
          'item': [
            text(),
            {
              'type': 'options',
              'id': 'env',
              'options': {
                'item': [
                  {'label': 'staging'},
                  {'label': 'prod'},
                ],
              },
            },
          ],
        },
      };
      final unwrapped = normalizeDshUi(wrapped) as Map<String, Object?>;
      expect(unwrapped['children'], isA<List<Object?>>());
      final second = (unwrapped['children'] as List)[1] as Map;
      expect(second['options'], isA<List<Object?>>());
      expect(ok(wrapped).interactive, isTrue);
      // Numeric strings land only on the numeric fields, never on labels or text.
      expect(normalizeDshUi({'type': 'progress', 'label': '70', 'percent': '70'}), {
        'type': 'progress',
        'label': '70',
        'percent': 70,
      });
      expect(normalizeDshUi({'type': 'metric', 'label': '70', 'value': '70'}), {
        'type': 'metric',
        'label': '70',
        'value': 70,
      });
      expect(normalizeDshUi(text('70')), text('70'), reason: 'text stays a string');
      expect(normalizeDshUi(metric('Progress', '70%')), metric('Progress', '70%'), reason: 'a non-numeric string stays a string');
      expect(normalizeDshUi({'value': 'NaN'}), {'value': 'NaN'});
      // Input is not mutated.
      expect(wrapped['children'], isA<Map<String, Object?>>());
      // A provider may nest the wrapper: { item: { item: [...] } } collapses too.
      final nested = ok({
        'type': 'stack',
        'children': {
          'item': {
            'item': [text()],
          },
        },
      });
      expect(children(nested).single, isA<DshUiText>());
    });

    test('an unknown component is a placeholder with the path and the catalog', () {
      final view = ok(
        stack([
          text(),
          metric(),
          {
            'type': 'gauge',
            'data': [1],
          },
        ]),
      );
      final placeholder = children(view)[2] as DshUiPlaceholder;
      expect(placeholder.issue.path, 'view.children[2].type');
      expect(
        placeholder.issue.message,
        'Unknown component "gauge"; available: stack, row, text, metric, chart, compare, steps, callout, options, confirm',
      );
      expect(view.issues, contains(placeholder.issue));
      // The other children still draw.
      expect(children(view)[0], isA<DshUiText>());
      expect(children(view)[1], isA<DshUiMetric>());

      // A broken root fails the whole block.
      expect(invalid(null).toString(), 'view: Expected a component object');
      expect(invalid(<Object?>[]).path, 'view.children');
      expect(invalid({'type': 'text'}).toString(), 'view.text: Expected a string');
      expect(invalid({'type': 'stack'}).path, 'view.children');
      expect(invalid({'type': 'stack', 'children': <Object?>[]}).message, contains('1 to 16'));
      expect(invalid({'type': 'nope'}).path, 'view.type');

      // Lenient where DS Bot is strict: unknown properties and tones.
      expect(ok({'type': 'text', 'text': 'hi', 'style': 'red'}).issues, isEmpty);
      final toned = ok({'type': 'metric', 'label': 'n', 'value': '1', 'tone': 'nope'});
      expect((toned.root as DshUiMetric).tone, isNull);
      expect(toned.issues.single.path, 'view.tone');

      // Too long a text is clipped and marked, not rejected.
      final long = ok({'type': 'text', 'text': 'x' * 2001});
      expect((long.root as DshUiText).text.length, 2001); // 2000 + '…'
      expect(long.root.truncation, 'Truncated: text too long');
      expect(long.issues.single.message, '2001 characters, exceeding the limit of 2000');
    });

    test('options, depth, node and child limits truncate instead of rejecting', () {
      final tooMany = ok(
        options('pick', {
          'options': [
            for (var i = 0; i < 9; i++) {'label': 'o$i'},
          ],
        }),
      );
      expect((tooMany.root as DshUiOptions).options, hasLength(8));
      expect(tooMany.root.truncation, 'Truncated: showing only the first 8 options');

      expect(invalid(options('pick', {'options': <Object?>[]})).path, 'view.options');
      final dup = ok(
        options('pick', {
          'options': [
            {'label': 'A'},
            {'label': 'A'},
          ],
        }),
      );
      expect((dup.root as DshUiOptions).labels, ['A']);
      expect(dup.issues.single.message, contains('Duplicate label "A"'));

      // Six levels draw; the seventh becomes a placeholder.
      Map<String, Object?> deep = text();
      for (var level = 1; level < 6; level++) {
        deep = stack([deep]);
      }
      expect(ok(deep).nodes.whereType<DshUiPlaceholder>(), isEmpty);
      final tooDeep = ok(stack([deep]));
      final leaf = tooDeep.nodes.whereType<DshUiPlaceholder>().single;
      expect(leaf.issue.message, 'Depth 7 exceeds the limit of 6');

      expect(ok(nodes(40)).nodes, hasLength(40));
      final over = ok(nodes(41));
      expect(over.nodes, hasLength(40));
      expect(over.truncated, isTrue);
      expect(over.issues.map((i) => i.message), contains(contains('Exceeded 40 components')));

      // Ids are not checked: the reply carries labels, not ids.
      expect(ok(stack([options('same'), confirm('same')])).interactive, isTrue);

      final many = ok(stack([for (var i = 0; i < 17; i++) text()]));
      expect(children(many), hasLength(16));
      expect(many.root.truncation, 'Truncated: 1 more item hidden');
    });

    test('a "__proto__" key is plain data', () {
      // No prototype to pollute in Dart: the key is just an unknown property.
      expect(
        parseDshUiUncached('{"__proto__": {"type": "options", "id": "x", "options": [{"label": "A"}]}}'),
        isA<DshUiInvalid>(),
      );
      final typed = parseDshUiUncached('{"type": "text", "text": "hi", "__proto__": {"polluted": true}}');
      expect(((typed as DshUiParsed).view.root as DshUiText).text, 'hi');
    });

    test('the size is measured on the source as sent', () {
      // A wrapped document cannot shrink under the limit...
      Object? wrappedChildren = [text()];
      while (utf8.encode(jsonEncode({'type': 'stack', 'children': wrappedChildren})).length <= 16384) {
        wrappedChildren = {'item': wrappedChildren};
      }
      final big = invalid({'type': 'stack', 'children': wrappedChildren});
      expect(big.message, matches(RegExp(r'^View is \d+ bytes, exceeding the limit of 16384 bytes$')));
      // ...while the same card wrapped a little fits and validates.
      final small = ok({
        'type': 'stack',
        'title': 'Pick',
        'children': {
          'item': {
            'item': [options()],
          },
        },
      });
      expect(small.title, 'Pick');
      expect(small.interactive, isTrue);
      // A view needs no title; a blank one is none.
      expect(ok({...text(), 'title': '  '}).title, isNull);
      expect(ok({...text(), 'title': '  Status  '}).title, 'Status');
      expect(ok(text()).title, isNull);
    });

    test('bytes count the source in UTF-8', () {
      final source = jsonEncode({...text('é'), 'title': 'Test'});
      final view = (parseDshUiUncached(source) as DshUiParsed).view;
      expect(view.bytes, utf8.encode(source).length);
      expect(view.bytes, greaterThan(source.length));
    });

    test('the summary keeps a short list of component values', () {
      final view = ok(stack([metric(), options(), text(' ${'word ' * 30}')]));
      final summary = dshUiSummary(view);
      expect(summary, startsWith('[View]'));
      final parts = summary.substring('[View] '.length).split('; ');
      expect(parts[0], 'Progress=70%');
      expect(parts[1], 'Options: A/B/C');
      expect(parts[2].length, lessThanOrEqualTo(40));
      expect(parts[2], startsWith('Text: word word'));
      final many = ok(stack([for (var i = 0; i < 9; i++) metric('m$i', '1')]));
      expect(dshUiSummary(many).split('; '), hasLength(8));
      expect(dshUiSummary(ok(stack([text('a')]))), '[View] Text: a');
      final titled = ok({
        ...stack([chart()]),
        'title': 'Expenses over the last 3 months',
      });
      expect(dshUiSummary(titled), '[View] Expenses over the last 3 months: Chart: May=3,800 yuan, June=4,100 yuan, ');
    });

    test('an answer keeps the question-card selection rules', () {
      final view = ok(
        stack([
          options('pick'),
          options('many', {'multi': true, 'id': 'many'}),
          confirm('go'),
        ]),
      );
      // DS Bot keeps the first label in the order sent; a reply we build has
      // one label for a single choice, so ours keeps the first in option order.
      final single = dshUiAnswerFor(view, const DshUiReply(kind: DshUiReplyKind.choice, value: 'Z、B、A'));
      expect(single!.selected, ['A']);
      expect(single.nodePath, 'view.children[0]');
      final none = dshUiAnswerFor(view, const DshUiReply(kind: DshUiReplyKind.choice, value: 'nope'));
      expect(none, isNull);
      final empty = dshUiAnswerFor(view, const DshUiReply(kind: DshUiReplyKind.choice));
      expect(empty, isNull);
      final yes = dshUiAnswerFor(view, const DshUiReply(kind: DshUiReplyKind.confirm));
      expect(yes!.confirmed, isTrue);
      expect(yes.nodePath, 'view.children[2]');
      final no = dshUiAnswerFor(view, const DshUiReply(kind: DshUiReplyKind.cancel));
      expect(no!.confirmed, isFalse);

      final multi = ok(options('many', {'multi': true}));
      final picked = dshUiAnswerFor(multi, const DshUiReply(kind: DshUiReplyKind.choice, value: 'A、A、C、nope'));
      expect(picked!.selected, ['A', 'C']);
    });
  });

  group('lenient parsing', () {
    test('broken JSON fails with a readable message and a resend text', () {
      final parsed = parseDshUiUncached('{"type": "text", "text": ');
      expect(parsed, isA<DshUiInvalid>());
      final error = (parsed as DshUiInvalid).error;
      expect(error.path, 'view');
      expect(error.message, startsWith('Invalid JSON'));
      expect(parsed.resendText, startsWith('The previous dsh-ui view couldn’t be displayed: view: Invalid JSON'));
      expect(parsed.resendText, endsWith('. Fix it and resend.'));
      expect(parseDshUiUncached('   '), isA<DshUiInvalid>());
    });

    test('comments and trailing commas are forgiven', () {
      final parsed = parseDshUiUncached('''
{
  // Title
  "type": "text", /* Body */
  "text": "a, b // not a comment",
}''');
      final view = (parsed as DshUiParsed).view;
      expect((view.root as DshUiText).text, 'a, b // not a comment');
      expect(view.issues.single.message, 'Comments or trailing commas ignored');
      final list = parseDshUiUncached('{"type":"steps","items":["a","b",],}');
      expect(((list as DshUiParsed).view.root as DshUiSteps).items, hasLength(2));
    });

    test('a top-level array is a stack', () {
      final view = ok([text(), metric()]);
      expect(view.root, isA<DshUiLayout>());
      expect(children(view), hasLength(2));
    });

    test('charts pad, clip and clean their data', () {
      // 1e400 decodes to infinity: not finite, so the point is empty.
      final view = (parseDshUiUncached(
        '{"type":"chart","kind":"pie","categories":["a","b","c"],'
        '"series":[{"values":["3,800","x",1e400]},{"values":[1,2,3]}]}',
      ) as DshUiParsed).view;
      final chartNode = view.root as DshUiChart;
      expect(chartNode.kind, DshUiChartKind.donut);
      expect(chartNode.series, hasLength(1));
      expect(chartNode.series.single.values, [3800, null, null]);
      expect(chartNode.truncation, 'Truncated: Drawing only the first series');

      final short =
          ok({
                'type': 'chart',
                'categories': ['a', 'b', 'c'],
                'series': [
                  {
                    'values': [1],
                  },
                ],
              }).root
              as DshUiChart;
      expect(short.kind, DshUiChartKind.bar);
      expect(short.series.single.values, [1, null, null]);

      final wide = ok({
        'type': 'chart',
        'kind': 'radar',
        'categories': [for (var i = 0; i < 70; i++) '$i'],
        'series': [
          for (var s = 0; s < 8; s++)
            {
              'values': [for (var i = 0; i < 70; i++) i * s],
            },
        ],
      });
      final w = wide.root as DshUiChart;
      expect(w.kind, DshUiChartKind.bar);
      expect(w.categories, hasLength(60));
      expect(w.series, hasLength(6));
      expect(w.series.first.values, hasLength(60));
      expect(w.truncation, 'Truncated: Showing only the first 60 points, Showing only the first 6 series');
      expect(wide.issues.first.message, contains('drawn as bars'));

      // A flat list of numbers is one series; values on the chart too.
      final flat =
          ok({
                'type': 'chart',
                'kind': 'line',
                'categories': ['a', 'b'],
                'series': [1, '2'],
              }).root
              as DshUiChart;
      expect(flat.series.single.values, [1, 2]);
      final loose =
          ok({
                'type': 'chart',
                'categories': ['a', 'b'],
                'values': [3, 4],
              }).root
              as DshUiChart;
      expect(loose.series.single.values, [3, 4]);

      // Nothing finite to draw: the chart is a placeholder.
      expect(
        invalid({
          'type': 'chart',
          'categories': ['a'],
          'series': [
            {
              'values': ['x'],
            },
          ],
        }).message,
        'No finite values',
      );
    });

    test('metric values must be finite; numbers are formatted', () {
      final infinite = parseDshUiUncached('{"type":"metric","label":"n","value":1e400}');
      expect((infinite as DshUiInvalid).error.message, 'Expected a finite number');
      expect((ok(metric('n', 41800)).root as DshUiMetric).value, '41,800');
      expect((ok(metric('n', 2024)).root as DshUiMetric).value, '2024');
      expect((ok(metric('n', 0.126)).root as DshUiMetric).value, '0.13');
      expect((ok(metric('n', true)).root as DshUiMetric).value, 'Yes');
    });

    test('compare, steps and callout accept loose shapes', () {
      final compare = ok({
        'type': 'compare',
        'items': [
          {
            'title': 'Plan A',
            'badge': 'Recommended',
            'rows': {'Monthly payment': '¥4,200', 'Total interest': '¥312k'},
          },
          {
            'title': 'Plan B',
            'rows': [
              ['Monthly payment', '¥5,100'],
              {'label': 'Total interest', 'value': '¥228k'},
              'bad',
            ],
          },
          {'rows': <Object?>[]},
          for (var i = 0; i < 3; i++) {'title': 'X$i'},
        ],
      });
      final c = compare.root as DshUiCompare;
      expect(c.items.map((i) => i.title), ['Plan A', 'Plan B', 'X0', 'X1']);
      expect(c.items[0].rows, [('Monthly payment', '¥4,200'), ('Total interest', '¥312k')]);
      expect(c.items[1].rows, [('Monthly payment', '¥5,100'), ('Total interest', '¥228k')]);
      expect(c.truncation, 'Truncated: Showing only the first 4 items');

      final steps = ok({
        'type': 'steps',
        'items': [
          {'label': 'a', 'status': 'completed'},
          {'label': 'b', 'status': 'in_progress'},
          'c',
          {'label': 'd', 'status': 'blocked', 'detail': 'Missing permission'},
          {'label': 'e', 'status': 'later'},
        ],
      });
      expect((steps.root as DshUiSteps).items.map((i) => i.status), [
        DshUiStepStatus.done,
        DshUiStepStatus.current,
        DshUiStepStatus.todo,
        DshUiStepStatus.failed,
        DshUiStepStatus.todo,
      ]);
      expect(steps.issues.single.path, 'view.items[4].status');

      final callout = ok({'type': 'callout', 'text': 'Note', 'tone': 'warning'});
      expect((callout.root as DshUiCallout).tone, DshUiCalloutTone.warn);
    });

    test('options take bare strings; confirm needs nothing', () {
      final view = ok({
        'type': 'options',
        'options': [
          'A',
          'B',
          '',
          {'label': 'C', 'description': 'Third'},
        ],
        'multi': 'true',
      });
      final node = view.root as DshUiOptions;
      expect(node.labels, ['A', 'B', 'C']);
      expect(node.multi, isTrue);
      expect(node.id, 'options');
      final c = ok({'type': 'confirm'}).root as DshUiConfirm;
      expect(c.confirmText, 'Confirm');
      expect(c.cancelText, 'Cancel');
    });

    test('parses are cached by source', () {
      final source = jsonEncode(stack([text('cached')]));
      expect(identical(parseDshUi(source), parseDshUi(source)), isTrue);
    });
  });

  group('options free text', () {
    DshUiOptions optionsNode(Object? freetext) {
      final parsed = parseDshUiUncached(
        jsonEncode({
          'type': 'stack',
          'children': [
            {
              'type': 'options',
              'id': 'plan',
              'freetext': ?freetext,
              'options': [
                {'label': 'A'},
                {'label': 'B'},
              ],
            },
          ],
        }),
      );
      return (parsed as DshUiParsed).view.nodes.whereType<DshUiOptions>().single;
    }

    test('off unless asked for', () {
      final node = optionsNode(null);
      expect(node.freetext, isFalse);
      expect(node.freetextHint, isNull);
    });

    test('true opens an input with the default hint', () {
      final node = optionsNode(true);
      expect(node.freetext, isTrue);
      expect(node.freetextHint, isNull);
    });

    test('a string is both the switch and the hint', () {
      final node = optionsNode('Write your own plan');
      expect(node.freetext, isTrue);
      expect(node.freetextHint, 'Write your own plan');
    });
  });

  group('plain text for copy and export', () {
    test('replaces dsh-ui blocks with their summary', () {
      final block = jsonEncode({
        ...stack([metric('Monthly average', '¥4,180')]),
        'title': 'Expenses',
      });
      final markdown = '结论在这里。\n\n```dsh-ui\n$block\n```\n\n后记';
      expect(dshUiPlainText(markdown), '结论在这里。\n\n[View] Expenses: Monthly average=¥4,180\n\n后记');
    });

    test('leaves other fences alone, even ones that mention dsh-ui', () {
      const markdown = '````markdown\n```dsh-ui\n{}\n```\n````\n```json\n{}\n```';
      expect(dshUiPlainText(markdown), markdown);
    });

    test('an unclosed or broken block still becomes one line', () {
      expect(dshUiPlainText('前文\n```dsh-ui\n{"type":"te'), '前文\n[View] (formatting error, couldn’t display)');
      expect(dshUiPlainText('No view'), 'No view');
    });

    test('a bare view JSON is summarised too', () {
      final block = jsonEncode({...stack([metric('Monthly average', '¥4,180')]), 'title': 'Expenses'});
      expect(dshUiPlainText('结论在这里。\n\n$block\n\n后记'), '结论在这里。\n\n[View] Expenses: Monthly average=¥4,180\n\n后记');
    });
  });

  group('a view JSON written without its fence', () {
    final view = jsonEncode({...stack([metric('Monthly average', '¥4,180')]), 'title': 'Local live'});

    test('gets its fence back so the block draws as a card', () {
      expect(fenceBareDshUiViews('先说结论。\n\n$view\n\n后记'), '先说结论。\n\n```dsh-ui\n$view\n```\n\n后记');
      expect(fenceBareDshUiViews(view), '```dsh-ui\n$view\n```');
    });

    test('pretty printed JSON across lines keeps its shape', () {
      final pretty = const JsonEncoder.withIndent('  ').convert({...stack([text('hi')]), 'title': 'T'});
      expect(fenceBareDshUiViews(pretty), '```dsh-ui\n$pretty\n```');
    });

    test('braces inside strings do not end the block', () {
      final braces = jsonEncode({'type': 'text', 'text': 'A } and {”x”:1}'});
      expect(fenceBareDshUiViews(braces), '```dsh-ui\n$braces\n```');
    });

    test('prose, existing fences and JSON that is not a view stay as they are', () {
      const prose = 'Return an object like {”type”:”text”,”text”:”hi”}';
      expect(fenceBareDshUiViews(prose), prose);
      const fenced = '```json\n{"type":"text","text":"hi"}\n```';
      expect(fenceBareDshUiViews(fenced), fenced);
      expect(fenceBareDshUiViews('{"looks":"json"}'), '{"looks":"json"}');
      expect(fenceBareDshUiViews('No view'), 'No view');
    });

    test('a half-streamed object stays text, and so does trailing prose', () {
      expect(fenceBareDshUiViews('{"type":"stack","children":['), '{"type":"stack","children":[');
      expect(fenceBareDshUiViews('$view 以上是今天的状况。'), '$view 以上是今天的状况。');
    });
  });

  group('number formatting', () {
    test('chart numbers', () {
      expect(formatDshUiNumber(3800), '3,800');
      expect(formatDshUiNumber(12.345), '12.3');
      expect(formatDshUiNumber(1.5), '1.5');
      expect(formatDshUiNumber(-0.001), '0');
      expect(formatDshUiNumber(double.nan), '—');
      expect(formatDshUiNumber(1e20), '1.0e+20');
    });

    test('compact ticks use K, M and B units', () {
      expect(formatDshUiCompact(999), '999');
      expect(formatDshUiCompact(1500), '1.5K');
      expect(formatDshUiCompact(12000), '12K');
      expect(formatDshUiCompact(320000000), '320M');
      expect(formatDshUiCompact(-20000), '-20K');
    });
  });
}
