// The sub-pages: restricted-settings guide, Do Not Disturb mode (the Shizuku and self-connect ADB
// set-ups; the channel picker itself is dnd_channels_test.dart), App list with
// its risk notes.

import 'package:dsh_app/state/phone_state.dart';
import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/common/ask_ai.dart';
import 'package:dsh_app/ui/common/list_page_row.dart';
import 'package:dsh_app/ui/common/risk_notice.dart';
import 'package:dsh_app/ui/phone/app_rules_page.dart';
import 'package:dsh_app/ui/phone/dnd_mode_page.dart';
import 'package:dsh_app/ui/phone/phone_widgets.dart';
import 'package:dsh_app/ui/phone/restricted_settings_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';
import 'support.dart';

Finder groupTitled(String title) => find.ancestor(of: find.text(title), matching: find.byType(ListPageCard));

ButtonStyleButton button(WidgetTester tester, String label) => tester.widget<ButtonStyleButton>(
  find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>()).first,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('restricted settings guide', () {
    testWidgets('picks the ROM from the device, switches, opens system pages', (tester) async {
      final h = await pumpPhone(tester, const RestrictedSettingsGuidePage());
      bool selected(String label) => tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;
      expect(selected('vivo / iQOO'), isTrue);
      expect(find.textContaining('Tap the three dots in the upper right corner and select ‘Allow restricted settings’'), findsOneWidget);
      expect(find.textContaining('OriginOS'), findsOneWidget);
      expect(find.byType(GuideDiagram), findsOneWidget);

      await tester.tap(find.text('Xiaomi / Redmi'));
      await tester.pumpAndSettle();
      expect(selected('Xiaomi / Redmi'), isTrue);
      expect(find.text('In ‘Advanced settings’, find ‘Allow restricted settings’ and turn it on.'), findsOneWidget);
      expect(tester.widget<GuideDiagram>(find.byType(GuideDiagram)).advanced, isTrue);

      await tester.tap(find.text('OPPO / OnePlus / realme'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Install over the existing app once'), findsOneWidget);

      await tester.tap(find.text('Huawei'));
      await tester.pumpAndSettle();
      expect(find.byType(GuideDiagram), findsNothing);

      await tester.tap(find.text('Open app info'));
      await tester.pump();
      await tester.tap(find.text('Go enable accessibility'));
      await tester.pump();
      expect(h.native!.methods, containsAll(['openAppDetails', 'openAccessibilitySettings']));
    });

    test('manufacturer → ROM family', () {
      expect(RomFamily.of('vivo'), RomFamily.vivo);
      expect(RomFamily.of('iQOO'), RomFamily.vivo);
      expect(RomFamily.of('Xiaomi'), RomFamily.xiaomi);
      expect(RomFamily.of('Redmi'), RomFamily.xiaomi);
      expect(RomFamily.of('OnePlus'), RomFamily.oppo);
      expect(RomFamily.of('HONOR'), RomFamily.honor);
      expect(RomFamily.of('HUAWEI'), RomFamily.huawei);
      expect(RomFamily.of('Google'), RomFamily.stock);
      expect(RomFamily.of(null), RomFamily.stock);
    });
  });

  group('Do Not Disturb mode', () {
    for (final manufacturer in ['Xiaomi', 'Google']) {
      testWidgets('USB debugging note only appears on Xiaomi: $manufacturer', (tester) async {
        await pumpPhone(
          tester,
          const PhoneDndPage(),
          native: FakePhoneNative(
            status: phoneStatus(device: {'manufacturer': manufacturer, 'sdkInt': 35, 'sideloaded': true}),
          ),
        );
        await tester.tap(find.text('Self-connect ADB'));
        await tester.pumpAndSettle();
        await openPhoneFold(tester, 'phone-adb-pairing-help');
        expect(find.textContaining('USB debugging (Security settings)'), manufacturer == 'Xiaomi' ? findsOneWidget : findsNothing);
      });
    }
    for (final sdk in [35, 37]) {
      testWidgets('Shizuku compatibility note follows Android version $sdk', (tester) async {
        await pumpPhone(
          tester,
          const PhoneDndPage(),
          native: FakePhoneNative(
            status: phoneStatus(device: {'manufacturer': 'Google', 'sdkInt': sdk, 'sideloaded': true}),
          ),
        );
        await tester.tap(find.text('Shizuku'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Official Shizuku'), sdk >= 37 ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('honest notes; below Android 14 nothing can be enabled', (tester) async {
      await pumpPhone(
        tester,
        const PhoneDndPage(),
        native: FakePhoneNative(
          status: phoneStatus(androidOk: false, shizukuInstalled: true, shizukuRunning: true, shizukuGranted: true),
        ),
      );
      expect(find.text('This phone cannot use it: Android 14 or later is required.'), findsOneWidget);
      expect(find.textContaining('Keep the screen on and unlocked'), findsNothing);
      await openPhoneFold(tester, 'phone-dnd-options');
      expect(find.textContaining('Keep the screen on and unlocked'), findsOneWidget);
      expect(find.textContaining('Reactivate after restarting the phone'), findsOneWidget);
      expect(find.textContaining('Keep wireless debugging on'), findsOneWidget);
      await tester.tap(find.text('Shizuku'));
      await tester.pumpAndSettle();
      expect(button(tester, 'Enable with Shizuku').onPressed, isNull);
    });

    testWidgets('Shizuku: install link, grant, enable, turn off', (tester) async {
      final h = await pumpPhone(tester, const PhoneDndPage());
      await tester.tap(find.text('Shizuku'));
      await tester.pumpAndSettle();
      expect(find.text('Open the Shizuku website'), findsOneWidget);
      expect(find.text('Enable with Shizuku'), findsNothing);

      h.native!.push(phoneStatus(shizukuInstalled: true));
      await settlePhone(tester);
      expect(find.textContaining('Start via wireless debugging'), findsOneWidget);

      h.native!.push(phoneStatus(shizukuInstalled: true, shizukuRunning: true));
      await settlePhone(tester);
      await tester.tap(find.text('Grant permission to KH Go'));
      await tester.pump();
      expect(h.native!.callsOf('requestShizukuPermission'), hasLength(1));

      h.native!.push(phoneStatus(shizukuInstalled: true, shizukuRunning: true, shizukuGranted: true));
      await settlePhone(tester);
      expect(find.text('Shizuku is started and authorized; next, connect the background screen.'), findsOneWidget);
      await tester.tap(find.text('Enable with Shizuku'));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('setBackgroundMode').single.arguments, {'mode': 'shizuku'});
      expect(find.text('Currently using: Shizuku'), findsOneWidget);
      expect(find.text('Enable with Shizuku'), findsNothing);

      await tester.tap(find.widgetWithText(TextButton, 'Close'));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('setBackgroundMode').last.arguments, {'mode': 'off'});
      expect(find.text('Currently using: Shizuku'), findsNothing);
    });

    testWidgets('Sui can grant and enable without the Shizuku manager', (tester) async {
      final h = await pumpPhone(
        tester,
        const PhoneDndPage(),
        native: FakePhoneNative(status: privilegedStatus(provider: 'sui', running: true)),
      );
      await openPhoneChannel(tester, 'Sui');
      await tester.pumpAndSettle();
      expect(find.text('Open the Shizuku website'), findsNothing);
      expect(find.text('Enable with Sui'), findsNothing);
      await tester.tap(find.text('Grant permission to KH Go'));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('requestShizukuPermission').single.arguments, {'provider': 'sui'});

      h.native!.push(privilegedStatus(provider: 'sui', running: true, granted: true));
      await settlePhone(tester);
      expect(find.text('Sui is started and authorized; next, connect the background screen.'), findsOneWidget);
      await tester.tap(find.text('Enable with Sui'));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('setBackgroundMode').single.arguments, {'mode': 'sui'});
    });

    testWidgets('Sui binder death disables enabling despite a stale grant', (tester) async {
      final h = await pumpPhone(
        tester,
        const PhoneDndPage(),
        native: FakePhoneNative(status: privilegedStatus(provider: 'sui', running: true, granted: true)),
      );
      await openPhoneChannel(tester, 'Sui');
      await tester.pumpAndSettle();
      expect(find.text('Enable with Sui'), findsOneWidget);
      h.native!.push(privilegedStatus(provider: 'sui', granted: true));
      await settlePhone(tester);
      expect(find.text('Enable with Sui'), findsNothing);
      expect(find.text('The Sui interface is unavailable. Make sure the module is enabled, restart your phone, and try again.'), findsOneWidget);
    });

    testWidgets('a refused mode shows the native reason', (tester) async {
      final native = FakePhoneNative(
        status: phoneStatus(shizukuInstalled: true, shizukuRunning: true, shizukuGranted: true),
      );
      native.results['setBackgroundMode'] = {'ok': false, 'reason': 'This phone cannot create a trusted virtual display'};
      await pumpPhone(tester, const PhoneDndPage(), native: native);
      await tester.tap(find.text('Shizuku'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enable with Shizuku'));
      await tester.pumpAndSettle();
      expect(find.text('This phone cannot create a trusted virtual display'), findsOneWidget);
    });

    testWidgets('Self-connect ADB: walkthrough, notification pairing, manual pairing, connect', (tester) async {
      final h = await pumpPhone(
        tester,
        const PhoneDndPage(),
        native: FakePhoneNative(status: phoneStatus(wirelessDebugging: null)),
      );
      await tester.tap(find.text('Self-connect ADB'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tap ’Build number’ 7 times'), findsNothing);
      await openPhoneFold(tester, 'phone-adb-pairing-help');
      expect(find.textContaining('Pair the device using a pairing code'), findsWidgets);
      expect(find.textContaining('Tap ’Build number’ 7 times'), findsOneWidget);
      // Unknown wireless-debugging state is not presented as a failed check.
      expect(find.text('Not sure'), findsNothing);
      expect(find.textContaining('Malware'), findsNothing);
      expect(find.text('Connect'), findsNothing);

      await tester.tap(find.text('Start pairing'));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('adbStartPairing'), hasLength(1));

      await tester.tap(find.text('Enter manually'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '12345');
      await tester.pump();
      expect(button(tester, 'Pair').onPressed, isNull);
      await tester.enterText(fields.at(0), '482913');
      await tester.enterText(fields.at(1), '37123');
      await tester.pump();
      await tester.tap(find.text('Pair'));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('adbPair').single.arguments, {'code': '482913', 'port': 37123});

      h.native!.push(phoneStatus(wirelessDebugging: true, paired: true));
      await settlePhone(tester);
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('adbConnect'), hasLength(1));
      expect(h.native!.callsOf('setBackgroundMode'), isEmpty);

      h.native!.push(phoneStatus(wirelessDebugging: true, paired: true, adbConnected: true));
      await settlePhone(tester);
      await tester.tap(find.text('Enable with self-connect ADB'));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('setBackgroundMode').single.arguments, {'mode': 'adb'});
    });

    testWidgets('manual ADB connection validates the connect port and keeps mode off', (tester) async {
      final h = await pumpPhone(
        tester,
        const PhoneDndPage(),
        native: FakePhoneNative(status: phoneStatus(paired: true)),
      );
      await tester.tap(find.text('Self-connect ADB'));
      await tester.pumpAndSettle();
      await openPhoneFold(tester, 'phone-adb-connect-help');
      await tester.tap(find.text('Connect by port'));
      await tester.pumpAndSettle();
      final connect = find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Connect'));
      expect(tester.widget<FilledButton>(connect).onPressed, isNull);
      for (final invalid in ['0', '65536']) {
        await tester.enterText(find.byKey(const ValueKey('adb-connect-port')), invalid);
        await tester.pump();
        expect(tester.widget<FilledButton>(connect).onPressed, isNull);
      }
      await tester.enterText(find.byKey(const ValueKey('adb-connect-port')), '45269');
      await tester.pump();
      await tester.tap(connect);
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('adbConnect').single.arguments, {'port': 45269});
      expect(h.native!.callsOf('setBackgroundMode'), isEmpty);
    });

    test('summary line for the main page', () {
      expect(dndSummary(const PhoneBackgroundStatus(androidOk: true)), 'Operate on a screen you cannot see');
      expect(dndSummary(const PhoneBackgroundStatus()), 'Requires Android 14 or later');
      expect(
        dndSummary(const PhoneBackgroundStatus(androidOk: true, mode: PhoneBackgroundMode.adb, ready: true)),
        'Self-connect ADB · Ready to use',
      );
      expect(
        dndSummary(const PhoneBackgroundStatus(androidOk: true, mode: PhoneBackgroundMode.shizuku)),
        'Shizuku · Not ready yet',
      );
    });
  });

  group('App list', () {
    testWidgets('banks and payment are off limits; WeChat confirms each step', (tester) async {
      await pumpPhone(tester, const PhoneAppRulesPage());
      final deny = groupTitled('Don’t touch');
      for (final app in ['Alipay', 'UnionPay', 'China Merchants Bank', 'Industrial and Commercial Bank of China']) {
        expect(find.descendant(of: deny, matching: find.text(app)), findsOneWidget);
      }
      expect(find.descendant(of: groupTitled('Confirm every step'), matching: find.text('WeChat')), findsOneWidget);
      expect(find.text('Passwords, verification codes, payments, and system settings are all handled by you'), findsOneWidget);
    });

    testWidgets('loosening shows the risk first; tightening does not', (tester) async {
      final h = await pumpPhone(tester, const PhoneAppRulesPage());
      Future<void> pick(String app, String rule) async {
        await tester.tap(find.text(app));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(of: find.byType(SheetGroup), matching: find.widgetWithText(ListPageRow, rule)),
        );
        await tester.pumpAndSettle();
      }

      await pick('Alipay', 'As usual');
      expect(find.text('Let KH Go operate ’Alipay’?'), findsOneWidget);
      expect(find.textContaining('Freeze account'), findsOneWidget);
      // Every time, in the danger colour: the cost lands outside the app.
      final notice = tester.widget<RiskNoticeSheet>(find.byType(RiskNoticeSheet)).notice;
      expect(notice.level, RiskLevel.high);
      expect(notice.ask, AskAiTopic.appRules);
      await tester.tap(find.descendant(of: find.byType(SheetHeader), matching: find.byType(SheetIconButton)));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('setPolicies'), isEmpty);

      await pick('Alipay', 'As usual');
      await tester.tap(find.text('I understand the risk and still want to change it'));
      await tester.pumpAndSettle();
      expect(h.native!.callsOf('setPolicies'), hasLength(1));
      expect(
        (h.native!.callsOf('setPolicies').single.arguments as Map)['denyPackages'],
        isNot(contains('com.eg.android.AlipayGphone')),
      );
      // Still listed, so it can be put back.
      expect(find.descendant(of: groupTitled('As usual · Changed by you'), matching: find.text('Alipay')), findsOneWidget);

      await pick('Alipay', 'Don’t touch');
      expect(find.byType(RiskNoticeSheet), findsNothing);
      expect(h.native!.callsOf('setPolicies'), hasLength(2));

      await pick('WeChat', 'As usual');
      expect(find.text('Stop confirming every step for ’WeChat’?'), findsOneWidget);
      expect(find.textContaining('Force sign-out'), findsOneWidget);
    });

    testWidgets('adds an app by package name', (tester) async {
      final h = await pumpPhone(tester, const PhoneAppRulesPage());
      await tester.tap(find.text('Add app'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'not a package');
      await tester.pump();
      expect(button(tester, 'Add').onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'com.taobao.taobao');
      await tester.pump();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect((h.native!.callsOf('setPolicies').single.arguments as Map)['denyPackages'], contains('com.taobao.taobao'));
      expect(find.descendant(of: groupTitled('Don’t touch'), matching: find.text('Taobao')), findsOneWidget);
    });

    testWidgets('unreadable list says so', (tester) async {
      await pumpPhone(tester, const PhoneAppRulesPage(), missingNative: true);
      expect(find.text('Couldn’t read the app list'), findsOneWidget);
      expect(find.byType(ListPageRow), findsNothing);
    });
  });

  testWidgets('CheckRow says the state in words', (tester) async {
    await pumpPhone(
      tester,
      const Scaffold(
        body: Column(
          children: [
            CheckRow(label: 'a', done: true),
            CheckRow(label: 'b', done: false),
            CheckRow(label: 'c', done: false, unknown: true),
          ],
        ),
      ),
    );
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text('Not yet'), findsOneWidget);
    expect(find.text('Not sure'), findsOneWidget);
  });
}
