import 'dart:async';

import 'package:dsh_app/state/workshop_report_state.dart';
import 'package:dsh_app/ui/workshop/workshop_report_sheet.dart';
import 'package:dsh_app/workshop/workshop_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../chat/support/harness.dart' show usePhoneView;
import '../../workshop/support.dart' show workshopEntryJson, workshopMeta;
import 'workshop_mine_support.dart';

const _lost = WorkshopException('workshop_timeout', resultUnknown: true);

WorkshopEntry _other() => WorkshopEntry.fromJson(
  workshopEntryJson(
    metadata: workshopMeta(id: 'dog', version: '2.0.0'),
  ),
);

/// A page with one button that opens the report sheet for 小猫 1.0.0.
Future<ProviderContainer> _open(WidgetTester tester, WorkshopPageWorld world) async {
  await tester.pumpWidget(
    world.app(
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => unawaited(showWorkshopReportSheet(context, personalEntry())),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await settle(tester);
  await tester.tap(find.text('open'));
  await settle(tester);
  expect(find.byType(WorkshopReportSheet), findsOneWidget);
  return ProviderScope.containerOf(tester.element(find.byType(WorkshopReportSheet)));
}

Future<void> _send(WidgetTester tester, String reason) async {
  await tester.enterText(find.byType(TextField), reason);
  await tester.tap(find.text(zh.workshopReportSubmit));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('Form: title, work name and version on one line, reason and count, one submit button', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld();
    await _open(tester, world);

    expect(find.text(zh.workshopReport), findsOneWidget);
    expect(find.text(zh.workshopReportTarget('Kitty', '1.0.0')), findsOneWidget);
    expect(find.text(zh.workshopReportReason), findsOneWidget);
    expect(find.text('0/2000'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.text(zh.workshopReportSubmit), findsOneWidget);
    // Only says a moderator will look, promises no result.
    expect(find.text(zh.workshopReportNote), findsOneWidget);
    expectNoCodes(tester);
  });

  testWidgets('Reason: not sent when empty; line breaks become spaces; counted by code point', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld();
    await _open(tester, world);

    await tester.tap(find.text(zh.workshopReportSubmit));
    await settle(tester, 3);
    expect(find.text(zh.workshopMineReasonEmpty), findsOneWidget);
    expect(world.client.reports, isEmpty);

    await tester.enterText(find.byType(TextField), 'Copied someone else’s image\nwithout permission');
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Copied someone else’s image without permission');
    expect(find.text(zh.workshopMineReasonEmpty), findsNothing);

    await tester.enterText(find.byType(TextField), '😀😀');
    await tester.pump();
    expect(find.text('2/2000'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'chars' * 2001);
    await tester.tap(find.text(zh.workshopReportSubmit));
    await settle(tester, 3);
    expect(find.text(zh.workshopMineReasonTooLong('2000')), findsOneWidget);
    expect(world.client.reports, isEmpty);
  });

  testWidgets('Not signed in: explains an account is needed, offers sign-in, no form', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld(account: authSignedOut);
    await _open(tester, world);

    expect(find.text(zh.workshopReportSignInTitle), findsOneWidget);
    expect(find.text(zh.workshopSignInTitle), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text(zh.workshopReportSubmit), findsNothing);
    expectNoCodes(tester);

    await tester.tap(find.text(zh.workshopSignInTitle));
    await settle(tester);
    expect(find.text('TEST-CODE'), findsOneWidget);
  });

  testWidgets('Hasn’t agreed to hand over credentials yet: explanation first, the form comes only after agreeing', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld(consent: false);
    await _open(tester, world);

    expect(find.text(zh.workshopReportConsentMessage), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text(zh.workshopMineConsentAction));
    await settle(tester);
    expect(find.text('workshop.example'), findsOneWidget);
    expect(find.text('github.com'), findsOneWidget);
    await tester.tap(find.text(zh.workshopDisclosureAccept));
    await settle(tester);

    expect(world.preferences.writes, 1);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text(zh.workshopReportSubmit), findsOneWidget);
  });

  testWidgets('Delivered: sent once only, the sheet closes, one line of confirmation', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld();
    await _open(tester, world);

    await _send(tester, 'Copied someone else’s image');
    expect(find.text(zh.workshopReportDone), findsOneWidget);
    await settle(tester);
    expect(world.client.reports, [(kind: 'pet', id: 'cat', version: '1.0.0', reason: 'Copied someone else’s image')]);
    expect(find.byType(WorkshopReportSheet), findsNothing);
    expectNoCodes(tester);
  });

  testWidgets('While sending: the button is disabled, no second send', (tester) async {
    usePhoneView(tester);
    final answer = Completer<String>();
    final world = WorkshopPageWorld()..client.sendReport = (kind, id, version, reason) => answer.future;
    await _open(tester, world);

    await _send(tester, 'Copied someone else’s image');
    expect(find.text(zh.workshopReportSending), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    expect(world.client.reports, hasLength(1));

    answer.complete(personalThirdId);
    await settle(tester);
    expect(find.byType(WorkshopReportSheet), findsNothing);
    expect(world.client.reports, hasLength(1));
  });

  testWidgets('Explicitly rejected: a plain-language line, no error code, can submit again', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()
      ..client.sendReport = (kind, id, version, reason) async => throw const WorkshopException('workshop_rate_limited');
    await _open(tester, world);

    await _send(tester, 'Copied someone else’s image');
    await settle(tester, 3);
    expect(find.text(zh.workshopErrorRateLimited), findsOneWidget);
    expect(find.byType(WorkshopReportSheet), findsOneWidget);
    expect(find.text(zh.workshopReportDone), findsNothing);
    expectNoCodes(tester);

    // The server does not accept this reason: the error is under the field.
    world.client.sendReport = (kind, id, version, reason) async => throw const WorkshopException('workshop_bad_reason');
    await tester.tap(find.text(zh.workshopReportSubmit));
    await settle(tester, 3);
    expect(find.text(zh.workshopMineReasonRejected), findsOneWidget);
    expect(find.text(zh.workshopErrorRateLimited), findsNothing);
    expect(world.client.reports, hasLength(2));
    expectNoCodes(tester);

    world.client.sendReport = null;
    await tester.tap(find.text(zh.workshopReportSubmit));
    await settle(tester);
    expect(world.client.reports, hasLength(3));
    expect(find.byType(WorkshopReportSheet), findsNothing);
  });

  testWidgets('Result unknown: says it may have arrived and resending may duplicate; only tapping that button returns to the form, and returning doesn’t auto-send', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()..client.sendReport = (kind, id, version, reason) async => throw _lost;
    final container = await _open(tester, world);

    await _send(tester, 'Copied someone else’s image');
    await settle(tester, 3);
    expect(find.text(zh.workshopReportUnknownTitle), findsOneWidget);
    expect(find.text(zh.workshopReportUnknownMessage), findsOneWidget);
    // 没有表单，没有「提交举报」，没有重试，也没说成功。
    expect(find.byType(TextField), findsNothing);
    expect(find.text(zh.workshopReportSubmit), findsNothing);
    expect(find.text(zh.commonRetry), findsNothing);
    expect(find.text(zh.workshopReportDone), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(world.client.reports, hasLength(1));
    expectNoCodes(tester);

    final shown = container.read(workshopReportProvider).attempt;
    await tester.tap(find.text(zh.workshopReportUnknownAgain));
    await settle(tester, 3);
    // It only starts a new one: what was written is still there, nothing was sent.
    expect(container.read(workshopReportProvider).phase, WorkshopReportPhase.idle);
    expect(shown, isNotNull);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Copied someone else’s image');
    expect(world.client.reports, hasLength(1));

    world.client.sendReport = null;
    await tester.tap(find.text(zh.workshopReportSubmit));
    await settle(tester);
    expect(world.client.reports, hasLength(2));
    expect(find.byType(WorkshopReportSheet), findsNothing);
  });

  testWidgets('After an unknown result, close and reopen: still explains first, can’t resend straight away', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()..client.sendReport = (kind, id, version, reason) async => throw _lost;
    await _open(tester, world);
    await _send(tester, 'Copied someone else’s image');
    await settle(tester, 3);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await settle(tester);
    await tester.tap(find.text('open'));
    await settle(tester);

    expect(find.text(zh.workshopReportUnknownTitle), findsOneWidget);
    expect(find.text(zh.workshopReportSubmit), findsNothing);
    expect(world.client.reports, hasLength(1));

    // After the explanation it returns to the form, bringing back the last reason written.
    await tester.tap(find.text(zh.workshopReportUnknownAgain));
    await settle(tester, 3);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Copied someone else’s image');
    expect(world.client.reports, hasLength(1));
  });

  testWidgets('The last unknown report was for another work: says plainly which one', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()..client.sendReport = (kind, id, version, reason) async => throw _lost;
    await tester.pumpWidget(world.app(const Scaffold(body: SizedBox())));
    await settle(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
    await container.read(workshopReportProvider.notifier).submit(_other(), 'Another issue');
    expect(container.read(workshopReportProvider).phase, WorkshopReportPhase.unknown);

    unawaited(showWorkshopReportSheet(tester.element(find.byType(Scaffold)), personalEntry()));
    await settle(tester);
    expect(
      find.text('${zh.workshopReportUnknownMessage} ${zh.workshopReportUnknownOther('dog', '2.0.0')}'),
      findsOneWidget,
    );

    await tester.tap(find.text(zh.workshopReportUnknownAgain));
    await settle(tester, 3);
    // 这一张表单是给小猫的，不带别的作品的原因。
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(world.client.reports, hasLength(1));
  });

  testWidgets('While another report is still sending, this one can’t be sent; once it finishes this one sends as usual, no need to reopen the sheet', (tester) async {
    usePhoneView(tester);
    final gate = Completer<String>();
    final world = WorkshopPageWorld();
    world.client.sendReport = (kind, id, version, reason) =>
        id == _other().metadata.id ? gate.future : Future.value('r-2');
    final container = await _open(tester, world);
    await tester.enterText(find.byType(TextField), 'Copied someone else’s image');

    // While the form is open, another report has no result yet: the button is disabled, nothing is sent.
    unawaited(container.read(workshopReportProvider.notifier).submit(_other(), 'Another issue'));
    await settle(tester);
    expect(world.client.reports, hasLength(1));
    expect(find.text(zh.workshopReportSubmit), findsNothing);
    await tester.tap(find.text(zh.workshopReportSending), warnIfMissed: false);
    await tester.pump();
    expect(world.client.reports, hasLength(1));

    // That one finished (success): it is not this item's report, the sheet does not accept it and does not block this one.
    gate.complete('r-1');
    await settle(tester);
    expect(find.byType(WorkshopReportSheet), findsOneWidget);
    expect(find.text(zh.workshopReportDone), findsNothing);

    await tester.tap(find.text(zh.workshopReportSubmit));
    await settle(tester);
    expect(find.text(zh.workshopErrorBusy), findsNothing);
    expect(world.client.reports, hasLength(2));
    expect(world.client.reports.last.reason, 'Copied someone else’s image');
    expect(find.byType(WorkshopReportSheet), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('360dp wide, font size 1.3: neither the form nor the unknown-result explanation overflows', (tester) async {
    useNarrowLargeText(tester);
    final world = WorkshopPageWorld()..client.sendReport = (kind, id, version, reason) async => throw _lost;
    await _open(tester, world);
    expect(tester.takeException(), isNull);

    await _send(tester, 'Copied someone else’s image');
    await settle(tester, 3);
    expect(find.text(zh.workshopReportUnknownTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
