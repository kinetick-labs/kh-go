// 设置 › 手机操控 › 解除限制 and what points at it: the three rules off by
// default, turning one on only through the confirmation page and a 1.5 s
// hold (never during a task), off in one tap; 确认方式's 「这些由你来操作」;
// the main page's 「已解除限制」 tag.

import 'package:kh_app/phone/phone_channel.dart';
import 'package:kh_app/ui/phone/app_rules_page.dart';
import 'package:kh_app/ui/phone/hold_to_confirm.dart';
import 'package:kh_app/ui/phone/phone_control_screen.dart';
import 'package:kh_app/ui/phone/phone_unlock_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';
import 'support.dart';

Map<String, Object?> lifted({bool system = false, bool secrets = false, bool ownApp = false}) => {
  ...defaultPolicies(),
  'unlocks': {'systemPages': system, 'secretFields': secrets, 'ownApp': ownApp},
};

/// The selected task (12) has ended; another conversation's (13) is [other].
Map<String, Object?> twoSessions(Map<String, Object?> other) => {
  ...phoneStatus(a11y: true),
  'taskProtocol': 1,
  'selectedTaskId': 12,
  'tasks': [
    {'id': 12, 'sessionId': 'A', 'runId': '1', 'active': false},
    {'id': 13, 'sessionId': 'B', 'runId': '1', ...other},
  ],
};

Switch switchOf(WidgetTester tester, PhoneUnlock unlock) => tester.widget<Switch>(
  find.descendant(of: find.byKey(ValueKey('unlock-${unlock.name}')), matching: find.byType(Switch)),
);

List<Object?> unlockWrites(FakePhoneNative native) => [
  for (final c in native.callsOf('setPolicies')) (c.arguments as Map)['unlocks'],
];

Future<void> hold(WidgetTester tester, Duration how) async {
  final gesture = await tester.startGesture(tester.getCenter(find.byType(HoldToConfirmButton)));
  // The fill's clock starts on the first frame after the press.
  await tester.pump();
  await tester.pump(how);
  await gesture.up();
  await settlePhone(tester);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the page', () {
    testWidgets('all three off by default, with the 不碰 list next door', (tester) async {
      await pumpPhone(tester, const PhoneUnlockPage());
      expect(find.text('Lift limits'), findsWidgets);
      for (final (unlock, title, hint) in [
        (PhoneUnlock.systemPages, '系统设置', '含权限页、安装器、安全中心、通知栏'),
        (PhoneUnlock.secretFields, '密码和验证码', '填写密码、验证码和支付密码'),
        (PhoneUnlock.ownApp, 'KH Go 自身', '读取和打开 KH Go 的界面'),
      ]) {
        expect(find.text(title), findsOneWidget);
        expect(find.text(hint), findsOneWidget);
        expect(switchOf(tester, unlock).value, isFalse);
      }
      expect(find.text('Once on, the consequences are yours. Turn on only when needed, and off when done.'), findsOneWidget);
      await tester.tap(find.text('Banking and payment apps'));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneAppRulesPage), findsOneWidget);
    });

    testWidgets('on: the confirmation page; a tap or a short press does nothing, 1.5 s does', (tester) async {
      final h = await pumpPhone(tester, const PhoneUnlockPage());
      await tester.tap(find.byKey(const ValueKey('unlock-secretFields')));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneUnlockConfirmPage), findsOneWidget);
      expect(find.text('Let AI fill in passwords and codes?'), findsWidgets);
      for (final line in [
        '开启后，AI 可以',
        '在密码、验证码和支付密码框里输入',
        '操作记录里只显示 ••••，不记下填写的内容',
        '可能出什么事',
        '恶意指令可能诱导 AI 把验证码填到别处，让他人登录你的账号',
        '免责声明',
        '开启后，AI 可以在无人确认的情况下执行上述操作。',
        'AI 可能被网页、消息或文件中的内容误导。',
        '由此造成的账号、资金、数据或设备损失由你自行承担，KH Go 及其开发者不承担责任。',
        '建议只在需要时临时开启，用完关闭。',
        '不建议在存有支付或银行信息的设备上开启。',
        '我了解风险，开启',
        '按住按钮约 1.5 秒',
      ]) {
        expect(find.text(line), findsWidgets, reason: line);
      }

      await tester.tap(find.byType(HoldToConfirmButton));
      await tester.pumpAndSettle();
      await hold(tester, const Duration(milliseconds: 1000));
      expect(unlockWrites(h.native!), isEmpty);
      expect(find.byType(PhoneUnlockConfirmPage), findsOneWidget);

      await hold(tester, const Duration(milliseconds: 1600));
      expect(unlockWrites(h.native!), [
        {'secretFields': true},
      ]);
      // Nothing else rides along with it.
      expect((h.native!.callsOf('setPolicies').single.arguments as Map).keys, ['unlocks']);
      expect(find.byType(PhoneUnlockConfirmPage), findsNothing);
      expect(switchOf(tester, PhoneUnlock.secretFields).value, isTrue);
      expect(switchOf(tester, PhoneUnlock.systemPages).value, isFalse);
      expect(find.text('“密码和验证码” is on'), findsOneWidget);
    });

    for (final off in [false, true]) {
      testWidgets('the hold is 1.5 s of real time with the system\'s remove animations ${off ? 'on' : 'off'}', (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(disableAnimations: off);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final h = await pumpPhone(tester, const PhoneUnlockConfirmPage(unlock: PhoneUnlock.secretFields));
        expect(SemanticsBinding.instance.disableAnimations, off);
        for (final ms in [100, 300, 1000]) {
          await hold(tester, Duration(milliseconds: ms));
          expect(unlockWrites(h.native!), isEmpty, reason: '$ms ms');
        }
        await hold(tester, const Duration(milliseconds: 1600));
        expect(unlockWrites(h.native!), [
          {'secretFields': true},
        ]);
      });
    }

    testWidgets('the hold is not an accessibility action: no tap or long press to fire it', (tester) async {
      await pumpPhone(tester, const PhoneUnlockConfirmPage(unlock: PhoneUnlock.systemPages));
      final node = tester.getSemantics(find.byType(HoldToConfirmButton));
      expect(node.label, '我了解风险，开启');
      expect(node.hint, '按住按钮约 1.5 秒');
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      expect(node.getSemanticsData().hasAction(SemanticsAction.longPress), isFalse);
    });

    testWidgets('off: one tap, no page', (tester) async {
      final h = await pumpPhone(tester, const PhoneUnlockPage(), native: FakePhoneNative(policies: lifted(system: true)));
      expect(switchOf(tester, PhoneUnlock.systemPages).value, isTrue);
      await tester.tap(find.byKey(const ValueKey('unlock-systemPages')));
      await settlePhone(tester);
      await tester.pumpAndSettle();
      expect(find.byType(PhoneUnlockConfirmPage), findsNothing);
      expect(unlockWrites(h.native!), [
        {'systemPages': false},
      ]);
      expect(switchOf(tester, PhoneUnlock.systemPages).value, isFalse);
      expect(find.text('“系统设置” is off'), findsOneWidget);
    });

    testWidgets('during a task: nothing turns on, but anything turns off', (tester) async {
      final native = FakePhoneNative(
        status: phoneStatus(a11y: true, taskActive: true, taskApp: '设置'),
        policies: lifted(ownApp: true),
      );
      await pumpPhone(tester, const PhoneUnlockPage(), native: native);
      expect(find.byKey(const ValueKey('unlock-busy')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('unlock-systemPages')));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneUnlockConfirmPage), findsNothing);
      expect(find.text('Can’t turn on while a task is running'), findsWidgets);
      expect(unlockWrites(native), isEmpty);

      await tester.tap(find.byKey(const ValueKey('unlock-ownApp')));
      await settlePhone(tester);
      expect(unlockWrites(native), [
        {'ownApp': false},
      ]);
    });

    for (final (what, other) in [
      ('still active', {'active': true}),
      ('with a call waiting to start', {'pendingCalls': 1}),
      ('still draining its last call', {'draining': true, 'stopped': true}),
    ]) {
      testWidgets('another conversation\'s task $what while the selected one ended: nothing turns on', (tester) async {
        final native = FakePhoneNative(status: twoSessions(other), policies: lifted(ownApp: true));
        await pumpPhone(tester, const PhoneUnlockPage(), native: native);
        expect(find.byKey(const ValueKey('unlock-busy')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('unlock-systemPages')));
        await tester.pumpAndSettle();
        expect(find.byType(PhoneUnlockConfirmPage), findsNothing);
        expect(unlockWrites(native), isEmpty);
        await tester.tap(find.byKey(const ValueKey('unlock-ownApp')));
        await settlePhone(tester);
        expect(unlockWrites(native), [
          {'ownApp': false},
        ]);
      });
    }

    testWidgets('another conversation\'s task: the hold goes dead, and a late one refuses the write', (tester) async {
      final h = await pumpPhone(tester, const PhoneUnlockConfirmPage(unlock: PhoneUnlock.secretFields));
      h.native!.status = twoSessions({'active': true});
      await hold(tester, const Duration(milliseconds: 1600));
      expect(unlockWrites(h.native!), isEmpty);
      expect(find.byType(PhoneUnlockConfirmPage), findsOneWidget);
      expect(find.text('Can’t turn on while a task is running'), findsWidgets);
      h.native!.push(twoSessions({'active': false}));
      await settlePhone(tester);
      expect(tester.widget<HoldToConfirmButton>(find.byType(HoldToConfirmButton)).enabled, isTrue);
      h.native!.push(twoSessions({'active': true}));
      await settlePhone(tester);
      expect(tester.widget<HoldToConfirmButton>(find.byType(HoldToConfirmButton)).enabled, isFalse);
    });

    testWidgets('a task that starts while the page is open: the hold goes dead', (tester) async {
      final h = await pumpPhone(tester, const PhoneUnlockConfirmPage(unlock: PhoneUnlock.ownApp));
      h.native!.push(phoneStatus(a11y: true, taskActive: true));
      await settlePhone(tester);
      expect(tester.widget<HoldToConfirmButton>(find.byType(HoldToConfirmButton)).enabled, isFalse);
      expect(find.text('Can’t turn on while a task is running'), findsOneWidget);
      await hold(tester, const Duration(milliseconds: 1600));
      expect(unlockWrites(h.native!), isEmpty);
    });

    testWidgets('a task that started since the last read: the write is refused at the last moment', (tester) async {
      final h = await pumpPhone(tester, const PhoneUnlockConfirmPage(unlock: PhoneUnlock.secretFields));
      // The native side knows; no event reached the page yet.
      h.native!.status = phoneStatus(a11y: true, taskActive: true);
      await hold(tester, const Duration(milliseconds: 1600));
      expect(unlockWrites(h.native!), isEmpty);
      expect(find.byType(PhoneUnlockConfirmPage), findsOneWidget);
    });

    testWidgets('a refused write keeps the page, says so, and the hold can be tried again', (tester) async {
      final h = await pumpPhone(tester, const PhoneUnlockConfirmPage(unlock: PhoneUnlock.systemPages));
      h.native!.accept = false;
      await hold(tester, const Duration(milliseconds: 1600));
      expect(find.byType(PhoneUnlockConfirmPage), findsOneWidget);
      expect(find.text('Couldn’t change. Try again later.'), findsOneWidget);
      h.native!.accept = true;
      await hold(tester, const Duration(milliseconds: 1600));
      expect(unlockWrites(h.native!).last, {'systemPages': true});
    });
  });

  group('手机操控', () {
    testWidgets('nothing lifted: no tag, the usual footnote, 未开启 on the row', (tester) async {
      await pumpPhone(tester, const PhoneControlScreen());
      expect(find.byType(UnlockedTag), findsNothing);
      expect(find.text('None on'), findsOneWidget);
      // The self-check panel makes the lazy list taller; build the footer by scrolling to it.
      final footnote = find.text('Passwords, verification codes, payments and system settings are up to you');
      await tester.scrollUntilVisible(footnote, 200, scrollable: find.byType(Scrollable).first);
      await settlePhone(tester);
      expect(footnote, findsOneWidget);
    });

    testWidgets('something lifted: the tag under the overview opens 解除限制', (tester) async {
      await pumpPhone(tester, const PhoneControlScreen(), native: FakePhoneNative(policies: lifted(secrets: true, ownApp: true)));
      expect(find.byType(UnlockedTag), findsOneWidget);
      expect(find.text('Limits lifted'), findsOneWidget);
      expect(find.text('Active 2 项'), findsOneWidget);
      expect(find.text('Passwords, verification codes, payments and system settings are up to you'), findsNothing);
      await tester.tap(find.byType(UnlockedTag));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneUnlockPage), findsOneWidget);
    });

    testWidgets('确认方式 says what stays with you, and where each is changed', (tester) async {
      await pumpPhone(tester, const PhoneControlScreen());
      await tester.ensureVisible(find.text('Confirmation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmation'));
      await tester.pumpAndSettle();
      final yours = find.byKey(const ValueKey('confirm-yours'));
      expect(find.descendant(of: yours, matching: find.text('These stay with you')), findsOneWidget);
      for (final line in ['System settings and permission pages', 'Passwords and codes', 'KH Go itself', 'Apps set to Hands off in App rules, banking and payment by default']) {
        expect(find.descendant(of: yours, matching: find.text(line)), findsOneWidget, reason: line);
      }
      expect(find.descendant(of: yours, matching: find.text('App rules')), findsOneWidget);
      await tester.tap(find.descendant(of: yours, matching: find.text('Lift limits')));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneUnlockPage), findsOneWidget);
    });

    testWidgets('a lifted rule drops out of that list', (tester) async {
      await pumpPhone(tester, const PhoneControlScreen(), native: FakePhoneNative(policies: lifted(system: true)));
      await tester.ensureVisible(find.text('Confirmation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmation'));
      await tester.pumpAndSettle();
      final yours = find.byKey(const ValueKey('confirm-yours'));
      expect(find.descendant(of: yours, matching: find.text('System settings and permission pages')), findsNothing);
      expect(find.descendant(of: yours, matching: find.text('Passwords and codes')), findsOneWidget);
      await tester.tap(find.descendant(of: yours, matching: find.text('App rules')));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneAppRulesPage), findsOneWidget);
    });
  });

  test('wire: only an explicit true lifts a rule, and the rules never ride along', () {
    expect(PhonePolicies.fromMap({}).unlocks, isEmpty);
    expect(
      PhonePolicies.fromMap({
        'unlocks': {'systemPages': 'true', 'secretFields': 1, 'ownApp': true},
      }).unlocks,
      {PhoneUnlock.ownApp},
    );
    final p = PhonePolicies.fromMap(lifted(system: true, secrets: true));
    expect(p.unlocks, {PhoneUnlock.systemPages, PhoneUnlock.secretFields});
    expect(p.toWire().containsKey('unlocks'), isFalse);
    expect(p.withConfirmMode(PhoneConfirmMode.always).unlocks, p.unlocks);
    expect(p.withRule('a.b', AppRule.deny).unlocks, p.unlocks);
    expect(p.withUnlock(PhoneUnlock.systemPages, false).unlocks, {PhoneUnlock.secretFields});
  });
}
