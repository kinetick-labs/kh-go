import 'dart:async';
import 'dart:convert';

import 'package:dsh_app/phone/operator/phone_operator_context.dart';
import 'package:dsh_app/phone/operator/phone_operator_legacy.dart';
import 'package:dsh_app/phone/operator/phone_operator_loop.dart';
import 'package:dsh_app/phone/operator/phone_operator_plan.dart';
import 'package:dsh_app/phone/operator/phone_operator_prelaunch.dart';
import 'package:flutter_test/flutter_test.dart';

const listing = '共 3 个应用（名称 · 包名）：\n微信 · com.tencent.mm\nMaps · org.dsh.maps\n商店 · 购物 · org.dsh.shop';
const before = '屏幕 s1 · 桌面 · 竖屏 · 键盘收起 · 共 1 项\n顶部\n  [1] 按钮 未打开';
const after = '屏幕 s2 · 故意不同的展示名 · 竖屏 · 键盘收起 · 共 1 项\n顶部\n  [1] 按钮 Next';
const done = '屏幕 s3 · 同一个应用 · 竖屏 · 键盘收起 · 共 1 项\n顶部\n  [1] 文本 已到达';

PhoneOperatorToolOutput nativePlan(String action, String screen, {bool? targetSensitive}) => PhoneOperatorToolOutput(
  'Completed 1 step',
  postScreenConfirmed: true,
  targetSensitive: targetSensitive,
  planResult: {
    'outcome': 'done',
    'stopped_at': null,
    'screen': screen,
    'candidates': [],
    'steps': [
      {
        'step': 1,
        'do': action,
        'skipped': false,
        'resolved': action == 'tap' ? {'text': 'Next'} : null,
      },
    ],
  },
);

class Fixture {
  Fixture({this.targetSensitive});

  final bool? targetSensitive;
  final sent = Completer<void>(), opening = Completer<void>(), tapped = Completer<void>();
  final release = Completer<PhoneOperatorToolOutput>();
  final server = StreamController<String>();
  final task = PhoneOperatorCancellation();
  final calls = <String>[], inputs = <Map>[];
  int ordinal = 0, aborts = 0;
  late final adapter = PhoneOperatorLegacy(
    supportsRun: true,
    call: (name, args) async {
      calls.add(name);
      if (name == 'openPackage') {
        opening.complete();
        return await release.future;
      }
      if (name == 'run' && (args['steps'] as List).single['do'] == 'tap') {
        tapped.complete();
        return nativePlan('tap', done, targetSensitive: targetSensitive);
      }
      throw StateError('unexpected $name');
    },
  );
  late final launch = PhoneOperatorPrelaunch((
    label: 'WeChat',
    package: 'com.tencent.mm',
  ), () => adapter.openForPlan('com.tencent.mm', PhoneOperatorScreen(before), task, background: false));
  Future<PhoneOperatorResult> run() => runPhoneOperator(
    goal: 'Tap Next in WeChat until ‘Arrived’ appears',
    initialScreen: PhoneOperatorScreen(before),
    maxSteps: 4,
    timeBudget: const Duration(seconds: 5),
    prelaunch: launch,
    cancellation: task,
    execute: adapter.execute,
    request: (_, ctx, round) async* {
      inputs.add(jsonDecode(ctx) as Map);
      ordinal++;
      if (ordinal > 1) {
        yield '{"handoff":"按新屏重新规划"}\n';
        return;
      }
      final unlink = round.onCancel(() {
        aborts++;
        if (!server.isClosed) server.close();
      });
      try {
        sent.complete();
        launch.modelSent();
        yield* server.stream;
      } finally {
        unlink();
      }
    },
  );
}

void main() {
  test('selected package opens use a private operation and never retry an old host refusal', () async {
    for (final background in [false, true]) {
      final calls = <(String, Map<String, Object?>)>[];
      final adapter = PhoneOperatorLegacy(
        supportsRun: true,
        call: (name, arguments) async {
          calls.add((name, arguments));
          return const PhoneOperatorToolOutput('The phone task was stopped or ended; subsequent steps were not executed.', isError: true);
        },
      );
      final initial = PhoneOperatorScreen(background ? before.replaceFirst('s1', 'b1') : before);
      final result = await adapter.openForPlan(
        'org.example.maps',
        initial,
        PhoneOperatorCancellation(),
        background: background,
      );
      expect(result.outcome, PhoneOperatorOutcome.unknown);
      expect(identical(result.screen, initial), isTrue);
      expect(calls, hasLength(1));
      expect(calls.single.$1, 'openPackage');
      expect(calls.single.$2, {'app': 'org.example.maps', if (background) 'background': true});
    }
  });

  test('an accepted prelaunch with hidden accessibility content clears the old screen without another read', () async {
    for (final background in [false, true]) {
      final calls = <String>[];
      final id = background ? 'b2' : 's2';
      final adapter = PhoneOperatorLegacy(
        supportsRun: true,
        call: (name, arguments) async {
          calls.add(name);
          return PhoneOperatorToolOutput(
            'opened\n\n屏幕 $id · Maps\n当前应用隐藏了无障碍内容，无法读取或操作。请 handoff。',
            openedPackage: 'org.dsh.maps',
          );
        },
      );
      final initial = PhoneOperatorScreen(background ? before.replaceFirst('s1', 'b1') : before);
      final result = await adapter.openForPlan(
        'org.dsh.maps',
        initial,
        PhoneOperatorCancellation(),
        background: background,
      );
      expect(result.outcome, PhoneOperatorOutcome.sensitive);
      expect(result.screen.text, isEmpty);
      expect(calls, ['openPackage']);
    }
  });

  test('an attested background detail frame retains partial rows and releases the key without another read', () async {
    // Matches BackgroundCompactCompletenessTest's real detailed renderer rows and coordinates.
    const detail =
        '屏幕 b2 · 后台屏 · Maps · 竖屏 · 键盘收起 · 共 5 项\n中部\n'
        '  [1] 按钮 Item 1 @[0,10,100,20]\n'
        '  [2] 按钮 Item 2 @[0,20,100,30]\n'
        '  [3] 按钮 Item 3 @[0,30,100,40]\n'
        '  [4] 按钮 Item 4 @[0,40,100,50]\n'
        '[5] Button Item 5 @[0,50,100,60]';
    for (final (status, complete) in [
      ('\n（树扫描完整；已读元素全列出）', true),
      ('', false), // Old detail has no positive scan/serialization evidence.
      ('\n（树扫描未知；已读元素省略数未知）', false),
      ('\n（树扫描未完整；已读元素全列出）\n（控件树扫描未完整结束；未读取的节点数量未知）', false),
      ('\n（树扫描完整；另有 3 项已读元素未列出）\n（本次已读取的元素中另有 3 项未列出；未列出的元素没有可用编号）', false),
    ]) {
      final task = PhoneOperatorCancellation();
      final calls = <String>[];
      final initial = PhoneOperatorScreen('Screen b1 · Background screen · Portrait · Keyboard hidden · 0 items total');
      final opened = '$detail$status';
      final adapter = PhoneOperatorLegacy(
        supportsRun: true,
        call: (name, args) async {
          calls.add(name);
          if (name == 'openPackage') {
            expect(args, {'app': 'org.dsh.maps', 'background': true});
            return PhoneOperatorToolOutput(opened, openedPackage: 'org.dsh.maps');
          }
          expect(name, 'run');
          expect(args, {
            'screen': 'background',
            'steps': [
              {'do': 'key', 'key': 'back'},
            ],
          });
          return nativePlan('key', opened.replaceFirst('b2', 'b3'));
        },
      );
      final launch = PhoneOperatorPrelaunch((
        label: 'Maps',
        package: 'org.dsh.maps',
      ), () => adapter.openForPlan('org.dsh.maps', initial, task, background: true));
      var requests = 0;
      final result = await runPhoneOperator(
        goal: 'Open the background map, then return',
        initialScreen: initial,
        maxSteps: 3,
        timeBudget: const Duration(seconds: 5),
        cancellation: task,
        prelaunch: launch,
        execute: adapter.execute,
        request: (_, _, _) async* {
          requests++;
          launch.modelSent();
          yield '{"do":"key","key":"back"}\n{"handoff":"核对结果"}\n';
        },
      );
      expect(calls, ['openPackage', 'run']);
      expect(requests, 1);
      expect(result.confirmedActions, ['open', 'key']);
      expect(result.reason, 'Verify the result');
      expect(result.screen.text, opened.replaceFirst('b2', 'b3'));
      expect(result.screen.verifyEvidenceRows(['[1] Button Item 1 @[0,10,100,20]']) != null, complete);
    }
  });

  for (final afterFirst in [false, true]) {
    test(
      'prelaunch cancellation closes a silent stream ${afterFirst ? 'between commands' : 'before its first command'}',
      () async {
        var sourceCancellations = 0;
        final source = StreamController<PhoneOperatorCommand>(
          onCancel: () {
            sourceCancellations++;
          },
        );
        final round = PhoneOperatorCancellation();
        final recorded = Completer<void>();
        final launch = PhoneOperatorPrelaunch((
          label: 'Maps',
          package: 'org.dsh.maps',
        ), () async => PhoneOperatorStepResult(PhoneOperatorOutcome.done, PhoneOperatorScreen(after)));
        final guarded = StreamIterator(launch.guard(source.stream, round, PhoneOperatorScreen(before), (_) => recorded.complete()));
        launch.modelSent();
        try {
          var pending = guarded.moveNext();
          await recorded.future;
          if (afterFirst) {
            source.add(PhoneOperatorCommand.parse({'do': 'key', 'key': 'back'}));
            expect(await pending, isTrue);
            expect(guarded.current, isA<PhoneOperatorStep>());
            pending = guarded.moveNext();
          }
          await Future<void>.delayed(Duration.zero);
          round.cancel();
          await Future<void>.delayed(Duration.zero);
          expect(sourceCancellations, 1);
          expect(await pending, isFalse);
        } finally {
          await source.close();
          await guarded.cancel();
        }
      },
    );
  }

  test('a failed pre-open stream cannot replace an attested canvas observation', () async {
    const canvas = '屏幕 s2 · 画布 · 竖屏 · 键盘收起 · 共 0 项\n（没有可读的元素）';
    final f = Fixture();
    final running = f.run();
    await f.opening.future;
    f.server.addError(StateError('first model stream failed'));
    await f.server.close();
    // Let the buffered read finish its error path while the native OPEN is held.
    await Future<void>(() {});
    f.release.complete(const PhoneOperatorToolOutput(canvas, openedPackage: 'com.tencent.mm'));
    final result = await running;
    expect(f.inputs.length, 2);
    expect(f.inputs.last['screens'].last, canvas);
    expect(f.calls, ['openPackage']);
    expect(result.confirmedActions, ['open']);
    expect(result.reason, 'Replan for the new screen');
  });

  test('an attested empty canvas discards the pre-open plan and reaches the model', () async {
    const canvas = '屏幕 s2 · 画布 · 竖屏 · 键盘收起 · 共 0 项\n（没有可读的元素）';
    final f = Fixture();
    final running = f.run();
    await f.opening.future;
    f.server.add('{"do":"key","key":"back"}\n');
    f.release.complete(const PhoneOperatorToolOutput(canvas, openedPackage: 'com.tencent.mm'));
    final result = await running;
    expect(f.calls, ['openPackage']);
    expect(f.inputs.length, 2);
    expect(f.inputs.last['screens'].last, canvas);
    expect(result.confirmedActions, ['open']);
    expect(result.completed, isFalse);
    expect(result.reason, 'Replan for the new screen');
  });

  test('unchanged canvas text still allows the model to receive this launch’s new capture', () async {
    const canvas = ' · 画布 · 竖屏 · 键盘收起 · 共 0 项\n（没有可读的元素）';
    final initial = PhoneOperatorScreen('屏幕 s1$canvas');
    final task = PhoneOperatorCancellation();
    final adapter = PhoneOperatorLegacy(
      call: (tool, _) async {
        expect(tool, 'openPackage');
        return const PhoneOperatorToolOutput('屏幕 s3$canvas', openedPackage: 'org.maps');
      },
    );
    final launch = PhoneOperatorPrelaunch((
      label: 'Maps',
      package: 'org.maps',
    ), () => adapter.openForPlan('org.maps', initial, task, background: false));
    var samples = 0;
    final requests = <String>[];
    final result = await runPhoneOperator(
      goal: 'View canvas',
      initialScreen: initial,
      maxSteps: 3,
      timeBudget: const Duration(seconds: 5),
      cancellation: task,
      prelaunch: launch,
      observeForRequest: (_, _) async =>
          PhoneOperatorStepResult(PhoneOperatorOutcome.done, PhoneOperatorScreen('屏幕 s${++samples * 2}$canvas')),
      request: (_, input, _) async* {
        requests.add((jsonDecode(input)['screens'] as List).last as String);
        if (requests.length == 1) launch.modelSent();
        yield '{"handoff":"交还"}\n';
      },
      execute: (_, _, _) async => throw StateError('unexpected device action'),
    );
    expect(requests, ['屏幕 s2$canvas', '屏幕 s4$canvas']);
    expect(result.confirmedActions, ['open']);
    expect(result.reason, 'Hand back');
  });

  test('an explicit open from a new request still runs after the prelaunch plan ends', () async {
    final calls = <String>[];
    final initial = PhoneOperatorScreen(before);
    final opened = PhoneOperatorScreen(after);
    final settings = PhoneOperatorScreen('屏幕 s4 · 设置 · 竖屏 · 键盘收起 · 共 1 项\n顶部\n  [1] 文本 设置');
    final launch = PhoneOperatorPrelaunch((label: 'WeChat', package: 'com.tencent.mm'), () async {
      calls.add('prelaunch');
      return PhoneOperatorStepResult(PhoneOperatorOutcome.done, opened);
    });
    var requests = 0;
    final result = await runPhoneOperator(
      goal: 'Return to WeChat',
      initialScreen: initial,
      maxSteps: 3,
      timeBudget: const Duration(seconds: 5),
      cancellation: PhoneOperatorCancellation(),
      prelaunch: launch,
      observeForRequest: (current, _) async =>
          identical(current, opened) ? PhoneOperatorStepResult(PhoneOperatorOutcome.done, settings) : null,
      request: (_, input, _) async* {
        if (++requests == 1) {
          launch.modelSent();
          yield '{"do":"tap","on":{"screen":"s1","id":1}}\n';
        } else {
          expect((jsonDecode(input)['screens'] as List).last, settings.text);
          yield '{"do":"open","app":"com.tencent.mm"}\n{"handoff":"核对结果"}\n';
        }
      },
      execute: (step, current, _) async {
        calls.add(step.action);
        expect(current, same(settings));
        return PhoneOperatorStepResult(PhoneOperatorOutcome.done, PhoneOperatorScreen(done));
      },
    );
    expect(requests, 2);
    expect(calls, ['prelaunch', 'open']);
    expect(result.confirmedActions, ['open', 'open']);
  });

  test('a quoted launch target must name the whole installed app', () {
    expect(phoneLaunchApp('Open "Maps and search for cafes"', listing), isNull);
    expect(phoneLaunchApp('Open "Maps" and search for cafes', listing)?.package, 'org.dsh.maps');
    expect(phoneLaunchApp('Open “org.dsh.maps” and search for cafes', listing)?.package, 'org.dsh.maps');
    expect(phoneLaunchApp('Open ‘WeChat and search for coffee’', listing), isNull);
    expect(phoneLaunchApp('Search for ‘WeChat’ in ‘Maps’', listing)?.package, 'org.dsh.maps');
    const overlap = '共 2 个应用（名称 · 包名）：\nMaps · org.short\nMaps and search for cafes · org.long';
    expect(phoneLaunchApp('Open "Maps and search for cafes"', overlap)?.package, 'org.long');
    expect(phoneLaunchApp('Open "Next Week"', '共 1 个应用（名称 · 包名）：\nNext Week · org.calendar')?.package, 'org.calendar');
  });

  test('complete installation list plus literal unique positive target', () {
    expect(phoneLaunchApp('View content in WeChat', listing)?.package, 'com.tencent.mm');
    expect(phoneLaunchApp('Open ‘WeChat’ and search for ‘Maps’', listing)?.package, 'com.tencent.mm');
    expect(phoneLaunchApp('Search for a place in Maps', listing)?.package, 'org.dsh.maps');
    expect(phoneLaunchApp('Open Store · Shopping', listing)?.package, 'org.dsh.shop');
    for (final g in [
      'Enter ‘WeChat’ into the field',
      'Do not open WeChat',
      'open org.dsh.maps.beta',
      'WeChat and Maps',
      'MapsExtra',
      'Don’t use WeChat',
      'Open WeChat Reading',
      'Enter WeChat',
      'type Maps',
      'Search the browser for information about WeChat',
      'Search for the history of Maps',
      'Search for ‘WeChat',
    ]) {
      expect(phoneLaunchApp(g, listing), null, reason: g);
    }
    expect(phoneLaunchApp('WeChat', listing.replaceFirst('3 total', '4 total')), null);
    expect(phoneLaunchApp('WeChat', '共 2 个应用（名称 · 包名）：\n微信 · x.a\n微信 · x.b'), null);
  });

  test('explicit deferment is not a first action but quoted search data stays literal', () {
    for (final goal in [
      'Open Maps to search for cafés later',
      'Open Maps to search for cafés tomorrow',
      'Open Maps to search for cafés next week',
      'Open Maps to search for cafés _next week_',
      'Open Maps to search for cafés __NEXT WEEK__',
      'Open WeChat and search for coffee; run next week',
      'Open WeChat and search for coffee (later)',
      'Open WeChat and search for coffee (later)',
      'Open Maps to search for cafés (wait for my go-ahead to open Maps)',
      'Open Maps and search for coffee (start only after receiving my permission)',
    ]) {
      expect(phoneLaunchApp(goal, listing), isNull, reason: goal);
    }
    for (final goal in [
      'Open Maps to search for "later"',
      'Open Maps to search for "next week"',
      'Open Maps to search for "_next week_"',
      'Open Maps to search for authors of _next weekend_',
      'Open Maps to search for tag foo_next week_bar',
      'Open WeChat and search for ‘next week’',
      'Open WeChat and search for ‘later’',
      'Open Maps to search for "cafés (wait for my go-ahead to open Maps)"',
      'Open Maps and search for ‘coffee (start only after receiving my permission)’',
    ]) {
      expect(phoneLaunchApp(goal, listing), isNotNull, reason: goal);
    }
  });

  test('only a proven expected page releases the buffered tail after the one attested open', () async {
    const package = 'com.tencent.mm';
    final page = after.replaceFirst('1 item total', '1 item total (ambiguous original quoted)');
    final partial = '$page\n提示：页面元素太多';
    const exists = {
      'exists': {'text': 'Next', 'role': 'button'},
    };
    const missing = {
      'exists': {'text': 'Search'},
    };
    const oldNumber = {
      'exists': {'screen': 's1', 'id': 1},
    };
    for (final (screen, condition, release) in <(String, Map<String, Object?>?, bool)>[
      (page, null, true),
      for (final (label, release) in [
        ('${'A' * 59}…', false),
        ('${'A' * 58}…', false),
        ('Short…', true),
        ('A' * 60, true),
      ])
        (
          '${page.replaceFirst('共 1 项', '共 2 项')}\n  [2] 输入框 $label = "ready"',
          {
            'text_equals': {
              'on': {'text': label, 'role': 'input'},
              'text': 'ready',
            },
          },
          release,
        ),
      (page, exists, true),
      (page, missing, false), // Both the intended page and the unrelated resumed page can have a Next button.
      (page, oldNumber, false),
      (
        page,
        {
          'any': [exists, oldNumber],
        },
        false,
      ),
      (page, {'app': package}, true),
      (page, {'app': 'WeChat'}, false),
      (
        page,
        {
          'all': [
            {'app': package},
            exists,
          ],
        },
        true,
      ),
      (
        page,
        {
          'all': [exists, missing],
        },
        false,
      ),
      (
        page,
        {
          'exists': {'view_id': 'org.example:id/search'},
        },
        false,
      ),
      (page, {'changed': true}, false), // The receipt contains no native pre-dispatch baseline.
      (partial, exists, true),
      (
        partial,
        {
          'gone': {'text': 'Search'},
        },
        false,
      ),
      (
        partial,
        {
          'exists': {'text': 'Next', 'index': 0},
        },
        false,
      ),
      (
        page,
        {
          'gone': {'text': 'Search'},
        },
        true,
      ),
      (
        page,
        {
          'text_equals': {
            'on': {'role': 'button'},
            'text': 'Next',
          },
        },
        true,
      ),
      (
        page,
        {
          'text_equals': {
            'on': {'role': 'button'},
            'text': 'Search',
          },
        },
        false,
      ),
    ]) {
      final f = Fixture(targetSensitive: false);
      final work = f.run();
      await f.opening.future;
      final open = {'do': 'open', 'app': 'WeChat', 'optional': true, 'expect': ?condition};
      f.server.add(
        '${jsonEncode(open)}\n'
        '{"do":"tap","on":{"text":"Next","role":"button"},"expect":{"exists":{"text":"已到达"}}}\n'
        '{"done":true,"evidence":["[1] 文本 已到达"]}\n',
      );
      f.release.complete(PhoneOperatorToolOutput(screen, openedPackage: package));
      await f.server.close();
      final result = await work;
      final scenario = '$screen / $condition';
      expect(result.completed, release, reason: scenario);
      expect(f.calls, ['openPackage', if (release) 'run'], reason: scenario);
      expect(f.inputs, hasLength(release ? 1 : 2), reason: scenario);
      expect(result.confirmedActions, ['open', if (release) 'tap'], reason: scenario);
      expect(result.steps, hasLength(release ? 2 : 1), reason: scenario);
      if (!release) {
        expect(result.reason, 'Replan for the new screen');
        expect(result.screen.text, screen);
        expect(f.inputs.last['screens'], contains(screen));
      }
    }
  });

  test('a buffered disappearance uses the OCR evidence in the actual pre-open model request', () async {
    const visual = 'On-device text region (screenshot pixels 100×100): V numbers are not the native ids for tap; coordinates are only for tap_xy and still require the original confirmation. Text does not prove completeness, safety, or clickability.';
    const ocr = '$visual\nV1 "Loading" [只读文字，未提供点击点]';
    final page = after.replaceFirst('1 item total', '1 item total (ambiguous original quoted)');
    for (final requestHasOcr in [true, false]) {
      final initial = PhoneOperatorScreen(requestHasOcr ? before : '$before\n$ocr');
      final requestScreen = PhoneOperatorScreen(requestHasOcr ? '$before\n$ocr' : before);
      final task = PhoneOperatorCancellation();
      final calls = <String>[], requests = <Map>[];
      final adapter = PhoneOperatorLegacy(
        call: (tool, _) async {
          calls.add(tool);
          return PhoneOperatorToolOutput(page, openedPackage: 'org.dsh.maps');
        },
      );
      final launch = PhoneOperatorPrelaunch((
        label: 'Maps',
        package: 'org.dsh.maps',
      ), () => adapter.openForPlan('org.dsh.maps', initial, task, background: false));
      final result = await runPhoneOperator(
        goal: 'Open the map and verify the loading state',
        initialScreen: initial,
        maxSteps: 3,
        timeBudget: const Duration(seconds: 5),
        cancellation: task,
        prelaunch: launch,
        observeForRequest: (screen, _) async =>
            identical(screen, initial) ? PhoneOperatorStepResult(PhoneOperatorOutcome.done, requestScreen) : null,
        execute: (_, _, _) => fail('no physical action should be requested'),
        request: (_, input, _) async* {
          requests.add(jsonDecode(input) as Map);
          if (requests.length == 1) {
            launch.modelSent();
            yield '{"do":"open","app":"Maps","expect":{"gone":{"text":"Loading"}}}\n{"handoff":"已核对"}\n';
          } else {
            yield '{"handoff":"加载状态待核实"}\n';
          }
        },
      );
      expect((requests.first['screens'] as List).last, requestScreen.text);
      expect(result.reason, requestHasOcr ? 'Loading state pending verification' : 'Verified');
      expect(requests, hasLength(requestHasOcr ? 2 : 1));
      expect(calls, ['openPackage']);
      expect(result.confirmedActions, ['open']);
    }
  });

  test('a recovery plan can check an attested open without dispatching it again', () async {
    const package = 'org.dsh.maps';
    const unsupported = {'exists': {'view_id': 'org.dsh.maps:id/search'}};
    const visible = {'exists': {'text': 'Next'}};
    final page = after.replaceFirst('1 item total', '1 item total (ambiguous original quoted)');
    for (final (app, condition, refresh, twice, release) in <(String, Map<String, Object?>?, bool, bool, bool)>[
      ('Maps', unsupported, false, false, false),
      (' maps ', unsupported, false, false, false),
      (' M a p s ', unsupported, false, false, false),
      ('Map', unsupported, false, false, false),
      ('My Maps app', unsupported, false, false, false),
      (package, null, false, false, false),
      ('Maps', visible, false, false, true),
      (package, visible, true, false, false),
      ('Maps', visible, false, true, false),
      ('org.dsh.settings', null, false, false, true),
      ('Maps Pro', null, false, false, true),
    ]) {
      final initial = PhoneOperatorScreen(before);
      final task = PhoneOperatorCancellation();
      final calls = <String>[], requests = <Map>[];
      final adapter = PhoneOperatorLegacy(
        supportsRun: true,
        call: (tool, arguments) async {
          if (tool == 'openPackage') {
            calls.add(tool);
            return PhoneOperatorToolOutput(page, openedPackage: package);
          }
          final step = (arguments['steps'] as List).single;
          calls.add("$tool ${step['app']}");
          return nativePlan('open', done);
        },
      );
      final listing = '共 2 个应用（名称 · 包名）：\nMaps · $package\n${app == 'Maps Pro' ? 'Maps Pro' : 'Settings'} · org.dsh.settings';
      final selection = phoneLaunchSelection('Open Maps', listing)!;
      final launch = PhoneOperatorPrelaunch(
        selection.app,
        () => adapter.openForPlan(package, initial, task, background: false),
        installedApps: selection.installed,
      );
      final result = await runPhoneOperator(
        goal: 'Open the map and verify the search page',
        initialScreen: initial,
        maxSteps: 4,
        timeBudget: const Duration(seconds: 5),
        cancellation: task,
        prelaunch: launch,
        observeForRequest: (current, _) async => refresh && requests.length == 1
            ? PhoneOperatorStepResult(PhoneOperatorOutcome.done, PhoneOperatorScreen(page.replaceFirst('s2', 's4')))
            : null,
        execute: adapter.execute,
        request: (_, input, _) async* {
          requests.add(jsonDecode(input) as Map);
          if (requests.length == 1) {
            launch.modelSent();
            yield '${jsonEncode({'do': 'open', 'app': 'Maps', 'expect': unsupported})}\n{"handoff":"旧尾部"}\n';
            return;
          }
          final retry = jsonEncode({'do': 'open', 'app': app, 'expect': ?condition});
          yield '$retry\n${twice ? '$retry\n' : ''}{"handoff":"新计划继续"}\n';
        },
      );
      final different = app == 'org.dsh.settings' || app == 'Maps Pro';
      expect(requests, hasLength(2));
      expect((requests.last['warnings'] as List).single, contains('Expected result unverified'));
      expect(calls, ['openPackage', if (different) 'run $app']);
      expect(result.confirmedActions, ['open', if (different) 'open']);
      expect(result.steps, hasLength(different ? 2 : 1));
      expect(result.reason, release ? 'Continue with the new plan' : contains('Do not open again'));
    }
  });

  test('an attested canvas cannot be reopened by an alias on the recovery request', () async {
    const canvas = '屏幕 s2 · 地图 · 竖屏 · 键盘收起 · 共 0 项\n（没有可读的元素）';
    const package = 'org.dsh.maps';
    final selection = phoneLaunchSelection('Open Maps', listing)!;
    for (final sameApp in [true, false]) {
      final initial = PhoneOperatorScreen(before);
      final task = PhoneOperatorCancellation();
      final requests = <Map>[], calls = <String>[];
      final adapter = PhoneOperatorLegacy(
        supportsRun: true,
        call: (tool, arguments) async {
          calls.add(tool);
          if (tool == 'openPackage') return const PhoneOperatorToolOutput(canvas, openedPackage: package);
          final step = (arguments['steps'] as List).single;
          expect(step['app'], 'WeChat');
          return nativePlan('open', done);
        },
      );
      final launch = PhoneOperatorPrelaunch(
        selection.app,
        () => adapter.openForPlan(package, initial, task, background: false),
        installedApps: selection.installed,
      );
      final result = await runPhoneOperator(
        goal: 'Open the map and verify the map canvas',
        initialScreen: initial,
        maxSteps: 4,
        timeBudget: const Duration(seconds: 5),
        cancellation: task,
        prelaunch: launch,
        observeForRequest: (current, _) async => current.text == canvas
            ? PhoneOperatorStepResult(PhoneOperatorOutcome.done, PhoneOperatorScreen(after))
            : null,
        execute: adapter.execute,
        request: (_, input, _) async* {
          requests.add(jsonDecode(input) as Map);
          if (requests.length == 1) {
            launch.modelSent();
            yield '{"do":"open","app":"Maps","expect":{"exists":{"text":"Next"}}}\n{"handoff":"旧尾部"}\n';
          } else {
            yield '${jsonEncode({'do': 'open', 'app': sameApp ? ' M a p ' : '微信'})}\n{"handoff":"新计划继续"}\n';
          }
        },
      );
      expect(requests, hasLength(2));
      expect((requests.last['screens'] as List).last, after);
      expect((requests.last['warnings'] as List).single, contains('No readable elements'));
      expect(calls, ['openPackage', if (!sameApp) 'run']);
      expect(result.confirmedActions, ['open', if (!sameApp) 'open']);
      expect(result.reason, sameApp ? contains('Do not open again') : 'Continue with the new plan');
    }
  });

  test('a clipped marked main label cannot release an OPEN tail on a possible gone match', () async {
    final prefix = 'A' * 59;
    final intact = 'A' * 58;
    for (final (label, wanted, role, index, release) in <(String, String, String?, int?, bool)>[
      ('$prefix…', '$prefix draft', null, null, false),
      ('$prefix…', '$prefix draft', 'text', null, false),
      ('$prefix…', '$prefix draft', 'button', null, true),
      ('$prefix…', '$prefix draft', 'text', 1, true),
      ('$prefix…', 'other $prefix', null, null, true),
      ('$prefix…', '${prefix}X', null, null, true),
      ('$intact…', '$intact😀 draft', null, null, false),
      ('$intact?…', '$intact😀 draft', null, null, false),
      ('$intact�…', '$intact😀 draft', null, null, false),
      ('A…', '$prefix draft', null, null, true),
    ]) {
      final condition = {
        'gone': {'text': wanted, 'role': ?role, 'index': ?index},
      };
      final page = '屏幕 s2 · 微信 · 竖屏 · 键盘收起 · 共 2 项（歧义原文加引号）\n  [1] 文本 $label\n  [2] 按钮 Next';
      final f = Fixture(targetSensitive: false);
      final work = f.run();
      await f.opening.future;
      f.server.add(
        '${jsonEncode({'do': 'open', 'app': '微信', 'expect': condition})}\n'
        '{"do":"tap","on":{"text":"Next","role":"button"},"expect":{"exists":{"text":"已到达"}}}\n'
        '{"done":true,"evidence":["已到达"]}\n',
      );
      f.release.complete(PhoneOperatorToolOutput(page, openedPackage: 'com.tencent.mm'));
      await f.server.close();
      final result = await work;
      expect(f.calls, ['openPackage', if (release) 'run'], reason: '$label / $condition');
      expect(f.inputs, hasLength(release ? 1 : 2));
      expect(result.confirmedActions, ['open', if (release) 'tap']);
      expect(result.completed, release);
    }
  });

  test('an exact OPEN selector distinguishes a short ellipsis from a possible clipping mark', () async {
    final initial = PhoneOperatorScreen(before);
    for (final (label, genuine) in [('Short…', true), ('${'A' * 59}…', false), ('${'A' * 58}…', false)]) {
      final page = '屏幕 s2 · 微信 · 竖屏 · 键盘收起 · 共 1 项（歧义原文加引号）\n  [1] 按钮 $label';
      final calls = <String>[];
      final adapter = PhoneOperatorLegacy(call: (tool, _) async {
        calls.add(tool);
        return PhoneOperatorToolOutput(page, openedPackage: 'com.tencent.mm');
      });
      final opened = await adapter.openForPlan('com.tencent.mm', initial, PhoneOperatorCancellation(), background: false);
      final check = opened.openExpectationMet!;
      expect(check({'exists': {'text': label}}, initial), genuine);
      expect(check({'gone': {'text': label}}, initial), isFalse);
      expect(check({'gone': {'text': 'Elsewhere'}}, initial), isTrue);
      expect(calls, ['openPackage']);
    }
  });

  test('a background OPEN can use a visible label beside a bare native role', () async {
    final initial = PhoneOperatorScreen(before.replaceFirst('s1', 'b1'));
    for (final (sibling, reliable) in [
      ('Button', true),
      ('Switch', true),
      ('Button (selected)', false),
      ('Button @[0,0,90,30]', false),
      ('按钮 ${'x' * 59}…', false),
      ('Unknown role', false),
    ]) {
      for (final complete in [true, false]) {
        final scan = complete ? '(Tree scan complete; all read elements are listed)' : '(Tree scan incomplete; all read elements are listed)';
        final seen = '屏幕 b2 · 后台屏 · Maps · 竖屏 · 键盘收起 · 共 2 项\n  [1] 按钮 Next\n  [2] $sibling\n$scan';
        final calls = <String>[];
        final adapter = PhoneOperatorLegacy(call: (tool, args) async {
          calls.add(tool);
          expect(args, {'app': 'org.dsh.maps', 'background': true});
          return PhoneOperatorToolOutput(seen, openedPackage: 'org.dsh.maps');
        });
        final result = await adapter.openForPlan('org.dsh.maps', initial, PhoneOperatorCancellation(), background: true);
        final satisfies = result.openExpectationMet!;
        expect(satisfies({'exists': {'text': 'Next'}}, initial), reliable);
        expect(satisfies({'gone': {'text': 'Elsewhere'}}, initial), reliable && complete);
        expect(calls, ['openPackage']);
      }
    }
  });

  test('only reliable background rows can prove the page reached by a background open', () async {
    const package = 'org.dsh.maps';
    const header = 'Screen b2 · Background screen · Maps · Portrait · Keyboard hidden · 1 item total';
    const status = '(Tree scan complete; all read elements are listed)';
    for (final (row, condition, release) in <(String, Map<String, Object?>, bool)>[
      (
        'Button Next',
        {
          'exists': {'text': 'Next'},
        },
        true,
      ),
      (
        'Button Next',
        {
          'gone': {'text': 'Search'},
        },
        true,
      ),
      (
        'Button Next',
        {
          'exists': {'text': 'Search'},
        },
        false,
      ),
      (
        'Button Next @[0,0,100,50]',
        {
          'gone': {'text': 'Next'},
        },
        false,
      ),
      (
        'Button Next @[0,0,100,50]',
        {
          'exists': {'text': 'Next @[0,0,100,50]'},
        },
        false,
      ),
      (
        'Button Next (selected)',
        {
          'exists': {'text': 'Next'},
        },
        false,
      ),
    ]) {
      final task = PhoneOperatorCancellation();
      final calls = <String>[], requests = <Map>[];
      final initial = PhoneOperatorScreen(before.replaceFirst('s1', 'b1'));
      final screen = '$header\n顶部\n  [1] $row\n$status';
      final adapter = PhoneOperatorLegacy(
        call: (tool, _) async {
          calls.add(tool);
          return PhoneOperatorToolOutput(screen, openedPackage: package);
        },
      );
      final launch = PhoneOperatorPrelaunch((
        label: 'Maps',
        package: package,
      ), () => adapter.openForPlan(package, initial, task, background: true));
      final result = await runPhoneOperator(
        goal: 'Open the background map',
        initialScreen: initial,
        maxSteps: 3,
        timeBudget: const Duration(seconds: 5),
        cancellation: task,
        prelaunch: launch,
        execute: (_, _, _) => fail('neither round dispatches another action'),
        request: (_, input, _) async* {
          requests.add(jsonDecode(input) as Map);
          if (requests.length == 1) {
            launch.modelSent();
            yield '${jsonEncode({'do': 'open', 'app': package, 'expect': condition})}\n{"handoff":"已核对"}\n';
          } else {
            yield '{"handoff":"按新屏重新规划"}\n';
          }
        },
      );
      expect(result.reason, release ? 'Verified' : 'Replan for the new screen', reason: '$row / $condition');
      expect(requests, hasLength(release ? 1 : 2));
      expect(calls, ['openPackage']);
      expect(result.confirmedActions, ['open']);
      if (!release) expect(requests.last['screens'], contains(screen));
    }
  });

  test('a different first open or a second matching open still retires the buffered plan', () async {
    for (final first in [true, false]) {
      final f = Fixture(targetSensitive: false);
      final work = f.run();
      await f.opening.future;
      f.server.add(
        first
            ? '{"do":"open","app":"org.dsh.maps"}\n{"do":"key","key":"home"}\n'
            : '{"do":"tap","on":{"text":"Next","role":"button"},"expect":{"exists":{"text":"已到达"}}}\n'
                  '{"do":"open","app":"com.tencent.mm"}\n{"do":"key","key":"home"}\n',
      );
      f.release.complete(const PhoneOperatorToolOutput(after, openedPackage: 'com.tencent.mm'));
      final result = await work;
      expect(result.completed, isFalse);
      expect(result.reason, 'Replan for the new screen');
      expect(f.inputs, hasLength(2));
      expect(f.calls, first ? ['openPackage'] : ['openPackage', 'run']);
      expect(result.confirmedActions, first ? ['open'] : ['open', 'tap']);
    }
  });

  test('partial prelaunch rows reach planning but cannot supply final completion evidence', () async {
    for (final background in [false, true]) {
      for (final partial in [false, true]) {
        for (final evidence in ['evidence', 'evidence_rows']) {
          final prefix = background ? 'b' : 's';
          final public =
              '屏幕 ${prefix}2 · ${background ? '后台屏 · ' : ''}App · 竖屏 · 键盘收起 · 共 1 项\n'
              '[1] Text Arrived'
              '${background ? '\n（树扫描完整；已读元素全列出）' : ''}'
              '${partial ? '\n提示：页面元素太多' : ''}';
          final initial = PhoneOperatorScreen(before.replaceFirst('s1', '${prefix}1'));
          final task = PhoneOperatorCancellation();
          final calls = <String>[];
          final adapter = PhoneOperatorLegacy(
            call: (tool, _) async {
              calls.add(tool);
              expect(tool, 'openPackage');
              return PhoneOperatorToolOutput(public, openedPackage: 'org.dsh.maps');
            },
          );
          final launch = PhoneOperatorPrelaunch((
            label: 'Maps',
            package: 'org.dsh.maps',
          ), () => adapter.openForPlan('org.dsh.maps', initial, task, background: background));
          var requests = 0;
          final result = await runPhoneOperator(
            goal: 'Verify ‘Arrived’ in the map',
            initialScreen: initial,
            maxSteps: 3,
            timeBudget: const Duration(seconds: 5),
            cancellation: task,
            prelaunch: launch,
            execute: (_, _, _) => fail('no model action was requested'),
            request: (_, _, _) async* {
              requests++;
              launch.modelSent();
              yield '{"done":true,"$evidence":["[1] 文本 已到达"]}\n';
            },
          );
          expect(result.completed, !partial, reason: '$prefix / $partial / $evidence');
          expect(result.screen.text, public);
          expect(result.steps.single, contains('open org.dsh.maps → done'));
          expect(result.confirmedActions, ['open']);
          expect(requests, 1);
          expect(calls, ['openPackage']);
          if (partial) expect(result.reason, contains('Missing completion evidence'));
        }
      }
    }
  });

  test('attested partial main-screen rows release a native ordinary target without another read or request', () async {
    for (final suffix in ['\n提示：页面元素太多', '\n  …另有 2 项']) {
      final f = Fixture(targetSensitive: false);
      final work = f.run();
      await f.opening.future;
      f.server.add(
        '{"do":"tap","on":{"text":"Next","role":"button"},"expect":{"exists":{"text":"已到达"}}}\n'
        '{"done":true,"evidence":["[1] 文本 已到达"]}\n',
      );
      f.release.complete(PhoneOperatorToolOutput('$after$suffix', openedPackage: 'com.tencent.mm'));
      await f.server.close();
      final result = await work;
      expect(result.completed, isTrue, reason: suffix);
      expect(result.screen.text, done);
      expect(f.calls, ['openPackage', 'run']);
      expect(f.inputs, hasLength(1));
      expect(result.confirmedActions, ['open', 'tap']);
    }
  });

  test(
    'one early step waits for actual open, duplicate is suppressed, next dispatch need not wait for end of stream',
    () async {
      final f = Fixture(targetSensitive: false);
      final future = f.run();
      await Future.wait([f.sent.future, f.opening.future]);
      f.server.add(
        '{"do":"open","app":"微信"}\n{"do":"tap","on":{"text":"Next","role":"button"},"expect":{"exists":{"text":"已到达"}}}\n',
      );
      await Future<void>.delayed(Duration.zero);
      expect(f.calls, ['openPackage']);
      f.release.complete(const PhoneOperatorToolOutput(after, openedPackage: 'com.tencent.mm'));
      await Future.any<void>([
        f.tapped.future,
        future.then<void>((r) => fail('Operator exited before tap: ${r.reason}')),
      ]);
      expect(f.calls, ['openPackage', 'run']);
      expect(f.server.isClosed, isFalse);
      f.server.add('{"done":true,"evidence":["[1] 文本 已到达"]}\n');
      await f.server.close();
      final r = await future;
      expect(r.completed, true);
      expect(r.steps.length, 2);
      expect(f.inputs.single['opening_app'], {'package': 'com.tencent.mm', 'screens_before_open': true});
    },
  );

  test('model errors before first command retain confirmed same-call open and screen', () async {
    final f = Fixture();
    final future = f.run();
    await f.opening.future;
    f.server.addError(StateError('model disconnected'));
    await f.server.close();
    f.release.complete(const PhoneOperatorToolOutput(after, openedPackage: 'com.tencent.mm'));
    final r = await future;
    expect(r.completed, false);
    expect(r.screen.text, after);
    expect(r.steps.single, contains('open com.tencent.mm → done'));
    expect(f.calls, ['openPackage']);
  });

  test('parent stop retains only the attested successful open and never runs a buffered key', () async {
    const package = 'com.tencent.mm';
    for (final (response, confirmed) in [
      (const PhoneOperatorToolOutput(after, openedPackage: package), true),
      (const PhoneOperatorToolOutput(after, openedPackage: 'other.app'), false),
      (const PhoneOperatorToolOutput(after, isError: true, openedPackage: package), false),
      (const PhoneOperatorToolOutput(after, readRestricted: true, openedPackage: package), false),
      (const PhoneOperatorToolOutput('opened', openedPackage: package), false),
      (PhoneOperatorToolOutput(after.replaceFirst('s2', 'b2'), openedPackage: package), false),
      (const PhoneOperatorToolOutput('$after\n提示：页面元素太多', openedPackage: package), true),
      (
        const PhoneOperatorToolOutput(
          '$after\n提示：这是系统权限 / 安全相关页面，KH Go 只看不操作；需要的话用 handoff 交给用户。',
          openedPackage: package,
        ),
        false,
      ),
      (const PhoneOperatorToolOutput(after, openedPackage: package, userInterjections: ['Pause']), false),
    ]) {
      final f = Fixture();
      final work = f.run();
      await f.opening.future;
      f.server.add('{"do":"key","key":"back"}\n');
      f.task.cancel();
      f.release.complete(response);
      final result = await work;
      expect(result.completed, isFalse);
      expect(result.reason, contains('Task stopped'));
      expect(result.steps.single.contains('open $package → done'), confirmed);
      if (confirmed) expect(result.screen.text, response.screenBody);
      expect(f.calls, ['openPackage']);
    }
  });

  test('no first token is needed to reject failed, redirected, missing or wrong-plane opens', () async {
    for (final response in [
      const PhoneOperatorToolOutput(after, openedPackage: 'different.package'),
      const PhoneOperatorToolOutput(after),
      const PhoneOperatorToolOutput('$after\n  …另有 2 项'),
      const PhoneOperatorToolOutput('This phone action was canceled and not executed; other phone operations in this round are unaffected.', isError: true),
      const PhoneOperatorToolOutput('Opened successfully', openedPackage: 'com.tencent.mm'),
      PhoneOperatorToolOutput(after.replaceFirst('s2', 'b2'), openedPackage: 'com.tencent.mm'),
    ]) {
      final f = Fixture();
      final future = f.run();
      await f.opening.future;
      f.release.complete(response);
      final r = await future;
      expect(r.completed, false);
      expect(r.steps.length, 1);
      expect(r.reason, isNotEmpty);
      expect(r.steps.single, endsWith(' ${r.reason}'), reason: 'handoff must report the recorded OPEN failure');
      expect(f.calls, ['openPackage']);
      expect(f.aborts, 1);
    }
  });
  test('nested numeric screen selector invalidates the whole remaining first response', () async {
    final f = Fixture();
    final future = f.run();
    await f.opening.future;
    f.server.add(
      '{"do":"tap","on":{"text":"Next","role":"button"},"expect":{"any":[{"exists":{"screen":"s2","id":1}}]}}\n{"do":"key","key":"home"}\n',
    );
    f.release.complete(const PhoneOperatorToolOutput(after, openedPackage: 'com.tencent.mm'));
    final r = await future;
    expect(r.reason, 'Replan for the new screen');
    expect(r.steps.length, 1);
    expect(f.calls, ['openPackage']);
    expect(f.inputs.last['opening_app'], isNull);
    expect((f.inputs.last['screens'] as List).last, after);
  });
}
