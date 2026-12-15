import 'dart:convert';

import 'package:dsh_app/companion/social/diplomatic_runner.dart';
import 'package:dsh_app/companion/social/social_card_drafter.dart';
import 'package:dsh_app/companion/social/social_generation.dart';
import 'package:dsh_app/companion/social/social_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (label, text, cleaned) in [
    ('ASCII host/path', 'Leaves notes at garden.example.org/fern. Brings tea.', 'Leaves notes at •••. Brings tea.'),
    ('IDN host/path', 'Draw the leaf in courtyard.test/journal. Add another stroke after the rain.', 'Draw the leaf in •••. Add another stroke after the rain.'),
    ('fullwidth host/path', 'Draw the leaf in courtyard．test/journal. Add another stroke after the rain.', 'Draw the leaf in •••. Add another stroke after the rain.'),
    ('halfwidth host/port/path', 'Leaves at garden｡example:8443/fern. Brings tea.', 'Leaves at •••. Brings tea.'),
    ('fullwidth WWW marker', 'Leaves at WWW．garden.example. Brings tea.', 'Leaves at •••.example. Brings tea.'),
    ('halfwidth www marker', 'Leaves at www｡garden.example/fern. Brings tea.', 'Leaves at •••.example/fern. Brings tea.'),
    ('protocol and sentence ending', 'Leaf is at https://garden．example/fern. Will draw again.', 'Leaf is at •••. Will draw again.'),
    ('ordinary Chinese', 'A small courtyard. Tea on rainy days.', 'A small courtyard. Tea on rainy days.'),
    ('filenames and initials', 'Read notes.md with R.J. after tea.', 'Read notes.md with R.J. after tea.'),
    ('bare domains', 'garden．example and garden｡example', 'garden．example and garden｡example'),
  ]) {
    test('card input and output clean $label', () async {
      final inputs = <String>[];
      final drafter = ModelSocialCardDrafter(({required system, required input, required maxTokens, cancelled}) async {
        inputs.add(input);
        return jsonEncode({
          'publicPersona': text,
          'greetingLine': 'Come in and have a cup of tea.',
          'tags': ['tea'],
        });
      }, () => 'zh');
      final card = await drafter.draft(
        base: const SocialCard(fishId: 'g', fishName: 'reed', ownerAlias: 'Slowly'),
        persona: text,
        variant: 0,
      );
      final request = jsonDecode(inputs.single) as Map;
      expect(request['persona'], cleaned);
      expect(card.publicPersona, cleaned);
    });
  }

  test('a postcard keeps its English sentence ending after masking an address or local path', () async {
    const base = SocialCard(fishId: 'g', fishName: 'Ash', ownerAlias: 'June');
    for (final (address, shown) in [
      ('https://example.org/garden', '•••.org/garden'),
      ('www.example.org/garden', '•••.org/garden'),
      ('~/Garden/leaf.txt', '•••.txt'),
      ('/Users/Fern/Garden/leaf.txt', '•••.txt'),
      (r'C:\Users\Fern\Garden\leaf.txt', '•••.txt'),
    ]) {
      final replies = [
        {
          'guestGift': 'tea',
          'hostGift': 'spoon',
          'rounds': [
            {'guest': 'I brought tea.', 'host': 'Take a spoon.'},
          ],
        },
        {
          'reportForGuestOwner': ['I took tea.', 'I brought back a spoon.', 'I left a note at $address.'],
          'reportForHostOwner': ['I heard the leaves.', 'I went home at dusk.'],
        },
      ].iterator;
      final runner = DiplomaticRunner(({required system, required input, required maxTokens, cancelled}) async {
        expect(replies.moveNext(), isTrue);
        return jsonEncode(replies.current);
      }, () => 'en');
      final visit = await runner.run(guest: base, host: base, gift: VisitGift.tea);
      expect(visit.reportForGuestOwner, 'I took tea. I brought back a spoon. I left a note at $shown.');
    }
  });

  test('standalone filenames, initials and surrounding punctuation stay readable', () {
    for (final clean in [socialInput, socialOutput]) {
      expect(clean('Read notes.md with R.J. after tea.'), 'Read notes.md with R.J. after tea.');
      expect(clean('Leaf (garden.example.org/fern), then sun.'), 'Leaf (•••, then sun.');
      expect(clean('Visit garden.example.org:8443/fern later.'), 'Visit ••• later.');
      expect(clean('garden.example.org'), 'garden.example.org');
      expect(clean('Path garden.example.org/fern?leaf=green, back tomorrow.'), 'Path •••?leaf=green, back tomorrow.');
    }
  });
}
