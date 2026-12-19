import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dsh_app/companion/social/diplomatic_runner.dart';
import 'package:dsh_app/companion/social/social_generation.dart';
import 'package:dsh_app/companion/social/social_types.dart';
import 'package:flutter_test/flutter_test.dart';

const _guest = SocialCard(fishId: 'g', fishName: 'Weizi', ownerAlias: 'Mimi');
const _host = SocialCard(fishId: 'h', fishName: 'Pip', ownerAlias: 'June', publicPersona: 'Mends old kites.');
const _first = {
  'guestGift': 'Pine needle tea',
  'hostGift': 'Spool bookmark',
  'rounds': [
    {'guest': 'I brought a jar of pine needle tea.', 'host': 'Put it by the window; it can catch the last bit of sun there.'},
    {'guest': 'Did you use the old kite spool as a coaster?', 'host': 'There is a piece left; I will make you a spool bookmark.'},
  ],
};
const _last = {
  'reportForGuestOwner': ['I put the pine needle tea on the windowsill where he dries his line.', 'The spool bookmark he gave me still has a small loop of kite string around it.', 'When I got back, I clipped it to the page I had not finished last time.'],
  'reportForHostOwner': ['When I left, that jar of tea was still sunning.', 'If the wind picks up this afternoon, remember to weigh the spool down with a stone.'],
};

const _invalidUtf16Dialogue =
    r'{"guestGift":"mint tea","hostGift":"bookmark",'
    r'"rounds":[{"guest":"REJECTED_UTF16\ud800","host":"Come in."}]}';
const _invalidUtf16Reports =
    r'{"reportForGuestOwner":["REJECTED_UTF16\udc00"],"reportForHostOwner":["The tea is on the sill."]}';

SocialModel _script(List<Object> replies, List<String> inputs) =>
    ({required system, required input, required maxTokens, cancelled}) async {
      inputs.add(input);
      return jsonEncode(replies[inputs.length - 1]);
    };

void main() {
  test('one dialogue and one postcard preserve turn order and the exchanged objects', () async {
    final inputs = <String>[];
    final visit = await DiplomaticRunner(
      _script([_first, _last], inputs),
      () => 'en',
    ).run(guest: _guest, host: _host, gift: VisitGift.tea);
    expect(inputs, hasLength(2));
    expect(visit.transcript.map((line) => (line.speaker, line.text)), [
      for (final round in _first['rounds'] as List<Map<String, String>>) ...[
        (VisitSpeaker.guest, round['guest']),
        (VisitSpeaker.host, round['host']),
      ],
    ]);
    expect(visit.guestGift, 'Pine needle tea');
    expect(visit.hostGift, 'Spool bookmark');
    expect(visit.reportForGuestOwner, 'I put the pine needle tea on the windowsill where he dries his line. The spool bookmark he gave me still has a small loop of kite string around it. When I got back, I clipped it to the page I had not finished last time.');
    expect(visit.reportForHostOwner, 'When I left, that jar of tea was still sunning. If the wind picks up this afternoon, remember to weigh the spool down with a stone.');
  });

  test('a neighbor named Aiko remains ordinary prose in the homecoming report', () async {
    const dialogue = {
      'guestGift': 'Pine needle tea',
      'hostGift': 'Blue-thread coaster',
      'rounds': [
        {'guest': 'I brought pine needle tea. Is that blue-rimmed cup by the window still there?', 'host': 'It is, I just dried it. Put the tea beside the cup first.'},
        {'guest': 'Did you sew this ring of blue thread under the cup?', 'host': 'I mended it last night. Take this blue-thread coaster back with you.'},
      ],
    };
    const reports = {
      'reportForGuestOwner': ['As Aiko’s neighbor, I remember that cup by her window.', 'I put the pine needle tea beside the cup, and she gave me the blue-thread coaster.', 'When I got home, I put the coaster under my own teacup.'],
      'reportForHostOwner': ['I put the pine needle tea by the window; there was still a glint of water on the rim.', 'Thanks for the blue-thread coaster; next time I will bring my cup and try it.'],
    };
    final budgets = <int>[];
    final visit =
        await DiplomaticRunner(({required system, required input, required maxTokens, cancelled}) async {
          budgets.add(maxTokens);
          return jsonEncode(maxTokens == 1800 ? dialogue : reports);
        }, () => 'zh_CN').run(
          guest: _guest.copyWith(publicPersona: 'Loves drinking plain tea and often walks along the fence.'),
          host: _host.copyWith(fishName: 'Aiko', publicPersona: 'Keeps a blue-rimmed cup by the window and often brews tea for neighbors.'),
          gift: VisitGift.tea,
        );
    expect(budgets, [1800, 1000]);
    expect(visit.reportForGuestOwner, reports['reportForGuestOwner']!.join());
    expect(visit.reportForHostOwner, reports['reportForHostOwner']!.join());
  });

  test('a full visit has eight lines and clips whole grapheme clusters before summarizing', () async {
    const step = '👩🏽‍🌾';
    final long = step * 121;
    final pair = {'guest': long, 'host': 'One more step.'};
    final inputs = <String>[];
    final runner = DiplomaticRunner(
      _script([
        {..._first, 'rounds': List.filled(4, pair)},
        _last,
      ], inputs),
      () => 'zh',
    );
    final visit = await runner.run(guest: _guest, host: _host, gift: VisitGift.tea);
    expect(visit.transcript, hasLength(8));
    expect(visit.transcript.first.text, step * 120);
    expect(inputs.last, contains(step * 120));
    expect(inputs.last, isNot(contains(long)));
  });

  test('relaxed visit responses keep usable prose and the first four pairs', () async {
    const hello = '打扰啦，我带了桂花茶。\n外面刚下过雨。';
    const goodbye = '伞落在门边了。\n我明天再来';
    const pair = {'guest': hello, 'host': 'Come on, the ground is still very slippery.'};
    for (final (gift, count, home, postcard) in [
      (VisitGift.none, 5, ['  ', goodbye], ['First photo.', 'Second photo.', 'Third photo.', 'Fourth photo.']),
      (VisitGift.tea, 1, ['One.', 'Two.', 'Three.', 'Four.', 'Five.'], [goodbye]),
    ]) {
      final inputs = <String>[];
      final kept = count > 4 ? 4 : count;
      final visit = await DiplomaticRunner(
        _script([
          {
            ..._first,
            'rounds': [
              for (var i = 0; i < kept; i++) pair,
              if (count > 4) {'guest': 'Fifth round.', 'host': 'Time to go.'},
            ],
          },
          {'reportForGuestOwner': home, 'reportForHostOwner': postcard},
        ], inputs),
        () => 'zh',
      ).run(guest: _guest, host: _host, gift: gift);
      expect(inputs, hasLength(2));
      expect(inputs.last, isNot(contains('Fifth round')));
      expect(visit.transcript.map((l) => (l.speaker, l.text)), [
        for (var i = 0; i < kept; i++) ...[
          (VisitSpeaker.guest, hello.replaceAll('\n', ' ')),
          (VisitSpeaker.host, pair['host']),
        ],
      ]);
      expect(visit.guestGift, gift == VisitGift.none ? 'Empty-handed' : _first['guestGift']);
      expect(visit.hostGift, _first['hostGift']);
      expect(
        visit.reportForGuestOwner,
        home.take(4).where((item) => item.trim().isNotEmpty).join().replaceAll('\n', ' '),
      );
      expect(visit.reportForHostOwner, postcard.take(3).join().replaceAll('\n', ' '));
    }
  });

  test('unusable text twice in the same stage is a visit failure', () async {
    for (final (locale, line, note) in [
      ('zh', 'As an AI, I cannot drink tea with you.', 'My owner asked me to visit.'),
      ('zh', 'As an AI I cannot drink tea with you.', 'As an AI assistant, I cannot drink tea for you.'),
      (
        'en',
        'My owner sent me to visit, and I completed the interaction as requested.',
        'I was sent by my owner to visit.',
      ),
      ('en', 'As a large language model, I cannot drink tea.', 'I am an AI assistant, so I cannot accept gifts.'),
      ('zh', 'As a language model, I cannot accept this gift.', 'I am an AI assistant and cannot drink tea.'),
    ]) {
      final badDialogue = {
        ..._first,
        'rounds': [
          {'guest': line, 'host': '…'},
        ],
      };
      final badReport = {
        ..._last,
        'reportForHostOwner': [note],
      };
      for (final replies in [
        [badDialogue, badDialogue],
        [_first, badReport, badReport],
      ]) {
        final inputs = <String>[];
        final runner = DiplomaticRunner(_script(replies, inputs), () => locale);
        await expectLater(
          runner.run(guest: _guest, host: _host, gift: VisitGift.tea),
          throwsA(isA<SocialException>().having((e) => e.failure, 'failure', SocialFailure.visitFailed)),
        );
        expect(inputs, hasLength(replies.length));
      }
    }
  });

  test('model identity introductions regenerate only the affected visit stage', () async {
    for (final (locale, text) in [
      ('en', 'As a large language model, I cannot drink tea.'),
      ('en', 'I am an AI assistant, so I cannot accept gifts.'),
      ('zh', 'As a language model, I cannot accept this gift.'),
      ('zh', 'I am an AI assistant and cannot drink tea.'),
    ]) {
      final budgets = <int>[];
      final inputs = <String>[];
      final runner = DiplomaticRunner(({required system, required input, required maxTokens, cancelled}) async {
        final retry = budgets.contains(maxTokens);
        budgets.add(maxTokens);
        inputs.add(input);
        return jsonEncode(switch (maxTokens) {
          1800 =>
            retry
                ? _first
                : {
                    ..._first,
                    'rounds': [
                      {'guest': text, 'host': 'Sit down and have some tea.'},
                    ],
                  },
          _ =>
            retry
                ? _last
                : {
                    ..._last,
                    'reportForGuestOwner': [text],
                  },
        });
      }, () => locale);
      final visit = await runner.run(guest: _guest, host: _host, gift: VisitGift.tea);
      expect(budgets, [1800, 1800, 1000, 1000]);
      expect(visit.transcript.first.text, 'I brought a jar of pine needle tea.');
      expect(visit.reportForGuestOwner, (_last['reportForGuestOwner'] as List).join(locale == 'en' ? ' ' : ''));
      expect(inputs.every((input) => !input.contains(text)), isTrue);
    }
  });

  test('dialogue and reports repair lone surrogates without retrying either stage', () async {
    const spoken = 'Cafe\u0301 tea is warm. 👩🏽‍🌾';
    final dialogue = jsonEncode({
      'guestGift': 'cafe\u0301 tea',
      'hostGift': 'paper crane ❤️',
      'rounds': [
        {'guest': spoken, 'host': 'The cups are on the windowsill.'},
      ],
    });
    final reports = jsonEncode({
      'reportForGuestOwner': [spoken, '', '', '', jsonDecode(r'"\ud800"')],
      'reportForHostOwner': ['The cups are drying.', '', '', jsonDecode(r'"\udc00"')],
    });
    for (final (first, last, text, gift, hostReport) in [
      (_invalidUtf16Dialogue, _invalidUtf16Reports, 'REJECTED_UTF16\uFFFD', 'mint tea', 'The tea is on the sill.'),
      (dialogue, reports, spoken, 'cafe\u0301 tea', 'The cups are drying.'),
    ]) {
      final budgets = <int>[];
      final visit = await DiplomaticRunner(({required system, required input, required maxTokens, cancelled}) async {
        budgets.add(maxTokens);
        return maxTokens == 1800 ? first : last;
      }, () => 'en').run(guest: _guest, host: _host, gift: VisitGift.tea);
      expect(budgets, [1800, 1000]);
      expect(visit.transcript.first.text, text);
      expect(visit.guestGift, gift);
      expect(visit.reportForGuestOwner, text);
      expect(visit.reportForHostOwner, hostReport);
      for (final shown in [
        ...visit.transcript.map((line) => line.text),
        visit.guestGift,
        visit.hostGift,
        visit.reportForGuestOwner,
        visit.reportForHostOwner,
      ]) {
        final paragraph = (ui.ParagraphBuilder(ui.ParagraphStyle())..addText(shown)).build();
        paragraph.dispose();
      }
    }
  });

  test('names, model boats, occupations and quoted introductions remain ordinary text', () {
    for (final text in [
      'As Aiko’s neighbor, I remember that cup by her window.',
      'I am AIris, the neighbor who mends kites.',
      'I brought a model boat with a blue sail.',
      'I train AI assistants, and I brought a paper boat.',
      'My cousin, a language model researcher, also likes origami.',
      'The label reads “I am an AI assistant,” and the toy boat still floats.',
      'The letter says the phrase as a language model, and I folded these words inside.',
      '“As a large language model,” read the label on the toy boat.',
    ]) {
      expect(visitText(text, 120), text);
    }
  });

  test('dialogue can use a pronoun while the exchange retains its original labels', () async {
    final inputs = <String>[];
    final runner = DiplomaticRunner(
      _script([
        {
          ..._first,
          'rounds': [
            {'guest': 'This packet is roasted with pine needles.', 'host': 'Take it and clip it to the same page as last time.'},
          ],
        },
        {..._last, 'guestGift': 'Orange peel tea', 'hostGift': 'Small pottery bell'},
      ], inputs),
      () => 'zh',
    );
    final visit = await runner.run(guest: _guest, host: _host, gift: VisitGift.tea);
    expect(visit.guestGift, 'Pine needle tea');
    expect(visit.hostGift, 'Spool bookmark');
    expect(visit.transcript.last.text, 'Take it and clip it to the same page as last time.');
    expect(inputs.last, contains('Pine needle tea'));
    expect(inputs.last, contains('Spool bookmark'));
  });

  test('English corrections keep a multi-sentence memory and a short postcard about a past journey', () async {
    const memory = 'My owner sent me to Paris last spring. I still have the ticket.';
    const postcard = 'I was sent by my owner to the fish market last week.';
    final inputs = <String>[];
    Map<String, Object> dialogue(String guest) => {
      'guestGift': '',
      'hostGift': 'kite spool',
      'rounds': [
        {'guest': guest, 'host': 'I asked my owner to mend that spool.'},
      ],
    };
    final runner = DiplomaticRunner(
      _script([
        dialogue('My owner told me to come over.'),
        dialogue(memory),
        {
          'reportForGuestOwner': ['My owner asked me to see you.'],
          'reportForHostOwner': [postcard],
        },
        {
          'reportForGuestOwner': ['I came to Mrs. Reed with empty fins.', 'It was raining.'],
          'reportForHostOwner': [postcard],
        },
      ], inputs),
      () => 'en',
    );
    final visit = await runner.run(guest: _guest, host: _host, gift: VisitGift.none);
    expect(inputs, hasLength(4));
    expect(visit.guestGift, 'Empty-handed');
    expect(visit.hostGift, 'kite spool');
    expect(visit.transcript.first.text, memory);
    expect(visit.transcript.last.text, 'I asked my owner to mend that spool.');
    expect(visit.reportForGuestOwner, 'I came to Mrs. Reed with empty fins. It was raining.');
    expect(visit.reportForHostOwner, postcard);
  });

  test('non-Chinese locales ask the model for the active language and avoid Chinese empty-handed label', () async {
    for (final (code, expectedName) in const [
      ('ja', 'Japanese'),
      ('ru', 'Russian'),
      ('es', 'Spanish'),
      ('ko', 'Korean'),
    ]) {
      final systems = <String>[];
      final runner = DiplomaticRunner(({required system, required input, required maxTokens, cancelled}) async {
        systems.add(system);
        return jsonEncode(systems.length == 1 ? _first : _last);
      }, () => code);
      final visit = await runner.run(guest: _guest, host: _host, gift: VisitGift.none);
      expect(systems.first, contains('Write all dialogue, reports and gift names in $expectedName.'), reason: code);
      expect(visit.guestGift, 'Empty-handed', reason: code);
    }
  });
}
