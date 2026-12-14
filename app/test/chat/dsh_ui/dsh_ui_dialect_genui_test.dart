// The genui dialect of the ```dsh-ui fence (docs/design/plugin-seams.md):
// `@changfenhuang/dsh-genui` writes its own JSON under the same fence.
// Its blocks become a read-only plugin view, never 'Format error + Ask it to resend'.

import 'dart:convert';

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui.dart';
import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui_dialect_card.dart';
import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui_dialect_genui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

String j(Object json) => jsonEncode(json);

/// A status report the way genui's SKILL.md teaches it.
final report = j({
  'title': 'This week’s builds',
  'items': [
    {
      'type': 'grid',
      'cols': 3,
      'items': [
        {'type': 'stat', 'label': 'Passed', 'value': '26', 'delta': '+4'},
        {'type': 'stat', 'label': 'Failed', 'value': '2', 'delta': '-1'},
        {'type': 'stat', 'label': 'Duration', 'value': '6.2 min'},
      ],
    },
    {
      'type': 'table',
      'columns': ['Task', 'Status', 'Duration'],
      'types': ['text', 'badge', 'num'],
      'rows': [
        ['lint', 'Passed', 42],
        ['test', 'Failed', 318],
      ],
    },
    {
      'type': 'steps',
      'current': 1,
      'steps': [
        {'title': 'Pull code'},
        {'title': 'Run tests', 'desc': 'Shard 2 failed'},
        {'title': 'Release'},
      ],
    },
    {'type': 'callout', 'tone': 'warning', 'title': 'Note', 'content': 'The [logs](https://ci.example/1) for `test` contain ==timeout=='},
    {'type': 'echart', 'preset': 'bar', 'data': []},
    {'type': 'button', 'label': 'Rerun', 'action': 'rerun'},
    {'type': 'submit', 'label': 'Commit', 'action': 'grade'},
  ],
});

void main() {
  group('detection', () {
    test('genui roots: an items envelope, a bare genui component, a root list', () {
      expect(isGenuiDialect(jsonDecode(report)), isTrue);
      expect(isGenuiDialect({'type': 'stat', 'label': 'a', 'value': '1'}), isTrue);
      expect(
        isGenuiDialect([
          {'type': 'keyvalue', 'pairs': []},
        ]),
        isTrue,
      );
      expect(isGenuiDialect({'type': 'text', 'content': 'Hello'}), isTrue);
      expect(isGenuiDialect({'type': 'steps', 'steps': []}), isTrue);
    });

    test("the app's own format is never taken for genui", () {
      expect(
        isGenuiDialect({
          'type': 'stack',
          'children': [
            {'type': 'metric', 'label': 'a', 'value': 1},
          ],
        }),
        isFalse,
      );
      expect(isGenuiDialect({'type': 'text', 'text': 'Hello'}), isFalse);
      expect(
        isGenuiDialect([
          {'type': 'metric', 'label': 'a', 'value': 1},
        ]),
        isFalse,
      );
      expect(
        isGenuiDialect({
          'type': 'steps',
          'items': ['a'],
        }),
        isFalse,
      );
      expect(isGenuiDialect('nope'), isFalse);
    });
  });

  group('mapping', () {
    test('a status report becomes a read-only plugin view, marked genui', () {
      final parsed = parseDshUiUncached(report);
      expect(parsed, isA<DshUiParsed>());
      final view = (parsed as DshUiParsed).view;
      expect(view.dialect, 'genui');
      expect(view.version, 2);
      expect(view.title, 'This week’s builds');
      expect(view.interactive, isFalse, reason: 'nothing in a genui block answers the model from the app');

      final metrics = view.nodes.whereType<DshUiMetric>().toList();
      expect([for (final m in metrics) m.label], ['Passed', 'Failed', 'Duration']);
      expect([for (final m in metrics) m.tone], [DshUiTone.good, DshUiTone.bad, null]);
      expect(metrics.first.caption, '+4');

      final table = view.nodes.whereType<DshUiTable>().single;
      expect([for (final c in table.columns) c.label], ['Task', 'Status', 'Duration']);

      final steps = view.nodes.whereType<DshUiSteps>().single;
      expect(
        [for (final s in steps.items) s.status],
        [DshUiStepStatus.done, DshUiStepStatus.current, DshUiStepStatus.todo],
      );
      expect(steps.items[1].detail, 'Shard 2 failed');

      // A callout is a tinted panel: the title in the tone's colour, then the words.
      final texts = [for (final n in view.nodes.whereType<DshUiText>()) n.text];
      expect(
        texts,
        containsAllInOrder(['Note', 'The logs for `test` contain timeout']),
        reason: 'links keep their words, highlights their text',
      );
      final panel = view.nodes.whereType<DshUiLayout>().firstWhere(
        (l) => l.children.whereType<DshUiText>().any((t) => t.text == 'Note'),
      );
      expect(view.styles[panel.path]?.card, DshUiCardStyle.tinted);
    });

    test('parts without a native counterpart read 「… · 在网页版查看」; a run of them folds into one', () {
      final view = (parseDshUiUncached(report) as DshUiParsed).view;
      final tags = [
        for (final n in view.nodes)
          if (n is DshUiControlDisplay && n.kind == 'tag') n.text,
      ];
      expect(tags, [
        appL10n.viewUiDialectWebOnly(appL10n.viewUiDialectKindChart),
        appL10n.viewUiDialectWebOnly(appL10n.viewUiDialectKindInteractive),
      ]);
      expect(view.nodes.whereType<DshUiPlaceholder>(), isEmpty, reason: 'no grey 「这部分无法显示」 rows');
      expect([for (final i in view.issues) i.path], containsAll(['spec.items[4]', 'spec.items[5]', 'spec.items[6]']));
    });

    test('genui chart data become categories and aligned series', () {
      final view = (parseDshUiUncached(
        j({
          'items': [
            {
              'type': 'chart',
              'kind': 'bars',
              'horizontal': true,
              'series': [
                {
                  'label': 'This year',
                  'data': [
                    {'label': 'Q1', 'value': 30},
                    {'label': 'Q2', 'value': 45},
                  ],
                },
                {
                  'label': 'Last year',
                  'data': [
                    {'label': 'Q2', 'value': 20},
                  ],
                },
              ],
            },
          ],
        }),
      ) as DshUiParsed).view;
      final chart = view.nodes.whereType<DshUiChart>().single;
      expect(chart.kind, DshUiChartKind.hbar);
      expect(chart.categories, ['Q1', 'Q2']);
      expect([for (final s in chart.series) s.name], ['This year', 'Last year']);
      expect(chart.series[1].values, [null, 20]);
    });

    test('keyvalue, list aliases, timeline, tabs and code map to their native components', () {
      final view = (parseDshUiUncached(
        j({
          'items': [
            {
              'type': 'keyvalue',
              'pairs': [
                {'key': 'Version', 'value': '0.2.1'},
              ],
            },
            {
              'type': 'list',
              'items': [
                'Plain text',
                {'label': 'Title', 'description': 'Description'},
              ],
            },
            {
              'type': 'timeline',
              'items': [
                {'title': 'Release', 'time': '10-30', 'desc': 'Public beta'},
              ],
            },
            {
              'type': 'tabs',
              'tabs': [
                {
                  'label': 'Overview',
                  'items': [
                    {'type': 'text', 'content': 'Content'},
                  ],
                },
              ],
            },
            {'type': 'code', 'lang': 'ts', 'code': 'const a = 1'},
            {
              'type': 'json',
              'value': {'ok': true},
            },
          ],
        }),
      ) as DshUiParsed).view;
      final kv = view.nodes.whereType<DshUiKeyValue>().single;
      expect(kv.items.single.label, 'Version');
      final list = view.nodes.whereType<DshUiList>().single;
      expect([for (final i in list.items) (i.title, i.subtitle)], [('Plain text', null), ('Title', 'Description')]);
      final containers = view.nodes.whereType<DshUiControlContainer>().toList();
      expect([for (final c in containers) c.kind], ['timeline', 'tabs']);
      expect(containers.first.sections.single.label, '10-30 · Release');
      final code = [
        for (final n in view.nodes)
          if (n is DshUiControlDisplay && n.kind == 'codeBlock') (n.language, n.text),
      ];
      expect(code.first, ('ts', 'const a = 1'));
      expect(code.last.$1, 'json');
    });

    test('only inline images show; a host or web address reads 「图片 · 在网页版查看」', () {
      const pixel =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
      final view = (parseDshUiUncached(
        j({
          'items': [
            {'type': 'image', 'src': pixel, 'alt': 'Point'},
            {'type': 'image', 'src': '/mmx-files/a.png'},
            {'type': 'image', 'src': 'https://example.com/a.png'},
          ],
        }),
      ) as DshUiParsed).view;
      expect(view.nodes.whereType<DshUiImage>(), hasLength(1));
      final tags = [
        for (final n in view.nodes)
          if (n is DshUiControlDisplay && n.kind == 'tag') n.text,
      ];
      expect(tags, [appL10n.viewUiDialectWebOnly(appL10n.viewUiDialectKindImage)]);
    });

    test('stat spark → metric trend (last 30), progress ring → ring, image-group → gallery', () {
      const pixel =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
      final view = (parseDshUiUncached(
        j({
          'items': [
            {
              'type': 'stat',
              'label': 'Balance',
              'value': '¥12',
              'spark': [for (var i = 0; i < 40; i++) i],
            },
            {
              'type': 'stat',
              'label': 'Broken',
              'value': '1',
              'spark': [1, 'x'],
            },
            {'type': 'progress', 'variant': 'ring', 'value': 40, 'label': 'Quota'},
            {
              'type': 'image-group',
              'items': [
                {'src': pixel, 'alt': 'One', 'caption': 'First image'},
                {'src': 'https://example.com/b.png', 'alt': 'External link'},
                {'src': pixel, 'alt': 'Two'},
              ],
            },
          ],
        }),
      ) as DshUiParsed).view;
      final metrics = view.nodes.whereType<DshUiMetric>().toList();
      expect(metrics.first.trend, [for (var i = 10; i < 40; i++) i.toDouble()]);
      expect(metrics.last.trend, isNull, reason: 'a spark that is not all numbers is left out, not noted');
      expect(view.nodes.whereType<DshUiProgress>().single.ring, isTrue);
      final gallery = view.nodes.whereType<DshUiGallery>().single;
      expect(gallery.items.map((i) => i.image.alt), ['One', 'Two'], reason: 'only inline pictures');
      expect(gallery.items.first.caption, 'First image');
      expect(gallery.items.every((i) => i.action == null), isTrue);
    });

    test('a block with nothing to show stays a quiet fallback, marked genui (no resend)', () {
      final parsed = parseDshUiUncached(
        j({
          'items': [
            {'type': 'arrow', 'dir': 'down'},
            {'type': 'icon', 'name': 'Nodes'},
          ],
        }),
      );
      expect(parsed, isA<DshUiInvalid>());
      expect((parsed as DshUiInvalid).dialect, 'genui');
    });

    test('a genui block may use the panel budget; the app format keeps its 16 KiB limit', () {
      final rows = [
        for (var i = 0; i < 50; i++) ['任务 $i', 'The description in this row is fairly long, used to stretch the whole block past sixteen KiB.' * 6, '$i'],
      ];
      final big = j({
        'items': [
          {
            'type': 'table',
            'columns': ['Task', 'Description', 'No.'],
            'rows': rows,
          },
          {
            'type': 'list',
            'items': [for (var i = 0; i < 50; i++) '第 $i 条：这一条也写得很长很长，帮整块越过模型卡的上限'],
          },
        ],
      });
      expect(utf8.encode(big).length, greaterThan(DshUiLimits.hardBytes));
      expect(parseDshUiUncached(big), isA<DshUiParsed>());

      final own = j({
        'type': 'stack',
        'children': [
          for (var i = 0; i < 120; i++) {'type': 'text', 'text': 'This paragraph is very very very very very very very very long.' * 2 + '$i'},
        ],
      });
      expect(utf8.encode(own).length, greaterThan(DshUiLimits.hardBytes));
      expect(parseDshUiUncached(own), isA<DshUiInvalid>());
      expect((parseDshUiUncached(own) as DshUiInvalid).dialect, isNull);
    });

    test('the mapped tree never carries an action', () {
      final mapping = genuiToPluginView(jsonDecode(report));
      final text = jsonEncode(mapping.view);
      expect(text.contains('"action"'), isFalse);
      expect(text.contains('"onChange"'), isFalse);
      expect(text.contains('"bind"'), isFalse);
    });

    test('mapping is total on hostile input', () {
      for (final input in <Object?>[
        null,
        42,
        'x',
        <Object?>[],
        {'items': 'nope'},
        {
          'items': [null, 1, 'a', <Object?>[], {}],
        },
        {
          'items': [
            {'type': 'table', 'columns': 'x', 'rows': 3},
            {'type': 'chart', 'data': 'x'},
            {
              'type': 'grid',
              'cols': 'x',
              'items': [
                {'type': 'stat'},
              ],
            },
            {'type': 'card'},
            {'type': 'tabs', 'tabs': 'x'},
            {
              'type': 'steps',
              'current': 'x',
              'steps': [1, null],
            },
          ],
        },
      ]) {
        expect(() => genuiToPluginView(input), returnsNormally, reason: '$input');
      }
    });
  });

  group('block', () {
    setUpAll(loadTestFonts);

    testWidgets('a genui block draws the read-only card, no resend', (tester) async {
      usePhoneView(tester);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: DshUiScope(
                sessionId: 's1',
                messageId: 'a1',
                state: DshUiState.live,
                onReply: (_) async => true,
                onAskResend: (_) async => true,
                child: DshUiBlock(source: report),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(DshUiDialectCard), findsOneWidget);
      expect(find.text('Pull code'), findsOneWidget);
      expect(find.text(appL10n.viewUiResend), findsNothing);
      expect(find.text(appL10n.viewUiInvalid), findsNothing);
      expect(
        find.byKey(const ValueKey('plugin-v2-attribution')),
        findsNothing,
        reason: 'model output, not a plugin surface',
      );
    });

    testWidgets('an unmappable genui block falls back without offering a resend', (tester) async {
      usePhoneView(tester);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: DshUiScope(
              sessionId: 's1',
              messageId: 'a1',
              state: DshUiState.live,
              onReply: (_) async => true,
              onAskResend: (_) async => true,
              child: DshUiBlock(
                source: j({
                  'items': [
                    {'type': 'arrow'},
                  ],
                }),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(appL10n.viewUiDialectInvalid), findsOneWidget);
      expect(find.text(appL10n.viewUiResend), findsNothing);
    });
  });
}
