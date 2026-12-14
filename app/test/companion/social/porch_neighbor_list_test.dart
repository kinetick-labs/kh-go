import 'package:dsh_app/companion/social/social_models.dart';
import 'package:dsh_app/ui/companion/social/porch_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../chat/support/harness.dart';
import 'social_fakes.dart';

void main() {
  final many = [
    ...sampleNeighbors,
    for (final (i, name) in ['Sea Salt', 'Coral', 'Little Mist'].indexed)
      SocialNeighbor(
        card: SocialCard(fishId: 'f$i', fishName: name, ownerAlias: 'A$name', tags: const ['Diving']),
        pairedAt: DateTime(2026, 12, 9),
      ),
  ];

  Future<FakeSocialController> openPorch(WidgetTester tester, List<SocialNeighbor> neighbors) async {
    final social = FakeSocialController(
      CompanionSocialState(ready: true, card: sampleMyCard, neighbors: neighbors),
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

  testWidgets('a few neighbors need no search field', (tester) async {
    await openPorch(tester, sampleNeighbors);
    expect(find.widgetWithText(TextField, 'Find neighbors: name, nickname, or tag'), findsNothing);
  });

  testWidgets('many neighbors can be found by name, owner or tag', (tester) async {
    await openPorch(tester, many);
    final search = find.widgetWithText(TextField, 'Find neighbors: name, nickname, or tag');
    await tester.ensureVisible(search);

    await tester.enterText(search, 'Ah Shan');
    await tester.pump();
    expect(find.text('Coral'), findsOneWidget);
    expect(find.text('Sea Salt'), findsNothing);
    expect(find.text(sampleNeighbors.first.card.fishName), findsNothing);

    await tester.enterText(search, 'Diving');
    await tester.pump();
    for (final name in ['Sea Salt', 'Coral', 'Little Mist']) {
      expect(find.text(name), findsOneWidget);
    }

    await tester.enterText(search, 'No such person');
    await tester.pump();
    expect(find.text('No neighbor matches "no such person" '), findsOneWidget);
  });

  testWidgets('a long press pins a neighbor to the top', (tester) async {
    final social = await openPorch(tester, sampleNeighbors);
    final last = sampleNeighbors.last.card;
    await tester.ensureVisible(find.text(last.fishName));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.longPress(find.text(last.fishName));
    await tester.pump();
    expect(social.calls, contains('pin ${last.fishId}'));
    expect(social.state.neighbors.first.card.fishId, last.fishId);
    expect(find.text('Pinned'), findsOneWidget);
    // The row itself says so, apart from the passing notice.
    expect(find.bySemanticsLabel('${last.fishName}, pinned'), findsOneWidget);
  });
}
