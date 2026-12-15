import 'package:dsh_app/companion/social/social_models.dart';
import 'package:dsh_app/ui/companion/social/porch_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../chat/support/harness.dart';
import 'social_fakes.dart';

void main() {
  Future<FakeSocialController> openPorch(WidgetTester tester) async {
    final social = FakeSocialController(
      CompanionSocialState(ready: true, card: sampleMyCard, neighbors: sampleNeighbors),
    );
    await tester.pumpWidget(
      testApp(
        const Scaffold(body: PorchPage(herName: 'Whale Girl')),
        overrides: [
          companionSocialProvider.overrideWith(() => social),
          oceanPulseProvider.overrideWith((ref) => Stream.value(const OceanPulse(online: 3, today: 12))),
        ],
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    return social;
  }

  testWidgets('her trip shows each line as it comes, and whose turn it is', (tester) async {
    final social = await openPorch(tester);
    final host = sampleNeighbors.first.card;
    await social.sendVisit(host.fishId, gift: VisitGift.tea);
    await tester.pump();
    // A trip without a conversation yet shows nothing new.
    expect(find.text('Visiting now'), findsNothing);

    const g0 = VisitLine(VisitSpeaker.guest, 'I brought some tea; your lamp is so warm.');
    const h0 = VisitLine(VisitSpeaker.host, 'Come in and sit; the water just boiled.');
    const g1 = VisitLine(VisitSpeaker.guest, 'What is that plant on your windowsill?');
    const h1 = VisitLine(VisitSpeaker.host, 'It is mint; I will pick a leaf for you to take back.');

    social.converse([g0], waiting: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Visiting now'), findsOneWidget);
    expect(find.text(g0.text), findsOneWidget);
    expect(find.text('Waiting for ${host.fishName} to reply…'), findsOneWidget);

    social.converse([g0, h0]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(h0.text), findsOneWidget);
    expect(find.text('${sampleMyCard.fishName} is thinking what to say…'), findsOneWidget);
    expect(find.text('Waiting for ${host.fishName} to reply…'), findsNothing);

    social.converse([g0, h0, g1, h1]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (final line in [g0, h0, g1, h1]) {
      expect(find.text(line.text), findsOneWidget);
    }
    expect(find.text('${sampleMyCard.fishName} is writing it up…'), findsOneWidget);
  });

  testWidgets('a line her model did not give waits for the owner to retry', (tester) async {
    final social = await openPorch(tester);
    social.stall();
    await tester.pump();
    expect(find.text("A line didn't come out during a visit"), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(social.calls, contains('retry'));
    expect(find.text("A line didn't come out during a visit"), findsNothing);
  });

  testWidgets('she hosts visitors by default and keeps your days to herself until allowed', (tester) async {
    final social = await openPorch(tester);
    final hosts = find.text('She hosts visitors herself');
    final shares = find.text('She may talk about your days together');
    // Settings sit at the foot of a lazily built list.
    await tester.dragUntilVisible(shares, find.byType(CustomScrollView).last, const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 500));
    expect(social.state.receiveGuests, isTrue);
    expect(social.state.shareVisitMemories, isFalse);

    await tester.tap(hosts);
    await tester.pump();
    await tester.tap(shares);
    await tester.pump();
    expect(social.state.receiveGuests, isFalse);
    expect(social.state.shareVisitMemories, isTrue);
  });

  testWidgets('she hosts five guests a day in person unless the owner changes it', (tester) async {
    final social = await openPorch(tester);
    final cap = find.text('Hosts in person, per day');
    await tester.dragUntilVisible(cap, find.byType(CustomScrollView).last, const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('5 times'), findsOneWidget);

    await tester.tap(cap);
    await tester.pumpAndSettle();
    await tester.tap(find.text('No limit').last);
    await tester.pump();
    expect(social.state.hostDailyCap, isNull);
    await tester.tap(find.text('3 times'));
    await tester.pump();
    expect(social.state.hostDailyCap, 3);
    Navigator.of(tester.element(find.text('3 times').last)).pop();
    await tester.pumpAndSettle();

    // Not hosting at all: there is no limit to set.
    await tester.tap(find.text('She hosts visitors herself'));
    await tester.pumpAndSettle();
    expect(cap, findsNothing);
  });
}
