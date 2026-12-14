// The row above the composer: ui.json's capsules and the plugins' in one
// row, the plugins' status line above it, and what a tap does — insert,
// never send; static effects without asking the plugin; the 3 s window;
// the one-time 'Wants to read clipboard'; deferred results with a working capsule
// that a tap cancels.

import 'dart:async';

import 'package:dsh_app/state/android_features.dart';
import 'package:dsh_app/plugins/native/native_model.dart';
import 'package:dsh_app/plugins/native/native_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/ui/plugins/native/composer_capsules.dart';
import 'package:dsh_app/ui/plugins/native/composer_strip.dart';
import 'package:dsh_app/ui/plugins/native/native_composer_bar.dart';
import 'package:dsh_app/ui/plugins/native/native_panel.dart';
import 'package:dsh_app/ui/theme/glass.dart';
import 'package:dsh_app/ui/theme/surfaces.dart';
import 'package:dsh_app/ui_config/ui_config.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../clipboard/fake_paste.dart';
import '../../chat/support/harness.dart';
import 'support.dart';

const _quick = [
  UiQuickAction(label: 'Summarize', action: UiSendAction('Summarize the conversation above')),
  UiQuickAction(label: 'Compress', action: UiCommandAction('compact')),
];

/// The bar over a stand-in composer, at the bottom of a phone screen.
Widget bar(
  FakeBridge bridge, {
  FakeComposer? composer,
  List<UiQuickAction>? quick,
  String? sessionId = 's1',
  bool visible = true,
  DateTime Function()? clock,
  Widget? leading,
  String? os,
}) {
  final host = composer ?? FakeComposer(sessionId: sessionId);
  return testApp(
    Scaffold(
      backgroundColor: Colors.transparent,
      body: withComposer(
        host,
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NativeComposerBar(sessionId: sessionId, visible: visible, leading: leading),
                const SizedBox(key: ValueKey('composer'), height: 56),
              ],
            ),
          ),
        ),
      ),
    ),
    overrides: [
      if (os != null) operatingSystemProvider.overrideWithValue(os),
      ...nativeOverrides(bridge, quick: quick, clock: clock),
    ],
  );
}

List<String> capsuleLabels(WidgetTester tester) => [
  for (final c in tester.widgetList<ComposerCapsule>(find.byType(ComposerCapsule))) c.item.label,
];

void main() {
  setUpAll(loadTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('no ui.json capsules and no plugins: the bar takes no room', (tester) async {
    usePhoneView(tester);
    await tester.pumpWidget(bar(FakeBridge()));
    await pumpFrames(tester);
    expect(tester.getSize(find.byType(NativeComposerBar)).height, 0);
    expect(find.byType(ComposerCapsule), findsNothing);
    expect(find.byType(ComposerStrip), findsNothing);
  });

  testWidgets('ui.json first, then each plugin; eight at most; commands need a conversation', (tester) async {
    usePhoneView(tester);
    final bridge = FakeBridge(
      contributions([
        quickPlugin(),
        plugin(
          'more',
          composer: [
            {'id': 'a', 'label': 'A'},
            {'id': 'b', 'label': 'B'},
          ],
        ),
      ]),
    );
    final many = [for (var i = 0; i < 5; i++) UiQuickAction(label: '模板$i', action: UiSendAction('t$i')), ..._quick];
    await tester.pumpWidget(bar(bridge, quick: many));
    await pumpFrames(tester);
    expect(capsuleLabels(tester), ['Template 0', 'Template 1', 'Template 2', 'Template 3', 'Template 4', 'Summarize', 'Compress', 'Translate to English']);

    await tester.pumpWidget(bar(bridge, quick: _quick, sessionId: null));
    await pumpFrames(tester);
    expect(capsuleLabels(tester), ['Summarize', 'Translate to English', 'Say hello', 'A', 'B'], reason: 'no Compress on the new-chat screen');
  });

  testWidgets('a ui.json capsule fills the composer and never sends', (tester) async {
    usePhoneView(tester);
    final composer = FakeComposer();
    await tester.pumpWidget(bar(FakeBridge(), composer: composer, quick: _quick));
    await pumpFrames(tester);
    await tester.tap(find.text('Summarize'));
    await pumpFrames(tester);
    expect(composer.inserted, ['Summarize the conversation above']);
  });

  testWidgets('a plugin capsule asks the plugin and puts its answer in the composer', (tester) async {
    usePhoneView(tester);
    final composer = FakeComposer();
    final bridge = FakeBridge(contributions([quickPlugin()]))
      ..answer = (_) => DshGoInvokeResult.fromJson({
        'v': 1,
        'effects': [
          {'type': 'insert', 'text': 'Hello'},
        ],
      });
    await tester.pumpWidget(bar(bridge, composer: composer));
    await pumpFrames(tester);
    await tester.tap(find.text('Translate to English'));
    await pumpFrames(tester);
    final call = bridge.invocations.single;
    expect((call.pkg, call.id, call.surface), ('dsh-go-example-quick', 'translate', 'composer.actions'));
    expect(call.scope, const DshGoScope(sessionId: 's1'));
    expect(call.stream, 'c1', reason: 'the stream connection a deferred result would come back on');
    expect(call.draft, isNull, reason: 'nothing it did not ask for');
    expect(composer.inserted, ['Hello']);
  });

  testWidgets('a static effect runs here; the plugin is never asked', (tester) async {
    usePhoneView(tester);
    final composer = FakeComposer();
    final bridge = FakeBridge(contributions([quickPlugin()]));
    await tester.pumpWidget(bar(bridge, composer: composer));
    await pumpFrames(tester);
    await tester.tap(find.text('Say hello'));
    await pumpFrames(tester);
    expect(composer.inserted, ['Hello']);
    expect(bridge.invocations, isEmpty);
  });

  testWidgets('what comes back more than 3 s after the tap is dropped', (tester) async {
    usePhoneView(tester);
    final composer = FakeComposer();
    var now = DateTime(2026, 10, 25, 12);
    final bridge = FakeBridge(contributions([quickPlugin()]))
      ..answer = (_) {
        now = now.add(const Duration(seconds: 4));
        return DshGoInvokeResult.fromJson({
          'effects': [
            {'type': 'insert', 'text': 'late'},
          ],
        });
      };
    late ProviderContainer container;
    await tester.pumpWidget(bar(bridge, composer: composer, clock: () => now));
    await pumpFrames(tester);
    container = ProviderScope.containerOf(tester.element(find.byType(NativeComposerBar)));
    await tester.tap(find.text('Translate to English'));
    await pumpFrames(tester);
    expect(composer.inserted, isEmpty);
    final issues = container.read(nativePluginDiagnosticsProvider('dsh-go-example-quick')).issues;
    expect(issues.single.message, 'Returned only after 3 seconds; ignored');
    expect(issues.single.pointer, '/runtime/translate/effects');
  });

  testWidgets('reading the clipboard asks once; declined, nothing is sent', (tester) async {
    usePhoneView(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' ? {'text': 'Hello world'} : null,
    );
    final bridge = FakeBridge(
      contributions([
        quickPlugin(wants: ['clipboard']),
      ]),
    );
    await tester.pumpWidget(bar(bridge));
    await pumpFrames(tester);

    await tester.tap(find.text('Translate to English'));
    await pumpFrames(tester);
    expect(find.text('’Quick Commands’ wants to read the clipboard'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await pumpFrames(tester);
    expect(bridge.invocations, isEmpty);

    await tester.tap(find.text('Translate to English'));
    await pumpFrames(tester);
    await tester.tap(find.text('Allow'));
    await pumpFrames(tester);
    expect(bridge.invocations.single.clipboard, 'Hello world');

    await tester.tap(find.text('Translate to English'));
    await pumpFrames(tester);
    expect(find.text('’Quick Commands’ wants to read the clipboard'), findsNothing, reason: 'asked once');
    expect(bridge.invocations, hasLength(2));
  });

  group('reading the clipboard on HarmonyOS', () {
    Future<FakeBridge> allowed(WidgetTester tester, {DateTime Function()? clock}) async {
      usePhoneView(tester);
      SharedPreferences.setMockInitialValues({});
      final bridge = FakeBridge(
        contributions([
          quickPlugin(wants: ['clipboard']),
        ]),
      );
      await tester.pumpWidget(bar(bridge, os: 'ohos', clock: clock));
      await pumpFrames(tester);
      return bridge;
    }

    Future<void> tapAndAllow(WidgetTester tester) async {
      await tester.tap(find.text('Translate to English'));
      await pumpFrames(tester);
      if (find.text('Allow').evaluate().isNotEmpty) {
        await tester.tap(find.text('Allow'));
        await pumpFrames(tester);
      }
    }

    testWidgets('允许 is not the system\'s grant: the paste button still opens, then the text travels', (tester) async {
      final paste = FakePaste(tester, reply: FakePaste.text('Hello world'), flutterText: 'wrong');
      final bridge = await allowed(tester);
      await tester.tap(find.text('Translate to English'));
      await pumpFrames(tester);
      expect(find.text('’Quick Commands’ wants to read the clipboard'), findsOneWidget);
      expect(paste.reads, isEmpty, reason: 'nothing read before Allow');
      await tester.tap(find.text('Allow'));
      await pumpFrames(tester);
      expect(paste.reads, hasLength(1));
      expect(paste.flutterReads, 0);
      expect(bridge.invocations.single.clipboard, 'Hello world');

      await tester.tap(find.text('Translate to English'));
      await pumpFrames(tester);
      expect(paste.reads, hasLength(2), reason: 'each tap asks the system again, though Allow is remembered');
      expect(bridge.invocations, hasLength(2));
    });

    testWidgets('backed out of: the tap ends, nothing is sent or said', (tester) async {
      FakePaste(tester, reply: {'status': 'cancelled'});
      final bridge = await allowed(tester);
      await tapAndAllow(tester);
      expect(bridge.invocations, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a read that failed: the tap ends and it says so', (tester) async {
      FakePaste(tester, reply: {'status': 'unavailable'});
      final bridge = await allowed(tester);
      await tapAndAllow(tester);
      expect(bridge.invocations, isEmpty);
      expect(find.text('Could not read the clipboard; try again or enter it manually'), findsOneWidget);
    });

    testWidgets('an empty clipboard goes on without one, as on Android; the toast has said it', (tester) async {
      FakePaste(tester, reply: {'status': 'empty', 'shown': true});
      final bridge = await allowed(tester);
      await tapAndAllow(tester);
      expect(bridge.invocations.single.clipboard, isNull);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('time spent in the window doesn\'t age the tap: the paste button is the gesture', (tester) async {
      var now = DateTime(2026, 10, 25, 12);
      final paste = FakePaste(tester, reply: FakePaste.text('Hello'))..gate = Completer<void>();
      final bridge = await allowed(tester, clock: () => now);
      await tapAndAllow(tester);
      expect(bridge.invocations, isEmpty);
      now = now.add(const Duration(seconds: 10));
      paste.gate!.complete();
      await pumpFrames(tester);
      expect(bridge.invocations.single.userGesture, isTrue);
    });
  });

  testWidgets('deferred: the capsule works in place until the result; a tap cancels; void says so', (tester) async {
    usePhoneView(tester);
    final composer = FakeComposer();
    var next = 0;
    final bridge = FakeBridge(contributions([quickPlugin()]))
      ..answer = (_) => DshGoInvokeResult.fromJson({
        'v': 1,
        'effects': [],
        'pending': {'id': 'p${++next}', 'label': 'Translating', 'timeoutMs': 30000},
      });
    await tester.pumpWidget(bar(bridge, composer: composer));
    await pumpFrames(tester);
    final capsule = find.widgetWithText(ComposerCapsule, 'Translate to English');
    final before = tester.getRect(capsule);

    // 1. Done: the result lands in the composer.
    await tester.tap(capsule);
    await pumpFrames(tester, 3);
    expect(find.byKey(const ValueKey('capsule-ring')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.getRect(capsule), before, reason: 'working, the capsule keeps its place and size');
    expect(
      tester.getCenter(find.byType(CircularProgressIndicator)),
      tester.getCenter(capsule),
      reason: 'the ring sits in the middle',
    );
    bridge.socket.push({
      't': 'done',
      'pending': 'p1',
      'effects': [
        {'type': 'insert', 'text': 'Hello'},
      ],
    });
    await pumpFrames(tester, 3);
    expect(composer.inserted, ['Hello']);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // 2. A tap on the working capsule cancels; no note for that.
    await tester.tap(capsule);
    await pumpFrames(tester, 3);
    await tester.tap(capsule);
    await pumpFrames(tester, 1);
    expect(bridge.socket.sent.last, {'t': 'cancel', 'pending': 'p2'});
    bridge.socket.push({'t': 'void', 'pending': 'p2', 'reason': 'cancelled'});
    await pumpFrames(tester, 3);
    expect(find.text('Not finished'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // 3. Void (timed out on the host): one short note.
    await tester.tap(capsule);
    await pumpFrames(tester, 3);
    bridge.socket.push({'t': 'void', 'pending': 'p3', 'reason': 'timeout'});
    await pumpFrames(tester, 3);
    expect(find.text('Not finished'), findsOneWidget);
    expect(composer.inserted, ['Hello']);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the chat\'s pills lead the capsules in one row, pinned while they scroll', (tester) async {
    usePhoneView(tester);
    const pill = SizedBox(key: ValueKey('pill'), width: 120, height: CapsuleMetrics.height);
    final many = [for (var i = 0; i < 8; i++) UiQuickAction(label: '长长的模板$i', action: UiSendAction('t$i'))];
    await tester.pumpWidget(bar(FakeBridge(), quick: many, leading: pill));
    await pumpFrames(tester);
    final row = tester.getRect(find.byType(ComposerCapsuleRow));
    final lead = tester.getRect(find.byKey(const ValueKey('pill')));
    final first = tester.getRect(find.byType(ComposerCapsule).first);
    final composer = tester.getRect(find.byKey(const ValueKey('composer')));
    expect(row.height, CapsuleMetrics.height + CapsuleMetrics.below);
    expect(lead.left, composer.left);
    expect(lead.top, first.top);
    expect(first.left - lead.right, CapsuleMetrics.gap);
    expect(composer.top - lead.bottom, CapsuleMetrics.below);

    // Scrolled to the end, the pill stays where it was.
    await tester.drag(find.byType(SingleChildScrollView), const Offset(-2000, 0));
    await pumpFrames(tester);
    expect(tester.getRect(find.byKey(const ValueKey('pill'))), lead);
    expect(tester.getRect(find.byType(ComposerCapsule).first).left, lessThan(lead.right));

    // No capsules at all: the pill still has its row.
    await tester.pumpWidget(bar(FakeBridge(), quick: const [], leading: pill));
    await pumpFrames(tester);
    expect(tester.getSize(find.byType(NativeComposerBar)).height, CapsuleMetrics.height + CapsuleMetrics.below);
    expect(find.byKey(const ValueKey('pill')), findsOneWidget);
  });

  testWidgets('Android status and scrolling capsules stay translucent without backdrop filters', (tester) async {
    usePhoneView(tester);
    final bridge = FakeBridge(contributions([usagePlugin()]));
    final many = [for (var i = 0; i < 8; i++) UiQuickAction(label: 'Long shortcut $i', action: UiSendAction('t$i'))];
    await tester.pumpWidget(
      bar(
        bridge,
        quick: many,
        os: 'android',
        leading: const GlassSurface(tier: GlassTier.chrome, child: SizedBox(width: 100)),
      ),
    );
    await pumpFrames(tester);
    bridge.socket.push({
      't': 'data',
      'sub': bridge.socket.subOf('cost')!['sub'],
      'rev': '1',
      'data': {'text': 'Usage today'},
    });
    await pumpFrames(tester);

    final strip = find.byType(ComposerStrip);
    final row = find.byType(ComposerCapsuleRow);
    expect(strip, findsOneWidget);
    final scroll = tester.state<ScrollableState>(find.descendant(of: row, matching: find.byType(Scrollable)));
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    final filters = find.byType(BackdropFilter);
    final capsules = find.byType(ComposerCapsule);
    expect(find.descendant(of: strip, matching: filters), findsNothing);
    expect(find.descendant(of: capsules, matching: filters), findsNothing);
    final fill = DshSurfaces.of(tester.element(row)).chrome.fill;
    expect(fill.a, lessThan(1));
    final tint = find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          widget.decoration is ShapeDecoration &&
          (widget.decoration as ShapeDecoration).color == fill,
    );
    expect(find.descendant(of: strip, matching: tint), findsOneWidget);
    expect(capsules, findsWidgets);
    expect(find.descendant(of: capsules, matching: tint), findsNWidgets(capsules.evaluate().length));
    // The pinned control still samples the backdrop: blur is not globally off.
    expect(find.descendant(of: row, matching: filters), findsOneWidget);
  });

  testWidgets('a reply generating: the bar steps aside', (tester) async {
    usePhoneView(tester);
    await tester.pumpWidget(bar(FakeBridge(), quick: _quick));
    await pumpFrames(tester);
    expect(tester.getSize(find.byType(NativeComposerBar)).height, greaterThan(0));
    await tester.pumpWidget(bar(FakeBridge(), quick: _quick, visible: false));
    await pumpFrames(tester);
    expect(tester.getSize(find.byType(NativeComposerBar)).height, 0);
  });

  testWidgets('the status line shows the plugin data in its tone, and opens its panel', (tester) async {
    usePhoneView(tester);
    final bridge = FakeBridge(contributions([usagePlugin()]));
    bridge.views['dsh-go-example-usage/usage'] = const DshGoView(
      pkg: 'dsh-go-example-usage',
      id: 'usage',
      title: 'Usage',
      view: {'type': 'metric', 'label': 'This chat', 'value': '¥0.42'},
    );
    await tester.pumpWidget(bar(bridge));
    await pumpFrames(tester);
    final sub = bridge.socket.subOf('cost')!;
    expect(sub['scope'], {'sessionId': 's1'});
    expect(bridge.socket.sent.first, {
      't': 'hello',
      'v': [1],
      'locale': 'zh-CN',
    });
    expect(find.byType(ComposerStrip), findsNothing, reason: 'nothing to say yet');

    bridge.socket.push({
      't': 'data',
      'sub': sub['sub'],
      'rev': '1',
      'data': {'text': 'This chat ¥0.42 · Today ¥3.1', 'tone': 'warn'},
    });
    await pumpFrames(tester);
    expect(find.text('This chat ¥0.42 · Today ¥3.1'), findsOneWidget);
    final strip = tester.widget<ComposerStrip>(find.byType(ComposerStrip));
    expect((strip.tone, strip.icon, strip.title), ('warn', 'coin', 'Usage'));

    await tester.tap(find.byType(ComposerStrip));
    await pumpFrames(tester);
    expect(find.byType(NativePanelPage), findsOneWidget);
    expect(find.text('¥0.42'), findsOneWidget);
  });

  testWidgets('two plugins with a status line take turns', (tester) async {
    usePhoneView(tester);
    final bridge = FakeBridge(
      contributions([
        usagePlugin(),
        plugin(
          'balance',
          strip: [
            {'id': 'left', 'live': true},
          ],
        ),
      ]),
    );
    await tester.pumpWidget(bar(bridge));
    await pumpFrames(tester);
    for (final (id, text) in [('cost', 'This chat ¥0.42'), ('left', 'Balance ¥12.00')]) {
      bridge.socket.push({
        't': 'data',
        'sub': bridge.socket.subOf(id)!['sub'],
        'rev': '1',
        'data': {'text': text},
      });
    }
    await pumpFrames(tester);
    expect(find.text('This chat ¥0.42'), findsOneWidget);
    await tester.pump(StripMetrics.turn);
    await pumpFrames(tester, 4);
    expect(find.text('Balance ¥12.00'), findsOneWidget);
    expect(find.text('This chat ¥0.42'), findsNothing);
    expect(find.byType(ComposerStrip), findsOneWidget, reason: 'one line at a time');
  });

  testWidgets('a plugin with its capsules switched off shows none', (tester) async {
    usePhoneView(tester);
    final bridge = FakeBridge(contributions([quickPlugin()]));
    await tester.pumpWidget(bar(bridge, quick: _quick));
    await pumpFrames(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(NativeComposerBar)));
    expect(capsuleLabels(tester), ['Summarize', 'Compress', 'Translate to English', 'Say hello']);
    unawaited(
      container
          .read(nativeSurfacePrefsProvider.notifier)
          .set(container.read(activeHostProvider), 'dsh-go-example-quick', NativeSurface.composerActions, false),
    );
    await pumpFrames(tester);
    expect(capsuleLabels(tester), ['Summarize', 'Compress']);
  });
}
