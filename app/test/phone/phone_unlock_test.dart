// Settings › Phone control › Remove restrictions and what points at it: the three rules off by
// default, turning one on only through the confirmation page and a 1.5 s
// hold (never during a task), off in one tap; Confirmation method's 'These are for you to operate';
// the main page's 'Restrictions removed' tag.

import 'package:dsh_app/phone/phone_channel.dart';
import 'package:dsh_app/ui/phone/app_rules_page.dart';
import 'package:dsh_app/ui/phone/hold_to_confirm.dart';
import 'package:dsh_app/ui/phone/phone_control_screen.dart';
import 'package:dsh_app/ui/phone/phone_unlock_page.dart';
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
    testWidgets('all three off by default, with the Don’t touch list next door', (tester) async {
      await pumpPhone(tester, const PhoneUnlockPage());
      expect(find.text('Lift restrictions'), findsWidgets);
      for (final (unlock, title, hint) in [
        (PhoneUnlock.systemPages, 'System settings', 'Includes permission pages, installer, security center, notification shade'),
        (PhoneUnlock.secretFields, 'Passwords and verification codes', 'Fill in passwords, verification codes, and payment passwords'),
        (PhoneUnlock.ownApp, 'KH Go itself', 'Read and open KH Go’s UI'),
      ]) {
        expect(find.text(title), findsOneWidget);
        expect(find.text(hint), findsOneWidget);
        expect(switchOf(tester, unlock).value, isFalse);
      }
      expect(find.text('You bear the consequences of enabling this. Enable it only when needed and turn it off when done.'), findsOneWidget);
      await tester.tap(find.text('Banking and payment apps'));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneAppRulesPage), findsOneWidget);
    });

    testWidgets('on: the confirmation page; a tap or a short press does nothing, 1.5 s does', (tester) async {
      final h = await pumpPhone(tester, const PhoneUnlockPage());
      await tester.tap(find.byKey(const ValueKey('unlock-secretFields')));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneUnlockConfirmPage), findsOneWidget);
      expect(find.text('Allow AI to fill in passwords and verification codes?'), findsWidgets);
      for (final line in [
        'After enabling, AI can',
        'Enter text in password, verification code, and payment password fields',
        'The activity log shows only •••• and does not record what was entered',
        'What could happen',
        'Malicious instructions could trick AI into entering the verification code somewhere else, letting someone else sign in to your account',
        'Disclaimer',
        'After enabling, AI can perform the above actions without anyone confirming.',
        'AI may be misled by content in web pages, messages, or files.',
        'You are responsible for any account, financial, data, or device losses caused by this; KH Go and its developers accept no liability.',
        'Enable it temporarily only when needed, and turn it off when done.',
        'Not recommended on devices that contain payment or banking information.',
        'I understand the risk; enable',
        'Hold the button for about 1.5 seconds',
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
      expect(find.text('Enabled ’Passwords and verification codes’'), findsOneWidget);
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
      expect(node.label, 'I understand the risk; enable');
      expect(node.hint, 'Hold the button for about 1.5 seconds');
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
      expect(find.text('Turned off ’System settings’'), findsOneWidget);
    });

    testWidgets('during a task: nothing turns on, but anything turns off', (tester) async {
      final native = FakePhoneNative(
        status: phoneStatus(a11y: true, taskActive: true, taskApp: 'Settings'),
        policies: lifted(ownApp: true),
      );
      await pumpPhone(tester, const PhoneUnlockPage(), native: native);
      expect(find.byKey(const ValueKey('unlock-busy')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('unlock-systemPages')));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneUnlockConfirmPage), findsNothing);
      expect(find.text('A task is in progress; you can enable this after it ends'), findsWidgets);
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
      expect(find.text('A task is in progress; you can enable this after it ends'), findsWidgets);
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
      expect(find.text('A task is in progress; you can enable this after it ends'), findsOneWidget);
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
      expect(find.text('Couldn’t change it. Try again later'), findsOneWidget);
      h.native!.accept = true;
      await hold(tester, const Duration(milliseconds: 1600));
      expect(unlockWrites(h.native!).last, {'systemPages': true});
    });
  });

  group('Phone control', () {
    testWidgets('nothing lifted: no tag, the usual footnote, Not enabled on the row', (tester) async {
      await pumpPhone(tester, const PhoneControlScreen());
      expect(find.byType(UnlockedTag), findsNothing);
      expect(find.text('None enabled'), findsOneWidget);
      // The self-check panel makes the lazy list taller; build the footer by scrolling to it.
      final footnote = find.text('Passwords, verification codes, payments, and system settings stay with you');
      await tester.scrollUntilVisible(footnote, 200, scrollable: find.byType(Scrollable).first);
      await settlePhone(tester);
      expect(footnote, findsOneWidget);
    });

    testWidgets('something lifted: the tag under the overview opens Lift restrictions', (tester) async {
      await pumpPhone(tester, const PhoneControlScreen(), native: FakePhoneNative(policies: lifted(secrets: true, ownApp: true)));
      expect(find.byType(UnlockedTag), findsOneWidget);
      expect(find.text('Restrictions lifted'), findsOneWidget);
      expect(find.text('2 items enabled'), findsOneWidget);
      expect(find.text('Passwords, verification codes, payments, and system settings stay with you'), findsNothing);
      await tester.tap(find.byType(UnlockedTag));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneUnlockPage), findsOneWidget);
    });

    testWidgets('Confirmation method says what stays with you, and where each is changed', (tester) async {
      await pumpPhone(tester, const PhoneControlScreen());
      await tester.ensureVisible(find.text('Confirmation method'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmation method'));
      await tester.pumpAndSettle();
      final yours = find.byKey(const ValueKey('confirm-yours'));
      expect(find.descendant(of: yours, matching: find.text('These are handled by you')), findsOneWidget);
      for (final line in ['System settings and permission pages', 'Passwords and verification codes', 'KH Go itself', 'Apps marked ’Don’t touch’ in the app list, including banking and payment apps by default']) {
        expect(find.descendant(of: yours, matching: find.text(line)), findsOneWidget, reason: line);
      }
      expect(find.descendant(of: yours, matching: find.text('App list')), findsOneWidget);
      await tester.tap(find.descendant(of: yours, matching: find.text('Lift restrictions')));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneUnlockPage), findsOneWidget);
    });

    testWidgets('a lifted rule drops out of that list', (tester) async {
      await pumpPhone(tester, const PhoneControlScreen(), native: FakePhoneNative(policies: lifted(system: true)));
      await tester.ensureVisible(find.text('Confirmation method'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmation method'));
      await tester.pumpAndSettle();
      final yours = find.byKey(const ValueKey('confirm-yours'));
      expect(find.descendant(of: yours, matching: find.text('System settings and permission pages')), findsNothing);
      expect(find.descendant(of: yours, matching: find.text('Passwords and verification codes')), findsOneWidget);
      await tester.tap(find.descendant(of: yours, matching: find.text('App list')));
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
