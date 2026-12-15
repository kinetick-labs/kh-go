import 'package:dsh_app/companion/companion_reply.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseCompanionReply', () {
    test('holds a split surrogate pair and repairs an unfinished final reply', () {
      final reader = CompanionReplyStream();
      const raw = 'A\uD83D';
      final held = reader.read(raw, streaming: true);
      expect(held.words, 'A');
      expect(held.wordRangesFrom(1, 2), isEmpty);
      expect(reader.read(raw, streaming: false).words, 'A\uFFFD');
      expect(reader.read(raw, streaming: true).words, 'A');
      final joined = reader.read('$raw\uDE42', streaming: true);
      expect(joined.words, 'A🙂');
      expect(joined.wordRangesFrom(1, 3), [(start: 1, end: 3)]);
      expect(held.wordRangesFrom(1, 2), isEmpty);
      expect(reader.read('B\uDE42', streaming: false).words, 'B\uFFFD');
    });

    test('display repairs survive later appends without changing source ranges', () {
      for (final (raw, shown) in [
        ('A\uD83Dx', 'A\uFFFDx'),
        ('A\uDE42x', 'A\uFFFDx'),
        ('A\uD83D\uD83Dx', 'A\uFFFD\uFFFDx'),
        ('A🙂e\u0301\u200B', 'A🙂e\u0301\u200B'),
      ]) {
        final reader = CompanionReplyStream();
        final first = reader.read(raw, streaming: true);
        expect(first.words, shown);
        expect(parseCompanionReply(raw).words, shown);
        expect(reader.read('$raw!', streaming: true).words, '$shown!');
        for (var i = 0; i < raw.length; i++) {
          expect(first.wordRangesFrom(i, i + 1), [(start: i, end: i + 1)]);
        }
        expect(first.wordRangesFrom(raw.length, raw.length + 1), isEmpty);
      }
    });

    test('held surrogates keep their ranges across hidden marks and spaces', () {
      final reader = CompanionReplyStream();
      const raw = 'A\uD83D[action:nod]';
      final held = reader.read(raw, streaming: true);
      expect(held.words, 'A');
      expect(held.marks, const [CompanionMark(CompanionMarkKind.action, 'nod')]);
      final joined = reader.read('$raw\uDE42', streaming: true);
      expect(joined.words, 'A🙂');
      expect(joined.wordRangesFrom(1, 2), [(start: 1, end: 2)]);
      expect(joined.wordRangesFrom(2, raw.length), isEmpty);
      expect(joined.wordRangesFrom(raw.length, raw.length + 1), [(start: 2, end: 3)]);
      expect(parseCompanionReply('A\uD83D [Emotion:', streaming: true).words, 'A\uFFFD');
    });

    test('takes marks out of the words, in order', () {
      const raw = '[emotion:happy]Today is good.[action:nod]And you?';
      final reply = parseCompanionReply(raw);
      expect(reply.words, 'Today is good.And you?');
      expect(reply.marks, const [
        CompanionMark(CompanionMarkKind.emotion, 'happy'),
        CompanionMark(CompanionMarkKind.action, 'nod'),
      ]);
      final boundary = raw.indexOf('[action');
      expect(reply.wordRangesFrom(0, boundary), [
        (start: 0, end: 5),
        (start: 6, end: 8),
        (start: 9, end: 14),
      ]);
      expect(reply.wordRangesFrom(boundary, raw.length), [
        (start: 14, end: 17),
        (start: 18, end: 22),
      ]);
      expect(reply.wordRangesFrom(0, raw.indexOf('Today')), isEmpty);

      // The complete bubble parser, not an independent parse of each source,
      // decides whether a mark crossing a source boundary contributes words.
      const first = '[emotion:';
      const second = 'happy] Yeah🙂\t ';
      const third = '[Action: nod]\nDone.';
      const combined = '$first\n$second\n$third';
      final joined = parseCompanionReply(combined);
      expect(joined.words, 'Yeah🙂 \n\nDone.');
      expect(joined.marks, reply.marks);
      expect(joined.wordRangesFrom(0, first.length), isEmpty);
      final secondStart = first.length + 1;
      expect(joined.wordRangesFrom(secondStart, secondStart + second.length), [(start: 0, end: 'Yeah🙂'.length)]);
      final thirdStart = secondStart + second.length + 1;
      expect(joined.wordRangesFrom(thirdStart, combined.length), [
        (start: joined.words.indexOf('Done.'), end: joined.words.length),
      ]);
    });

    test('a trimmed hard break survives stream parsing and held stage marks', () {
      for (final ending in ['\n', '\r\n', '\v', '\f', '\u2028', '\u2029', ' ', '\t', '\r', '\u0085']) {
        final hard = ['\n', '\r\n', '\v', '\f', '\u2028', '\u2029'].contains(ending);
        final reader = CompanionReplyStream();
        for (final tail in ['', ending, '$ending[action:nod]', '$ending[action:nod][emotion:']) {
          final raw = 'Night voyage$tail';
          final full = parseCompanionReply(raw, streaming: true);
          final read = reader.read(raw, streaming: true);
          expect(read.words, full.words);
          expect(read.endsHardLine, hard && tail.isNotEmpty, reason: raw);
          expect(read.endsHardLine, full.endsHardLine);
          expect(read.wordRangesFrom(0, 2), [(start: 0, end: 2)]);
        }
        expect(reader.read('Night voyage $ending docks', streaming: true).endsHardLine, isFalse);
      }
    });

    test('takes the variants models actually write', () {
      expect(parseCompanionReply(' [Emotion: shy] Yeah').marks.single.name, 'shy');
      expect(parseCompanionReply('[emotion: sad ] Yeah').marks.single.name, 'sad');
      expect(parseCompanionReply('[emotion:Happy] hi').marks.single.name, 'happy');
      expect(parseCompanionReply('[ACTION:wave] hi').marks.single.name, 'wave');
    });

    test('an unknown name still disappears from the words', () {
      const raw = '[emotion:eye roll] Never mind.';
      final reply = parseCompanionReply(raw);
      expect(reply.words, 'Never mind.');
      expect(reply.marks, isEmpty);
      expect(reply.wordRangesFrom(0, raw.indexOf('Never mind')), isEmpty);
      expect(reply.wordRangesFrom(raw.indexOf('Never mind'), raw.length), [
        (start: 0, end: 5),
        (start: 6, end: 11),
      ]);
      const blank = '[Emotion:happy]\n \t ';
      expect(parseCompanionReply(blank).wordRangesFrom(0, blank.length), isEmpty);
      expect(parseCompanionReply('').wordRangesFrom(0, 0), isEmpty);
    });

    test('leaves brackets that are not marks alone', () {
      expect(parseCompanionReply('See [here] and [1:2]').words, 'See [here] and [1:2]');
      expect(parseCompanionReply('Array a[0]').words, 'Array a[0]');
    });

    test('holds back a mark still arriving, only while streaming', () {
      for (final partial in ['Hello[', 'Hello[emotio', 'Hello [Emotion', 'Hello [emotion:', 'Hello[emoti: ha', 'Hello [action: no', 'Hello[emot']) {
        final reply = parseCompanionReply(partial, streaming: true);
        expect(reply.words, 'Hello', reason: partial);
        expect(reply.wordRangesFrom(0, 2), [(start: 0, end: 2)], reason: partial);
        expect(reply.wordRangesFrom(5, partial.length), isEmpty, reason: partial);
      }
      expect(parseCompanionReply('Hello[emoti: ha', streaming: false).words, 'Hello[emoti: ha');
      // Not the start of a mark: shown straight away.
      expect(parseCompanionReply('Look [this', streaming: true).words, 'Look [this');
    });

    test('streamed words, moves and source ranges agree at every saved frame', () {
      final actions = {'Pat': 'TapBody'};
      final stream = CompanionReplyStream(actions: actions);
      final snapshots = <({String raw, bool streaming, CompanionReply reply})>[];
      var raw = '';
      void capture(bool streaming) {
        snapshots.add((raw: raw, streaming: streaming, reply: stream.read(raw, streaming: streaming)));
      }

      for (final piece in [
        'A',
        ' [action:nod]',
        'B',
        '[Emo',
        '[action: pat]',
        'tion:',
        'not',
        '】',
        '【EmOtIoN',
        ' ' * 80,
        ':',
        'Happy',
        '\t' * 80,
        ']',
        '  ',
        'C\t',
        'D\n',
        '[action:',
        '\n',
        'Pat pat] ',
        String.fromCharCode(0xd83d),
        String.fromCharCode(0xde42),
        ' [Act',
      ]) {
        raw += piece;
        capture(true);
      }
      capture(false);
      capture(true);

      // Frame acknowledgements can outlive the notification that created them.
      for (final snapshot in snapshots) {
        final expected = parseCompanionReply(snapshot.raw, streaming: snapshot.streaming, actions: actions);
        expect(snapshot.reply.words, expected.words);
        expect(snapshot.reply.marks, expected.marks);
        for (var i = 0; i < snapshot.raw.length; i++) {
          expect(snapshot.reply.wordRangesFrom(i, i + 1), expected.wordRangesFrom(i, i + 1));
        }
      }
    });

    test('a final text that rewrites the streamed start is read afresh', () {
      final stream = CompanionReplyStream();
      expect(stream.read('B first', streaming: true).words, 'B first');
      final sealed = stream.read('[action:nod]B', streaming: false);
      final expected = parseCompanionReply('[action:nod]B');
      expect(sealed.words, expected.words);
      expect(sealed.marks, expected.marks);
      for (var i = 0; i < 8; i++) {
        expect(sealed.wordRangesFrom(i, i + 1), expected.wordRangesFrom(i, i + 1));
      }
    });

    test('the same text gives the same marks on every streaming update', () {
      const text = '[Emotion: happy] Hello [Action: wave], today';
      final seen = <CompanionMark>[];
      for (var i = 1; i <= text.length; i++) {
        final reply = parseCompanionReply(text.substring(0, i), streaming: true);
        expect(reply.words, isNot(contains('[')), reason: text.substring(0, i));
        seen
          ..clear()
          ..addAll(reply.marks);
      }
      expect(seen.map((m) => m.name), ['happy', 'wave']);
    });
  });

  group('companionAside', () {
    test('says the time and what just happened', () {
      expect(
        companionAside(now: DateTime(2026, 11, 6, 9, 5), notes: const ['The other person just patted your head']),
        '〔11月6日 x 09:05，The other person just patted your head〕',
      );
    });

    test('nothing to say, no aside', () {
      expect(companionAside(), isNull);
    });
  });

  group('companionSaidText', () {
    const aside = '〔11月8日 周日 13:20，The other person just patted your head〕';

    test('what the person typed, without what the page put in front', () {
      expect(companionSaidText('$aside\nSo tired today'), 'So tired today');
      expect(
        companionSaidText(
          ['(Your current name is "Xiaojing"; the other person gave it to you. Use this name when referring to yourself.)', '(The other party changed your settings. From now on, follow this:\nTalk more)', aside, 'First line\nSecond line'].join('\n'),
        ),
        'First line\nSecond line',
      );
    });

    test('a message without an aside is all theirs, brackets and all', () {
      expect(companionSaidText('〔laughs〕Good morning'), '〔laughs〕Good morning');
      expect(companionSaidText('(quietly) Are you there?'), '(quietly) Are you there?');
    });
  });

  group('companionGreeting', () {
    final evening = DateTime(2026, 11, 6, 21);

    test('first time', () {
      expect(companionGreeting(evening, null), CompanionGreeting.firstTime);
    });

    test('just left', () {
      expect(companionGreeting(evening, evening.subtract(const Duration(minutes: 5))), CompanionGreeting.justNow);
    });

    test('follows the clock', () {
      final before = DateTime(2026, 11, 5, 21);
      expect(companionGreeting(DateTime(2026, 11, 6, 8), before), CompanionGreeting.morning);
      expect(companionGreeting(DateTime(2026, 11, 6, 12), before), CompanionGreeting.noon);
      expect(companionGreeting(DateTime(2026, 11, 6, 15), before), CompanionGreeting.afternoon);
      expect(companionGreeting(evening, before), CompanionGreeting.evening);
      expect(companionGreeting(DateTime(2026, 11, 6, 2), before), CompanionGreeting.lateNight);
      expect(companionGreeting(DateTime(2026, 11, 6, 23, 30), before), CompanionGreeting.lateNight);
    });

    test('a long time away is news, whatever the hour', () {
      expect(companionGreeting(evening, evening.subtract(const Duration(days: 4))), CompanionGreeting.longAbsence);
    });
  });

  test('a note with a line break keeps the aside on one line', () {
    final aside = companionAside(now: DateTime(2026, 11, 8, 9, 0), notes: const [' "Tidy\nphotos"  finished over there'])!;
    expect(aside, isNot(contains('\n')));
    expect(aside, contains('Tidy photos'));
    expect(companionSaidText('〔11月8日 周日 09:00，the note〕\nYou there?'), 'You there?');
  });
}
