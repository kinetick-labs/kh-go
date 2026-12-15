import 'dart:collection';

import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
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

/// The preview, its state at the current message being [values]: a card's
/// own state unless [legacy] (then what its macros saved). Edits are kept
/// at a top-level key, or refused by [refuse].
class _Saved extends PreviewTavern {
  _Saved(
    this.values, {
    this.legacy = true,
    this.changes = const [],
    this.hidden = const [],
    this.preview = false,
    this.refuse,
  }) : super(tick: Duration.zero);

  Map<String, Object?> values;
  final bool legacy;
  final List<Map<String, Object?>> changes;
  final List<String> hidden;
  final bool preview;
  final String? refuse;
  final edits = <(String, Object?, String?)>[];

  Future<TavernStateSnapshot> _snapshot(String chatId) async => TavernStateSnapshot(
    chatId: chatId,
    nodeId: (await path(chatId)).last.nodeId,
    legacy: legacy,
    initialized: !preview,
    valueExists: !preview,
    automaticEnabled: !legacy,
    values: preview ? null : values,
    initialValuesAvailable: preview,
    initialValues: preview ? values : null,
    hiddenPaths: hidden,
    changes: changes,
  );

  @override
  Future<TavernStateSnapshot> readState(String chatId) => _snapshot(chatId);

  @override
  Future<TavernStateEditResult> setStateValue(
    String chatId,
    String path,
    Object? value, {
    String? expectedNodeId,
  }) async {
    edits.add((path, value, expectedNodeId));
    final key = path.substring(1);
    final same = values[key] == value;
    if (refuse == null) values = {...values, key: value};
    return TavernStateEditResult(
      applied: refuse == null,
      changed: refuse == null && !same,
      snapshot: await _snapshot(chatId),
      issues: [
        if (refuse case final reason?) {'code': 'permission', 'message': reason},
      ],
    );
  }
}

class _CountedFields extends MapView<String, Object?> {
  _CountedFields(super.map);
  int reads = 0;
  int encodings = 0;

  @override
  Object? operator [](Object? key) {
    reads++;
    return super[key];
  }

  @override
  void forEach(void Function(String, Object?) action) {
    encodings++;
    super.forEach(action);
  }
}

class _CountedSnapshot extends TavernStateSnapshot {
  _CountedSnapshot(this.fields, String chatId)
    : super(chatId: chatId, nodeId: 'one', legacy: true, initialized: true, valueExists: true, automaticEnabled: false);

  final _CountedFields fields;

  @override
  Object? get values => {'pack': fields};
}

class _CountedState extends PreviewTavern {
  _CountedState(this.fields);
  final _CountedFields fields;

  @override
  Future<TavernStateSnapshot> readState(String chatId) async => _CountedSnapshot(fields, chatId);
}

/// The engine returns a detached list on each read of this snapshot.
class _ObservedSnapshot extends TavernStateSnapshot {
  _ObservedSnapshot({required super.values, required super.changes})
    : super(
        chatId: 'state',
        nodeId: 'turn',
        legacy: false,
        initialized: true,
        valueExists: true,
        automaticEnabled: true,
      );

  var issuesReads = 0;
  var changesReads = 0;

  @override
  List<Map<String, Object?>> get issues {
    issuesReads++;
    return super.issues;
  }

  @override
  List<Map<String, Object?>> get changes {
    changesReads++;
    return super.changes;
  }
}

class _ObservedState extends PreviewTavern {
  _ObservedState(this.snapshot) : super(tick: Duration.zero);

  final _ObservedSnapshot snapshot;

  @override
  Future<TavernStateSnapshot> readState(String chatId) async => snapshot;
}

/// [_Saved], its edits written at their whole path.
class _Nested extends _Saved {
  _Nested(super.values) : super(legacy: true);

  @override
  Future<TavernStateEditResult> setStateValue(
    String chatId,
    String path,
    Object? value, {
    String? expectedNodeId,
  }) async {
    edits.add((path, value, expectedNodeId));
    final steps = path.substring(1).split('/');
    Object? at = values;
    for (final step in steps.take(steps.length - 1)) {
      at = at is Map ? at[step] : (at as List)[int.parse(step)];
    }
    if (at is Map) {
      at[steps.last] = value;
    } else {
      (at as List)[int.parse(steps.last)] = value;
    }
    return TavernStateEditResult(applied: true, changed: true, snapshot: await readState(chatId));
  }
}

Future<void> _open(WidgetTester tester, PreviewTavern tavern, {Size size = const Size(390, 844)}) async {
  SharedPreferences.setMockInitialValues({});
  final chat = (await tester.runAsync(() => tavern.createChat('sample-innkeeper')))!;
  tester.view.physicalSize = size * 2;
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
}

Future<void> _stateTab(WidgetTester tester) async {
  await tester.tap(find.descendant(of: find.byKey(const ValueKey('tavern-stage-tabs')), matching: find.text('State')));
  await tester.pumpAndSettle();
}

Future<void> _openState(WidgetTester tester, PreviewTavern tavern) async {
  await _open(tester, tavern);
  await tester.tap(find.byKey(const ValueKey('bot-action')));
  await tester.pumpAndSettle();
  await _stateTab(tester);
}

Finder _row(String key) => find.byKey(ValueKey('tavern-variable-$key'));

/// Opens [key], Edit, writes [text] in the editor and saves it.
Future<void> _change(WidgetTester tester, String key, String text) async {
  await tester.tap(_row(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('tavern-state-edit')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('tavern-message-field')), text);
  await tester.pump();
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('one detached change list supplies all visible state marks', (tester) async {
    Map<String, Object?> delta(String path, num old, num next) => {
      'path': path,
      'old': old,
      'new': next,
      'oldExists': true,
      'newExists': true,
    };

    final snapshot = _ObservedSnapshot(
      values: {
        'Affection': 3.5,
        'Location': {'floor/level': 4},
        'duplicate': 3,
        'earth': 'north',
        for (var i = 0; i < 8; i++) '旁项$i': i,
      },
      changes: [delta('/Affection', 4, 3.5), delta('/Location/floor~1level', 1, 4), delta('/duplicate', 1, 2), delta('/duplicate', 2, 3)],
    );
    await _openState(tester, _ObservedState(snapshot));
    final labels = [
      for (final title in ['Affection', 'Location', 'duplicate'])
        tester.widget<Text>(find.byKey(ValueKey('tavern-state-change-$title'))).data,
    ];
    expect(labels, ['−0.5', 'changed', 'changed']);
    expect(find.byKey(const ValueKey('tavern-state-change-earth')), findsNothing);
    expect(snapshot.issuesReads, greaterThan(0));
    expect(snapshot.changesReads, snapshot.issuesReads);

    final before = snapshot.changesReads;
    await tester.enterText(find.byKey(const ValueKey('tavern-state-search')), 'No matching variables');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-state-no-match')), findsOneWidget);
    expect(snapshot.changesReads, before);
  });

  testWidgets('State lists what the macros saved, sorted; one opens whole', (tester) async {
    await _openState(
      tester,
      _Saved({
        'location': 'The inn',
        'affection': 5,
        'stat_data': {
          'hp': 10,
          'items': ['key'],
        },
      }),
    );

    expect(find.byKey(const ValueKey('tavern-stage-variables')), findsOneWidget);
    expect(find.text('Variables'), findsOneWidget);
    expect(find.descendant(of: _row('affection'), matching: find.text('5')), findsOneWidget);
    expect(find.descendant(of: _row('location'), matching: find.text('The inn')), findsOneWidget);
    expect(find.descendant(of: _row('stat_data'), matching: find.text('2 items')), findsOneWidget);
    expect(tester.getTopLeft(_row('affection')).dy, lessThan(tester.getTopLeft(_row('location')).dy)); // sorted by name

    // An object opens in place; its values are rows of their own.
    await tester.tap(_row('stat_data'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _row('/stat_data/hp'), matching: find.text('10')), findsOneWidget);
    expect(find.descendant(of: _row('/stat_data/items'), matching: find.text('key')), findsOneWidget);
    await tester.tap(_row('stat_data'));
    await tester.pumpAndSettle();
    expect(_row('/stat_data/hp'), findsNothing);

    // Held, it shows whole.
    await tester.longPress(_row('stat_data'));
    await tester.pumpAndSettle();
    final whole = tester.widget<SelectableText>(find.byKey(const ValueKey('tavern-variable-whole')));
    expect(whole.data, contains('"hp": 10'));
    expect(whole.data, contains('"key"'));
  });

  testWidgets('a value deep inside is changed at its own path', (tester) async {
    final tavern = _Nested({
      'stat_data': {
        'hp': 10,
        'bag': [
          {'name': 'key'},
        ],
      },
    });
    await _openState(tester, tavern);
    await tester.tap(_row('stat_data'));
    await tester.pumpAndSettle();
    await tester.tap(_row('/stat_data/bag'));
    await tester.pumpAndSettle();
    await tester.tap(_row('/stat_data/bag/0'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _row('/stat_data/bag/0/name'), matching: find.text('key')), findsOneWidget);

    await _change(tester, '/stat_data/hp', '7');
    expect(tavern.edits.single.$1, '/stat_data/hp');
    expect(tavern.edits.single.$2, 7);
    expect(find.descendant(of: _row('/stat_data/hp'), matching: find.text('7')), findsOneWidget);
  });

  testWidgets('with many values, Search finds them by name or value, each by its whole path', (tester) async {
    await _openState(
      tester,
      _Saved({
        for (var i = 0; i < 6; i++) 'v$i': i,
        'stat_data': {'hp': 10, 'mood': 'calm'},
      }),
    );
    expect(find.byKey(const ValueKey('tavern-state-search')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('tavern-state-search')), 'calm');
    await tester.pumpAndSettle();
    expect(find.descendant(of: _row('/stat_data/mood'), matching: find.text('stat_data › mood')), findsOneWidget);
    expect(_row('v0'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('tavern-state-search')), 'Not found');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-state-no-match')), findsOneWidget);
  });

  testWidgets('a folded field is sampled for search and its last value can still be found', (tester) async {
    final fields = _CountedFields({for (var i = 0; i < 500; i++) 'field$i': i == 499 ? 'needle' : i});
    await _openState(tester, _CountedState(fields));
    final search = find.byKey(const ValueKey('tavern-state-search'));
    expect(search, findsOneWidget);
    expect(fields.reads, lessThan(100));
    expect(_row('/pack/field499'), findsNothing);

    fields.encodings = 0;
    await tester.enterText(search, 'needle');
    await tester.pumpAndSettle();
    expect(_row('/pack/field499'), findsOneWidget);
    expect(fields.encodings, 0);
  });

  testWidgets('with nothing saved, State says what will be there', (tester) async {
    await _openState(tester, _Saved({}));
    expect(find.byKey(const ValueKey('tavern-stage-variables')), findsNothing);
    expect(find.byKey(const ValueKey('tavern-stage-state')), findsOneWidget);
  });

  testWidgets("a card's own state: in its order, this turn's change marked, a kept value folded", (tester) async {
    await _openState(
      tester,
      _Saved(
        {'Affection': 8, 'Location': 'The inn', 'secret': 'She is a fugitive'},
        legacy: false,
        changes: [
          {'path': '/Affection', 'oldExists': true, 'old': 5, 'newExists': true, 'new': 8, 'actor': 'model'},
          {'path': '/Location', 'oldExists': true, 'old': 'the street', 'newExists': true, 'new': 'The inn', 'actor': 'model'},
        ],
        hidden: ['/secret'],
      ),
    );
    expect(find.text('Variables'), findsNothing);
    expect(tester.getTopLeft(_row('Affection')).dy, lessThan(tester.getTopLeft(_row('Location')).dy)); // the card's order
    expect(tester.widget<Text>(find.byKey(const ValueKey('tavern-state-change-Affection'))).data, '+3');
    expect(tester.widget<Text>(find.byKey(const ValueKey('tavern-state-change-Location'))).data, 'changed');
    expect(find.byKey(const ValueKey('tavern-state-change-secret')), findsNothing);
    expect(find.descendant(of: _row('secret'), matching: find.text('She is a fugitive')), findsNothing);
    expect(find.descendant(of: _row('secret'), matching: find.text('Spoiler · tap to see')), findsOneWidget);
    await tester.tap(_row('secret'));
    await tester.pumpAndSettle();
    expect(tester.widget<SelectableText>(find.byKey(const ValueKey('tavern-variable-whole'))).data, 'She is a fugitive');
  });

  testWidgets("before anything is saved, the card's starting values say so", (tester) async {
    await _openState(tester, _Saved({'Affection': 0}, legacy: false, preview: true));
    expect(find.descendant(of: _row('Affection'), matching: find.text('0')), findsOneWidget);
    expect(find.textContaining('these are the starting values'), findsOneWidget);
  });

  testWidgets('a value changed by hand goes to the engine at that message, and shows', (tester) async {
    final tavern = _Saved({'affection': 5, 'location': 'The inn'}, legacy: false);
    await _openState(tester, tavern);
    final at = (await tester.runAsync(
      () async => (await tavern.path((await tavern.watchChats().first).single.id)).last,
    ))!;

    await _change(tester, 'affection', '9');
    expect(tavern.edits.single, ('/affection', 9, at.nodeId));
    expect(find.descendant(of: _row('affection'), matching: find.text('9')), findsOneWidget);
    expect(find.text('Changed'), findsOneWidget);

    // Text stays text; JSON that does not read is not sent.
    await _change(tester, 'location', 'The cellar');
    expect(tavern.edits.last, ('/location', 'The cellar', at.nodeId));
    await _change(tester, 'affection', 'nine');
    expect(tavern.edits, hasLength(2));
    expect(find.text('That is not valid JSON; nothing changed'), findsOneWidget);
  });

  testWidgets('a change the card refuses says why, and the value stays', (tester) async {
    await _openState(tester, _Saved({'affection': 5}, legacy: false, refuse: 'Affection can only be changed by the story'));
    await _change(tester, 'affection', '99');
    expect(find.text('Not changed: Affection can only be changed by the story'), findsOneWidget);
    expect(find.descendant(of: _row('affection'), matching: find.text('5')), findsOneWidget);
  });

  testWidgets('beside the story, a new message reads them again', (tester) async {
    final tavern = _Saved({'affection': 5});
    await _open(tester, tavern, size: const Size(1200, 900));
    await _stateTab(tester);
    expect(find.descendant(of: _row('affection'), matching: find.text('5')), findsOneWidget);

    tavern.values = {'affection': 6};
    await tester.enterText(find.byType(TextField), 'What is going on outside?');
    await tester.pump();
    await tester.tap(find.byIcon(AppIcons.send));
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 5));
    }
    await tester.pumpAndSettle();
    expect(find.descendant(of: _row('affection'), matching: find.text('6')), findsOneWidget);
  });
}
