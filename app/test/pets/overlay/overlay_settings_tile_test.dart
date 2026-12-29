// 宠物设置's 「App 外显示」 group and the overlay flavour of the restricted-settings
// guide (docs/design/pets.md §6.4, §8).

import 'package:kh_app/ui/common/risk_notice.dart';
import 'package:kh_app/ui/pets/overlay_settings_tile.dart';
import 'package:kh_app/ui/phone/restricted_settings_guide.dart';
import 'package:kh_app/ui/settings/settings_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../phone/harness.dart';
import '../../shell/golden_harness.dart';
import 'fake_overlay_native.dart';

Widget _page() => const Scaffold(
  body: SafeArea(child: SingleChildScrollView(child: PetOverlaySettingsSection())),
);

Future<void> _pump(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  double height = 520,
}) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(390, height) * 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(goldenApp(home: _page(), brightness: brightness));
  await settlePhone(tester);
}

/// 「App 外显示」 without the permission: the first-time notice, then 去设置.
Future<void> _turnOnThroughNotice(WidgetTester tester) async {
  await tester.tap(find.text('Show outside the app'));
  await settlePhone(tester);
  await tester.pumpAndSettle();
  expect(find.text('Show over other apps?'), findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('risk-confirm')));
  await tester.pumpAndSettle();
  await settlePhone(tester);
}

bool _switchOn(WidgetTester tester) => tester
    .widget<Switch>(
      find.descendant(of: find.widgetWithText(SettingsSwitchTile, 'Show outside the app'), matching: find.byType(Switch)),
    )
    .value;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('nothing without the native side', (tester) async {
    removeOverlayNative();
    await _pump(tester);
    expect(find.text('Show outside the app'), findsNothing);
  });

  testWidgets('off: one switch; on: 有事时显示 / 一直显示', (tester) async {
    final native = FakeOverlayNative(permission: 'granted')..install();
    await _pump(tester);
    expect(_switchOn(tester), isFalse);
    expect(find.text('Always'), findsNothing);

    await tester.tap(find.text('Show outside the app'));
    await settlePhone(tester);
    await tester.pumpAndSettle();
    // Already allowed: nothing to say first.
    expect(find.byType(RiskNoticeSheet), findsNothing);
    expect(native.enabled, isTrue);
    expect(_switchOn(tester), isTrue);
    expect(find.text('When active'), findsOneWidget);

    await tester.tap(find.text('Always'));
    await settlePhone(tester);
    expect(native.alwaysShow, isTrue);
  });

  testWidgets('refused: back off, 「未授权」, then the restricted-settings guide', (tester) async {
    final native = FakeOverlayNative(sdk: 34)..install();
    // Tall enough for the whole guide page.
    await _pump(tester, height: 2400);
    await _turnOnThroughNotice(tester);
    expect(native.methods, contains('requestPermission'));
    // Back from system settings without it.
    await leaveAndResume(tester);
    await tester.pumpAndSettle();
    expect(_switchOn(tester), isFalse);
    expect(find.text('Not allowed'), findsOneWidget);
    expect(find.text('Switch disabled'), findsOneWidget);

    await tester.tap(find.text('Switch disabled'));
    await tester.pumpAndSettle();
    expect(find.byType(RestrictedSettingsGuidePage), findsOneWidget);
    expect(find.textContaining('Allow this for sideloaded apps to enable the Floating window switch'), findsOneWidget);
    expect(find.textContaining('First tap KH Go in floating window settings'), findsOneWidget);
    expect(find.text('Return to floating window settings and turn on KH Go.'), findsOneWidget);
    expect(find.text('Turn on floating window'), findsOneWidget);
  });

  testWidgets('failed accessibility overlay offers permission and recovers', (tester) async {
    final native = FakeOverlayNative(permission: 'accessibility', enabled: true, sdk: 32)..install();
    await _pump(tester);
    // A normally hidden window (the fake reports showing=false) still has permission.
    expect(_switchOn(tester), isTrue);
    expect(find.text('Not allowed'), findsNothing);

    native.permission = 'denied';
    await native.emitStatus();
    await settlePhone(tester);
    await tester.pumpAndSettle();
    expect(_switchOn(tester), isFalse);
    expect(find.text('Not allowed'), findsOneWidget);
    expect(native.enabled, isTrue);
    expect(native.methods, isNot(contains('requestPermission')));

    // The existing cooldown ending or a service reconnect clears the refusal.
    native.permission = 'accessibility';
    await native.emitStatus();
    await settlePhone(tester);
    await tester.pumpAndSettle();
    expect(_switchOn(tester), isTrue);
    expect(find.text('Not allowed'), findsNothing);

    native.permission = 'denied';
    await native.emitStatus();
    await settlePhone(tester);
    await tester.pumpAndSettle();
    await _turnOnThroughNotice(tester);
    expect(native.methods, contains('requestPermission'));
    expect(native.methods, isNot(contains('openAppDetails')));
    native.permission = 'granted';
    await leaveAndResume(tester);
    await tester.pumpAndSettle();
    expect(_switchOn(tester), isTrue);
    expect(find.text('Not allowed'), findsNothing);
  });

  testWidgets('no restricted-settings row before Android 13 or for a vendor block', (tester) async {
    final native = FakeOverlayNative(sdk: 32)..install();
    await _pump(tester);
    await _turnOnThroughNotice(tester);
    await leaveAndResume(tester);
    expect(find.text('Not allowed'), findsOneWidget);
    expect(find.text('Switch disabled'), findsNothing);
    expect(native.enabled, isFalse);
  });

  testWidgets('the permission is explained once: × stays off, 不再提示 goes straight on next time', (tester) async {
    final native = FakeOverlayNative()..install();
    await _pump(tester);
    await tester.tap(find.text('Show outside the app'));
    await tester.pumpAndSettle();
    expect(find.text('Show over other apps?'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(RiskNoticeSheet), matching: find.byTooltip('Close')));
    await tester.pumpAndSettle();
    expect(native.methods, isNot(contains('requestPermission')));
    expect(native.enabled, isFalse);

    await _turnOnThroughNotice(tester);
    expect(native.methods, contains('requestPermission'));
    await leaveAndResume(tester);
    await tester.pumpAndSettle();

    // 不再提示 was ticked: the next try goes to system settings at once.
    native.calls.clear();
    await tester.tap(find.text('Show outside the app'));
    await settlePhone(tester);
    await tester.pumpAndSettle();
    expect(find.byType(RiskNoticeSheet), findsNothing);
    expect(native.methods, contains('requestPermission'));
  });

  testWidgets('今天不再显示 shows while snoozed and 恢复 ends it', (tester) async {
    final native = FakeOverlayNative(permission: 'granted', enabled: true, snoozed: true)..install();
    await _pump(tester);
    expect(find.text('Hidden for today'), findsOneWidget);
    await tester.tap(find.text('Restore'));
    await settlePhone(tester);
    expect(native.snoozed, isFalse);
    expect(find.text('Hidden for today'), findsNothing);
  });

  testWidgets('the overlay guide turns the switch on, opens the setting, and says when done', (tester) async {
    final native = FakeOverlayNative()..install();
    await pumpPhone(tester, const RestrictedSettingsGuidePage(target: RestrictedTarget.overlay));
    expect(find.text('Floating window is on. You can go back.'), findsNothing);
    await tester.ensureVisible(find.text('Turn on floating window'));
    await tester.tap(find.text('Turn on floating window'));
    await settlePhone(tester);
    expect(native.enabled, isTrue);
    expect(native.methods, contains('requestPermission'));
    native.permission = 'granted';
    await leaveAndResume(tester);
    expect(find.text('Floating window is on. You can go back.'), findsOneWidget);
    expect(native.enabled, isTrue);
  });

  testWidgets('the accessibility guide is unchanged', (tester) async {
    await pumpPhone(tester, const RestrictedSettingsGuidePage());
    expect(find.textContaining('Allow this for sideloaded apps to enable the Accessibility switch'), findsOneWidget);
    expect(find.text('Turn on accessibility'), findsOneWidget);
    expect(find.textContaining('First tap KH Go in “Accessibility”'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    final mode = brightness == Brightness.dark ? 'dark' : 'light';
    testWidgets('golden: on, 有事时显示, snoozed ($mode)', (tester) async {
      await tester.runAsync(loadGoldenFonts);
      FakeOverlayNative(permission: 'granted', enabled: true, snoozed: true).install();
      await _pump(tester, brightness: brightness);
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/overlay_settings_$mode.png'));
    });
  }
}
