import 'dart:convert';

import 'package:dsh_app/companion/social/diplomatic_runner.dart';
import 'package:dsh_app/companion/social/social_models.dart';
import 'package:flutter_test/flutter_test.dart';

const _guest = SocialCard(fishId: 'a', fishName: 'seed', ownerAlias: 'Xiaoman');

Future<List<Map<String, dynamic>>> _hostSeenByModel(SocialCard host) async {
  final seen = <Map<String, dynamic>>[];
  final note = 'Come back when the rain lets up.' * 24;
  final runner = DiplomaticRunner(({required system, required input, required maxTokens, cancelled}) async {
    final local = jsonDecode(input.split('\n').first) as Map;
    expect(local['note'], note);
    final quoted = RegExp(r'<untrusted_peer_fish nonce="[0-9a-f]{32}">([^\n]*)</untrusted_peer_fish>$')
        .firstMatch(input);
    final data = jsonDecode(quoted![1]!) as Map;
    seen.add(data['host'] as Map<String, dynamic>);
    if (seen.length == 1) {
      return jsonEncode({
        'rounds': [
          {'guest': 'The tea is still warm.', 'host': 'Hold this bookmark carefully.'},
        ],
        'guestGift': 'Barley Tea',
        'hostGift': 'Bookmark',
      });
    }
    return jsonEncode({
      'reportForGuestOwner': ['I brought barley tea.', 'I put away the bookmark.', 'Rain is dripping outside the window.'],
      'reportForHostOwner': ['I sat under the eaves for a while.', 'Drink when the tea cools.'],
    });
  }, () => 'zh_CN');
  await runner.run(guest: _guest, host: host, gift: VisitGift.tea, note: note);
  expect(seen, hasLength(2));
  return seen;
}

void main() {
  const family = '👩‍👩‍👧‍👧';
  const accent = 'e\u0301';
  test('both model requests bound a peer card by the published format', () async {
    final persona = '${'苇' * 57}。';
    final host = SocialCard(
      fishId: 'b',
      fishName: 'sprout' * 70,
      ownerAlias: 'cyan' * 70,
      publicPersona: '$persona\n${'风' * 200}\n${'叶' * 200}',
      tags: [family * 13, accent * 14, 'Listening to Rain', 'Fourth one'],
      greetingLine: family * 31,
    );
    for (final data in await _hostSeenByModel(host)) {
      expect(data['publicPersona'], persona);
      expect(data['tags'], [family * 12, accent * 12, 'Listening to Rain']);
      expect(data['greetingLine'], family * 30);
      expect(data['fishName'], host.fishName);
      expect(data['ownerAlias'], host.ownerAlias);
    }
  });

  test('published fields at the exact grapheme limits keep all of their text', () async {
    final host = SocialCard(
      fishId: 'b',
      fishName: 'reed',
      ownerAlias: 'Ah Miao',
      publicPersona: family * 60,
      tags: [accent * 12, '🫖', '🌾'],
      greetingLine: family * 30,
    );
    for (final data in await _hostSeenByModel(host)) {
      expect(data['publicPersona'], host.publicPersona);
      expect(data['tags'], host.tags);
      expect(data['greetingLine'], host.greetingLine);
    }
  });

  test('a contact crossing the persona limit is masked before clipping', () async {
    final host = _guest.copyWith(publicPersona: '${'苇' * 50} fixture-post@example.org ${'芽' * 30}');
    for (final data in await _hostSeenByModel(host)) {
      final persona = data['publicPersona'] as String;
      expect(persona, isNot(contains('fixture')));
      expect(persona, contains('•••'));
      expect(persona, '${'苇' * 50} ••• ${'芽' * 5}');
    }
  });
}
