import 'package:dsh_app/companion/companion_moves.dart';
import 'package:dsh_app/companion/companion_reply.dart';
import 'package:dsh_app/companion/companion_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Names the way her own model (and others like it) ships them.
const _info = CompanionModelInfo(
  expressions: ['04 Blushing', '03 Scowl', '05 》《', '11 Hide tail', '13 Watermark removed', '01 Mouth shape switch', '02 3m'],
  motions: ['Idle_1', 'TapBody', 'Wave'],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a readable name: no folder, no extension, no numbering', () {
    expect(companionMoveLabel('04 Blushing'), 'Blushing');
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
      expect(ai('11 Hide tail'), isFalse);
      expect(ai('13 Watermark removed'), isFalse);
      expect(ai('01 Mouth shape switch'), isFalse);
      expect(ai('Idle_1'), isFalse);
      expect(ai('05 》《'), isFalse);
      expect(ai('02 3m'), isFalse);
    });

    test('a name one of her own marks answers to stays hers', () {
      // Blush and Wave are allowed, but her Blush and Wave carry her pose too.
      expect(ai('04 Blushing'), isTrue);
      expect(moves.emotionLabels, {'Scowl': '03 Scowl'});
      expect(moves.actionLabels, {'TapBody': 'TapBody'});
      final rules = moves.rules()!;
      expect(rules, contains('[Emoji:Scowl]'));
      expect(rules, contains('[Action:TapBody]'));
      expect(rules, isNot(contains('Blush')));
      expect(rules, isNot(contains('Wave')));
      expect(rules, isNot(contains('tail')));
    });
  });

  test('what the person changed wins, and survives a round trip', () {
    final saved = {
      'e:04 Blushing': {'label': 'red cheeks', 'ai': true},
      'm:TapBody': {'ai': false},
      'e:05 》《': {'label': '  ', 'ai': true},
    };
    final moves = CompanionMoves.from(_info, saved);
    expect(moves.emotionLabels, {'red cheeks': '04 Blushing', 'Scowl': '03 Scowl', '》《': '05 》《'});
    expect(moves.actionLabels, isEmpty);
    expect(moves.rules(), isNot(contains('[Action:')));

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
    expect(CompanionMoves.from(const CompanionModelInfo(expressions: ['11 Hide tail']), const {}).rules(), isNull);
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
      '[emotion:scowl] Hmph. [action:pat][emotion:blushing]',
      emotions: const {'scowl': '03 Scowl', 'blush': '04 Blushing'},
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
    expect(persona.indexOf('[Action:TapBody]'), greaterThan(persona.indexOf('[表情:开心]')));
    expect(persona, contains('no tools are needed'));
    expect(persona.indexOf('no tools are needed'), greaterThan(persona.indexOf('[Action:TapBody]')));
    final withTools = companionPersona(moves: rules, tools: true);
    expect(withTools, isNot(contains('no tools are needed')));
    expect(withTools.indexOf('use the tools you have'), greaterThan(withTools.indexOf('[Action:TapBody]')));
    expect(companionPersona(moves: '  '), companionPersonaCore);
  });

  test('two moves of a kind never answer to one label, renamed or not', () {
    final moves = CompanionMoves.from(
      const CompanionModelInfo(expressions: ['01 Star eyes.exp3.json', '02 Star eyes.exp3.json', 'Spin around']),
      const {},
    );
    expect(moves.expressions.map((m) => m.label), ['Star eyes', 'Star eyes 2', 'Spin around']);
    expect(moves.emotionLabels, {'Star eyes': '01 Star eyes.exp3.json', 'Star eyes 2': '02 Star eyes.exp3.json', 'Spin around': 'Spin around'});
    final renamed = moves.replaced(moves.expressions.last.copyWith(label: 'Star eyes'));
    expect(renamed.expressions.last.label, 'Star eyes 3');
  });

  test('the AI may write exactly what it was told: the first 24, labels a mark can carry', () {
    final many = [for (var i = 0; i < 30; i++) '表情$i号'];
    final moves = CompanionMoves.from(
      CompanionModelInfo(expressions: [...many, 'A very very very very very very very very very very very very very very very long name ahhhh']),
      const {},
    );
    expect(moves.emotionLabels.keys, hasLength(CompanionMoves.most));
    expect(moves.emotionLabels.keys, isNot(contains('表情29号')));
    expect(moves.rules(), isNot(contains('表情29号')));
  });

  test('her own marks parse whatever the case, and up to 40 characters', () {
    final labels = {'TapBody': 'TapBody', 'wobble around, spin once, then wave': 'Long'};
    expect(parseCompanionReply('[action:tapbody] Okay.', actions: labels).marks.single.name, 'TapBody');
    expect(parseCompanionReply('[action:wobble around, spin once, then wave]', actions: labels).marks.single.name, 'Long');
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
