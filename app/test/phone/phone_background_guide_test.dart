import 'package:kh_app/state/phone_state.dart';
import 'package:kh_app/ui/phone/phone_background_guide.dart';
import 'package:kh_app/ui/phone/phone_control_screen.dart';
import 'package:kh_app/ui/phone/phone_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/golden_harness.dart';
import 'harness.dart';
import 'support.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('an existing disclosure acceptance still gets the new first-enable guide', (tester) async {
    SharedPreferences.setMockInitialValues({PhoneController.disclosureKey: true});
    final h = await pumpPhone(
      tester,
      const PhoneControlScreen(),
      native: FakePhoneNative(status: phoneStatus(enabled: false)),
    );
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text('Before turning on Phone control'), findsNothing);
    expect(find.byKey(const Key('phone-background-guide')), findsOneWidget);
    expect(find.textContaining('When your approval is needed, a KH Go card pops up'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Open system settings'));
    await tester.pumpAndSettle();
    expect(h.native!.callsOf('openAppDetails'), hasLength(1));
    expect((await SharedPreferences.getInstance()).getBool(phoneBackgroundGuideSeenKey), isTrue);
  });

  testWidgets('a blocked dedicated confirmation channel is not shown as allowed', (tester) async {
    final h = await pumpPhone(
      tester,
      const PhoneControlScreen(),
      native: FakePhoneNative(status: {...phoneStatus(a11y: true), 'confirmationNotifications': false}),
    );
    expect(find.text('Allow pop-up alerts for phone-control notifications'), findsOneWidget);
    final row = find.ancestor(of: find.text('Notifications'), matching: find.byType(PhoneStepRow));
    expect(find.descendant(of: row, matching: find.byType(DoneMark)), findsNothing);
    await tester.tap(find.descendant(of: row, matching: find.text('Turn on')));
    await tester.pump();
    expect(h.native!.callsOf('openAppDetails'), hasLength(1));
    h.native!.push({...phoneStatus(a11y: true), 'confirmationNotifications': true});
    await settlePhone(tester);
    expect(find.text('Notifications'), findsNothing);
  });

  testWidgets('the help remains scrollable on a narrow screen with large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(loadGoldenFonts);
    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showPhoneBackgroundGuide(context, const PhoneDevice(manufacturer: 'vivo')),
                child: const Text('Help'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Help'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone-background-guide')), findsOneWidget);
    final dialogContext = tester.element(find.byKey(const Key('phone-background-guide')));
    expect(MediaQuery.textScalerOf(dialogContext).scale(10), 20);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Got it'));
    await tester.tap(find.widgetWithText(TextButton, 'Got it'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone-background-guide')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
