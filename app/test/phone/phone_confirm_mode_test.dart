import 'package:dsh_app/phone/phone_channel.dart';
import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/common/risk_notice.dart';
import 'package:dsh_app/ui/phone/phone_control_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'support.dart';

Future<void> openPicker(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Confirmation'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Confirmation'));
  await tester.pumpAndSettle();
}

Object? sentMode(FakePhoneNative native) => (native.callsOf('setPolicies').single.arguments as Map)['confirmMode'];

void main() {
  testWidgets('three modes; Always skip confirmation warns first and Cancel changes nothing', (tester) async {
    final h = await pumpPhone(tester, const PhoneControlScreen());
    expect(find.text('Always ask'), findsOneWidget);

    await openPicker(tester);
    for (final label in ['Always ask', 'This task', 'Always skip']) {
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(label)), findsOneWidget);
    }
    // Under the three: what stays with you whichever is picked (test/phone/phone_unlock_test.dart).
    final yours = find.descendant(of: find.byType(BottomSheet), matching: find.text('These stay with you'));
    expect(yours, findsOneWidget);
    // Its group title sits on the column of the sheet's group titles.
    final title = find.descendant(of: find.byType(BottomSheet), matching: find.text('Confirmation'));
    expect(tester.getTopLeft(yours).dx, greaterThan(tester.getTopLeft(title).dx));
    await tester.tap(find.text('Always skip'));
    await tester.pumpAndSettle();
    // The every-time risk notice: no "Don't show again", the action named on its key.
    expect(find.byType(RiskNoticeSheet), findsOneWidget);
    expect(find.text('Always skip confirmation?'), findsOneWidget);
    expect(find.text('Opening apps, tapping, sending and deleting will happen without asking you.'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Not sure? Ask AI'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(SheetHeader), matching: find.byType(SheetIconButton)));
    await tester.pumpAndSettle();
    expect(h.native!.callsOf('setPolicies'), isEmpty);

    await openPicker(tester);
    await tester.tap(find.text('Always skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('risk-confirm')));
    await tester.pumpAndSettle();
    expect(sentMode(h.native!), 'always');
    // The lists go along unchanged.
    expect((h.native!.callsOf('setPolicies').single.arguments as Map)['denyPackages'], isNotEmpty);
    expect(find.text('Always skip'), findsOneWidget);
    expect(find.text('Acts without asking'), findsNothing);
  });

  testWidgets('This task needs no confirmation and needs no warning (each task still asks once)', (tester) async {
    final h = await pumpPhone(tester, const PhoneControlScreen());
    await openPicker(tester);
    await tester.tap(find.text('This task'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(RiskNoticeSheet), findsNothing);
    expect(sentMode(h.native!), 'task');
    expect(find.text('This task'), findsOneWidget);
  });

  testWidgets('going stricter needs no warning', (tester) async {
    final native = FakePhoneNative(policies: {...defaultPolicies(), 'confirmMode': 'always'});
    await pumpPhone(tester, const PhoneControlScreen(), native: native);
    await openPicker(tester);
    await tester.tap(find.text('Always ask'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(RiskNoticeSheet), findsNothing);
    expect(sentMode(native), 'ask');
  });

  testWidgets('a waived task says so on its card', (tester) async {
    await pumpPhone(
      tester,
      const PhoneControlScreen(),
      native: FakePhoneNative(status: phoneStatus(a11y: true, taskActive: true, taskApp: 'Amap', taskWaived: true)),
    );
    expect(find.text('Operating “Amap”'), findsOneWidget);
    expect(find.text('Confirmation skipped for this task · Pause or stop from the floating bar'), findsOneWidget);
  });

  test('wire: unknown or missing modes read as Ask every time', () {
    expect(PhonePolicies.fromMap({}).confirmMode, PhoneConfirmMode.ask);
    expect(PhonePolicies.fromMap({'confirmMode': 'yolo'}).confirmMode, PhoneConfirmMode.ask);
    expect(PhonePolicies.fromMap({'confirmMode': 'task'}).confirmMode, PhoneConfirmMode.task);
    final p = PhonePolicies.fromMap({
      'denyPackages': ['a.b'],
      'confirmMode': 'always',
    });
    expect(p.withRule('c.d', AppRule.deny).confirmMode, PhoneConfirmMode.always);
    expect(p.toWire()['confirmMode'], 'always');
    expect(PhoneDecision.parse('confirmed-task'), PhoneDecision.allowed);
  });
}
