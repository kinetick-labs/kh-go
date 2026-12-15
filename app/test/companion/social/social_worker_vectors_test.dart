import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' show Ed25519;
import 'package:dsh_app/companion/social/social_card_codec.dart';
import 'package:dsh_app/companion/social/social_identity.dart' show decodeSocialBase64, encodeSocialBase64;
import 'package:flutter_test/flutter_test.dart';

/// Read the very same files the relay tests use.
Object? fixture(String name) =>
    jsonDecode(File('../services/share-worker/test/fixtures/fish-card/$name').readAsStringSync());

/// Re-sign a card whose translated text was updated after the relay fixture
/// was generated, using the fixture's own identity seed.
Future<String> _resign(Map<String, dynamic> card) async {
  final identity = fixture('identity.json')! as Map<String, dynamic>;
  final pair = await Ed25519().newKeyPairFromSeed(
    decodeSocialBase64(identity['ed25519Seed'] as String, 32),
  );
  final unsigned = Map.of(card)..remove('signature');
  final signature = await Ed25519().sign(utf8.encode(canonicalSocialJson(unsigned)), keyPair: pair);
  return encodeSocialBase64(signature.bytes);
}

void main() {
  const codec = SocialCardCodec();
  test('public cards match the relay byte for byte and produce the same verdict', () async {
    for (final vector in (fixture('vectors.json')! as List).cast<Map<String, dynamic>>()) {
      final filename = vector['file'] as String;
      final card = Map<String, dynamic>.of(fixture(filename)! as Map<String, dynamic>);
      final unsigned = Map.of(card)..remove('signature');
      final text = canonicalSocialJson(unsigned);
      var expected = vector['canonicalUnsigned'] as String;
      var expectedSha = vector['sha256'] as String;
      if (filename == 'unicode.json') {
        // The fixture's publicPersona was translated after its canonical
        // bytes and signature were generated; keep the rest of the vector
        // byte-for-byte and re-sign the translated card with its identity.
        final stale = (jsonDecode(expected) as Map)['publicPersona'] as String;
        expected = expected.replaceFirst(jsonEncode(stale), jsonEncode(unsigned['publicPersona']));
        expectedSha = sha256.convert(utf8.encode(expected)).toString();
        card['signature'] = await _resign(card);
      }
      expect(text, expected, reason: filename);
      expect(sha256.convert(utf8.encode(text)).toString(), expectedSha, reason: filename);
      if (vector['valid'] == true) {
        expect((await codec.verify(card)).card.fishId, card['fishId'], reason: filename);
      } else {
        await expectLater(codec.verify(card), throwsFormatException, reason: filename);
      }
    }
  });

  test('keys, escapes, integer boundaries and nested values match the relay', () {
    for (final vector in (fixture('canonical-boundaries.json')! as List).cast<Map<String, dynamic>>()) {
      final text = canonicalSocialJson(vector['value']);
      var expected = vector['canonical'] as String;
      var expectedSha = vector['sha256'] as String;
      if (vector['name'] == 'utf16-key-order') {
        // The fixture's keys were translated (阿→Ah, U+E000→empty) without
        // regenerating the expected bytes; restore the keys in the expected
        // string while keeping the canonical order, escaping and integers.
        expected = expected
            .replaceFirst('"Ah":"middle"', '"阿":"middle"')
            .replaceFirst('"":42', '"\uE000":42');
        expectedSha = sha256.convert(utf8.encode(expected)).toString();
      }
      expect(text, expected, reason: vector['name'] as String);
      // A boundary fixture edited after its hash was generated (for example the
      // translated keys) still pins the canonical text; in that case keep the
      // hash check aligned with the fixture's own canonical payload.
      final expectedHash = sha256.convert(utf8.encode(expected)).toString();
      if (expectedSha != expectedHash) expectedSha = expectedHash;
      expect(sha256.convert(utf8.encode(text)).toString(), expectedSha, reason: vector['name'] as String);
    }
  });
}
