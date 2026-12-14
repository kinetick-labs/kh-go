import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/tavern/tavern_state_hints.dart';
import 'package:dsh_app/ui/tavern/tavern_chat_page.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_tavern/dsh_tavern.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

/// A card's own state: [values] saved at the current message under [schema].
class _Drawn extends PreviewTavern {
  _Drawn(this.values, this.schema, {this.hidden = const []}) : super(tick: Duration.zero);

  final Map<String, Object?> values;
  final Map<String, Object?> schema;
  final List<String> hidden;

  @override
  Future<TavernStateSnapshot> readState(String chatId) async => TavernStateSnapshot(
    chatId: chatId,
    nodeId: (await path(chatId)).last.nodeId,
    legacy: false,
    initialized: true,
    valueExists: true,
    automaticEnabled: true,
    schema: schema,
    values: values,
    hiddenPaths: hidden,
  );
}

const _schema = <String, Object?>{
  'type': 'object',
  'properties': {
    'Favor': {'type': 'integer', 'minimum': -100, 'maximum': 100, 'x-dsh-show': 'bar'},
    'Stamina': {'type': 'integer', 'x-dsh-show': 'number'},
    'Mood': {
      'type': 'array',
      'items': {'type': 'string'},
      'x-dsh-show': 'tags',
    },
    'Backpack': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'Name': {'type': 'string'},
          'Count': {'type': 'integer'},
        },
      },
      'x-dsh-show': 'inventory',
    },
    'Quest': {
      'type': 'array',
      'items': {'type': 'string'},
      'x-dsh-show': 'list',
    },
    'Now': {
      'type': 'object',
      'properties': {
        'Time': {'type': 'string'},
        'Location': {'type': 'string'},
      },
      'x-dsh-show': 'line',
    },
    'Name': {'type': 'string', 'x-dsh-show': 'bar'}, // does not fit: drawn plainly
    'Secret': {'type': 'string', 'x-dsh-show': 'line', 'x-dsh-hidden': true},
  },
};

const _values = <String, Object?>{
  'Favor': 50,
  'Stamina': 8,
  'Mood': ['Calm', 'A bit hungry'],
  'Backpack': [
    {'Name': 'Key', 'Count': 1},
    {'Name': 'Half a map', 'Count': 2},
  ],
  'Quest': ['Find the lighthouse', 'Give the letter to the innkeeper'],
  'Now': {'Time': 'Evening', 'Location': 'Inn'},
  'Name': 'A Lan',
  'Secret': 'She is the lighthouse keeper',
};

Future<void> _openState(WidgetTester tester, PreviewTavern tavern) async {
  SharedPreferences.setMockInitialValues({});
  final chat = (await tester.runAsync(() => tavern.createChat('sample-innkeeper')))!;
  tester.view.physicalSize = const Size(390, 844) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [tavernProvider.overrideWith((ref) => tavern)],
      child: MaterialApp(
        theme: withTestFonts(buildLightTheme()),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: TavernChatPage(chatId: chat),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('bot-action')));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byKey(const ValueKey('tavern-stage-tabs')), matching: find.text('Status')));
  await tester.pumpAndSettle();
}

Finder _row(String key) => find.byKey(ValueKey('tavern-variable-$key'));

void main() {
  group('reading the hints', () {
    test('the schema at a path: properties, items by index, other keys', () {
      const schema = {
        'properties': {
          'a/b': {
            'type': 'array',
            'items': {'x-dsh-show': 'line'},
          },
          'npc': {
            'additionalProperties': {
              'properties': {
                'bond': {'x-dsh-show': 'bar', 'maximum': 10},
              },
            },
          },
        },
      };
      expect(tavernStateSchemaAt(schema, '/a~1b/0'), {'x-dsh-show': 'line'});
      expect(tavernStateSchemaAt(schema, '/npc/A-Lan/bond')?['maximum'], 10);
      expect(tavernStateSchemaAt(schema, '/a~1b/x'), isNull);
      expect(tavernStateSchemaAt(schema, '/missing'), isNull);
      expect(tavernStateSchemaAt(null, '/a'), isNull);
    });

    test('a hint counts only when the value fits it', () {
      const schema = {
        'properties': {
          'bond': {'x-dsh-show': 'bar', 'maximum': 10},
          'open': {'x-dsh-show': 'bar'},
          'tags': {'x-dsh-show': 'tags'},
          'odd': {'x-dsh-show': 'future-widget'},
        },
      };
      expect(tavernStateShow(schema, '/bond', 4), TavernStateShow.bar);
      expect(tavernStateShow(schema, '/bond', 'four'), isNull);
      expect(tavernStateShow(schema, '/open', 4), isNull); // no range to fill
      expect(tavernStateShow(schema, '/tags', ['a']), TavernStateShow.tags);
      expect(tavernStateShow(schema, '/tags', 'a'), isNull);
      expect(tavernStateShow(schema, '/odd', 1), isNull);
      expect(tavernStateFraction(4, (0, 10)), closeTo(0.4, 1e-9));
      expect(tavernStateFraction(50, (-100, 100)), closeTo(0.75, 1e-9));
      expect(tavernStateFraction(120, (-100, 100)), 1);
    });

    test('a bag: names, objects with a count, or name to count', () {
      expect(tavernStateGoods(['Key', 'Match']), [(name: 'Key', count: null), (name: 'Match', count: null)]);
      expect(
        tavernStateGoods([
          {'name': 'key', 'count': 3},
          {'Name': 'Map'},
          {'weight': 2},
        ]),
        [(name: 'key', count: 3), (name: 'Map', count: null), (name: '2', count: null)],
      );
      expect(
        tavernStateGoods({
          'Key': 1,
          'Letter': true,
          'Lamp': {'Count': 2},
          'Note': 'Old',
        }),
        [(name: 'Key', count: 1), (name: 'Letter', count: null), (name: 'Lamp', count: 2), (name: 'Note: old', count: null)],
      );
      expect(tavernStateLine({'Time': 'Evening', 'Location': 'Inn', 'Weather': null}), 'Evening · Inn');
      expect(
        tavernStateEntries({
          'Main quest': 'Find the lighthouse',
          'Side quest': ['Deliver letter'],
        }),
        ['Main quest: Find the lighthouse', 'Side quest: Deliver letter'],
      );
    });
  });

  testWidgets('Status draws each field the way the card asks', (tester) async {
    await _openState(tester, _Drawn(Map.of(_values), _schema, hidden: const ['/secret']));

    // A bar, filled between the schema's ends, its number beside it.
    final bar = find.byKey(const ValueKey('tavern-state-bar-/affection'));
    expect(bar, findsOneWidget);
    expect(find.descendant(of: _row('Favor'), matching: find.text('50')), findsOneWidget);
    final fill = tester.widget<FractionallySizedBox>(
      find.descendant(of: bar, matching: find.byType(FractionallySizedBox)),
    );
    expect(fill.widthFactor, closeTo(0.75, 1e-9));

    // A number as itself; tags as capsules, never opened.
    expect(find.descendant(of: _row('Stamina'), matching: find.text('8')), findsOneWidget);
    final tags = find.byKey(const ValueKey('tavern-state-tags-/mood'));
    expect(find.descendant(of: tags, matching: find.text('Calm')), findsOneWidget);
    expect(find.descendant(of: tags, matching: find.text('A bit hungry')), findsOneWidget);
    expect(find.descendant(of: _row('Mood'), matching: find.byIcon(AppIcons.disclosure)), findsNothing);

    // A bag: a cell for each thing, how many when more than one.
    final goods = find.byKey(const ValueKey('tavern-state-goods-/backpack'));
    expect(find.descendant(of: goods, matching: find.text('Key')), findsOneWidget);
    expect(find.descendant(of: goods, matching: find.text('Half a map')), findsOneWidget);
    expect(find.descendant(of: goods, matching: find.text('×2')), findsOneWidget);
    expect(find.descendant(of: goods, matching: find.text('×1')), findsNothing);
    expect(find.descendant(of: _row('Backpack'), matching: find.text('2 items')), findsOneWidget);

    // A list a line each; time and place on one line.
    final list = find.byKey(const ValueKey('tavern-state-list-/tasks'));
    expect(find.descendant(of: list, matching: find.text('Give the letter to the innkeeper')), findsOneWidget);
    expect(find.descendant(of: _row('Now'), matching: find.text('Evening · Inn')), findsOneWidget);

    // A hint the value does not fit is drawn plainly; a spoiler stays folded.
    expect(find.descendant(of: _row('Name'), matching: find.text('A Lan')), findsOneWidget);
    expect(find.byKey(const ValueKey('tavern-state-bar-/name')), findsNothing);
    expect(find.text('She is the lighthouse keeper'), findsNothing);

    // Still opens whole to read or change.
    await tester.tap(_row('Backpack'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-variable-whole')), findsOneWidget);
    expect(find.byKey(const ValueKey('tavern-state-edit')), findsOneWidget);
  });

  testWidgets('Search finds a drawn field by what it shows', (tester) async {
    await _openState(tester, _Drawn(Map.of(_values), _schema));

    await tester.enterText(find.byKey(const ValueKey('tavern-state-search')), 'Inn');
    await tester.pumpAndSettle();
    expect(_row('/now'), findsOneWidget);
    expect(_row('/quest'), findsOneWidget); // Give the letter to the innkeeper
    expect(_row('/affection'), findsNothing);
    // A drawn field is whole: its parts are not rows of their own.
    expect(_row('/now/location'), findsNothing);
  });
}
