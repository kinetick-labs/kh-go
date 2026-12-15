import 'dart:convert';

import 'package:dsh_app/companion/social/social_card_drafter.dart';
import 'package:dsh_app/companion/social/social_generation.dart';
import 'package:dsh_app/companion/social/social_models.dart';
import 'package:flutter_test/flutter_test.dart';

const _base = SocialCard(fishId: 'ae01', fishName: 'Little Reed', ownerAlias: '');
const _draft = {
  'publicPersona': 'Likes hearing the cup lid clink.',
  'tags': ['☕', '‼️', '👩🏽‍🌾'],
  'greetingLine': 'Come sit for a while.',
  'ownerAlias': 'Xiaoman',
};
const _masked = 'twig@example.org。';

SocialModel _script(List<Object> replies) {
  final sequence = replies.iterator;
  return ({required system, required input, required maxTokens, cancelled}) async {
    expect(sequence.moveNext(), isTrue, reason: 'unexpected extra request');
    return jsonEncode(sequence.current);
  };
}

Matcher get _privateText =>
    throwsA(isA<SocialException>().having((error) => error.failure, 'failure', SocialFailure.privateText));

void main() {
  test('a draft retries a clipped greeting with no visible writing and keeps emoji and an empty base alias', () async {
    final drafter = ModelSocialCardDrafter(
      _script([
        {..._draft, 'greetingLine': '${'\u200b' * 30} tea'},
        {..._draft, 'greetingLine': '👩🏽‍🌾……', 'publicPersona': '⠃⠀⠓'},
      ]),
      () => 'zh',
    );
    final result = await drafter.draft(base: _base, persona: '', variant: 0);
    expect(result.greetingLine, '👩🏽‍🌾……');
    expect(result.publicPersona, '⠃⠀⠓');
    expect(result.ownerAlias, _draft['ownerAlias']);
  });

  for (final field in _draft.keys) {
    test('a fully redacted $field cannot become the finished card', () async {
      final drafter = ModelSocialCardDrafter(
        _script([
          {
            ..._draft,
            field: field == 'tags' ? [_masked] : _masked,
          },
        ]),
        () => 'zh_CN',
      );
      await expectLater(drafter.draft(base: _base, persona: '', variant: 0), _privateText);
    });
  }

  test('clipping cannot turn a redacted greeting into a row of punctuation', () async {
    final drafter = ModelSocialCardDrafter(
      _script([
        {..._draft, 'greetingLine': '${'。' * 29}$_masked'},
      ]),
      () => 'zh_CN',
    );
    await expectLater(drafter.draft(base: _base, persona: '', variant: 0), _privateText);
  });

  test('a credential prefix left by the diagnostics mask cannot become a public persona', () async {
    final fixture = 'sk-${'s' * 20}7';
    final drafter = ModelSocialCardDrafter(
      _script([
        {..._draft, 'publicPersona': fixture},
      ]),
      () => 'zh_CN',
    );
    await expectLater(drafter.draft(base: _base, persona: '', variant: 0), _privateText);
  });

  for (final mask in ['API_KEY=•••', 'Authorization: Bearer •••']) {
    test('a masked credential declaration cannot become a public name: $mask', () async {
      final drafter = ModelSocialCardDrafter(
        _script([
          {..._draft, 'ownerAlias': mask},
        ]),
        () => 'zh_CN',
      );
      await expectLater(drafter.draft(base: _base, persona: '', variant: 0), _privateText);
    });
  }

  test('visible words and emoji still count beside credential declarations', () async {
    final drafter = ModelSocialCardDrafter(
      _script([
        {..._draft, 'publicPersona': 'She loves listening to the rain, API_KEY=•••', 'greetingLine': '👋 Authorization: Bearer •••'},
      ]),
      () => 'zh_CN',
    );
    final card = await drafter.draft(base: _base, persona: '', variant: 0);
    expect(card.publicPersona, contains('She loves listening to the rain'));
    expect(card.greetingLine, startsWith('👋'));
  });

  test('a visible emoji beside a masked credential is preserved', () async {
    final fixture = 'sk-${'s' * 20}7';
    final drafter = ModelSocialCardDrafter(
      _script([
        {..._draft, 'greetingLine': '👋 $fixture。'},
      ]),
      () => 'zh_CN',
    );
    final draft = await drafter.draft(base: _base, persona: '', variant: 0);
    expect(draft.greetingLine, '👋 sk-•••。');
  });

  test('rejects a private existing alias before starting a draft', () async {
    final drafter = ModelSocialCardDrafter(_script([]), () => 'zh_CN');
    await expectLater(
      drafter.draft(
        base: _base.copyWith(ownerAlias: _masked),
        persona: '',
        variant: 0,
      ),
      _privateText,
    );
  });

  test('a fish name containing only a private address is rejected before dispatch', () async {
    final drafter = ModelSocialCardDrafter(_script([]), () => 'zh_CN');
    await expectLater(
      drafter.draft(
        base: _base.copyWith(fishName: _masked),
        persona: '',
        variant: 0,
      ),
      _privateText,
    );
  });

  test('keeps emoji labels and the safe part of a greeting', () async {
    final drafter = ModelSocialCardDrafter(
      _script([
        {..._draft, 'greetingLine': 'Sit for a while, $_masked'},
      ]),
      () => 'zh_CN',
    );
    final result = await drafter.draft(base: _base, persona: '', variant: 0);
    expect(result.tags, _draft['tags']);
    expect(result.greetingLine, 'Sit for a while, •••。');
  });
}
