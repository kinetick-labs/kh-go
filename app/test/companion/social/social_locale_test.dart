import 'dart:convert';

import 'package:dsh_app/companion/companion_memory_worker.dart' show CompanionAuxiliaryReply, CompanionMemoryTransport;
import 'package:dsh_app/companion/social/social_models.dart';
import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/state/companion_agent_state.dart' show companionSocialRouteProvider;
import 'package:dsh_app/state/settings_state.dart' show AppSettings, settingsProvider;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _LocaleTransport implements CompanionMemoryTransport {
  _LocaleTransport(this.reply);

  final Object Function(String system, String input) reply;

  @override
  bool get configured => true;
  @override
  String get provider => 'fixture';
  @override
  String get model => 'fixture';

  @override
  Future<CompanionAuxiliaryReply> call({
    required String requestId,
    String? reservedModel,
    required String category,
    required String system,
    required String input,
    required int maxTokens,
    required Future<void> cancelled,
    required void Function() onDispatchUncertain,
    required void Function() onSent,
    required void Function(Map<String, Object?>) onUsage,
  }) async => CompanionAuxiliaryReply(text: jsonEncode(reply(system, input)), terminal: 'complete', complete: true);
}

void main() {
  for (final startsEnglish in [true, false]) {
    test('the local language stays with a visit across a settings change (English first: $startsEnglish)', () async {
      final previous = AppLocale.current;
      addTearDown(() => AppLocale.use(previous));
      final start = startsEnglish ? const Locale('en', 'GB') : const Locale('zh', 'HK');
      final next = startsEnglish ? AppLocale.en : AppLocale.en;
      AppLocale.use(AppLocale.resolve(null, [start]));

      final guest = SocialCard(fishId: 'g', fishName: startsEnglish ? 'Wren' : 'Tea Twig', ownerAlias: 'Lin');
      final host = SocialCard(
        fishId: 'h',
        fishName: startsEnglish ? 'Bamboo Leaf' : 'Reed',
        ownerAlias: 'Q',
        publicPersona: startsEnglish ? 'Arrange broken pottery pieces into flowers.' : 'Arranges bits of pottery into flowers.',
      );
      final home = startsEnglish
          ? ['I came empty-handed.', 'I took home a blue tile.', 'It fits my windowsill.']
          : ['I went to see her empty-handed.', 'I brought back a blue tile.', 'I want to compare it on the windowsill.'];
      final front = startsEnglish
          ? ['I left the petals on your step.', 'I hope the wind stays gentle.']
          : ['I left the petals by the porch.', 'Hope the wind is lighter tonight.'];
      final systems = <String>[];
      final transport = _LocaleTransport((system, input) {
        systems.add(system);
        if (systems.length == 1) {
          expect(input, contains(host.publicPersona));
          expect(appL10n.localeName.startsWith('en'), startsEnglish);
          AppLocale.use(AppLocale.resolve(next, [start]));
          return {
            'guestGift': '',
            'hostGift': startsEnglish ? 'blue tile' : 'Blue Brick',
            'rounds': [
              {
                'guest': startsEnglish ? 'One petal has come loose.' : 'One petal came loose.',
                'host': startsEnglish ? 'Take the blue tile with you.' : 'Take that blue tile back with you.',
              },
            ],
          };
        }
        if (systems.length == 2) {
          expect(appL10n.localeName.startsWith('en'), !startsEnglish);
          return {
            'reportForGuestOwner': home,
            'reportForHostOwner': front,
            'guestGift': '',
            'hostGift': startsEnglish ? 'blue tile' : 'Blue Brick',
          };
        }
        return {
          'publicPersona': startsEnglish ? 'I like the mint smell in the wind.' : 'Keeps mint at the sill.',
          'tags': [startsEnglish ? 'Mint' : 'mint'],
          'greetingLine': startsEnglish ? 'Come in and have a glass of water.' : 'Come in for a cup.',
        };
      });
      final container = ProviderContainer(
        overrides: [
          companionSocialRouteProvider.overrideWithValue(() async => transport),
          settingsProvider.overrideWithBuild((_, _) => const AppSettings()),
        ],
      );
      addTearDown(container.dispose);
      final runner = container.read(visitRunnerProvider);
      final drafter = container.read(socialCardDrafterProvider);
      final result = await runner.run(guest: guest, host: host, gift: VisitGift.none);
      final draft = await drafter.draft(base: guest, persona: host.publicPersona, variant: 0);

      expect(systems, hasLength(3));
      for (final system in systems.take(2)) {
        expect(system, contains(startsEnglish ? 'English' : 'Simplified Chinese'));
      }
      final joiner = startsEnglish ? ' ' : '';
      expect(result.reportForGuestOwner, home.join(joiner));
      expect(result.reportForHostOwner, front.join(joiner));
      expect(result.guestGift, startsEnglish ? 'Empty-handed' : 'Empty-handed');
      expect(systems.last, contains(startsEnglish ? 'Simplified Chinese' : 'English'));
      expect(draft.tags.single, startsEnglish ? 'Mint' : 'mint');
    });
  }
}
