import 'dart:async';

import 'package:dsh_app/companion/companion_agent.dart';
import 'package:dsh_app/companion/companion_mind.dart';
import 'package:dsh_app/companion/companion_screen_observer.dart';
import 'package:dsh_app/companion/companion_screen_pace.dart';
import 'package:dsh_app/notify/chat_alerts.dart' show companionHostKey;
import 'package:dsh_app/state/connection_state.dart' show HostConnection;
import 'package:dsh_app/state/hosts_state.dart' show HostRef;
import 'package:dsh_app/state/models_state.dart';
import 'package:dsh_app/state/read_list_identity.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

// These exercise the real local policy with explicit display/user events.
// They do not assert a real overlay acknowledgement, model call, or device capture.
CompanionScreenReading reading({
  double salience = .9,
  bool busy = false,
  String scene = 'other',
  String quip = 'This move is solid',
}) =>
    CompanionScreenReading(scene: scene, mood: 'calm', salience: salience, busy: busy, quip: quip, emotion: 'neutral');

void main() {
  test('screen speech repairs isolated surrogates and preserves complete characters', () {
    const input = 'The whale 🐋\uD800 [emotion:happy]set sail\uDC00.';
    const spoken = 'The whale 🐋� set sail�.';
    expect(companionScreenLineWords(input), spoken);
    expect(companionScreenLineWords(spoken), spoken);
  });

  test('glances follow the chosen frequency; only quiet backs off, and a newer user reply resets it', () {
    final beforeAnyScreenLine = CompanionScreenPace()
      ..cheapStarted(0)
      ..userSpoke(1000);
    expect(beforeAnyScreenLine.cheapDue(15999), isFalse);
    expect(
      beforeAnyScreenLine.cheapDue(16000),
      isTrue,
      reason: 'any recent real user reply applies, without a prior screen line',
    );
    beforeAnyScreenLine.cheapStarted(120000);
    expect(beforeAnyScreenLine.cheapDue(136000), isFalse, reason: 'the recent-user factor expires after two minutes');
    expect(beforeAnyScreenLine.cheapDue(140000), isTrue);
    final pace = CompanionScreenPace()..frequency = 'quiet';
    expect(pace.cheapDue(1000), isTrue);
    pace.cheapStarted(1000);
    expect(pace.unanswered, 0);
    expect(pace.cheapDue(60999), isFalse);
    expect(pace.cheapDue(61000), isTrue);
    pace.shown(1000, reading(), quip: true);
    pace.shown(2000, reading(), quip: true);
    expect(pace.unanswered, 2);
    expect(pace.cheapDue(75999), isFalse);
    expect(pace.cheapDue(76000), isTrue);
    for (final at in [3000, 4000, 5000, 6000]) {
      pace.shown(at, reading(), quip: true);
    }
    expect(pace.cheapDue(120999), isFalse);
    expect(pace.cheapDue(121000), isTrue, reason: 'unanswered lines slow her to twice at most');
    pace.frequency = 'live';
    expect(pace.cheapDue(5999), isFalse);
    expect(pace.cheapDue(6000), isTrue, reason: 'only quiet backs off');
    pace.frequency = 'quiet';
    pace.userSpoke(7000);
    expect(pace.unanswered, 0);
    pace.cheapStarted(7000);
    expect(pace.cheapDue(54999), isFalse);
    expect(pace.cheapDue(55000), isTrue, reason: 'recent genuine reply applies the 0.8 factor');
    pace.shown(8000, reading(), quip: true);
    pace.userSpoke(7000);
    expect(pace.unanswered, 1, reason: 'the same old user timestamp is not a new reply');
  });

  test('asides need an empty high-salience quip or a recent reply, with the existing timing and busy limits', () {
    final pace = CompanionScreenPace();
    expect(pace.seriousDue(100000, reading(), userBusy: false), isFalse,
      reason: 'a ready quip needs no second model request');
    expect(pace.seriousDue(100000, reading(quip: '', salience: .84), userBusy: false), isFalse);
    expect(pace.seriousDue(100000, reading(quip: '', salience: .85), userBusy: true), isTrue);
    expect(pace.waitsForIdle(reading(salience: .8)), isTrue);
    pace.userSpoke(100000);
    expect(pace.seriousDue(99999, reading(quip: '', salience: 1), userBusy: false), isFalse);
    expect(pace.seriousDue(102999, reading(salience: 1), userBusy: false), isFalse);
    expect(pace.seriousDue(103000, reading(salience: .69), userBusy: false), isFalse);
    expect(pace.seriousDue(103000, reading(salience: .7), userBusy: false), isTrue);
    expect(pace.seriousDue(103000, reading(salience: .84), userBusy: true), isFalse);
    expect(pace.seriousDue(103000, reading(salience: .85), userBusy: true), isTrue);
    expect(pace.seriousDue(103000, reading(salience: .8, busy: true), userBusy: false), isFalse);
    pace.shown(103000, reading(quip: ''), quip: false);
    expect(pace.seriousDue(150999, reading(), userBusy: false), isFalse);
    expect(pace.seriousDue(151000, reading(), userBusy: false), isTrue, reason: 'a recent reply applies 0.8');
    expect(pace.seriousDue(220000, reading(), userBusy: false), isTrue);
    expect(pace.seriousDue(220001, reading(), userBusy: false), isFalse,
      reason: 'the existing two-minute recent-user window has expired');
    expect(pace.seriousDue(220001, reading(quip: ''), userBusy: false), isTrue);

    for (final (frequency, gap) in [('normal', 60000), ('quiet', 180000)]) {
      final spaced = CompanionScreenPace()..frequency = frequency;
      expect(spaced.seriousDue(0, reading(salience: 1), userBusy: false), isFalse, reason: frequency);
      expect(spaced.seriousDue(0, reading(quip: '', salience: .84), userBusy: false), isFalse, reason: frequency);
      expect(spaced.seriousDue(0, reading(quip: '', salience: .85), userBusy: false), isTrue, reason: frequency);
      spaced.shown(0, reading(quip: ''), quip: false);
      expect(spaced.seriousDue(gap - 1, reading(quip: ''), userBusy: false), isFalse, reason: frequency);
      expect(spaced.seriousDue(gap, reading(quip: ''), userBusy: false), isTrue, reason: frequency);
    }
  });

  for (final frequency in ['quiet', 'normal']) {
    test('a high-salience $frequency reading can ask for an aside after an unpresentable quip', () {
      final pace = CompanionScreenPace()..frequency = frequency;
      for (final input in ['……', '!?', 'a${List.filled(50, '\u0301').join()}There is new progress']) {
        final sample = CompanionScreenReading.parse({'salience': .85, 'quip': input})!;
        expect(pace.quipIsNew(sample.quip), isFalse);
        expect(pace.seriousDue(0, sample, userBusy: true), isTrue);
        final quieter = CompanionScreenReading.parse({'salience': .84, 'quip': input})!;
        expect(pace.seriousDue(0, quieter, userBusy: false), isFalse);
      }
    });
  }

  test('invisible controls around screen punctuation leave the aside available', () {
    final pace = CompanionScreenPace();
    for (final words in ['!\u2060', '\u200d...', '(\ufe0f)']) {
      final sample = CompanionScreenReading.parse({'salience': 1, 'quip': words})!;
      expect(pace.quipIsNew(sample.quip), isFalse);
      expect(pace.seriousDue(0, sample, userBusy: false), isTrue);
    }
    for (final words in ['👩‍🚀!', '❤️', 'New progress\u2060!']) {
      final sample = CompanionScreenReading.parse({'salience': 1, 'quip': words})!;
      expect(pace.quipIsNew(sample.quip), isTrue);
      expect(pace.seriousDue(0, sample, userBusy: false), isFalse);
    }
  });

  test('an old punctuation-only row does not match a visible subdivision flag', () {
    const tags = '\u{e0067}\u{e0062}\u{e0065}\u{e006e}\u{e0067}\u{e007f}';
    const old = '!$tags';
    const flag = '🏴$tags';
    final pace = CompanionScreenPace()..shown(0, reading(quip: old), quip: true);
    expect(pace.quipIsNew(flag), isTrue);
    expect(companionScreenLineRepeats(flag, [(text: old, at: 0)]), isFalse);
    pace.shown(1, reading(quip: flag), quip: true);
    expect(pace.quipIsNew(flag), isFalse);
    expect(companionScreenLineRepeats(flag, [(text: flag, at: 1)]), isTrue);
  });

  test('a real quip or its repetition does not start a second request', () {
    final pace = CompanionScreenPace();
    final sample = CompanionScreenReading.parse({'salience': 1, 'quip': '🐋!'})!;
    expect(pace.quipIsNew(sample.quip), isTrue);
    expect(pace.seriousDue(0, sample, userBusy: false), isFalse);
    pace.shown(0, sample, quip: true);
    expect(pace.quipIsNew(sample.quip), isFalse);
    expect(pace.seriousDue(180000, sample, userBusy: false), isFalse);
    for (final frequency in ['chatty', 'live']) {
      pace.frequency = frequency;
      expect(pace.seriousDue(180000, reading(quip: '……'), userBusy: false), isFalse);
    }
  });

  test('a shown quip uses the quiet or normal line interval before a later aside', () {
    for (final (frequency, gap) in [('normal', 60000), ('quiet', 180000)]) {
      final pace = CompanionScreenPace()..frequency = frequency;
      pace.shown(1000, reading(), quip: true);
      expect(pace.seriousDue(1000 + gap - 1, reading(quip: ''), userBusy: false), isFalse,
        reason: frequency);
      expect(pace.seriousDue(1000 + gap, reading(quip: ''), userBusy: false), isTrue,
        reason: frequency);
    }
  });

  test('chatty and live never ask for an aside, even after a reply or an empty high-salience quip', () {
    for (final frequency in ['chatty', 'live']) {
      for (final int? replyAt in [null, 100000]) {
        final pace = CompanionScreenPace()
          ..frequency = frequency
          ..userSpoke(replyAt);
        expect(pace.seriousDue(103000, reading(quip: '', salience: 1), userBusy: false), isFalse,
          reason: '$frequency, reply: $replyAt');
        expect(pace.seriousDue(103000, reading(salience: 1), userBusy: false), isFalse,
          reason: '$frequency, reply: $replyAt');
        expect(pace.waitsForIdle(reading(salience: .5)), isFalse);
      }
    }
  });

  test('short structured readings and recent similar quips are bounded', () {
    final value = <String, Object?>{
      'scene': 'coding',
      'mood': 'calm',
      'salience': .9,
      'busy': false,
      'quip': 'This move is solid',
      'emotion': 'neutral',
    };
    final decoded = CompanionScreenReading.parse(value)!;
    expect(decoded.scene, 'coding');
    expect(CompanionScreenReading.parse({...value, 'salience': double.nan})?.salience, 0);
    expect(CompanionScreenReading.parse({...value, 'busy': 'false'})?.busy, isFalse);
    final sentence = '${List.filled(22, 'a').join()}.';
    final long = CompanionScreenReading.parse({...value, 'quip': '$sentence${List.filled(40, 'b').join()}'})!;
    expect(long.quip, sentence, reason: 'keep a complete sentence within the bubble instead of dropping the line');
    expect(long.scene, 'coding');
    final exact = List.filled(45, '🐳').join();
    expect(CompanionScreenReading.parse({...value, 'quip': exact})!.quip, exact);
    final unbroken = CompanionScreenReading.parse({...value, 'quip': '$exact🐳'})!.quip;
    expect(unbroken, '${List.filled(44, '🐳').join()}…', reason: 'no sentence boundary still leaves a bounded, readable line');
    final prefix = List.filled(43, 'x').join();
    for (final glyph in ['🇨🇳', '👍🏽', 'e\u0301', '👩‍🚀']) {
      expect(CompanionScreenReading.parse({...value, 'quip': '$prefix$glyph continue'})!.quip, '$prefix…',
        reason: 'the ellipsis must not change the final visible character');
    }
    final joinedEnding = List.filled(40, 'x').join();
    expect(CompanionScreenReading.parse({...value, 'quip': '$joinedEnding!\u0301 then continue talking'})!.quip,
      '$joinedEnding!\u0301', reason: 'a sentence ending can also have a combining mark');
    final decimalAfterSentence = 'Okay.${List.filled(41, 'w').join()}1.5 points';
    expect(CompanionScreenReading.parse({...value, 'quip': decimalAfterSentence})!.quip, 'Okay.',
      reason: 'a decimal at the artificial cutoff must not replace the earlier complete sentence');
    final decimalWithoutSentence = '${List.filled(43, 'w').join()}1.5 points';
    expect(CompanionScreenReading.parse({...value, 'quip': decimalWithoutSentence})!.quip,
      '${List.filled(43, 'w').join()}1…', reason: 'a decimal point is not a complete sentence at the cutoff');
    final pace = CompanionScreenPace();
    expect(pace.quipIsNew(decoded.quip), isTrue);
    pace.shown(1000, decoded, quip: true);
    expect(pace.quipIsNew('This move is solid!'), isFalse);
    expect(pace.quipIsNew('This move is solid, huh.'), isFalse);
    expect(pace.quipIsNew('Let us talk after this round ends.'), isTrue);
  });

  test('short quips strip marks before applying the visible bubble limit and repeat checks', () {
    final value = <String, Object?>{
      'scene': 'coding',
      'mood': 'calm',
      'salience': .9,
      'busy': false,
      'quip': '[emotion:happy]This move is solid',
      'emotion': 'neutral',
    };
    final decoded = CompanionScreenReading.parse(value)!;
    expect(decoded.quip, 'This move is solid');
    expect(decoded.emotion, 'calm');
    final pace = CompanionScreenPace()..shown(1000, reading(), quip: true);
    expect(pace.quipIsNew(decoded.quip), isFalse);

    final marksOnly = CompanionScreenReading.parse({...value, 'quip': '[action:nod]'})!;
    expect(marksOnly.quip, isEmpty);
    expect(marksOnly.scene, 'coding');
    expect(pace.quipIsNew(marksOnly.quip), isFalse);

    final visible = List.filled(40, 'a').join();
    final rawLong = '[emotion:happy]$visible';
    expect(rawLong.runes, hasLength(55));
    expect(CompanionScreenReading.parse({...value, 'quip': rawLong})!.quip, visible);
    // Removing the NUL must not join two lone halves into one emoji.
    expect(CompanionScreenReading.parse({...value, 'quip': '\uD83D\u0000\uDC0B'})!.quip, '��');
  });

  test('screen detail cleaning stays idempotent across whitespace, marks and the scalar limit', () {
    final cases = <String, String>{
      'Practical Gardening demo': 'Practical Gardening',
      '\ud800': '', '\udc00': '', '🐳': '🐳',
      '[emotion:ha\nppy]Lighthouse': 'Lighthouse',
      '\u0000[action:nod]\t🐳Title': '🐳Title',
      'Light\u0080house': 'Light house',
      '${List.filled(20, '🐳').join()}Follow-up': List.filled(20, '🐳').join(),
    };
    for (final entry in cases.entries) {
      final clean = companionScreenSaw(entry.key);
      expect(clean, entry.value);
      expect(companionScreenSaw(clean), clean, reason: 'parsing and later persistence must retain the same detail');
      expect(clean, clean.trim());
      expect(clean.runes.length, lessThanOrEqualTo(20));
    }
  });

  test('one malformed screen field does not discard her usable words', () {
    const value = <String, Object?>{
      'scene': 'coding', 'mood': 'calm', 'salience': .9, 'busy': false,
      'quip': 'The error is pinpointed now.', 'emotion': 'happy',
    };
    for (final (key, input, expected) in <(String, Object?, Object)>[
      ('scene', 42, 'other'), ('scene', ' Coding ', 'coding'), ('scene', 'unknown', 'other'),
      ('mood', false, 'calm'), ('mood', List.filled(41, '🌙').join(), List.filled(40, '🌙').join()),
      ('salience', '0.8', .8), ('salience', 'bad', 0.0), ('salience', null, 0.0),
      ('salience', double.nan, 0.0), ('salience', double.infinity, 0.0),
      ('salience', -0.5, 0.0), ('salience', 1.5, 1.0),
      ('busy', ' true ', true), ('busy', 'FALSE', false), ('busy', null, false),
      ('quip', <String>['not a string'], ''), ('emotion', 42, 'calm'),
    ]) {
      final parsed = CompanionScreenReading.parse({...value, key: input});
      expect(parsed, isNotNull, reason: '$key: $input');
      final fields = <String, Object>{
        'scene': parsed!.scene, 'mood': parsed.mood, 'salience': parsed.salience,
        'busy': parsed.busy, 'quip': parsed.quip, 'emotion': parsed.emotion,
      };
      expect(fields[key], expected, reason: '$key: $input');
      if (key != 'quip') expect(parsed.quip, value['quip']);
    }
    expect(CompanionScreenReading.parse(null), isNull);
    expect(CompanionScreenReading.parse(const {}), isNull);
    expect(CompanionScreenReading.parse(const {'error': 'could not read the image'}), isNull,
      reason: 'an object with no reading field is not a quiet reading');
    final sceneOnly = CompanionScreenReading.parse(const {'scene': 'video'});
    expect(sceneOnly, isNotNull, reason: 'missing optional model fields become a quiet reading');
    expect((sceneOnly!.scene, sceneOnly.mood, sceneOnly.salience, sceneOnly.busy, sceneOnly.quip, sceneOnly.emotion),
      ('video', 'calm', 0.0, false, '', 'calm'));
  });

  test('screen emotions use the same Chinese names and legal faces as her replies', () {
    const names = {
      'happy': 'happy', 'shy': 'shy', 'sad': 'sad', 'angry': 'angry', 'surprised': 'surprised',
      'confused': 'confused', 'smug': 'smug', 'sleepy': 'sleepy', 'worried': 'worried', 'calm': 'calm',
      'Happy': 'happy', 'Glad': 'happy', 'Shy': 'shy', 'Blushing': 'shy', 'Sad': 'sad', 'Heartbroken': 'sad',
      'Angry': 'angry', 'Frowning': 'angry', 'Surprised': 'surprised', 'Puzzled': 'confused', 'Confused': 'confused',
      'Proud': 'smug', 'Sleepy': 'sleepy', 'Drowsy': 'sleepy', 'Worried': 'worried', 'Calm': 'calm',
      ' HAPPY ': 'happy', 'neutral': 'calm', 'unrecognized': 'calm', '': 'calm',
    };
    for (final entry in names.entries) {
      final parsed = CompanionScreenReading.parse({
        'scene': 'reading', 'mood': 'calm', 'salience': .9, 'busy': false,
        'quip': 'A twist appears here.', 'emotion': entry.key,
      });
      expect(parsed?.emotion, entry.value, reason: entry.key);
      expect(parsed?.quip, 'A twist appears here.');
    }
  });

  test('a line she said lately, kept on the phone, is not said again', () {
    final earlier = [(text: 'Star went up again, amazing!', at: 0), (text: 'This round of tests still has 18 failures left.', at: 0)];
    expect(companionScreenLineRepeats('star went up again, amazing', earlier), isTrue);
    expect(companionScreenLineRepeats('This round of tests still has 18 failures left!', earlier), isTrue);
    // Progress is news, however alike the words; the newest such line decides.
    expect(companionScreenLineRepeats('This round of tests still has 1 failure left.', earlier), isFalse);
    final back = [...earlier, (text: 'This round of tests still has 1 failure left.', at: 0)];
    expect(companionScreenLineRepeats('This round of tests still has 18 failures left.', back), isFalse);
    expect(companionScreenLineRepeats('This round of tests still has 1 failure left!', back), isTrue);
    expect(companionScreenLineRepeats('CPU usage 18%', [(text: 'CPU usage 1.8%', at: 0)]), isFalse);
    expect(companionScreenLineRepeats('CPU usage 1.8%!', [(text: 'CPU usage 1.8%', at: 0)]), isTrue);
    expect(companionScreenLineRepeats('Outside 18°C', [(text: 'Outside -18°C', at: 0)]), isFalse);
    expect(companionScreenLineRepeats('Outside -18°C!', [(text: 'Outside -18°C', at: 0)]), isTrue);
    // The same thing in other words is left to her model, which is shown these.
    expect(companionScreenLineRepeats('Star went up again, huh.', earlier), isFalse);
    expect(companionScreenLineRepeats('The Boss in this level is hard to beat', earlier), isFalse);
    expect(companionScreenLineRepeats('!!', earlier), isFalse);
    expect(companionScreenLineRepeats('Star went up again, amazing!', const []), isFalse);
  });

  test('recent quips last thirty minutes instead of twelve presentations', () {
    const line = 'The wisteria has wound around the stone bridge.';
    final pace = CompanionScreenPace()..shown(0, reading(quip: line), quip: true);
    for (var i = 1; i <= 13; i++) {
      pace.shown(i * 1000, reading(quip: 'Screen change number $i.'), quip: true);
    }
    expect(pace.quipIsNew(line), isFalse, reason: 'thirteen newer lines cannot erase a recent observation');
    pace.shown(30 * 60000, reading(quip: ''), quip: false);
    expect(pace.quipIsNew(line), isFalse, reason: 'the thirty-minute boundary is inclusive');
    pace.shown(30 * 60000 + 1, reading(quip: ''), quip: false);
    expect(pace.quipIsNew(line), isTrue, reason: 'elapsed time, not a presentation count, ends the window');
  });

  test('spoken scores distinguish both teams without recounting an unchanged score', () {
    for (final (before, after, repeats) in [
      ('The scoreboard on the right: eleven to nine, the game is still going.', 'The scoreboard on the right: twelve to nine, the game is still going.', false),
      ('The scoreboard on the right: eleven to nine, the game is still going.', 'The scoreboard on the right: 11:9, the game is still going.', true),
      ('The scoreboard on the right: two to zero, the game is still going.', 'The scoreboard on the right: two to zero, the game is still going.', true),
      ('The scoreboard shows one hundred two to ninety-nine.', 'The scoreboard shows 102:99.', true),
      ('The scoreboard shows one hundred twenty to ninety-nine.', 'The scoreboard shows one hundred two to ninety-nine.', false),
      ('Compare these two photos and the positioning in the second one becomes clear.', 'Compare these two photos and the positioning in the third one becomes clear.', true),
      ('The kids in the front row of the stands came to cheer for the players. This team’s coordination is getting better match after match, and even the coach on the sidelines is clapping along.', 'The kids in the front row of the stands came to cheer for the players. This team’s coordination is getting better with each match, and even the coach on the sidelines is clapping along.', true),
      ('At nine in the evening, the scoreboard on the right is one to zero.', 'At ten in the evening, the scoreboard on the right is one to zero.', true),
      ('At nine in the evening, the scoreboard on the right is one to zero.', 'At ten in the evening, the scoreboard on the right is one to one.', false),
    ]) {
      expect(companionScreenLineRepeats(after, [(text: before, at: 0)]), repeats, reason: '$before → $after');
      final pace = CompanionScreenPace()..shown(0, reading(quip: before), quip: true);
      expect(pace.quipIsNew(after, now: 1000), !repeats, reason: '$before → $after');
    }
  });

  test('the scoreboard keeps word boundaries, spacing and display padding', () {
    for (final (before, after, repeats) in [
      ('The home team led two to one at one point, and now it is the away team’s turn to counterattack.', 'The home team led 2:1 at one point, and now it is the away team’s turn to counterattack.', true),
      ('The home team took the lead at twelve to eleven in one go.', 'The home team took the lead at 12:11 in one go.', true),
      ('The score in the upper right corner is one to zero, and the stands are all red.', 'The score in the upper right corner is 1 : 0, and the stands are all red.', true),
      ('The score in the upper right corner is one to zero, and the stands are all red.', 'The score in the upper right corner is 01:00, and the stands are all red.', true),
      ('The score on the big screen is still one to zero, and the fans are still standing in the stands waiting.', 'The score on the big screen is still 01:00, and the fans are still standing in the stands waiting.', true),
      ('The scoreboard shows eleven to nine, and the game is still going.', 'The scoreboard shows ０１１　：　０９, and the game is still going.', true),
      ('The scoreboard shows eleven to nine, and the game is still going.', 'The scoreboard shows twelve to nine, and the game is still going.', false),
      ('At 01:00 in the evening, the score in the upper right corner is one to zero.', 'At 01:01 in the evening, the score in the upper right corner is 01:00.', true),
      ('At 01:00 in the evening, the score in the upper right corner is one to zero.', 'At 01:01 in the evening, the score in the upper right corner is 01:01.', false),
      ('The countdown is still running, and the time is 01:00.', 'The countdown is still running, and the time is 01:01.', false),
    ]) {
      for (final (old, next) in [(before, after), (after, before)]) {
        expect(companionScreenLineRepeats(next, [(text: old, at: 0)]), repeats, reason: '$old → $next');
        final pace = CompanionScreenPace()..shown(0, reading(quip: old), quip: true);
        expect(pace.quipIsNew(next, now: 1000), !repeats, reason: '$old → $next');
      }
    }
  });

  for (final (left, right, repeats) in [
    ('Two to one, very close', '2:1 is very close', true),
    ('Two to one, very close', '2:10 is very close', false),
    ('Eleven to nine, very intense', '11:9 very intense', true),
    ('Nine to twelve, very exciting', '9:12 very exciting', true),
    ('Two to ten, very close', '2:10 very close', true),
    ('Eleven to nine', '11:9', true),
    ('Eleven to twenty points', '11:20 points', true),
    ('Eleven to twenty points decides the winner.', '11:20 points decides the winner.', true),
    ('Thirty to twenty points or more', '30:20 points or more', true),
    ('Around thirty to twenty points', 'Around 30:20 points', true),
    ('Eleven to twenty points, nine points apart', '11:20 points, nine points apart', true),
    ('Eleven to twenty points, nine points apart', '11:2 points, nine points apart', false),
    ('Thirty-one to twenty points wins.', '31:20 points wins', true),
    ('Thirty-one to twenty points wins.', '31:2 points wins', false),
    ('Eleven to twenty points, very intense', '11:20, very intense', true),
    ('Two to one, very close; both sides are still fighting for the next ball.', '2:1 is very close; both sides are still fighting for the next ball.', true),
    ('Two to one, very close; both sides are still fighting for the next ball.', '2:10 is very close; both sides are still fighting for the next ball.', false),
    ('Eleven to two, very tense; the fans on the sidelines have all stood up.', '11:2 is especially tense; the fans on the sidelines have all stood up.', true),
    ('Eleven to two, very tense; the fans on the sidelines have all stood up.', '11:20 is especially tense; the fans on the sidelines have all stood up.', false),
  ]) {
    test('a score before the next Chinese word keeps the digits in $left and $right', () {
      final first = 'The game is not over yet, and the live score is $left.';
      final second = 'The game is not over yet, and the live score is $right.';
      for (final (old, next) in [(first, second), (second, first)]) {
        expect(companionScreenLineRepeats(next, [(text: old, at: 0)]), repeats, reason: '$old → $next');
        final pace = CompanionScreenPace()..shown(0, reading(quip: old), quip: true);
        expect(pace.quipIsNew(next, now: 1000), !repeats, reason: '$old → $next');
      }
    });
  }

  test('a reordered score belongs to its own team when reading tens', () {
    const first = 'Team A’s score is around two to twenty points; Team B’s score 2:2 is very close, and the fans are still waiting in the stands.';
    const second = 'Team B’s score 2:2 is very close; Team A’s score is around 2:2 points, and the fans are still waiting in the stands.';
    for (final (old, next) in [(first, second), (second, first)]) {
      expect(companionScreenLineRepeats(next, [(text: old, at: 0)]), isFalse);
      final pace = CompanionScreenPace()..shown(0, reading(quip: old), quip: true);
      expect(pace.quipIsNew(next, now: 1000), isTrue);
    }
  });

  test('generic prefixes do not turn scores or ratios into clock times', () {
    for (final (earlier, line) in [
      ('It is now 1:10, quite a bit behind.', 'It is now 2:10, quite a bit behind.'),
      ('It is already 1:10, and the score still has not caught up.', 'It is already 2:10, and the score still has not caught up.'),
      ('It is already 1:10, and the point gap has widened.', 'It is already 2:10, and the point gap has widened.'),
      ('It is now 1:10, the ratio gap is too large.', 'It is now 2:10, the ratio gap is too large.'),
    ]) {
      expect(companionScreenLineRepeats(line, [(text: earlier, at: 0)]), isFalse, reason: '$earlier → $line');
      final pace = CompanionScreenPace()..shown(0, reading(quip: earlier), quip: true);
      expect(pace.quipIsNew(line, now: 1000), isTrue, reason: '$earlier → $line');
    }
  });

  test('lap times and results keep their numbers while a clock can tick past midnight', () {
    for (final (earlier, line, repeats) in [
      ('This lap is done, and the time is 1:10.', 'This lap is done, and the time is 1:05.', false),
      ('The last lap’s result is out, and the time is １：１０.', 'The last lap’s result is out, and the time is １：０５.', false),
      ('The time just now was 1:10.', 'The time just now was 1:05.', false),
      ('This lap is done, and the time is 1:10.', 'This lap is done, and the time is １：１０.', true),
      ('This lap is done, and the time is already 23:59.', 'This lap is done, and the time is already 00:01.', true),
      ('This lap is done, and the clock shows 23:59.', 'This lap is done, and the clock shows 00:01.', true),
      ('I looked up, and the time was 23:59.', 'I looked up, and the time was 00:01.', true),
      ('When the app was opened, the time was 23:59.', 'When the app was opened, the time was 00:01.', true),
      ('When in use, the time was 23:59.', 'When in use, the time was 00:01.', true),
      ('When enabled, the time was 23:59.', 'When enabled, the time was 00:01.', true),
      ('A report card and a clock hang on the wall, and the time is 23:59.', 'A report card and a clock hang on the wall, and the time is 00:01.', true),
      ('The elapsed time just came out, and the time is 1:10.', 'The elapsed time just came out, and the time is 1:05.', false),
      ('The total elapsed time is out, and the time is 1:10.', 'The total elapsed time is out, and the time is 1:05.', false),
      ('This lap was -1.5 seconds faster, and the time is 1:10.', 'This lap was -1.5 seconds faster, and the time is 1:09.', false),
      ('This lap covered 1,234 meters, and the time is 1:10.', 'This lap covered 1,234 meters, and the time is 1:09.', false),
      ('The previous lap covered 1,234.5 meters, and the time is 1:10.', 'The previous lap covered 1,234.5 meters, and the time is １：１０.', true),
      ('This lap was １．５ seconds faster, and the time is １：１０.', 'This lap was 1.5 seconds faster, and the time is 1:09.', false),
      ('This lap took 1.5 seconds. I looked up at the watch, and the time was 23:59.', 'This lap took 1.5 seconds. I looked up at the watch, and the time was 00:01.', true),
      ('This lap covered 1,234 meters. I looked up at the watch, and the time was 23:59.', 'This lap covered 1,234 meters. I looked up at the watch, and the time was 00:01.', true),
      ('This lap was 1.5 seconds faster, and the clock shows 23:59.', 'This lap was 1.5 seconds faster, and the clock shows 00:01.', true),
      ('The time is 1:10 , this lap’s result.', 'The time is 1:05 , this lap’s result.', false),
      ('The time is 1:10　,\tthis is the result for this lap.', 'The time is 1:05　,\tthis is the result for this lap.', false),
      ('The time is 23:59\n,this lap’s result.', 'The time is 00:01\n,this lap’s result.', true),
      ('The time is 23:59,\nthis lap’s result.', 'The time is 00:01,\nthis lap’s result.', true),
      ('The time is 23:59 , this lap’s result has just been announced.', 'The time is 00:01 , this lap’s result has just been announced.', true),
      ('The time is 1:10, the result for this lap.', 'The time is 1:05, the result for this lap.', false),
      ('The time is 1:10, this is the result for this lap.', 'The time is １：０５, this is the result for this lap.', false),
      ('The time is 1:10, this is the result for this lap.', 'The time is １：１０, this is the result for this lap.', true),
      ('The time is 23:59, this lap’s result has just been announced.', 'The time is 00:01, this lap’s result has just been announced.', true),
      ('The time is 23:59, this is the report card for this lap.', 'The time is 00:01, this is the report card for this lap.', true),
      ('The clock shows 23:59, the result for this lap.', 'The clock shows 00:01, the result for this lap.', true),
      ('The time is already 23:59, this is the result for this lap.', 'The time is already 00:01, this is the result for this lap.', true),
      ('The time is 23:59. This is the result for this lap.', 'The time is 00:01. This is the result for this lap.', true),
      ('The time is 23:59; I looked up at the watch, and this is the result for this lap.', 'The time is 00:01; I looked up at the watch, and this is the result for this lap.', true),
      ('The previous lap has a result. I glanced at the clock on the wall, and the time is 23:59.', 'The previous lap has a result. I glanced at the clock on the wall, and the time is 00:01.', true),
    ]) {
      expect(companionScreenLineRepeats(line, [(text: earlier, at: 0)]), repeats, reason: line);
      final pace = CompanionScreenPace()..shown(0, reading(quip: earlier), quip: true);
      expect(pace.quipIsNew(line, now: 1000), !repeats, reason: line);
    }
  });

  test('punctuated time labels keep the same clock and duration rules', () {
    for (final (first, second, repeats) in [
      ('I looked up, and the time is: 23:59.', 'I looked up, and the time is: 00:01.', true),
      ('The screen is on, and the time is : 23:59.', 'The screen is on, and the time is 00:01.', true),
      ('I looked up, and the time is\u2009：\t２３：５９.', 'I looked up, and the time is００：０１.', true),
      ('This lap is over, and the time is already: 23:59.', 'This lap is over, and the time is already: 00:01.', true),
      ('This lap is done, and the time is : 1:10.', 'This lap is done, and the time is : 1:05.', false),
      ('The time is: 1:10, this is the result for this lap.', 'The time is: 1:05, this is the result for this lap.', false),
      ('The remaining time is: 1:10, hurry up.', 'The remaining time is: 1:05, hurry up.', false),
      ('Countdown, the time is:1:10.', 'Countdown, the time is:1:05.', false),
      ('Countdown, the time is 1:10.', 'Countdown, the time is 1:05.', false),
      ('Timer, the time is: 1:10.', 'Timer, the time is: 1:05.', false),
      ('The timer is still running, and the time is: 1:10.', 'The timer is still running, and the time is: 1:05.', false),
      ('The countdown is still running, and the time is 1:10.', 'The countdown is still running, and the time is 1:05.', false),
      ('The countdown that has not ended is still running, and the time is 1:10.', 'The countdown that has not ended is still running, and the time is 1:05.', false),
      ('The timer has not stopped, and the time is 1:10.', 'The timer has not stopped, and the time is 1:05.', false),
      ('There is no unfinished countdown, and the time is 23:59.', 'There is no unfinished countdown, and the time is 00:01.', true),
      ('There is no unfinished countdown in the scene, and the time is 23:59.', 'There is no unfinished countdown in the scene, and the time is 00:01.', true),
      ('This is not an unfinished countdown, and the time is 23:59.', 'This is not an unfinished countdown; the time is 00:01.', true),
      ('Look here. The unfinished countdown is still running; the time is 1:10.', 'Look here. The unfinished countdown is still running; the time is 1:05.', false),
      ('The unfinished countdown is still running; the current time is 23:59.', 'The unfinished countdown is still running; the current time is 00:01.', true),
      ('The countdown has ended; the time is 23:59.', 'The countdown has ended; the time is 00:01.', true),
      ('The countdown has reached zero; the time is: 23:59.', 'The countdown has reached zero; the time is: 00:01.', true),
      ('The countdown ended after running for 2.5 minutes; the time is: 23:59.', 'The countdown ended after running for 2.5 minutes; the time is: 00:01.', true),
      ('There is a clock above the countdown; the time is: 23:59.', 'There is a clock above the countdown; the time is: 00:01.', true),
      ('There is a clock on the wall next to the timer; the time is 23:59.', 'There is a clock on the wall next to the timer; the time is 00:01.', true),
      ('There is no timer display in the frame; the time is 23:59.', 'There is no timer display in the frame; the time is 00:01.', true),
      ('There is not a single timer in the frame; the time is 23:59.', 'There is not a single timer in the frame; the time is 00:01.', true),
      ('The timer in the upper right corner of the screen; the time is 1:10.', 'The timer in the upper right corner of the screen; the time is 1:05.', false),
      ('There is no timer in the frame; the time is 23:59.', 'There is no timer in the frame; the time is 00:01.', true),
      ('Time: 1:10.', 'Time: 1:05.', false),
      ('The time is: 23:59, and the score is 12:11.', 'The time is: 00:01, and the score is 12:12.', false),
      ('The time is:\n1:10.', 'The time is:\n1:05.', false),
    ]) {
      for (final (earlier, line) in [(first, second), (second, first)]) {
        expect(companionScreenLineRepeats(line, [(text: earlier, at: 0)]), repeats, reason: '$earlier → $line');
        final pace = CompanionScreenPace()..shown(0, reading(quip: earlier), quip: true);
        expect(pace.quipIsNew(line, now: 1000), !repeats, reason: '$earlier → $line');
      }
    }
  });

  test('screen repeats compare fullwidth numbers without treating a ticking clock as progress', () {
    for (final (earlier, line, repeats) in [
      ('After this round of build finishes, １８ failing test cases remain.', 'After this round of build finishes, １９ failing test cases remain.', false),
      ('After this round of build finishes, １８ failing test cases remain.', 'After this round of build finishes, 18 failing test cases remain.', true),
      ('CPU usage １．８%.', 'CPU usage 1.8%.', true),
      ('The server’s average usage has been showing １．８%.', 'The server’s average usage has been showing １８%.', false),
      ('The clock shows １２：０１, and the team score is １８：１１.', 'The clock shows 12:02, and the team score is 18:11.', true),
      ('The clock shows １２：０１, and the team score is １８：１１.', 'The clock shows １２：０２, and the team score is １８：１２.', false),
      ('Outdoor temperature －１８°C', 'Outdoor temperature -18°C', true),
      ('Outdoor temperature －１８°C', 'Outdoor temperature 18°C', false),
      ('Outdoor temperature −18°C', 'Outdoor temperature -18°C', true),
      ('Outdoor temperature －１８°C', 'Outdoor temperature −18°C', true),
      ('Temperature −．５°C', 'Temperature -.5°C', true),
      ('Outdoor temperature −18°C', 'Outdoor temperature 18°C', false),
      ('Temperature −.5°C', 'Temperature −.6°C', false),
      ('１，５ items remain.', '15 items remain.', false),
      ('Usage ．５%', 'Usage ５%', false),
      ('Usage ＋５%', 'Usage +5%', true),
      ('The clock shows：１２：０１', 'The clock shows：１２：０２', true),
      ('The clock shows：１２：０１', 'The clock shows 12:02', true),
      ('The score：１８：１１, the gap is widening.', 'The score：１８：１２, the gap is widening.', false),
      ('The remaining time is：１：１０, hurry up.', 'The remaining time is：０：５０, hurry up.', false),
      ('The outdoor sensor keeps showing the current temperature －．５°C', 'The outdoor sensor keeps showing the current temperature ．５°C', false),
      ('Temperature －．５°C', 'Temperature -.5°C', true),
      ('Temperature ＋.５°C', 'Temperature +.5°C', true),
      ('This lap is finished; the time is: 1:10.', 'This lap is finished; the time is: 1:05.', false),
      ('This lap is finished; the time is：１：１０.', 'This lap is finished; the time is：１：０５.', false),
      ('The build has finished, with 18 failures.', 'The build has finished...18 failures.', true),
      ('The build has finished, with １８ failures.', 'The build has finished...１８ failures.', true),
      ('Usage .5%', 'Usage 5%', false),
      ('There are still...18 items.', 'There are still...19 items.', false),
      ('The clock shows：１２：０１.', 'The clock shows：１２：０２.', true),
    ]) {
      expect(companionScreenLineRepeats(line, [(text: earlier, at: 0)]), repeats, reason: '$earlier → $line');
      final pace = CompanionScreenPace()..shown(0, reading(quip: earlier), quip: true);
      expect(pace.quipIsNew(line, now: 1000), !repeats, reason: '$earlier → $line');
    }
  });

  for (final (description, previous, latest, repeats) in [
    ('score changes', 'The scoreboard to the right of the live match shows that the away team already has १८ points.', 'The scoreboard to the right of the live match shows that the away team already has १९ points.', false),
    ('fraction changes', 'The gauge in the live feed shows the current water level is ১.৫ meters.', 'The gauge in the live feed shows the current water level is ১৫ meters.', false),
    ('digit style changes', 'The match scoreboard shows the away team leads by 𝟙𝟠 points.', 'The match scoreboard shows the away team leads by １８ points.', true),
    ('only the clock advances', 'The clock shows ๑๒:๐๑.', 'The clock shows 12:02.', true),
  ]) {
    test('screen compares decimal digits when $description', () {
      expect(companionScreenLineRepeats(latest, [(text: previous, at: 0)]), repeats);
      final pace = CompanionScreenPace()..shown(0, reading(quip: previous), quip: true);
      expect(pace.quipIsNew(latest, now: 1000), !repeats);
    });
  }

  test('screen repeats compare Arabic-Indic scores, progress and clocks', () {
    for (final (earlier, line, repeats) in [
      ('After this round of build finishes, ١٢ failing test cases remain.', 'After this round of build finishes, ١٣ failing test cases remain.', false),
      ('After this round of build finishes, ۱۲ failing test cases remain.', 'After this round of build finishes, ۱۳ failing test cases remain.', false),
      ('Score ١٢:١١.', 'Score １２：１１.', true),
      ('Score ۱۲:۱۱.', 'Score 12:11.', true),
      ('The current score of this round is ١٢:١١.', 'The current score of this round is ١٢:١٢.', false),
      ('The remaining time of this round’s countdown is ۱:۱۰.', 'The remaining time of this round’s countdown is ۱:۰۹.', false),
      ('The current completion progress is ١٫٢%.', 'The current completion progress is １．２%.', true),
      ('The current completion progress is ۱٫۲%.', 'The current completion progress is ۱۲%.', false),
      ('The current completion progress is －٫٥%.', 'The current completion progress is -.5%.', true),
      ('A total of ١٬٢٣٤ items have been completed.', 'A total of 1,234 items have been completed.', true),
      ('The progress table shows ۹٬۸۷۶٬۵۴۳.', 'The progress table shows 9,876,543.', true),
      ('The cumulative distance is ١٬٢٣٤٫٥ kilometers.', 'The cumulative distance is 1,234.5 kilometers.', true),
      ('Each of the two groups completed ١،٢٣٤ items.', 'Each of the two groups completed 1,234 items.', false),
      ('Each of the two groups completed ۱，۲۳۴ items.', 'Each of the two groups completed 1,234 items.', false),
      ('Scale ٬١٢', 'Scale,12', false),
      ('The clock shows: ۱۲:۰۱.', 'The clock shows: ١٢:٠٢.', true),
      ('The clock shows ١٢:٠١, and the team score is ۱۲:۱۱.', 'The clock shows 12:02, and the team score is 12:12.', false),
      ('This map is finally displayed completely!', 'This map is finally displayed completely.', true),
    ]) {
      expect(companionScreenLineRepeats(line, [(text: earlier, at: 0)]), repeats, reason: '$earlier → $line');
      final pace = CompanionScreenPace()..shown(0, reading(quip: earlier), quip: true);
      expect(pace.quipIsNew(line, now: 1000), !repeats, reason: '$earlier → $line');
    }
  });

  test('clock changes are the same observation while other numbers remain news', () {
    for (final (earlier, line) in [
      ('The time is already 1 o’clock and you still have not gone to sleep.', 'The time is already 1:05 and you still have not gone to sleep.'),
      ('The time is already 1 o’clock and you still have not gone to sleep.', 'The time is already 1:05 and you still have not gone to sleep.'),
      ('It is already 1 a.m. and you still have not gone to sleep.', 'It is already 01:05 a.m. and you still have not gone to sleep.'),
      ('The time is already one o’clock and you still have not gone to sleep.', 'The time is already 1:05 and you still have not gone to sleep.'),
      ('The time is already 23:00 and you still have not gone to sleep.', 'The time is already 00:05 and you still have not gone to sleep.'),
      ('The time is already 23:59; it is time to rest.', 'The time is already 00:01; it is time to rest.'),
      ('The time is 9:30, and it is really bright outside the window.', 'The time is 10:15, and it is really bright outside the window.'),
      ('The clock shows 12：01：04, and the server still has 18 failures.', 'The clock shows 12:02:05, and the server still has 18 failures.'),
      ('It is already 1:10 a.m., and you are still scrolling.', 'It is already 1:12 a.m., and you are still scrolling.'),
      ('It is already late at night at 23:58, and you are still scrolling.', 'It is already late at night at 23:59, and you are still scrolling.'),
      ('It is already 1:10 a.m., and you are still scrolling.', 'It is already 1:12 a.m., and you are still scrolling.'),
      ('The clock in the upper right corner of the screen shows 12:01, and the server is normal.', 'The clock in the upper right corner of the screen shows 12:02, and the server is normal.'),
    ]) {
      expect(companionScreenLineRepeats(line, [(text: earlier, at: 0)]), isTrue, reason: '$earlier → $line');
    }
    for (final (earlier, line) in [
      ('The clock shows 12:01, and the server still has 18 failures.', 'The clock shows 12:02, and the server still has 1 failure.'),
      ('CPU usage is 1.8%.', 'CPU usage is 18%.'),
      ('There is 1 minute left before it ends.', 'There are 5 minutes left before it ends.'),
      ('Point 1 of the advice is very practical.', 'Point 2 of the advice is very practical.'),
      ('The score is 1:10; we are behind by quite a lot.', 'The score is 2:10; we are behind by quite a lot.'),
      ('The remaining time is 1:10, hurry up.', 'The remaining time is 0:50, hurry up.'),
      ('The tax rate is 1.5%, which is not high yet.', 'The tax rate is 2.5%, which is not high yet.'),
      ('There is 1.5 minutes left before it ends.', 'There are 2.5 minutes left before it ends.'),
      ('These 12 pieces of advice are very practical.', 'These 13 pieces of advice are very practical.'),
      ('It has already been 1.5 hours.', 'It has already been 2.5 hours.'),
      ('It has already been 1.5 minutes.', 'It has already been 2.5 minutes.'),
      ('It has already been 1.5 minutes.', 'It has already been 2.5 minutes.'),
      ('It has already been 01:10:05 minutes.', 'It has already been 02:10:05 minutes.'),
      ('It has already been 1.5 minutes.', 'It has already been 2.5 minutes.'),
      ('It has already been 1.5 hours.', 'It has already been 2.5 hours.'),
      ('It has already been 1.5 %.', 'It has already been 2.5 %.'),
      ('It has already been 1.5 minutes.', 'It has already been 2.5 minutes.'),
      ('It has already been 1.5 hours.', 'It has already been 2.5 hours.'),
      ('It has already been 01:10:05 minutes.', 'It has already been 02:10:05 minutes.'),
      ('There are now 1 5 items left.', 'There are now 15 items left.'),
      ('It has already been 1.5 yuan.', 'It has already been 2.5 yuan.'),
      ('It is now 1.5 kilograms.', 'It is now 2.5 kilograms.'),
      ('That is already 1 point of damage.', 'That is already 2 points of damage.'),
      ('It is already twenty-nine points.', 'It is already thirty-nine points.'),
      ('The price is already 1.05.', 'The price is already 2.05.'),
    ]) {
      expect(companionScreenLineRepeats(line, [(text: earlier, at: 0)]), isFalse, reason: '$earlier → $line');
    }
  });

  test('her screen lines go to her model with how many minutes ago', () {
    const now = 10 * 60 * 60 * 1000;
    final lines = [(text: 'The first sentence.', at: now - 25 * 60 * 1000 - 5), (text: 'The second sentence.', at: now + 3000)];
    expect(companionScreenLinesInput(lines, now: now), [
      {'text': 'The first sentence.', 'minutes_ago': 25},
      {'text': 'The second sentence.', 'minutes_ago': 0},
    ]);
    expect(companionScreenLinesSaid(lines, now: now), '’The first sentence.’ (25 minutes ago) ’The second sentence.’ (0 minutes ago)');
    expect(companionScreenLinesSaid(const [], now: now), isEmpty);
  });

  for (final (words, expectedOp) in [
    ('Stop looking.', 'pause'),
    ('Stop looking at my screen.', 'pause'),
    ('Please stop looking at my screen for now, okay?!', 'pause'),
    ('Excuse me, could you stop looking at the screen, please?', 'pause'),
    ('Could you please stop looking at my screen for now?', 'pause'),
    ('Excuse me, could you please stop looking at my screen for now?', 'pause'),
    ('Please, could you stop looking at my screen, okay?', 'pause'),
    ('Be quiet for now.', 'mute'),
    ('Be quiet for a while.', 'mute'),
    ('Please be quiet for a while, okay?', 'mute'),
    ('Excuse me, please stop bothering me for now.', 'mute'),
    ('Could you be quiet for a while?', 'mute'),
    ('Please, could you be quiet for a while?', 'mute'),
    ('Excuse me, could you be quiet for a while?', 'mute'),
    ('Do not stop looking at my screen.', null),
    ('Do not be quiet; keep chatting with me.', null),
    ('I was not telling you to stop looking at my screen.', null),
    ('What I just said was ’Stop looking at my screen.’', null),
    ('’Be quiet for a while.’', null),
    ('Please explain what ’Be quiet for now’ means.', null),
    ('Does ’Stop looking at my screen’ sound harsh?', null),
    ('Let us talk about the sentence ’Be quiet for a while.’', null),
    ('Please do not be quiet for a while.', null),
    ('Do not stop looking at my screen.', null),
    ('Excuse me, could you explain ’Stop looking at my screen for now’?', null),
    ('Please, could you not stop looking at my screen?', null),
  ]) {
    testWidgets('a direct screen request controls watching without treating discussion as an order: $words', (tester) async {
      const phone = MethodChannel('dsh/phone');
      const states = MethodChannel('dsh/companion_screen/state');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final release = Completer<void>();
      final operations = <String>[];
      var enabled = true;
      var resident = false;
      var generation = 0;
      var mutedUntil = 0;
      var captures = 0;
      messenger.setMockMethodCallHandler(states, (_) async => null);
      messenger.setMockMethodCallHandler(phone, (call) async {
        final args = call.arguments as Map?;
        if (call.method == 'companionScreenState') {
          final op = args?['op'];
          if (op == 'resident') {
            resident = args?['active'] == true;
            generation++;
          } else if (op == 'pause' || op == 'mute') {
            operations.add(op as String);
            await release.future;
            if (op == 'pause') enabled = false;
            if (op == 'mute') mutedUntil = DateTime.now().millisecondsSinceEpoch + 3600000;
            generation++;
          } else if (op == 'configure' && args?['enabled'] == true) {
            enabled = true;
            mutedUntil = 0;
            generation++;
          } else if (op == 'unmute') {
            mutedUntil = 0;
            generation++;
          }
          return {'enabled': enabled, 'resident_active': resident, 'generation': generation,
            'frequency': 'live', 'vision_enabled': false, 'muted_until_ms': mutedUntil};
        }
        if (call.method == 'companionScreenSample') {
          captures++;
          return {'status': 'unknown_application'};
        }
        return null;
      });
      final agent = CompanionAgent(client: http.Client.new, mind: () => const CompanionMind.deepseek());
      final observer = CompanionScreenObserver(agent: agent);
      try {
        observer.start();
        await tester.pump();
        expect(agent.onScreenUserText, isNotNull);
        agent.onScreenUserText!(words);
        // Local quiet must take effect before the native acknowledgement.
        expect(observer.state.value['enabled'], expectedOp != 'pause');
        expect(observer.state.value['muted_until_ms'], expectedOp == 'mute'
            ? greaterThan(DateTime.now().millisecondsSinceEpoch) : 0);
        await tester.pump();
        expect(operations, expectedOp == null ? isEmpty : [expectedOp]);
        await tester.pump(const Duration(seconds: 2));
        expect(captures, expectedOp == null ? 1 : 0);
        release.complete();
        await tester.pump();
        if (expectedOp != null) {
          if (expectedOp == 'pause') {
            await observer.configure(enabled: true);
          } else {
            await observer.unmute();
          }
          expect(observer.state.value['enabled'], isTrue);
          expect(observer.state.value['muted_until_ms'], 0);
          await tester.pump(const Duration(seconds: 2));
          expect(captures, 1, reason: 'the existing settings and unmute entry points restore watching');
        }
      } finally {
        if (!release.isCompleted) release.complete();
        observer.dispose();
        await tester.pump();
        agent.dispose();
        messenger.setMockMethodCallHandler(phone, null);
        messenger.setMockMethodCallHandler(states, null);
      }
    });
  }

  for (final (words, op) in [('Stop looking.', 'pause'), ('Be quiet for now.', 'mute')]) {
    for (final external in [false, true]) {
      testWidgets('a late snapshot respects $op then resumes watching (native action: $external)', (tester) async {
        const phone = MethodChannel('dsh/phone');
        const states = MethodChannel('dsh/companion_screen/state');
        final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final outstanding = <Completer<Map<String, Object?>>>[];
        final get = Completer<Map<String, Object?>>();
        var generation = 1;
        var captures = 0;
        final deadline = DateTime.now().millisecondsSinceEpoch + 3600000;
        Map<String, Object?> snapshot({bool enabled = true, int mute = 0, double cost = 0}) => {
          'enabled': enabled, 'muted_until_ms': mute, 'resident_active': true, 'generation': generation,
          'frequency': 'live', 'vision_enabled': false, 'today_estimated_cny': cost,
        };
        messenger.setMockMethodCallHandler(states, (_) async => null);
        messenger.setMockMethodCallHandler(phone, (call) async {
          final args = call.arguments as Map?;
          if (call.method == 'companionScreenSample') {
            captures++;
            return {'status': 'unknown_application'};
          }
          if (call.method != 'companionScreenState') return null;
          final command = args?['op'];
          if (command == null) return get.future;
          if (command == 'mute' || command == 'pause') {
            final pending = Completer<Map<String, Object?>>();
            outstanding.add(pending);
            return pending.future;
          }
          if (command == 'configure' || command == 'unmute') generation++;
          return snapshot();
        });
        final agent = CompanionAgent(client: http.Client.new, mind: () => const CompanionMind.deepseek());
        final observer = CompanionScreenObserver(agent: agent);
        bool quiet() => op == 'pause' ? observer.state.value['enabled'] == false :
            (observer.state.value['muted_until_ms']! as int) > DateTime.now().millisecondsSinceEpoch;
        try {
          observer.start();
          await tester.pump();
          final stale = snapshot(cost: 2.5);
          final refresh = observer.refresh();
          agent.onScreenUserText!(words);
          await tester.pump();
          get.complete(stale);
          await refresh;
          expect(observer.state.value['today_estimated_cny'], 2.5);
          expect(quiet(), isTrue);
          await tester.pump(const Duration(seconds: 2));
          expect(captures, 0);

          // A later quiet command owns its field even if the first reply arrives.
          agent.onScreenUserText!(words);
          await tester.pump();
          expect(outstanding, hasLength(2));
          outstanding.first.complete(snapshot(enabled: op != 'pause', mute: op == 'mute' ? deadline : 0));
          await tester.pump();
          await messenger.handlePlatformMessage(states.name,
              const StandardMethodCodec().encodeSuccessEnvelope(snapshot(cost: 3.5)), (_) {});
          await tester.pump(const Duration(seconds: 2));
          expect(observer.state.value['today_estimated_cny'], 3.5);
          expect(quiet(), isTrue);
          expect(captures, 0);

          generation++;
          if (external) {
            // Other settings can advance the generation without serving this command.
            await messenger.handlePlatformMessage(states.name,
                const StandardMethodCodec().encodeSuccessEnvelope(snapshot(cost: 4.5)), (_) {});
            await tester.pump();
            expect(quiet(), isTrue);
            expect(observer.state.value['today_estimated_cny'], 4.5);
          }
          generation++;
          final oldReply = snapshot(enabled: !external && op != 'pause', mute: op == 'mute' ? deadline : 0);
          if (external) {
            // Native applied quiet, then the owner chose to watch again in the
            // float. Both events may deliver the latest snapshot before the RPC reply.
            generation++;
            await messenger.handlePlatformMessage(states.name,
                const StandardMethodCodec().encodeSuccessEnvelope(snapshot(cost: 5.5, mute: op == 'pause' ? 1 : 0)), (_) {});
            await tester.pump();
            expect(quiet(), isTrue, reason: 'the later generation alone cannot confirm which command ran');
          } else if (op == 'pause') {
            await observer.configure(enabled: true);
          } else {
            await observer.unmute();
          }
          outstanding.last.complete(oldReply);
          await tester.pump(const Duration(seconds: 2));
          expect(observer.state.value['enabled'], isTrue);
          expect(observer.state.value['muted_until_ms'], external && op == 'pause' ? 1 : 0);
          expect(captures, 1);
          if (external) expect(observer.state.value['today_estimated_cny'], 5.5);
        } finally {
          if (!get.isCompleted) get.complete(snapshot());
          for (final reply in outstanding) {
            if (!reply.isCompleted) reply.complete(snapshot());
          }
          observer.dispose();
          await tester.pump();
          agent.dispose();
          messenger.setMockMethodCallHandler(phone, null);
          messenger.setMockMethodCallHandler(states, null);
        }
      });
    }
  }

  for (final (words, command) in [('Stop looking.', 'pause'), ('Be quiet for now.', 'mute')]) {
    for (final outcome in ['quiet', 'new quiet', 'retry', 'superseded']) {
      testWidgets('settings recovery after $command follows the latest native state ($outcome)', (tester) async {
        const phone = MethodChannel('dsh/phone');
        const events = MethodChannel('dsh/companion_screen/state');
        final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final writes = <Completer<Map<String, Object?>>>[];
        final reads = <Completer<Map<String, Object?>>>[];
        var settings = 0;
        var samples = 0;
        final deadline = DateTime.now().millisecondsSinceEpoch + 3600000;
        Map<String, Object?> snapshot(int generation, {bool quiet = false}) => {
          'enabled': !(quiet && command == 'pause'),
          'muted_until_ms': quiet && command == 'mute' ? deadline : 0,
          'resident_active': true, 'generation': generation, 'frequency': 'live',
          'vision_enabled': false, 'today_estimated_cny': generation.toDouble(),
        };
        messenger.setMockMethodCallHandler(events, (_) async => null);
        messenger.setMockMethodCallHandler(phone, (call) async {
          if (call.method == 'companionScreenSample') {
            samples++;
            return {'status': 'unknown_application'};
          }
          if (call.method != 'companionScreenState') return null;
          final op = (call.arguments as Map?)?['op'];
          if (op == command || op == null) {
            final reply = Completer<Map<String, Object?>>();
            (op == null ? reads : writes).add(reply);
            return reply.future;
          }
          if (op == 'configure' || op == 'unmute') {
            if (++settings > 1) return snapshot(5);
            if (op == 'unmute') throw PlatformException(code: 'unsaved');
            return {...snapshot(2), 'error': 'invalid_or_unsaved_settings'};
          }
          return snapshot(1);
        });
        final agent = CompanionAgent(client: http.Client.new, mind: () => const CompanionMind.deepseek());
        final observer = CompanionScreenObserver(agent: agent);
        final retire = agent.onScreenCancelled!;
        var cancellations = 0;
        agent.onScreenCancelled = () { cancellations++; retire(); };
        bool quiet() => command == 'pause' ? observer.state.value['enabled'] == false :
            (observer.state.value['muted_until_ms']! as num) > DateTime.now().millisecondsSinceEpoch;
        Future<void> event(int generation) async {
          await messenger.handlePlatformMessage(events.name,
              const StandardMethodCodec().encodeSuccessEnvelope(snapshot(generation)), (_) {});
          await tester.pump();
        }
        try {
          observer.start();
          await tester.pump();
          agent.onScreenUserText!(words);
          await tester.pump();
          final setting = command == 'pause' ? observer.configure(enabled: true) :
              expectLater(observer.unmute(), throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'unsaved')));
          await tester.pump(const Duration(seconds: 2));
          expect(quiet(), isTrue);
          expect(samples, 0);
          if (command == 'pause') expect(observer.state.value['today_estimated_cny'], 2);
          if (outcome == 'quiet') {
            // The failed setting left native quiet. A later float action really did resume it.
            if (reads.isNotEmpty) reads.single.complete(snapshot(2, quiet: true));
            await setting;
            expect(quiet(), isTrue);
            await event(4);
            writes.first.complete(snapshot(2, quiet: true));
            await tester.pump(const Duration(seconds: 2));
            expect(quiet(), isFalse);
            expect(observer.state.value['today_estimated_cny'], 4);
            expect(samples, 1);
            expect(reads, hasLength(1));
          } else {
            expect(reads, hasLength(1));
            final refresh = Future.wait([observer.refresh(), if (outcome == 'superseded') observer.refresh()]);
            await tester.pump();
            expect(reads, hasLength(1), reason: 'settings joins the outstanding state read');
            if (outcome == 'new quiet') {
              agent.onScreenUserText!(words);
              await tester.pump();
              reads.first.complete(snapshot(3));
              await refresh;
              await setting;
              await event(4);
              await tester.pump(const Duration(seconds: 2));
              expect(quiet(), isTrue);
              expect(samples, 0);
              writes.last.complete(snapshot(5, quiet: true));
              await tester.pump();
              await event(6);
              expect(quiet(), isFalse);
            } else if (outcome == 'retry') {
              reads.first.completeError(PlatformException(code: 'read_failed'));
              await tester.pump();
              expect(reads, hasLength(2));
              reads.last.completeError(PlatformException(code: 'still_unavailable'));
              await refresh;
              await setting;
              await tester.pump(const Duration(seconds: 2));
              expect(reads, hasLength(2));
              expect(quiet(), isTrue);
              expect(samples, 0);
              await event(4);
              expect(reads, hasLength(3));
              reads.last.complete(snapshot(4));
              await tester.pump();
              expect(quiet(), isFalse);
            } else {
              await observer.configure(enabled: true);
              expect(quiet(), isFalse);
              final before = cancellations;
              reads.first.completeError(PlatformException(code: 'late_failure'));
              await tester.pump();
              expect(reads, hasLength(1), reason: 'both refreshes already have the newer settings acknowledgement');
              await refresh;
              await setting;
              expect(cancellations, before, reason: 'an obsolete failure cannot retire current observation');
              expect(quiet(), isFalse);
            }
          }
          expect(settings, outcome == 'superseded' ? 2 : 1);
        } finally {
          agent.onScreenCancelled = retire;
          observer.dispose();
          for (final reply in [...writes, ...reads]) {
            if (!reply.isCompleted) reply.complete(snapshot(7));
          }
          await tester.pump();
          agent.dispose();
          messenger.setMockMethodCallHandler(phone, null);
          messenger.setMockMethodCallHandler(events, null);
        }
      });
    }
  }

  for (final (words, op, earlier) in [
    ('Stop looking.', 'pause', 'refresh'), ('Be quiet for now.', 'mute', 'refresh'),
    ('Stop looking.', 'pause', 'cost'), ('Be quiet for now.', 'mute', 'cost'),
    ('Stop looking.', 'pause', 'unmute'), ('Be quiet for now.', 'mute', 'configure'),
    ('Stop looking.', 'pause', 'request_projection'), ('Be quiet for now.', 'mute', 'request_usage_access'),
  ]) {
    testWidgets('an earlier $earlier reply cannot confirm a later $op', (tester) async {
      const phone = MethodChannel('dsh/phone');
      const states = MethodChannel('dsh/companion_screen/state');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final pendingState = Completer<Map<String, Object?>>();
      final command = Completer<Map<String, Object?>>();
      final deadline = DateTime.now().millisecondsSinceEpoch + 3660000;
      var stateCalls = 0;
      var samples = 0;
      var probes = 0;
      Map<String, Object?> snapshot(int generation, {bool quiet = false}) => {
        'generation': generation, 'resident_active': true, 'frequency': 'live',
        'enabled': !(quiet && op == 'pause'), 'muted_until_ms': quiet && op == 'mute' ? deadline : 0,
        'vision_enabled': false, 'today_estimated_cny': generation.toDouble(),
      };
      messenger.setMockMethodCallHandler(states, (_) async => null);
      messenger.setMockMethodCallHandler(phone, (call) async {
        if (call.method == 'companionScreenSample') {
          if ((call.arguments as Map?)?['probe'] == true) {
            probes++;
            return {'status': 'unknown_application'};
          }
          samples++;
          return {'status': 'unknown_application'};
        }
        if (call.method != 'companionScreenState') return null;
        final operation = (call.arguments as Map?)?['op'];
        if ((operation ?? 'refresh') == earlier) { stateCalls++; return pendingState.future; }
        if (operation == op) return command.future;
        return snapshot(1);
      });
      final agent = CompanionAgent(client: http.Client.new, mind: () => const CompanionMind.deepseek());
      final observer = CompanionScreenObserver(agent: agent);
      bool quiet() => op == 'pause' ? observer.state.value['enabled'] == false :
          (observer.state.value['muted_until_ms']! as num) > DateTime.now().millisecondsSinceEpoch;
      Future<void> event(Map<String, Object?> value) async {
        await messenger.handlePlatformMessage(states.name, const StandardMethodCodec().encodeSuccessEnvelope(value), (_) {});
        await tester.pump();
      }
      try {
        observer.start();
        await tester.pump();
        final Future<void>? reply;
        if (earlier == 'cost') {
          agent.onScreenCost!('prior-screen-request', 1000, .25);
          reply = null;
        } else {
          reply = switch (earlier) {
            'unmute' => observer.unmute(),
            'configure' => observer.configure(frequency: 'live'),
            'request_projection' => observer.requestProjection(),
            'request_usage_access' => observer.requestUsageAccess(),
            _ => observer.refresh(),
          };
        }
        await tester.pump();
        expect(stateCalls, 1);
        final readBeforeCommand = snapshot(2, quiet: true);
        final restoredBeforeCommand = snapshot(3);
        agent.onScreenUserText!(words);
        await tester.pump();
        pendingState.complete(readBeforeCommand);
        if (reply != null) await reply;
        await tester.pump();
        await event(restoredBeforeCommand);
        await tester.pump(const Duration(seconds: 2));
        expect(quiet(), isTrue);
        expect(samples, 0);
        expect(probes, 0);
        expect(observer.state.value['today_estimated_cny'], 3);
        command.complete(snapshot(4, quiet: true));
        await tester.pump();
        await event(snapshot(5));
        await tester.pump(const Duration(seconds: 2));
        expect(quiet(), isFalse);
        expect(samples, 1, reason: 'native watching can resume after the current command is confirmed');
        expect(stateCalls, 1);
      } finally {
        if (!command.isCompleted) command.complete(snapshot(4));
        if (!pendingState.isCompleted) pendingState.complete(snapshot(2));
        observer.dispose();
        await tester.pump();
        agent.dispose();
        messenger.setMockMethodCallHandler(phone, null);
        messenger.setMockMethodCallHandler(states, null);
      }
    });
  }

  for (final (words, op) in [('Stop looking.', 'pause'), ('Be quiet for now.', 'mute')]) {
    for (final finish in ['clean', 'new command', 'disposed', 'other field', 'other setting']) {
      testWidgets('failed quiet reads back off for $op until $finish', (tester) async {
        const phone = MethodChannel('dsh/phone');
        final messenger = tester.binding.defaultBinaryMessenger;
        final reads = <Completer<Object?>>[];
        final laterCommand = Completer<Object?>();
        final deadline = DateTime.now().millisecondsSinceEpoch + 3600000;
        final other = op == 'pause' ? 'mute' : 'pause';
        var writes = 0;
        Map<String, Object?> snapshot(int generation, {bool enabled = true, int muted = 0}) => {
          'generation': generation, 'enabled': enabled, 'muted_until_ms': muted, 'resident_active': false,
          'today_estimated_cny': generation.toDouble(),
        };
        messenger.setMockMethodCallHandler(phone, (call) async {
          if (call.method != 'companionScreenState') return null;
          final operation = (call.arguments as Map?)?['op'];
          if (operation == null) {
            final result = Completer<Object?>();
            reads.add(result);
            return result.future;
          }
          if (operation == op && writes++ == 0) throw PlatformException(code: 'unsaved');
          if (operation == other) return laterCommand.future;
          if (operation == 'configure') return snapshot(30, enabled: (call.arguments as Map)['enabled'] == true);
          return snapshot(30);
        });
        final agent = CompanionAgent(client: http.Client.new, mind: () => const CompanionMind.deepseek());
        final observer = CompanionScreenObserver(agent: agent);
        bool quiet(String field) => field == 'pause' ? observer.state.value['enabled'] == false :
            (observer.state.value['muted_until_ms'] as num? ?? 0) > DateTime.now().millisecondsSinceEpoch;
        try {
          agent.onScreenUserText!(words);
          await tester.pump();
          expect(reads, hasLength(1));
          reads.single.completeError(PlatformException(code: 'read_failed'));
          await tester.pump();
          expect(quiet(op), isTrue);
          if (finish == 'new command' || finish == 'disposed') {
            if (finish == 'disposed') {
              observer.dispose();
            } else if (op == 'pause') {
              await observer.configure(enabled: true);
            } else {
              await observer.unmute();
            }
            await tester.pump(const Duration(minutes: 2));
            expect(reads, hasLength(1));
            return;
          }

          for (final (index, delay) in [4, 8, 16, 30, 30].indexed) {
            await tester.pump(Duration(milliseconds: delay * 1000 - 1));
            expect(reads, hasLength(index + 1), reason: 'no early retry');
            await tester.pump(const Duration(milliseconds: 1));
            expect(reads, hasLength(index + 2), reason: 'the pending command retries without another event');
            await tester.pump(const Duration(seconds: 40));
            expect(reads, hasLength(index + 2), reason: 'one read stays in flight');
            final read = reads.last;
            if (finish == 'other setting') {
              if (op == 'pause') {
                await observer.unmute();
              } else {
                await observer.configure(enabled: false);
              }
              final before = quiet(other);
              read.complete(snapshot(30, muted: op == 'pause' ? deadline : 0));
              await tester.pump();
              expect(quiet(other), before, reason: 'one command recovers while the other keeps its own acknowledgement');
              break;
            }
            if (finish == 'other field') {
              agent.onScreenUserText!(other == 'pause' ? 'Stop looking.' : 'Be quiet for now.');
              await tester.pump();
              expect(quiet(other), isTrue);
              read.complete(snapshot(10, enabled: true, muted: 0));
              await tester.pump();
              expect(quiet(op), isFalse);
              expect(quiet(other), isTrue, reason: 'the recovering read predates a command on this field');
              expect(observer.state.value['today_estimated_cny'], 10.0);
              laterCommand.complete(snapshot(11, enabled: other != 'pause', muted: other == 'mute' ? deadline : 0));
              break;
            }
            if (index == 0) {
              read.complete({...snapshot(10), 'error': 'unavailable'});
            } else if (index == 1) {
              read.complete(snapshot(10)..remove('muted_until_ms'));
            } else if (index == 2) {
              read.complete(snapshot(10)..remove('generation'));
            } else if (index == 3) {
              read.complete(null);
            } else {
              read.complete(snapshot(12));
            }
            await tester.pump();
            expect(quiet(op), index < 4);
          }
          final count = reads.length;
          await tester.pump(const Duration(minutes: 2));
          expect(reads, hasLength(count), reason: 'a clean confirmation ends the retry chain');
          expect(quiet(op), isFalse);
        } finally {
          observer.dispose();
          if (!laterCommand.isCompleted) laterCommand.complete(snapshot(40));
          for (final read in reads) {
            if (!read.isCompleted) read.complete(snapshot(40));
          }
          await tester.pump();
          agent.dispose();
          messenger.setMockMethodCallHandler(phone, null);
        }
      });
    }
  }

  testWidgets('failed quiet reads reuse an earlier in-flight scope after the other field changes', (tester) async {
    const phone = MethodChannel('dsh/phone');
    final messenger = tester.binding.defaultBinaryMessenger;
    final reads = <Completer<Object?>>[];
    final unmute = Completer<Object?>();
    Map<String, Object?> snapshot() => {'enabled': true, 'muted_until_ms': 0, 'resident_active': false, 'generation': 1};
    messenger.setMockMethodCallHandler(phone, (call) async {
      final operation = (call.arguments as Map?)?['op'];
      if (operation == 'pause' || operation == 'mute') throw PlatformException(code: 'unsaved');
      if (operation == 'unmute') return unmute.future;
      if (operation != null) return snapshot();
      final read = Completer<Object?>();
      reads.add(read);
      return read.future;
    });
    final agent = CompanionAgent(client: http.Client.new, mind: () => const CompanionMind.deepseek());
    final observer = CompanionScreenObserver(agent: agent);
    try {
      agent.onScreenUserText!('Stop looking.');
      await tester.pump();
      agent.onScreenUserText!('Be quiet for now.');
      await tester.pump();
      expect(reads, hasLength(2), reason: 'the first read cannot confirm the later mute');
      final setting = observer.unmute();
      final refresh = Future.wait([observer.refresh(), observer.refresh()]);
      await tester.pump();
      expect(reads, hasLength(2), reason: 'an outstanding read already covers the same pause command');
      unmute.complete(snapshot());
      for (final read in reads) { read.complete(snapshot()); }
      await setting;
      await refresh;
      await tester.pump(const Duration(minutes: 2));
      expect(reads, hasLength(2));
      expect(observer.state.value['enabled'], true);
      expect(observer.state.value['muted_until_ms'], 0);
    } finally {
      observer.dispose();
      if (!unmute.isCompleted) unmute.complete(snapshot());
      for (final read in reads) {
        if (!read.isCompleted) read.complete(snapshot());
      }
      await tester.pump();
      agent.dispose();
      messenger.setMockMethodCallHandler(phone, null);
    }
  });

  testWidgets('inactive screen polling backs off, skips vision checks and resumes after wake or restart', (tester) async {
    const phone = MethodChannel('dsh/phone');
    const states = MethodChannel('dsh/companion_screen/state');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var resident = false;
    var enabled = true;
    var generation = 0;
    var sampleStatus = 'inactive';
    var samples = 0;
    var visionChecks = 0;
    messenger.setMockMethodCallHandler(states, (_) async => null);
    messenger.setMockMethodCallHandler(phone, (call) async {
      final args = call.arguments as Map?;
      if (call.method == 'companionScreenState') {
        if (args?['op'] == 'resident') {
          resident = args?['active'] == true;
          generation++;
        }
        if (args?['op'] == 'configure' && args?['enabled'] is bool) {
          enabled = args!['enabled'] as bool;
          generation++;
        }
        return {
          'enabled': enabled,
          'resident_active': resident,
          'generation': generation,
          'frequency': 'live',
          'vision_enabled': true,
          'image_capture_supported': true,
        };
      }
      if (call.method == 'companionScreenSample') {
        samples++;
        return {'status': sampleStatus};
      }
      return null;
    });
    // No widgets, room, Host or model are opened. The real Observer uses fake
    // timer time; its bare Agent makes each vision refresh report unavailable.
    final agent = CompanionAgent(client: http.Client.new, mind: () => const CompanionMind.deepseek());
    final observer = CompanionScreenObserver(agent: agent);
    observer.state.addListener(() {
      if (observer.state.value['vision_status'] == 'unavailable') visionChecks++;
    });
    try {
      observer.start();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(samples, 1);
      expect(visionChecks, 1, reason: 'the first probe has not learned that native is inactive yet');
      await tester.pump(const Duration(seconds: 10));
      expect(samples, 1, reason: 'inactive must not keep the normal two-second polling cadence');
      expect(visionChecks, 1);

      agent.onScreenRouteChanged?.call();
      await tester.pump();
      await observer.refresh();
      expect(observer.state.value['vision_status'], 'unchecked');
      expect(visionChecks, 1, reason: 'route changes and explicit refresh also respect known inactivity');

      sampleStatus = 'unknown_application';
      await tester.pump(const Duration(seconds: 20));
      expect(samples, 2, reason: 'the next 30-second text probe detects waking');
      expect(visionChecks, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(samples, 3, reason: 'a non-inactive reply restores normal polling');
      expect(visionChecks, 2);

      sampleStatus = 'inactive';
      await tester.pump(const Duration(seconds: 2));
      expect(samples, 4);
      observer.stop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));
      expect(samples, 4);
      sampleStatus = 'unknown_application';
      observer.start();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(samples, 5, reason: 'a new resident start does not inherit the old inactive delay');

      sampleStatus = 'inactive';
      await tester.pump(const Duration(seconds: 2));
      expect(samples, 6);
      await observer.configure(enabled: false);
      await tester.pump(const Duration(seconds: 30));
      expect(samples, 6);
      sampleStatus = 'unknown_application';
      await observer.configure(enabled: true);
      await tester.pump(const Duration(seconds: 2));
      expect(samples, 7, reason: 'switching watching back on starts with the normal cadence');

      observer.setReducedPower(true);
      sampleStatus = 'inactive';
      await tester.pump(const Duration(seconds: 4));
      expect(samples, 8);
      await tester.pump(const Duration(seconds: 10));
      expect(samples, 8, reason: 'reduced power also uses the inactive backoff');
      sampleStatus = 'unknown_application';
      await tester.pump(const Duration(seconds: 20));
      expect(samples, 9);
      await tester.pump(const Duration(seconds: 3));
      expect(samples, 9);
      await tester.pump(const Duration(seconds: 1));
      expect(samples, 10, reason: 'waking restores the existing four-second reduced-power cadence');

      observer.dispose();
      await tester.pump();
      await tester.pump(const Duration(seconds: 60));
      expect(samples, 10, reason: 'disposing leaves no polling timer behind');
    } finally {
      observer.dispose();
      await tester.pump();
      agent.dispose();
      messenger.setMockMethodCallHandler(phone, null);
      messenger.setMockMethodCallHandler(states, null);
    }
  });

  for (final blocked in ['unchanged', 'protected', 'phone_busy', 'ocr_unavailable']) {
    testWidgets('active $blocked capture backs off, then recovers and cancels its retry', (tester) async {
      const phone = MethodChannel('dsh/phone');
      const states = MethodChannel('dsh/companion_screen/state');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var resident = false;
      var generation = 0;
      var status = blocked;
      var captures = 0;
      var app = 'test.first';
      String? nextApp;
      var packageKnown = true;
      var visionAttempts = 0;
      final permits = <String>[];
      messenger.setMockMethodCallHandler(states, (_) async => null);
      messenger.setMockMethodCallHandler(phone, (call) async {
        final args = call.arguments as Map?;
        if (call.method == 'companionScreenState') {
          if (args?['op'] == 'permit') permits.add(args!['tier'] as String);
          if (args?['op'] == 'resident') {
            resident = args?['active'] == true;
            generation++;
          }
          return {'enabled': true, 'resident_active': resident, 'generation': generation,
            'frequency': 'live', 'vision_enabled': true, 'image_capture_supported': true};
        }
        if (call.method == 'companionScreenSample') {
          if (args?['probe'] == true) {
            return status == 'phone_busy' ? {'status': 'phone_busy'} : {'status': 'active', 'package_name': app};
          }
          captures++;
          final capturedApp = app;
          if (nextApp != null) {
            app = nextApp!;
            nextApp = null;
          }
          return {
            'status': status,
            if (packageKnown && status != 'observed' && status != 'phone_busy') 'package_name': capturedApp,
            if (status == 'observed') ...{
              'sample_id': 'readable', 'text': 'Reading page', 'package_name': 'reader',
              'capture_method': 'tree', 'observed_at_ms': 1000,
            },
          };
        }
        return null;
      });
      final agent = CompanionAgent(client: http.Client.new, mind: () => const CompanionMind.deepseek());
      final observer = CompanionScreenObserver(agent: agent);
      // The bare Agent has no live image route. This counts the observable
      // capability preflight, not an HTTP GET or a device capture.
      observer.state.addListener(() {
        if (observer.state.value['vision_status'] == 'unavailable') visionAttempts++;
      });
      Future<void> advance(int seconds) async {
        for (var second = 0; second < seconds; second++) {
          await tester.pump(const Duration(seconds: 1));
        }
      }
      try {
        observer.start();
        await tester.pump();
        await advance(2);
        expect(captures, 1);
        expect(visionAttempts, 1);
        await advance(2);
        expect(captures, 1, reason: 'a known blocked capture is not retried at the next two-second tick');
        expect(visionAttempts, 1, reason: 'backoff precedes capability discovery as well as capture');
        await advance(60);
        expect(captures, inInclusiveRange(3, 7), reason: 'retry is bounded but still discovers recovery');
        expect(visionAttempts, captures);
        expect(permits, isEmpty, reason: 'an unreadable sample has no model or presentation permit');

        // A foreground app is available again once the phone controls have closed.
        if (blocked == 'phone_busy') status = 'unchanged';
        final beforeSwitch = captures;
        app = 'test.second';
        await advance(2);
        expect(captures, beforeSwitch + 1);
        await advance(2);
        expect(captures, beforeSwitch + 1, reason: 'the second blocked app has its own backoff');

        // A real native generation change retires the old retry. An active
        // non-backoff response then retains the ordinary polling cadence.
        final before = captures;
        generation++;
        status = 'unknown_application';
        await observer.refresh();
        await advance(2);
        expect(captures, before + 1);
        await advance(2);
        expect(captures, before + 2);
        status = 'observed';
        await advance(2);
        expect(permits, ['cheap'], reason: 'a readable tree can request its first glance after recovery');
        status = blocked;
        await advance(2);
        final stopped = captures;
        observer.stop();
        await tester.pump();
        await advance(60);
        expect(captures, stopped, reason: 'a pending retry cannot capture after stop');
        status = 'ocr_unavailable';
        nextApp = 'test.third';
        observer.start();
        await tester.pump();
        await advance(2);
        expect(captures, stopped + 1, reason: 'a new resident does not inherit the previous backoff');
        await advance(2);
        expect(captures, stopped + 2, reason: 'a switch during the failed capture leaves the new app eligible');
        await advance(2);
        expect(captures, stopped + 2, reason: 'the new app backs off only after its own failed capture');
        if (blocked == 'protected') {
          // The unreadable front window has no package. A probe sees a window behind it.
          status = 'protected';
          packageKnown = false;
          generation++;
          await observer.refresh();
          final beforeUnknown = captures;
          await advance(2);
          expect(captures, beforeUnknown + 1);
          await advance(2);
          expect(captures, beforeUnknown + 1, reason: 'the probed window cannot identify the blocked capture');
          // When both timers are due together, the poll may run before the retry expires.
          await advance(4);
          expect(captures, beforeUnknown + 2, reason: 'an unidentified window still gets its timed retry');
        }
        final beforeDispose = captures;
        observer.dispose();
        await tester.pump();
        await advance(60);
        expect(captures, beforeDispose);
      } finally {
        observer.dispose();
        await tester.pump();
        agent.dispose();
        messenger.setMockMethodCallHandler(phone, null);
        messenger.setMockMethodCallHandler(states, null);
      }
    });
  }

  for (final throws in [false, true]) {
    testWidgets('a retired validation cannot discard the next queued capture (error: $throws)', (tester) async {
      const channel = MethodChannel('dsh/phone');
      const events = MethodChannel('dsh/companion_screen/state');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final finishFirst = Completer<void>(), releasePhoneIo = Completer<void>(), finishNext = Completer<void>();
      var io = Future<void>.value();
      var requested = 0, checked = 0;
      var resident = false;
      final permits = <Object?>[];
      final replied = <String>[];
      messenger.setMockMethodCallHandler(events, (_) async => null);
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = call.arguments as Map?;
        if (call.method == 'companionScreenState') {
          if (args?['op'] == 'resident') resident = args?['active'] == true;
          if (args?['op'] == 'permit') permits.add(args?['sample_id']);
          return {'enabled': true, 'resident_active': resident, 'generation': 1,
            'frequency': 'live', if (args?['op'] == 'permit') 'allowed': true};
        }
        if (call.method != 'companionScreenSample') return null;
        final validate = args?['validate'];
        final id = validate == null ? 'sample-${++requested}' : validate as String;
        // Android runs validate and capture on the same serial phone executor.
        final firstCheck = validate != null && id == 'sample-1' && ++checked == 1;
        final reply = io.then((_) async {
          if (validate != null) {
            if (id == 'sample-1') {
              if (firstCheck) await finishFirst.future;
              if (!firstCheck && throws) throw PlatformException(code: 'phone_failed');
              return {'status': 'stale'};
            }
            return {'status': 'valid'};
          }
          if (id == 'sample-2') await finishNext.future;
          return {'status': 'observed', 'sample_id': id, 'text': id, 'package_name': 'test.reader',
            'observed_at_ms': 1, 'capture_method': 'tree', 'busy': false};
        });
        io = reply.then<void>((_) {}, onError: (Object _) {});
        // A phone self-check may occupy this same lane between the two validations.
        if (firstCheck) io = io.then((_) => releasePhoneIo.future);
        return reply.whenComplete(() => replied.add(validate == null ? 'read $id' : 'check $id'));
      });
      final agent = _StillClockAgent();
      final observer = CompanionScreenObserver(agent: agent);
      try {
        observer.start();
        await tester.pump();
        await tester.pump(const Duration(seconds: 2)); // A is awaiting its own validation.
        await tester.pump(const Duration(seconds: 2)); // A's occupancy check queues behind it.
        finishFirst.complete();
        await tester.pump(); // A no longer owns an in-flight sample.
        await tester.pump(const Duration(seconds: 2)); // B queues behind the old check.
        expect(requested, 2);
        expect(checked, 2);
        releasePhoneIo.complete();
        await tester.pump();
        finishNext.complete();
        await tester.pump();
        expect(replied.take(4), ['read sample-1', 'check sample-1', 'check sample-1', 'read sample-2']);
        expect(permits, ['sample-1', 'sample-2']);
      } finally {
        if (!finishFirst.isCompleted) finishFirst.complete();
        if (!releasePhoneIo.isCompleted) releasePhoneIo.complete();
        if (!finishNext.isCompleted) finishNext.complete();
        observer.dispose();
        await tester.pump();
        agent.dispose();
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(events, null);
      }
    });
  }

  testWidgets('a missing reading leaves a same-app change eligible on the next tick', (tester) async {
    const phone = MethodChannel('dsh/phone');
    const states = MethodChannel('dsh/companion_screen/state');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var resident = false;
    var page = 'A';
    final sampled = <String>[];
    final finished = <Map>[];
    messenger.setMockMethodCallHandler(states, (_) async => null);
    messenger.setMockMethodCallHandler(phone, (call) async {
      final args = call.arguments as Map?;
      if (call.method == 'companionScreenState') {
        if (args?['op'] == 'resident') resident = args?['active'] == true;
        if (args?['op'] == 'finish') finished.add(Map.of(args!));
        return {
          'enabled': true, 'resident_active': resident, 'generation': 1,
          'frequency': 'live', 'vision_enabled': false,
          if (args?['op'] == 'permit') 'allowed': true,
        };
      }
      if (call.method == 'companionScreenSample') {
        if (args?['probe'] == true) return {'status': 'active', 'package_name': 'test.reader'};
        if (args?['validate'] != null) return {'status': 'valid'};
        sampled.add(page);
        return {
          'status': 'observed', 'sample_id': 'sample-${sampled.length}',
          'text': 'Page $page', 'package_name': 'test.reader',
          'observed_at_ms': DateTime.now().millisecondsSinceEpoch,
          'capture_method': 'tree', 'busy': false,
        };
      }
      return null;
    });
    // No room is attached, so the real classifier returns null. Timer time is
    // controlled and the elapsed clock stands still, so the old interval stays pending.
    final agent = _StillClockAgent();
    final observer = CompanionScreenObserver(agent: agent);
    try {
      observer.start();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(sampled, ['A']);
      expect(finished, isEmpty);
      page = 'B';
      await tester.pump(const Duration(seconds: 2));
      expect(sampled, ['A', 'B'], reason: 'no valid reading or presentation consumed the first glance');
      expect(finished, isEmpty, reason: 'a missing classifier result is not an explicit skip');
    } finally {
      observer.dispose();
      await tester.pump();
      agent.dispose();
      messenger.setMockMethodCallHandler(phone, null);
      messenger.setMockMethodCallHandler(states, null);
    }
  });

  testWidgets('observer cancels timer during mute and screen-off, and skips isPresenting during retry backoff', (
    tester,
  ) async {
    const phone = MethodChannel('dsh/phone');
    const states = MethodChannel('dsh/companion_screen/state');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var resident = false;
    var generation = 0;
    var muteUntil = 0;
    var status = 'unchanged';
    var app = 'test.same';
    var probes = 0;
    var captures = 0;
    var presentingChecks = 0;
    messenger.setMockMethodCallHandler(states, (_) async => null);
    messenger.setMockMethodCallHandler(phone, (call) async {
      final args = call.arguments as Map?;
      if (call.method == 'companionScreenState') {
        if (args?['op'] == 'resident') {
          resident = args?['active'] == true;
          generation++;
        } else if (args?['op'] == 'mute') {
          muteUntil = DateTime.now().millisecondsSinceEpoch + 10000;
          generation++;
        } else if (args?['op'] == 'unmute') {
          muteUntil = 0;
          generation++;
        }
        return {
          'enabled': true,
          'resident_active': resident,
          'generation': generation,
          'muted_until_ms': muteUntil,
          'frequency': 'live',
          'vision_enabled': false,
        };
      }
      if (call.method == 'companionScreenSample') {
        if (args?['probe'] == true) {
          probes++;
          return {'status': 'active', 'package_name': app};
        }
        captures++;
        return {'status': status, 'package_name': app};
      }
      return null;
    });
    final agent = _StillClockAgent();
    final observer = CompanionScreenObserver(
      agent: agent,
      isPresenting: () async {
        presentingChecks++;
        return false;
      },
    );
    try {
      observer.start();
      await tester.pump();
      // First tick triggers capture ('unchanged'), entering 4s retry backoff.
      await tester.pump(const Duration(seconds: 2));
      expect(captures, 1);
      expect(presentingChecks, 1);

      // During retry backoff on the same package, probe checks package switch without calling isPresenting().
      await tester.pump(const Duration(seconds: 2));
      expect(probes, 1);
      expect(captures, 1);
      expect(presentingChecks, 1, reason: 'skip overlay.status() during retry backoff when package is unchanged');

      // Screen off (interactive == false) cancels the polling timer completely (no 30s fallback probes).
      observer.setInteractive(false);
      await tester.pump();
      final probesBeforeOff = probes;
      final capturesBeforeOff = captures;
      await tester.pump(const Duration(seconds: 90));
      expect(probes, probesBeforeOff);
      expect(captures, capturesBeforeOff);

      // Screen on (interactive == true) resumes normal polling immediately.
      observer.setInteractive(true);
      await tester.pump(const Duration(seconds: 2));
      expect(captures, capturesBeforeOff + 1);

      // Muting cancels the 2s timer; no ticks wake while muted, and unmute resumes immediately.
      agent.onScreenUserText?.call('Be quiet');
      await tester.pump();
      final probesWhileMuted = probes;
      final capturesWhileMuted = captures;
      await tester.pump(const Duration(seconds: 6));
      expect(probes, probesWhileMuted);
      expect(captures, capturesWhileMuted);

      await observer.unmute();
      await tester.pump();
      app = 'test.next';
      await tester.pump(const Duration(seconds: 2));
      expect(captures, greaterThan(capturesWhileMuted));

      // When a timed mute expires on its own (without calling unmute()), _scheduleMuteEnd()
      // must re-arm the sampling timer automatically.
      muteUntil = DateTime.now().millisecondsSinceEpoch + 40;
      generation++;
      await observer.refresh();
      await tester.pump();
      final capturesBeforeExpiry = captures;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 60));
      app = 'test.after_mute';
      await tester.pump(const Duration(seconds: 2));
      expect(
        captures,
        greaterThan(capturesBeforeExpiry),
        reason: 'sampling must resume automatically when a timed mute expires',
      );
    } finally {
      observer.dispose();
      await tester.pump();
      agent.dispose();
      messenger.setMockMethodCallHandler(phone, null);
      messenger.setMockMethodCallHandler(states, null);
    }
  });

  testWidgets('skips companionScreenSample when isPresenting turns true while async prepareScreenVision resolves null', (
    tester,
  ) async {
    const phone = MethodChannel('dsh/phone');
    const states = MethodChannel('dsh/phone/companion_screen_state');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const selection = ModelSelection(provider: 'deepseek', model: 'deepseek-chat');
    final catalog = ModelCatalog.fromJson({
      'groups': [
        {
          'id': 'deepseek',
          'name': 'DeepSeek',
          'models': [
            {'id': 'deepseek-chat', 'name': 'DeepSeek Chat'},
          ],
        },
      ],
    });
    var nativeGeneration = 1;
    var captures = 0;
    var presentingChecks = 0;
    var presenting = false;
    final capabilityStarted = Completer<void>();
    final capabilityGate = Completer<void>();
    final dshClient = DshClient(_DelayedNotFoundConnection(capabilityStarted, capabilityGate));
    addTearDown(dshClient.close);

    messenger.setMockMethodCallHandler(states, (_) async => null);
    messenger.setMockMethodCallHandler(phone, (call) async {
      if (call.method == 'companionScreenState') {
        return {
          'enabled': true,
          'resident_active': true,
          'generation': nativeGeneration,
          'muted_until_ms': 0,
          'frequency': 'live',
          'vision_enabled': true,
          'image_capture_supported': true,
          'vision_host': companionHostKey(HostRef.local),
          'vision_selection': selection.toJson(),
        };
      }
      if (call.method == 'companionScreenSample') {
        captures++;
        return {'status': 'unchanged', 'package_name': 'test.app'};
      }
      return null;
    });

    final agentProvider = Provider<_StillClockAgent>((ref) => _StillClockAgent(ref: ref));
    final container = ProviderContainer(
      overrides: [
        readListLiveConnectionProvider.overrideWithValue(HostConnection(client: dshClient, isLocal: true)),
        currentModelCatalogProvider.overrideWithValue(catalog),
        modelSelectionScopeProvider.overrideWithValue(Object()),
      ],
    );
    addTearDown(container.dispose);
    final agent = container.read(agentProvider);
    final observer = CompanionScreenObserver(
      agent: agent,
      isPresenting: () async {
        presentingChecks++;
        return presenting;
      },
    );
    try {
      observer.start();
      await tester.pump();
      // First tick triggers async prepareScreenVision() over the mocked DshClient.
      await tester.pump(const Duration(seconds: 2));
      expect(capabilityStarted.isCompleted, isTrue);
      expect(presentingChecks, 1);

      // While prepareScreenVision() is in flight, presentation begins AND native
      // state generation bumps so _refreshVision() returns null.
      presenting = true;
      nativeGeneration = 2;
      final refreshing = observer.refresh();
      await tester.pump();
      capabilityGate.complete();
      await refreshing;
      await tester.pump();
      await tester.pump();

      expect(presentingChecks, 2, reason: 'must re-check isPresenting after async prepareScreenVision returns null');
      expect(captures, 0, reason: 'must not capture screen when presentation started during prepareScreenVision');
    } finally {
      if (!capabilityGate.isCompleted) capabilityGate.complete();
      observer.dispose();
      await tester.pump();
      agent.dispose();
      messenger.setMockMethodCallHandler(phone, null);
      messenger.setMockMethodCallHandler(states, null);
    }
  });
}

class _StillClockAgent extends CompanionAgent {
  _StillClockAgent({super.ref}) : super(client: http.Client.new, mind: () => const CompanionMind.deepseek());

  @override
  int get screenElapsedMs => 0;
}

class _DelayedNotFoundConnection extends DshConnection {
  _DelayedNotFoundConnection(this._started, this._gate) : super(Uri.parse('http://127.0.0.1:1'));

  final Completer<void> _started;
  final Completer<void> _gate;

  @override
  Future<DshHttpResponse> get(
    String path, {
    Map<String, String>? query,
    Map<String, String>? headers,
    Duration? timeout,
    bool followRedirects = true,
    int? maxResponseBytes,
  }) async {
    if (!_started.isCompleted) _started.complete();
    await _gate.future;
    return DshHttpResponse(404, 'text/plain', Uint8List(0));
  }
}
