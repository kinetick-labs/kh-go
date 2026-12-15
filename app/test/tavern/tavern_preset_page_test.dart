import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/tavern/tavern_message_edit_page.dart';
import 'package:dsh_app/ui/tavern/tavern_preset_page.dart';
import 'package:dsh_app/ui/tavern/tavern_presets_page.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_tavern/dsh_tavern.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

/// A small ST preset: three prompts, sent as the 100001 group orders them.
final _preset = jsonEncode({
  'temperature': 1.0,
  'openai_max_context': 16384,
  'openai_max_tokens': 1000,
  'prompts': [
    {'identifier': 'main', 'name': 'Main prompt', 'content': 'You are Lin Wan.'},
    {'identifier': 'chatHistory', 'name': 'Chat History', 'marker': true},
    {'identifier': 'jailbreak', 'name': 'Closing instruction', 'content': 'Stay in character.'},
  ],
  'prompt_order': [
    {
      'character_id': 100000,
      'order': [
        {'identifier': 'jailbreak', 'enabled': true},
      ],
    },
    {
      'character_id': 100001,
      'order': [
        {'identifier': 'main', 'enabled': true},
        {'identifier': 'chatHistory', 'enabled': true},
        {'identifier': 'jailbreak', 'enabled': false},
      ],
    },
  ],
});

Future<(PreviewTavern, String)> _open(
  WidgetTester tester, {
  Widget Function(String id)? home,
  PreviewTavern? using,
  String? preset,
}) async {
  SharedPreferences.setMockInitialValues({});
  final tavern = using ?? PreviewTavern(tick: Duration.zero);
  final id = (await tester.runAsync(() => tavern.importPreset(preset ?? _preset, fileName: 'Long Novel.json')))!.preset.id;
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
        home: home?.call(id) ?? TavernPresetPage(presetId: id),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (tavern, id);
}

/// The preview, refusing every prompt edit as the engine would a bad value.
class _Refusing extends PreviewTavern {
  _Refusing() : super(tick: Duration.zero);

  @override
  Future<TavernPresetImportResult> updatePresetPrompt(String presetId, String identifier, Map<String, Object?> patch) =>
      Future.error(
        TavernPresetImportError([
          TavernPresetIssue(path: 'prompts[0].role', code: 'role', message: 'This item cannot be changed for now', identifier: identifier),
        ]),
      );
}

Future<Map<String, Object?>> _raw(WidgetTester tester, PreviewTavern tavern, String id) async =>
    (await tester.runAsync(() => tavern.preset(id)))!.raw;

void main() {
  test('the prompts come in the 100001 group\'s order, placeholders marked', () {
    final prompts = tavernPresetPrompts(jsonDecode(_preset) as Map<String, Object?>);
    expect(prompts.map((p) => p.name), ['Main prompt', 'Chat History', 'Closing instruction']);
    expect(prompts.map((p) => p.enabled), [true, true, false]);
    expect(prompts[1].marker, isTrue);
  });

  testWidgets('the page shows the numbers and the prompts as the preset has them', (tester) async {
    await _open(tester);
    expect(find.text('Long Novel'), findsWidgets);
    final order = [
      for (final id in ['main', 'chatHistory', 'jailbreak'])
        tester.getTopLeft(find.byKey(ValueKey('tavern-preset-prompt-$id'))).dy,
    ];
    expect(order, orderedEquals([...order]..sort()));
    expect(find.text('Placeholder'), findsOneWidget);
  });

  testWidgets('a prompt switched on, and a number changed, are saved to the preset', (tester) async {
    final (tavern, id) = await _open(tester);
    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('tavern-preset-temperature')), matching: find.text('1.3')),
    );
    await tester.pumpAndSettle();
    final jailbreak = find.byKey(const ValueKey('tavern-preset-prompt-jailbreak'));
    await _center(tester, jailbreak);
    await tester.tap(find.descendant(of: jailbreak, matching: find.byType(Switch)));
    await tester.pumpAndSettle();

    final raw = await _raw(tester, tavern, id);
    expect(tavernPresetPrompts(raw).last.enabled, isTrue);
    expect(raw['temperature'], 1.3);
    expect(raw['prompts'], isA<List<Object?>>().having((p) => p.length, 'length', 3)); // the rest kept
  });

  testWidgets('the library opens a preset for editing', (tester) async {
    final (_, id) = await _open(tester, home: (_) => const TavernPresetsPage());
    await tester.tap(find.byKey(ValueKey('tavern-preset-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit preset'));
    await tester.pumpAndSettle();
    expect(find.byType(TavernPresetPage), findsOneWidget);
  });

  prefillAndOrder();
  promptText();
}

/// Brings [target] to the middle of the page, clear of the glass header.
Future<void> _center(WidgetTester tester, Finder target) async {
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.5));
  await tester.pumpAndSettle();
}

Map<String, Object?> _prefill(Map<String, Object?> raw) => switch (raw['extensions']) {
  {'dshgo': {'prefill': final Map<String, Object?> p}} => p,
  _ => const {},
};

/// Lifts [id]'s row in the order sheet by its handle and drops it [rows]
/// rows down (up when negative), in small steps.
Future<void> _drag(WidgetTester tester, String id, int rows) async {
  final row = find.byKey(ValueKey('tavern-preset-order-$id'));
  final handle = find.descendant(of: row, matching: find.byIcon(AppIcons.dragHandle));
  final finger = await tester.startGesture(tester.getCenter(handle));
  await tester.pump(const Duration(milliseconds: 100));
  final height = tester.getSize(row).height;
  for (var i = 0; i < 12; i++) {
    await finger.moveBy(Offset(0, height * rows / 12));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await finger.up();
  await tester.pumpAndSettle();
}

class _OrderReceipts extends PreviewTavern {
  _OrderReceipts(this.engine, this.disk, {required this.failFirst});
  final Zone disk;
  final Tavern engine;

  @override
  Future<TavernPresetImportResult> importPreset(String text, {String? fileName}) =>
      engine.importPreset(text, fileName: fileName);

  @override
  Future<TavernPreset?> preset(String id) => engine.preset(id);

  @override
  Stream<List<TavernPresetSummary>> watchPresets() => engine.watchPresets();

  final bool failFirst;
  final started = Completer<void>();
  final release = Completer<void>();
  final calls = <(String, List<String>)>[];

  int finished = 0;
  final errors = <Object>[];
  final diskWrites = <Future<TavernPresetImportResult>>[];

  @override
  Future<TavernPresetImportResult> setPresetOrder(String presetId, List<String> identifiers) async {
    calls.add((presetId, [...identifiers]));
    final first = calls.length == 1;
    if (first) started.complete();
    try {
      if (first && failFirst) {
        await release.future;
        throw StateError('first save refused');
      }
      final write = disk.run(() => engine.setPresetOrder(presetId, identifiers));
      diskWrites.add(write);
      final stored = await write;
      if (first) await release.future;
      return stored;
    } catch (error) {
      errors.add(error);
      rethrow;
    } finally {
      finished++;
    }
  }
}

List<String> _visibleOrder(WidgetTester tester) {
  final ids = ['main', 'chatHistory', 'jailbreak'];
  double top(String id) => tester.getTopLeft(find.byKey(ValueKey('tavern-preset-order-$id'))).dy;
  return ids..sort((a, b) => top(a).compareTo(top(b)));
}

void witnessedOrders() {
  for (final reopen in [false, true]) {
    for (final failFirst in [false, true]) {
      testWidgets('drag receipts persist across sheet dismissal (reopen: $reopen, first fails: $failFirst)', (
        tester,
      ) async {
        final dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('preset-order-')))!;
        final engine = (await tester.runAsync(() => openTavern(dir.path)))!;
        addTearDown(() async {
          await engine.close();
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        });
        final disk = (await tester.runAsync(() async => Zone.current))!;
        final store = _OrderReceipts(engine, disk, failFirst: failFirst);
        final (_, id) = await _open(tester, using: store);
        Future<void> show() async {
          final open = find.byKey(const ValueKey('tavern-preset-order'));
          await _center(tester, open);
          await tester.tap(open);
          await tester.pumpAndSettle();
        }

        Future<void> close() async {
          final list = find.byKey(const ValueKey('tavern-preset-order-list'));
          Navigator.of(tester.element(list)).pop();
          await tester.pumpAndSettle();
          expect(list, findsNothing);
        }

        await show();
        await _drag(tester, 'jailbreak', -2);
        expect(store.started.isCompleted, isTrue);
        await _drag(tester, 'chatHistory', -2);
        final oldOrder = _visibleOrder(tester);
        var intended = oldOrder;
        var drops = 2;
        await close();
        if (reopen) {
          await show();
          final rows = _visibleOrder(tester);
          // Choose a different first row in one drag, whatever the first save changed.
          final index = rows.last != oldOrder.first ? 2 : 1;
          await _drag(tester, rows[index], -index);
          drops++;
          intended = _visibleOrder(tester);
          expect(intended.first, rows[index]);
          expect(intended, isNot(oldOrder));
          await close();
          // The new sheet's accepted drop is durable before the older receipt arrives.
          await tester.runAsync(() => Future.wait(store.diskWrites));
          await tester.pump();
        }
        store.release.complete();
        for (var i = 0; i < drops && store.finished < drops; i++) {
          await tester.pump();
          await tester.runAsync(() => Future.wait(store.diskWrites));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        final reopened = await tester.runAsync(() async {
          await engine.close();
          final next = await openTavern(dir.path);
          try {
            return tavernPresetPrompts((await next.preset(id))!.raw);
          } finally {
            await next.close();
          }
        });
        expect(store.finished, drops);
        expect(store.errors.map((e) => e.toString()), failFirst ? ['Bad state: first save refused'] : isEmpty);
        expect(store.calls.map((v) => v.$1), everyElement(id));
        expect(
          reopened!.map((p) => p.id),
          intended,
          reason: 'accepted order must survive the sheet and database restart',
        );
        expect(reopened.singleWhere((p) => p.id == 'jailbreak').enabled, isFalse);
      });
    }
  }
}

void prefillAndOrder() {
  witnessedOrders();
  testWidgets('prefill and prompt previews keep complete visible characters on the first nonblank line', (
    tester,
  ) async {
    final prefix = 'L' * 39;
    final raw = jsonDecode(_preset) as Map<String, Object?>;
    raw['assistant_prefill'] = '\r\n  $prefix🙂${' ' * 4000}\r\nNext line';
    (raw['prompts'] as List).first['content'] = '$prefix👩🏽‍💻 more\nNext line';
    await _open(tester, preset: jsonEncode(raw));

    final prefill = find.byKey(const ValueKey('tavern-preset-prefill-text'));
    await _center(tester, prefill);
    expect(find.descendant(of: prefill, matching: find.text('$prefix🙂')), findsOneWidget);
    final main = find.byKey(const ValueKey('tavern-preset-prompt-main'));
    await _center(tester, main);
    expect(find.descendant(of: main, matching: find.text('$prefix👩🏽‍💻…')), findsOneWidget);
  });

  testWidgets('the prefill is switched on, written, and put in the thinking; each part kept', (tester) async {
    final (tavern, id) = await _open(tester);
    expect(find.text('Not written yet'), findsOneWidget);

    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('tavern-preset-prefill')), matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(_prefill(await _raw(tester, tavern, id))['enabled'], isTrue);

    await tester.tap(find.byKey(const ValueKey('tavern-preset-prefill-text')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernMessageEditPage), findsOneWidget);
    expect(find.text('Prefill'), findsWidgets);
    await tester.enterText(find.byKey(const ValueKey('tavern-message-field')), 'Okay, I will keep writing as Lin Wan:\nSecond line');
    await tester.tap(find.byKey(const ValueKey('tavern-message-save')));
    await tester.pumpAndSettle();
    expect((await _raw(tester, tavern, id))['assistant_prefill'], 'Okay, I will keep writing as Lin Wan:\nSecond line');
    expect(find.text('Okay, I will keep writing as Lin Wan:'), findsOneWidget); // its first line

    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('tavern-preset-prefill-target')), matching: find.text('Thinking')),
    );
    await tester.pumpAndSettle();
    final raw = await _raw(tester, tavern, id);
    expect(_prefill(raw), {'enabled': true, 'target': 'reasoning'});
    expect(raw['prompts'], isA<List<Object?>>().having((p) => p.length, 'length', 3)); // the rest kept
  });

  testWidgets('Reorder drags a prompt up; the order is saved, each switch with it', (tester) async {
    final (tavern, id) = await _open(tester);
    final open = find.byKey(const ValueKey('tavern-preset-order'));
    await _center(tester, open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('Drag handles on the right to reorder. Prompts send top to bottom; disabled items stay in place.'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('tavern-preset-order-jailbreak')), matching: find.text('Off')),
      findsOneWidget,
    );

    await _drag(tester, 'jailbreak', -2);
    final prompts = tavernPresetPrompts(await _raw(tester, tavern, id));
    expect(prompts.map((p) => p.id), ['jailbreak', 'main', 'chatHistory']);
    expect(prompts.map((p) => p.enabled), [false, true, true]);
  });
}

void promptText() {
  test('a prompt carries its text; a placeholder has none', () {
    final prompts = tavernPresetPrompts(jsonDecode(_preset) as Map<String, Object?>);
    expect(prompts.map((p) => p.content), ['You are Lin Wan.', null, 'Stay in character.']);
  });

  testWidgets('a prompt opens to its text; what is saved goes to that prompt alone', (tester) async {
    final (tavern, id) = await _open(tester);
    final main = find.byKey(const ValueKey('tavern-preset-prompt-main'));
    await _center(tester, main);
    expect(find.descendant(of: main, matching: find.text('You are Lin Wan.')), findsOneWidget);

    await tester.tap(find.descendant(of: main, matching: find.text('Main prompt')));
    await tester.pumpAndSettle();
    // The prompt's sheet; its text opens in the whole-page editor.
    await tester.tap(find.byKey(const ValueKey('tavern-prompt-content')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernMessageEditPage), findsOneWidget);
    expect(find.text('Main prompt'), findsWidgets); // the editor's title
    await tester.enterText(find.byKey(const ValueKey('tavern-message-field')), 'You are Lin Wan, the innkeeper.\nSay only half.');
    await tester.tap(find.byKey(const ValueKey('tavern-message-save')));
    await tester.pumpAndSettle();

    final raw = await _raw(tester, tavern, id);
    expect(tavernPresetPrompts(raw).map((p) => p.content), ['You are Lin Wan, the innkeeper.\nSay only half.', null, 'Stay in character.']);
    expect(tavernPresetPrompts(raw).first.enabled, isTrue); // the switch untouched
    expect(
      find.descendant(of: find.byKey(const ValueKey('tavern-prompt-content')), matching: find.text('You are Lin Wan, the innkeeper.')),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(195, 60)); // the sheet away
    await tester.pumpAndSettle();
    expect(find.descendant(of: main, matching: find.text('You are Lin Wan, the innkeeper.')), findsOneWidget);
  });

  testWidgets("a prompt's sheet sets who says it and where it goes, as ST's prompt manager does", (tester) async {
    final (tavern, id) = await _open(tester);
    final main = find.byKey(const ValueKey('tavern-preset-prompt-main'));
    await _center(tester, main);
    await tester.tap(find.descendant(of: main, matching: find.text('Main prompt')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-prompt-depth')), findsNothing); // in order: no depth

    await tester.tap(find.descendant(of: find.byKey(const ValueKey('tavern-prompt-role')), matching: find.text('User')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('tavern-prompt-position')), matching: find.text('In chat')),
    );
    await tester.pumpAndSettle();
    final depth = find.byKey(const ValueKey('tavern-prompt-depth-value'));
    expect(tester.widget<Text>(depth).data, '4'); // ST's depth until set
    await tester.tap(find.byKey(const ValueKey('tavern-prompt-depth-up')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(depth).data, '5');

    final saved = ((await _raw(tester, tavern, id))['prompts'] as List).first as Map<String, Object?>;
    expect((saved['role'], saved['injection_position'], saved['injection_depth']), ('user', 1, 5));
    final prompt = tavernPresetPrompts(await _raw(tester, tavern, id)).first;
    expect((prompt.role, prompt.inChat, prompt.depth), ('user', true, 5));

    // Back on the page, the row says where it goes.
    await tester.tapAt(const Offset(195, 60));
    await tester.pumpAndSettle();
    expect(find.descendant(of: main, matching: find.text('In chat · depth 5 · You are Lin Wan.')), findsOneWidget);

    // Back in order: the depth is kept but no longer shown.
    await tester.tap(find.descendant(of: main, matching: find.text('Main prompt')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('tavern-prompt-position')), matching: find.text('In order')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-prompt-depth')), findsNothing);
    final back = tavernPresetPrompts(await _raw(tester, tavern, id)).first;
    expect((back.inChat, back.depth), (false, 5));
  });

  testWidgets("in the chat a prompt's order at its depth is set too; main can be kept from the card", (tester) async {
    final (tavern, id) = await _open(tester);
    final main = find.byKey(const ValueKey('tavern-preset-prompt-main'));
    await _center(tester, main);
    await tester.tap(find.descendant(of: main, matching: find.text('Main prompt')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tavern-prompt-order')), findsNothing); // in order: none
    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('tavern-prompt-position')), matching: find.text('In chat')),
    );
    await tester.pumpAndSettle();
    final order = find.byKey(const ValueKey('tavern-prompt-order-value'));
    expect(tester.widget<Text>(order).data, '100'); // the engine's when unset
    await tester.tap(find.byKey(const ValueKey('tavern-prompt-order-down')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(order).data, '99');

    // main (and jailbreak) can be kept from the card's own system prompt.
    final forbid = find.byKey(const ValueKey('tavern-prompt-forbid'));
    await tester.ensureVisible(forbid);
    await tester.tap(find.descendant(of: forbid, matching: find.byType(Switch)));
    await tester.pumpAndSettle();

    final saved = ((await _raw(tester, tavern, id))['prompts'] as List).first as Map<String, Object?>;
    expect((saved['injection_order'], saved['forbid_overrides']), (99, true));
    final prompt = tavernPresetPrompts(await _raw(tester, tavern, id)).first;
    expect((prompt.order, prompt.forbidOverrides), (99, true));
  });

  testWidgets("the engine's word on a save is shown, kept or refused", (tester) async {
    final (_, _) = await _open(tester, using: _Refusing());
    final main = find.byKey(const ValueKey('tavern-preset-prompt-main'));
    await _center(tester, main);
    await tester.tap(find.descendant(of: main, matching: find.text('Main prompt')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('tavern-prompt-role')), matching: find.text('Assistant')));
    await tester.pumpAndSettle();
    expect(find.text('This item cannot be changed for now'), findsOneWidget);
  });

  test('order and the lock read as the engine reads them', () {
    TavernPresetPrompt only(Map<String, Object?> fields) => tavernPresetPrompts({
      'prompts': [
        {'identifier': 'x', 'name': 'X', 'content': 'c', ...fields},
      ],
      'prompt_order': [
        {
          'character_id': 100001,
          'order': [
            {'identifier': 'x', 'enabled': true},
          ],
        },
      ],
    }).single;
    expect((only({}).order, only({}).forbidOverrides), (100, false));
    expect(only({'injection_order': '7'}).order, 7);
    expect(only({'injection_order': 'NaN'}).order, 100);
    expect(only({'forbid_overrides': 'true'}).forbidOverrides, isFalse); // only a real true
    expect(only({'forbid_overrides': true}).forbidOverrides, isTrue);
  });

  test('where a prompt goes reads as the engine reads it', () {
    TavernPresetPrompt only(Map<String, Object?> fields) => tavernPresetPrompts({
      'prompts': [
        {'identifier': 'x', 'name': 'X', 'content': 'c', ...fields},
      ],
      'prompt_order': [
        {
          'character_id': 100001,
          'order': [
            {'identifier': 'x', 'enabled': true},
          ],
        },
      ],
    }).single;
    expect((only({}).role, only({}).inChat, only({}).depth), ('system', false, 4));
    expect(only({'injection_position': 1, 'injection_depth': '2'}).depth, 2);
    expect(only({'injection_position': 1}).inChat, isTrue);
    expect(only({'injection_position': '1'}).inChat, isFalse); // the engine wants the number
    expect(only({'role': 'narrator'}).role, 'system');
    expect(only({'injection_depth': -3}).depth, 4);
  });

  testWidgets('the switch on a prompt with text turns it off without opening it', (tester) async {
    final (tavern, id) = await _open(tester);
    final main = find.byKey(const ValueKey('tavern-preset-prompt-main'));
    await _center(tester, main);
    await tester.tap(find.descendant(of: main, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect(find.byType(TavernMessageEditPage), findsNothing);
    expect(tavernPresetPrompts(await _raw(tester, tavern, id)).first.enabled, isFalse);
  });
}
