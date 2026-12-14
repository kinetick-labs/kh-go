import 'package:dsh_app/companion/companion_moves.dart';
import 'package:dsh_app/companion/companion_reply.dart';
import 'package:dsh_app/companion/companion_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Names the way her own model (and others like it) ships them.
const _info = CompanionModelInfo(
  expressions: ['04 Blush', '03 Scowl', '05 》《', '11 Tail disappears', '13 Watermark removed', '01 Mouth shape switch', '02 3 mouths'],
  motions: ['Idle_1', 'TapBody', 'Wave'],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a readable name: no folder, no extension, no numbering', () {
    expect(companionMoveLabel('04 Blush'), 'blush');
    expect(companionMoveLabel('expressions/F01.exp3.json'), 'F01');
    expect(companionMoveLabel('motions/02_tap_body.motion3.json'), 'tap_body');
    expect(companionMoveLabel('TapBody'), 'TapBody');
    // Nothing left after the numbering: keep what there was.
    expect(companionMoveLabel('07'), '07');
  });

  test('what the stage reports, with anything odd left out', () {
    final info = CompanionModelInfo.fromMessage({
      'expressions': ['04 Blush', 3, '', null],
      'motions': 'Wave',
    });
    expect(info.expressions, ['04 Blush']);
    expect(info.motions, isEmpty);
  });

  group('offered to the AI by default', () {
    final moves = CompanionMoves.from(_info, const {});
    bool ai(String raw) => [...moves.expressions, ...moves.motions].firstWhere((m) => m.raw == raw).ai;

    test('feelings and gestures, not parts switched on and off, idles or glyphs', () {
      expect(ai('03 Scowl'), isTrue);
      expect(ai('TapBody'), isTrue);
      expect(ai('11 Tail disappears'), isFalse);
      expect(ai('13 Watermark removed'), isFalse);
      expect(ai('01 Mouth shape switch'), isFalse);
      expect(ai('Idle_1'), isFalse);
      expect(ai('05 》《'), isFalse);
      expect(ai('02 3 mouths'), isFalse);
    });

    test('a name one of her own marks answers to stays hers', () {
      // Blush and Wave are allowed, but her Blush and Wave carry her pose too.
      expect(ai('04 Blush'), isTrue);
      expect(moves.emotionLabels, {'scowl': '03 Scowl'});
      expect(moves.actionLabels, {'TapBody': 'TapBody'});
      final rules = moves.rules()!;
      expect(rules, contains('[expression:scowl]'));
      expect(rules, contains('[action:TapBody]'));
      expect(rules, isNot(contains('blush')));
      expect(rules, isNot(contains('Wave')));
      expect(rules, isNot(contains('tail')));
    });
  });

  test('what the person changed wins, and survives a round trip', () {
    final saved = {
      'e:04 Blush': {'label': 'red cheeks', 'ai': true},
      'm:TapBody': {'ai': false},
      'e:05 》《': {'label': '  ', 'ai': true},
    };
    final moves = CompanionMoves.from(_info, saved);
    expect(moves.emotionLabels, {'red cheeks': '04 Blush', 'scowl': '03 Scowl', '》《': '05 》《'});
    expect(moves.actionLabels, isEmpty);
    expect(moves.rules(), isNot(contains('[action:')));

    final again = CompanionMoves.from(_info, moves.toJson());
    expect(again.emotionLabels, moves.emotionLabels);
    expect(again.fingerprint, moves.fingerprint);
  });

  test('a change tells the AI again; nothing offered says nothing', () {
    final moves = CompanionMoves.from(_info, const {});
    final tap = moves.motions.firstWhere((m) => m.raw == 'TapBody');
    final quieter = moves.replaced(tap.copyWith(ai: false));
    expect(quieter.fingerprint, isNot(moves.fingerprint));
    expect(quieter.motions.firstWhere((m) => m.raw == 'TapBody').ai, isFalse);
    expect(const CompanionMoves().rules(), isNull);
    expect(CompanionMoves.from(const CompanionModelInfo(expressions: ['11 Tail disappears']), const {}).rules(), isNull);
  });

  test('kept per character, whatever its name', () async {
    final moves = CompanionMoves.from(_info, const {});
    final renamed = moves.replaced(moves.motions.firstWhere((m) => m.raw == 'TapBody').copyWith(label: 'pat'));
    await companionMovesSave('Whale Girl / 2', renamed);
    final back = CompanionMoves.from(_info, await companionMovesSaved('Whale Girl / 2'));
    expect(back.actionLabels, {'pat': 'TapBody'});
    expect(await companionMovesSaved('someone else'), isEmpty);
  });

  test('the AI writes the labels; the stage gets the raw names', () {
    final reply = parseCompanionReply(
      '[expression:scowl] Hmph. [action:pat][expression:blush]',
      emotions: const {'scowl': '03 Scowl', 'blush': '04 Blush'},
      actions: const {'pat': 'TapBody'},
    );
    expect(reply.words, 'Hmph.');
    expect(reply.marks, const [
      // The model's own, marked as such so the stage plays exactly those.
      CompanionMark(CompanionMarkKind.emotion, '03 Scowl', native: true),
      CompanionMark(CompanionMarkKind.action, 'TapBody', native: true),
      // Hers, not the model's.
      CompanionMark(CompanionMarkKind.emotion, 'shy'),
    ]);
    expect(companionMarkKnown(CompanionMarkKind.action, 'Wave'), isTrue);
    expect(companionMarkKnown(CompanionMarkKind.action, 'TapBody'), isFalse);
  });

  test('her persona lists them after her own marks', () {
    final rules = CompanionMoves.from(_info, const {}).rules();
    final persona = companionPersona(moves: rules);
    expect(persona.indexOf('[action:TapBody]'), greaterThan(persona.indexOf('[expression:happy]')));
    expect(persona, contains('No tools needed'));
    expect(persona.indexOf('No tools needed'), greaterThan(persona.indexOf('[action:TapBody]')));
    final withTools = companionPersona(moves: rules, tools: true);
    expect(withTools, isNot(contains('No tools needed')));
    expect(withTools.indexOf('Use the tools on hand directly'), greaterThan(withTools.indexOf('[action:TapBody]')));
    expect(companionPersona(moves: '  '), companionPersonaCore);
  });

  test('two moves of a kind never answer to one label, renamed or not', () {
    final moves = CompanionMoves.from(
      const CompanionModelInfo(expressions: ['01 星星眼.exp3.json', '02 星星眼.exp3.json', 'spin around']),
      const {},
    );
    expect(moves.expressions.map((m) => m.label), ['star eyes', 'star eyes 2', 'spin around']);
    expect(moves.emotionLabels, {'star eyes': '01 星星眼.exp3.json', 'star eyes 2': '02 星星眼.exp3.json', 'spin around': 'spin around'});
    final renamed = moves.replaced(moves.expressions.last.copyWith(label: 'star eyes'));
    expect(renamed.expressions.last.label, 'star eyes 3');
  });

  test('the AI may write exactly what it was told: the first 24, labels a mark can carry', () {
    final many = [for (var i = 0; i < 30; i++) '表情$i号'];
    final moves = CompanionMoves.from(
      CompanionModelInfo(expressions: [...many, 'A very very very very very very very very very very very very very very very long name ahhhh']),
      const {},
    );
    expect(moves.emotionLabels.keys, hasLength(CompanionMoves.most));
    expect(moves.emotionLabels.keys, isNot(contains('Expression No. 29')));
    expect(moves.rules(), isNot(contains('Expression No. 29')));
  });

  test('her own marks parse whatever the case, and up to 40 characters', () {
    final labels = {'TapBody': 'TapBody', 'wobble around, spin once, then jump up, come down, and wave': 'Long'};
    expect(parseCompanionReply('[action:tapbody] Okay.', actions: labels).marks.single.name, 'TapBody');
    expect(parseCompanionReply('[action:wobble around, spin once, then jump up, come down, and wave]', actions: labels).marks.single.name, 'Long');
    expect(companionMarkLabelFits('x' * 41), isFalse);
    expect(companionMarkLabelFits('a]b'), isFalse);
  });

  test('a numbered label still fits in a mark', () {
    final long = 'Okay' * 40;
    final moves = CompanionMoves.from(CompanionModelInfo(expressions: ['a/$long', 'b/$long']), const {});
    final second = moves.expressions.last.label;
    expect(second, endsWith(' 2'));
    expect(second.length, lessThanOrEqualTo(40));
    expect(companionMarkLabelFits(second), isTrue);
  });
}
