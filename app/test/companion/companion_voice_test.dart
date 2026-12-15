// Her voice: sentences read as they complete, her mouth on the engine's word
// boundaries, silence the moment the person types.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_app/companion/companion_keeper.dart';
import 'package:dsh_app/companion/companion_pack.dart';
import 'package:dsh_app/companion/companion_voice.dart';
import 'package:dsh_app/companion/companion_voice_source.dart';
import 'package:dsh_app/ui/companion/companion_voice_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dsh_app/l10n/gen/app_localizations.dart';
import 'package:dsh_app/phone/phone_channel.dart' show PhoneStatus;
import 'package:dsh_app/speech/speech_settings.dart' show companionEffectiveVoiceProvider;
import 'package:dsh_app/state/android_features.dart' show operatingSystemProvider;
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/ui/companion/companion_page.dart';
import 'package:dsh_app/ui/companion/companion_stage.dart';
import 'package:dsh_app/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'phone_keeper_fake.dart';

const _channel = MethodChannel('dsh/companion_voice');

void main() {
  group('companionSpeakable', () {
    test('the room retains only the spoken stop when its selector arrives in the first frame', () {
      final (first, cut) = companionSpeakable('Sent!\uFE00', 0, final_: false);
      expect((first, cut), ('Sent!', 5));
      expect(companionSpeakable('Sent!', cut, final_: false), ('', 5));
      expect(companionSpeakable('Sent!\uFE00', cut, final_: true), ('', 5));
      expect(companionSpeakable('Sent!\u{E0100}', 0, final_: false), ('Sent!', 5));
      expect(companionSpeakable('Sent! Next sentence!', cut, final_: false), ('Next sentence!', 20));
    });

    test('accented stops retain a stable spoken prefix when a selector is withdrawn', () {
      for (final tail in ['\u0301\uFE00', '\uFE00\u0301']) {
        expect(companionSpeakable('Sent!$tail', 0, final_: false), ('Sent!', 5));
        expect(companionSpeakable('Sent!\u0301', 5, final_: false), ('', 5));
      }
    });

    test('whole sentences while streaming, the rest once finished', () {
      expect(companionSpeakable('Hello', 0, final_: false), ('', 0));
      expect(companionSpeakable('Hello! Today', 0, final_: false), ('Hello!', 6));
      expect(companionSpeakable('Hello! I am so tired today! I', 6, final_: false), ('I am so tired today!', 27));
      expect(companionSpeakable('Hello! I am so tired today! I am', 27, final_: true), ('I am', 32));
      expect(companionSpeakable('Hello!', 6, final_: true), ('', 6));
    });

    test('a late selector leaves the spoken stop and its cursor alone until another sentence', () {
      final (first, from) = companionSpeakable('Sent!', 0, final_: false);
      expect(first, 'Sent!');
      expect(companionSpeakable('Sent!\uFE00', from, final_: false), ('', from));
      const continued = 'Sent!\uFE00Wa';
      final (correction, to) = companionSpeakable(continued, from, final_: false);
      expect((correction, to), ('', from));
      expect(companionSpeakable('${continued}i', to, final_: false), ('', to));
      expect(companionSpeakable('${continued}it!', to, final_: false), ('Wait!', 11));
    });

    test('a retry that took words back starts over from where it now ends', () {
      expect(companionSpeakable('Okay!', 10, final_: false), ('', 5));
    });
  });

  group('CompanionPhoneLines', () {
    test('an intact final sentence outranks a previously observed tail after a prefix rewrite', () {
      final lines = CompanionPhoneLines();
      for (final words in ['South! East!', 'South! East! Behind.', 'West! East! East behind']) {
        lines.read(words, steps: 1, running: true);
      }
      expect(lines.read('West! East! East behind then', steps: 1, running: true), (line: 'East behind then', say: ''));
    });

    test('her line before a step is said as the step starts, even without a full stop', () {
      final lines = CompanionPhoneLines();
      // Streaming her first line: nothing whole to say yet.
      expect(lines.read('I will open the calculator first', steps: 0, running: true), (line: 'I will open the calculator first', say: ''));
      // She opens the calculator: that line is done.
      expect(lines.read('I will open the calculator first', steps: 1, running: true), (line: 'I will open the calculator first', say: 'I will open the calculator first'));
      // The bubble moves on to the next line; a whole sentence is said as it comes.
      expect(lines.read('I will open the calculator first\nOkay, tap 7!', steps: 1, running: true), (line: 'Okay, tap 7!', say: 'Okay, tap 7!'));
      // Two steps with nothing said between: nothing to say, the line stays.
      expect(lines.read('I will open the calculator first\nOkay, tap 7!', steps: 3, running: true), (line: 'Okay, tap 7!', say: ''));
      // The reply is in: the rest is said.
      expect(lines.read('I will open the calculator first\nOkay, tap 7!\nDone, it is 7', steps: 3, running: false), (line: 'Done, it is 7', say: 'Done, it is 7'));
    });

    for (final lateSelector in [false, true]) {
      test('streaming past a decorated sentence end speaks it once (late selector: $lateSelector)', () {
        final lines = CompanionPhoneLines();
        String say(String words) => lines.read(words, steps: 0, running: true).say;
        if (lateSelector) {
          expect(say('Sent!'), 'Sent!');
        }
        const complete = 'Sent!\uFE00';
        expect(say(complete), lateSelector ? '' : 'Sent!');
        expect(say('${complete}W'), isEmpty);
        expect(say('${complete}Wa'), isEmpty);
        expect(say('${complete}Wait!'), 'Wait!');
      });
    }

    test('a late decoration of a completed step does not open a punctuation-only bubble', () {
      final lines = CompanionPhoneLines();
      lines.read('Wait a moment!', steps: 1, running: true);
      expect(lines.read('Wait a moment!\uFE00', steps: 1, running: true), (line: '', say: ''));
      expect(lines.read('Wait a moment!\uFE00Wait', steps: 1, running: true), (line: 'Wait', say: ''));
      expect(lines.read('Wait a moment!\uFE00Wait a moment!', steps: 1, running: true), (line: 'Wait a moment!', say: 'Wait a moment!'));
    });

    test('removing a decoration from a spoken stop does not speak that stop again', () {
      final lines = CompanionPhoneLines();
      lines.read('Wait a moment!\uFE00', steps: 1, running: true);
      expect(lines.read('Wait a moment!', steps: 1, running: true), (line: '', say: ''));
      expect(lines.read('Wait a moment!', steps: 1, running: false), (line: '', say: ''));
      expect(lines.read('Wait a moment! Next sentence!', steps: 1, running: true), (line: 'Next sentence!', say: 'Next sentence!'));
    });

    for (final (whole, shorter) in [('👍🏽!', '👍'), ('e\u0301!', 'e'), ('👩‍🚀Here!', '👩')]) {
      test('a completed rollback speaks the changed character only once ($shorter)', () {
        final lines = CompanionPhoneLines();
        lines.read(whole, steps: 1, running: true);
        expect(lines.read(shorter, steps: 1, running: true), (line: shorter, say: ''));
        expect(lines.read(shorter, steps: 1, running: false).say, shorter);
        expect(lines.read(shorter, steps: 1, running: false).say, isEmpty);
      });
    }

    test('a retried round that took words back is not said again', () {
      final lines = CompanionPhoneLines();
      lines.read('Okay, tap 7!', steps: 1, running: true);
      expect(lines.read('Okay,', steps: 1, running: true).say, '');
    });

    test("the Host's saved reply rewriting what she said is said and shown again from the change", () {
      final lines = CompanionPhoneLines();
      expect(lines.read('East!', steps: 1, running: true), (line: 'East!', say: 'East!'));
      expect(lines.read('West!', steps: 1, running: true), (line: 'West!', say: 'West!'));
      // Past the rewrite, her line since the step goes on as before.
      expect(lines.read('West! Okay', steps: 1, running: true), (line: 'Okay', say: ''));
    });

    for (final (before, after) in [
      ('🇨🇳', '🇨🇦'), ('👍🏽', '👍🏻'), ('e\u0301', 'e\u0302'),
      ('👩‍🚀', '👩‍🔬'), ('👍🏽', '👍'), ('👍', '👍🏽'),
    ]) {
      test('a corrected visible character is shown and spoken in full ($before to $after)', () {
        final lines = CompanionPhoneLines();
        final original = 'I just saw $before!';
        expect(lines.read(original, steps: 1, running: true), (line: original, say: original));
        final corrected = lines.read('I just saw $after!', steps: 1, running: true);
        expect(corrected, (line: '$after!', say: '$after!'));
        final next = lines.read('I just saw $after! There is more!', steps: 2, running: true);
        expect(next, (line: 'There is more!', say: 'There is more!'));
      });
    }

    for (final (before, corrected) in [('🇲🇽!', 'ABCD!'), ('ABCD!', '🇲🇽!'), ('Lighthouse!', 'Lighthouses!')]) {
      test('the next bubble starts after a rewritten step ($before to $corrected)', () {
        final lines = CompanionPhoneLines();
        lines.read(before, steps: 1, running: true);
        lines.read(corrected, steps: 1, running: true);
        expect(lines.read('$corrected Still', steps: 1, running: true), (line: 'Still', say: ''));
        expect(lines.read('$corrected Still more!', steps: 2, running: true), (line: 'Still more!', say: 'Still more!'));
      });
    }

    for (final (before, revised) in [
      ('North?', 'West!'),
      ('North?', 'West seaside!'),
      ('East dock?', 'West!'),
      ('Windy? Breeze?', 'Seaside! West!'),
      ('North?', 'West,'),
      ('East cove!', 'West shore'),
      ('East dock?', 'West shore wind!'),
      ('From below?', 'West! Come!'),
    ]) {
      test('a corrected step ends before the appended sentence ($before to $revised)', () {
        final lines = CompanionPhoneLines();
        expect(lines.read(before, steps: 1, running: true), (line: before, say: before));
        final joined = '$revised Eat first!';
        expect(lines.read(joined, steps: 1, running: true), (line: joined, say: joined));
        expect(lines.read('$joined Then', steps: 1, running: true), (line: 'Eat first! Then', say: ''));
        expect(lines.read('$joined Then chat!', steps: 2, running: true), (line: 'Eat first! Then chat!', say: 'Then chat!'));
      });
    }

    for (final (before, revised) in [('👍', '👍🏽'), ('👍🏽', '👍'), ('e', 'e\u0301')]) {
      test('a changed final grapheme owns none of the appended sentence ($before to $revised)', () {
        final lines = CompanionPhoneLines();
        lines.read('Listen $before', steps: 1, running: true);
        expect(lines.read('Listen $revised Eat first!', steps: 1, running: true),
            (line: '$revised Eat first!', say: '$revised Eat first!'));
        expect(lines.read('Listen $revised Eat first! Then', steps: 1, running: true), (line: 'Eat first! Then', say: ''));
      });
    }

    test('a shared opening does not assign the appended sentence to the previous step', () {
      final lines = CompanionPhoneLines();
      lines.read('Star?', steps: 1, running: true);
      expect(lines.read('Start Eat first!', steps: 1, running: true), (line: 't Eat first!', say: 't Eat first!'));
      expect(lines.read('Start Eat first! Then', steps: 1, running: true), (line: 'Eat first! Then', say: ''));
    });

    test('new text before the known tail still belongs to the current step', () {
      final lines = CompanionPhoneLines();
      lines.read('East!', steps: 1, running: true);
      lines.read('East! Behind', steps: 1, running: true);
      expect(lines.read('West! Front and back', steps: 1, running: true), (line: 'West! Front and back', say: 'West!'));
      expect(lines.read('West! Front and back!', steps: 2, running: true), (line: 'Front and back!', say: 'Front and back!'));
    });

    test('text inside a new sentence cannot stand in for the previous completed sentence', () {
      final lines = CompanionPhoneLines();
      lines.read('East!', steps: 1, running: true);
      lines.read('West! Toward the east!', steps: 1, running: true);
      expect(lines.read('West! Toward the east! Then', steps: 1, running: true), (line: 'Toward the east! Then', say: ''));
    });

    test('a retained ending moves an unpunctuated corrected step', () {
      final lines = CompanionPhoneLines();
      lines.read('Go to the old home', steps: 1, running: true);
      lines.read('Go to the new home', steps: 1, running: true);
      expect(lines.read('Go to the new home ah', steps: 1, running: true), (line: 'ah', say: ''));
    });

    test('a shortened unpunctuated step keeps the cut proved by its surviving ending', () {
      final lines = CompanionPhoneLines();
      lines.read('Go to the foreigner’s home', steps: 1, running: true);
      lines.read('Go to the new home', steps: 1, running: true);
      expect(lines.read('Go to the new home ah', steps: 1, running: true).line, 'ah');
    });

    for (final tail in ['', ' Behind']) {
      test('adding a prefix keeps both previously completed sentences (observed tail: "$tail")', () {
        final lines = CompanionPhoneLines();
        lines.read('East! North!', steps: 1, running: true);
        if (tail.isNotEmpty) lines.read('East! North!$tail', steps: 1, running: true);
        lines.read('Southeast! North!$tail', steps: 1, running: true);
        expect(lines.read('Southeast! North! Behind!', steps: 2, running: true), (line: 'Behind!', say: 'Behind!'));
      });
    }

    test('appending a repeated old ending keeps the previously matched step', () {
      final lines = CompanionPhoneLines();
      lines.read('South! North!', steps: 1, running: true);
      lines.read('Sea! North! Behind', steps: 1, running: true);
      expect(lines.read('Sea! North! Behind! North!', steps: 1, running: true),
          (line: 'Behind! North!', say: 'Behind! North!'));
    });

    test('the following sentence cannot move the revised stop back to the old offset', () {
      final lines = CompanionPhoneLines();
      lines.read('A B C D!', steps: 1, running: true);
      lines.read('Go!', steps: 1, running: true);
      expect(lines.read('Go! Go again!', steps: 1, running: true), (line: 'Go again!', say: 'Go again!'));
    });

    test('a retained old sentence can settle a cut while its correction is still arriving', () {
      final lines = CompanionPhoneLines();
      lines.read('South! North!', steps: 1, running: true);
      lines.read('Sea!', steps: 1, running: true);
      lines.read('Sea! North! Behind', steps: 1, running: true);
      expect(lines.read('Sea! North! Behind!', steps: 1, running: true), (line: 'Behind!', say: 'Behind!'));
    });

    for (final (original, editedTail) in [('A B C D!', 'Where to?'), ('South! North!', 'North!')]) {
      test('editing the following sentence leaves the confirmed cut in place ($editedTail)', () {
        final lines = CompanionPhoneLines();
        lines.read(original, steps: 1, running: true);
        lines.read('Go!', steps: 1, running: true);
        lines.read('Go! Wait', steps: 1, running: true);
        expect(lines.read('Go! $editedTail', steps: 1, running: true), (line: editedTail, say: editedTail));
        expect(lines.read('Go! $editedTail Then', steps: 1, running: true), (line: '$editedTail Then', say: ''));
        lines.read('Hi!', steps: 1, running: true);
        expect(lines.read('Hi! Tomorrow!', steps: 1, running: true), (line: 'Tomorrow!', say: 'Tomorrow!'));
      });
    }

    test('a late selector completes the observed stop before the next bubble', () {
      final lines = CompanionPhoneLines();
      lines.read('A B C D!', steps: 1, running: true);
      lines.read('Go!', steps: 1, running: true);
      expect(lines.read('Go!\uFE00Go again!', steps: 1, running: true),
          (line: 'Go again!', say: 'Go again!'));
    });

    test('a repeated ending does not move the step boundary to its first occurrence', () {
      final lines = CompanionPhoneLines();
      lines.read('A B C', steps: 1, running: true);
      lines.read('C B C C', steps: 1, running: true);
      expect(lines.read('C B C C!', steps: 2, running: true), (line: 'C!', say: 'C B C C!'));
    });

    for (final tail in ['', ' Behind']) {
      test('restoring a temporarily withdrawn prefix shows the returning words once (tail: "$tail")', () {
        final lines = CompanionPhoneLines();
        lines.read('A B C D!', steps: 1, running: true);
        lines.read('A B', steps: 1, running: true);
        expect(lines.read('A B C D!$tail', steps: 1, running: true), (line: 'C D!$tail', say: 'C D!'));
        expect(lines.read('A B C D!$tail Then', steps: 1, running: true), (line: '$tail Then'.trim(), say: ''));
      });
    }

    test('an interior replacement stop leaves an identifiable current tail intact', () {
      final lines = CompanionPhoneLines();
      lines.read('ABC!', steps: 1, running: true);
      lines.read('ABC! behind', steps: 1, running: true);
      lines.read('A! BC behind', steps: 1, running: true);
      expect(lines.read('A! BC behind then', steps: 1, running: true).line, 'behind then');
    });

    test('a retained run before the known tail can lose its original last character', () {
      final lines = CompanionPhoneLines();
      lines.read('A B C D!', steps: 1, running: true);
      lines.read('A B C D! notes', steps: 1, running: true);
      lines.read('A! B C notes', steps: 1, running: true);
      expect(lines.read('A! B C notes then', steps: 1, running: true).line, 'notes then');
    });

    test('a later stop without a completed-step match does not consume the next sentence', () {
      final lines = CompanionPhoneLines();
      lines.read('Open first!', steps: 1, running: true);
      lines.read('Open that! Wait for it to start! Then', steps: 1, running: true);
      expect(lines.read('Open that! Wait for it to start! Then operate!', steps: 1, running: false).line, 'Wait for it to start! Then operate!');
    });

    for (final partial in ['', 'Please start it up! Wait for it to load! Then']) {
      test('chunking the following sentence leaves it in the bubble ($partial)', () {
        final lines = CompanionPhoneLines();
        lines.read('Please tap it open!', steps: 1, running: true);
        if (partial.isNotEmpty) lines.read(partial, steps: 1, running: true);
        const finalWords = 'Please start it up! Wait for it to load! Then operate!';
        lines.read(finalWords, steps: 1, running: true);
        expect(lines.read('$finalWords Then', steps: 1, running: true).line, 'Wait for it to load! Then operate! Then');
      });
    }

    for (final partial in ['', 'West sea', 'West seaside!', 'West seaside! Eat']) {
      test('chunking a replacement step leaves the same following sentence ($partial)', () {
        final lines = CompanionPhoneLines();
        lines.read('North?', steps: 1, running: true);
        if (partial.isNotEmpty) lines.read(partial, steps: 1, running: true);
        const finalWords = 'West seaside! Eat first!';
        lines.read(finalWords, steps: 1, running: true);
        expect(lines.read('$finalWords Then', steps: 1, running: true).line, 'Eat first! Then');
      });
    }

    test('a rewrite inside an emoji is said and shown again from the whole emoji', () {
      final lines = CompanionPhoneLines();
      expect(lines.read('😀!', steps: 1, running: true), (line: '😀!', say: '😀!'));
      expect(lines.read('😁!', steps: 1, running: true), (line: '😁!', say: '😁!'));
    });
  });

  group('companionPhoneUserStops', () {
    PhoneStatus status(List<Map<String, Object?>> tasks) =>
        PhoneStatus.fromMap({'ready': true, 'taskProtocol': 1, 'tasks': tasks});
    Map<String, Object?> task(String session, {bool stopped = false, String? source}) => {
      'sessionId': session,
      'id': 1,
      'active': !stopped,
      'stopped': stopped,
      'stopSource': ?source,
    };

    test('only her running phone work stopped by the person stops her voice', () async {
      final statuses = StreamController<PhoneStatus>();
      final stops = <void>[];
      final sub = companionPhoneUserStops(statuses.stream).listen(stops.add);
      addTearDown(sub.cancel);
      const her = 'companion:room:t:r';
      // Stopped before she was seen running (an earlier run): not this one.
      statuses.add(status([task('companion:room:old:r', stopped: true, source: 'USER')]));
      statuses.add(status([task(her), task('chat-session')]));
      // An engine conversation's task stopped: not hers.
      statuses.add(status([task(her), task('chat-session', stopped: true, source: 'USER')]));
      await pumpEventQueue();
      expect(stops, isEmpty);
      statuses.add(status([task(her, stopped: true, source: 'USER')]));
      // The same stop reported again counts once.
      statuses.add(status([task(her, stopped: true, source: 'USER')]));
      await pumpEventQueue();
      expect(stops, hasLength(1));
    });

    test('her run ending on its own, or the screen going off, does not', () async {
      final statuses = StreamController<PhoneStatus>();
      final stops = <void>[];
      final sub = companionPhoneUserStops(statuses.stream).listen(stops.add);
      addTearDown(sub.cancel);
      statuses.add(status([task('companion:floating:a:r'), task('companion:room:b:r')]));
      statuses.add(
        status([
          task('companion:floating:a:r', stopped: true),
          task('companion:room:b:r', stopped: true, source: 'SCREEN_OFF'),
        ]),
      );
      await pumpEventQueue();
      expect(stops, isEmpty);
    });

    test("a Full room's task counts on its own, not an old stop in the same session", () async {
      final statuses = StreamController<PhoneStatus>();
      final stops = <void>[];
      const full = 'engine-session';
      final sub = companionPhoneUserStops(statuses.stream, fullSessionId: () => full).listen(stops.add);
      addTearDown(sub.cancel);
      Map<String, Object?> run(int id, {bool stopped = false}) => {
        ...task(full, stopped: stopped, source: stopped ? 'USER' : null),
        'id': id,
      };
      // The previous run, stopped by the person, stays beside the current one.
      statuses.add(status([run(1, stopped: true), run(2)]));
      statuses.add(status([run(1, stopped: true), run(2)]));
      await pumpEventQueue();
      expect(stops, isEmpty);
      statuses.add(status([run(1, stopped: true), run(2, stopped: true)]));
      await pumpEventQueue();
      expect(stops, hasLength(1));
    });
  });

  group('page', () {
    late Directory root;
    final calls = <MethodCall>[];

    setUp(() {
      root = Directory.systemTemp.createTempSync('companion-voice');
      calls.clear();
      SharedPreferences.setMockInitialValues({
        'companion_touch_hint_done': true,
        'companion_home_hint_done': true,
        'companion_voice_enabled': true,
        // Her own voice, the phone's (not following Read aloud's).
        'companion_voice_v1': '{"source": "system"}',
      });
    });
    tearDown(() {
      try {
        root.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows can hold a file a moment longer; the system clears temp.
      }
    });

    Future<void> event(WidgetTester tester, Map<String, Object?> args) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          _channel.name,
          const StandardMethodCodec().encodeMethodCall(MethodCall('event', args)),
          (_) {},
        );

    testWidgets('her lines are read aloud, her mouth follows the voice, typing silences her', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'ready' || 'speak' => true,
          _ => null,
        };
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));
      Directory('${root.path}/pack/runtime').createSync(recursive: true);
      Directory('${root.path}/pack/character').createSync(recursive: true);
      File('${root.path}/pack/runtime/live2dcubismcore.min.js').writeAsStringSync('core');
      File('${root.path}/pack/character/index.json').writeAsStringSync('[]');
      File('${root.path}/pack/character/character.json').writeAsStringSync('{"name":"Whale Girl"}');
      final commands = <(String, Map<String, Object?>)>[];
      CompanionStageEvents? stage;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeConnectionProvider.overrideWithValue(const AsyncData<HostConnection?>(null)),
            companionPhoneKeeperProvider.overrideWithValue((_) => FakePhoneKeeper() as CompanionKeeper),
          ],
          child: MaterialApp(
            theme: buildDarkTheme(),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            locale: const Locale('en'),
            home: CompanionPage(
              storeOverride: CompanionPackStore(root),
              stageBuilder: (controller, events) {
                stage = events;
                return const SizedBox.expand();
              },
              stageController: CompanionStageController(sink: (type, args) => commands.add((type, args))),
            ),
          ),
        ),
      );
      for (var i = 0; i < 100 && stage == null; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 120));
      }
      expect(calls.map((c) => c.method), contains('ready'));
      stage!.onReady();
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 120));
      }
      // The greeting, aloud.
      final greeting = calls.where((c) => c.method == 'speak').single.arguments as Map;
      expect(greeting['text'], "Hi, I'm Whale Girl. I live here now, nice to meet you.");
      expect(greeting['flush'], isTrue);

      await tester.pump(const Duration(seconds: 8));
      calls.clear();
      commands.clear();
      stage!.onTouch('tail', 'tap');
      await tester.pump(const Duration(milliseconds: 100));
      final line = calls.where((c) => c.method == 'speak').single.arguments as Map;
      expect(find.text(line['text'] as String), findsOneWidget);
      // Her mouth waits for the voice, not the text.
      expect(commands.where((c) => c.$1 == 'say'), isEmpty);
      await event(tester, {'type': 'start', 'id': line['id']});
      await event(tester, {'type': 'range', 'id': line['id'], 'start': 0, 'end': 2});
      await tester.pump();
      expect(commands.where((c) => c.$1 == 'say').map((c) => c.$2['chars']), [line['text'].toString().length, 2]);

      // The person types: she stops.
      await tester.enterText(find.byType(TextField), 'Wait');
      await tester.pump();
      expect(calls.map((c) => c.method), contains('stop'));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('voice page', () {
    testWidgets('MiMo from the presets: a key and a voice are all it takes', (tester) async {
      // A phone-tall screen: the whole form fits, nothing hides under the bar.
      tester.view.physicalSize = const Size(1080, 3600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final calls = <MethodCall>[];
      const secureChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      final secureValues = <String, String>{};
      final release = Completer<void>();
      var armed = false;
      var secureEntered = 0;
      var secureReturned = 0;
      var heldEntered = 0;
      var heldReturned = 0;
      var timerStarted = false;
      var timerAdvanced = false;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(secureChannel, (call) async {
        final args = call.arguments as Map;
        final storageKey = args['key']! as String;
        if (call.method == 'read') return secureValues[storageKey];
        if (call.method != 'write') throw UnsupportedError(call.method);
        final value = args['value']! as String;
        secureEntered++;
        if (armed &&
            storageKey == 'companion_voice_preset_keys' &&
            (jsonDecode(value) as Map)['mimo'] == 'mimo-edited') {
          armed = false;
          heldEntered++;
          await release.future;
          heldReturned++;
        }
        secureValues[storageKey] = value;
        secureReturned++;
        return null;
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'ready' || 'speak' || 'play' => true,
          _ => null,
        };
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));
      final folder = Directory.systemTemp.createTempSync('companion-voice-preset');
      addTearDown(() {
        try {
          folder.deleteSync(recursive: true);
        } on FileSystemException {
          // The system clears temp.
        }
      });
      final sent = <http.Request>[];
      final wav = [...'RIFF'.codeUnits, 36, 0, 0, 0, ...'WAVE'.codeUnits];
      final client = MockClient((request) async {
        sent.add(request);
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'audio': {'data': base64.encode(wav)},
                },
              },
            ],
          }),
          200,
        );
      });
      addTearDown(() async {
        // Release while both real controllers and both platform handlers live.
        armed = false;
        if (!release.isCompleted) release.complete();
        await tester.pump();
        if (timerStarted && !timerAdvanced) {
          await tester.pump(const Duration(milliseconds: 400));
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        messenger.setMockMethodCallHandler(secureChannel, null);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            companionVoiceClientProvider.overrideWithValue(() => client),
            companionVoiceFolderProvider.overrideWithValue(() async => folder),
          ],
          child: MaterialApp(
            theme: buildDarkTheme(),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            locale: const Locale('en'),
            home: const CompanionVoicePage(),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Popular services'));
      await tester.pumpAndSettle();
      expect(find.text('Xiaomi MiMo'), findsOneWidget);
      final key = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'sk-…');
      await tester.scrollUntilVisible(key, 200, scrollable: find.byType(Scrollable).first);
      await tester.enterText(key, 'mimo-key');
      await tester.scrollUntilVisible(find.text('Jasmine · female'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Jasmine · female'));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.scrollUntilVisible(find.text('Preview'), 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview'));
      for (var i = 0; i < 20 && !calls.any((c) => c.method == 'play'); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(find.text('It works. Did you hear her?'), findsOneWidget);
      expect(sent.single.url.host, 'api.xiaomimimo.com');
      expect(sent.single.headers['api-key'], 'mimo-key');
      expect(((jsonDecode(sent.single.body) as Map)['audio'] as Map)['voice'], 'Jasmine');

      // The public notifier seeds A/B/C; only the following UI choices are
      // under the held write. No private Page field or replacement notifier.
      final container = ProviderScope.containerOf(tester.element(find.byType(CompanionVoicePage)));
      final notifier = container.read(companionVoiceSettingsProvider.notifier);
      const seedKeys = {'mimo': 'mimo-key', 'bailian': 'bailian-key', 'openai': 'openai-key'};
      const voices = {'mimo': 'Jasmine', 'bailian': 'Cherry', 'openai': 'coral'};
      final seed = notifier.update(
        container.read(companionVoiceSettingsProvider)!.copyWith(
          preset: 'mimo',
          presetKeys: seedKeys,
          presetVoices: voices,
        ),
      );
      await tester.pump();
      await seed;
      await tester.pump();
      final prefs = await SharedPreferences.getInstance();
      expect(container.read(companionVoiceSettingsProvider)!.preset, 'mimo');
      expect((jsonDecode(prefs.getString('companion_voice_v1')!) as Map)['preset'], 'mimo');
      expect(jsonDecode(secureValues['companion_voice_preset_keys']!), seedKeys);
      expect(secureReturned, secureEntered);

      // Arrange visibility before arming; no scroll/focus/rebuild after B
      // returns may repair the stale snapshot that the timer must expose.
      await tester.scrollUntilVisible(find.text('OpenAI'), -300, scrollable: find.byType(Scrollable).first);
      await tester.scrollUntilVisible(key, 200, scrollable: find.byType(Scrollable).first);
      await tester.pump();
      expect(find.text('Alibaba Cloud Bailian').hitTestable(), findsOneWidget);
      expect(find.text('OpenAI').hitTestable(), findsOneWidget);
      expect(key.hitTestable(), findsOneWidget);
      final beforeWrites = secureEntered;
      const editedKeys = {'mimo': 'mimo-edited', 'bailian': 'bailian-key', 'openai': 'openai-key'};
      armed = true;
      timerStarted = true;
      await tester.enterText(key, 'mimo-edited');
      await tester.tap(find.text('Alibaba Cloud Bailian'));
      await tester.pump();
      expect(heldEntered, 1);
      expect(heldReturned, 0);
      expect(secureEntered, beforeWrites + 1);
      expect(container.read(companionVoiceSettingsProvider)!.preset, 'bailian');
      expect((jsonDecode(prefs.getString('companion_voice_v1')!) as Map)['preset'], 'bailian');

      await tester.tap(find.text('OpenAI'));
      await tester.pump();
      expect(container.read(companionVoiceSettingsProvider)!.preset, 'openai');
      expect((jsonDecode(prefs.getString('companion_voice_v1')!) as Map)['preset'], 'openai');
      expect(tester.widget<TextField>(key).controller!.text, 'openai-key');
      final coral = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'coral');
      expect(tester.widget<TextField>(coral).controller!.text, 'coral');
      expect(heldReturned, 0);
      expect(secureEntered, beforeWrites + 1, reason: 'C keeps the already published key map');

      // C's frame has completed. Only the old B storage reply now resumes;
      // its completion schedules no Page build of its own.
      release.complete();
      await tester.pump();
      expect(heldReturned, 1);
      expect(secureReturned, secureEntered);
      expect(jsonDecode(secureValues['companion_voice_preset_keys']!), editedKeys);
      await tester.pump(const Duration(milliseconds: 400));
      timerAdvanced = true;
      await tester.pump();
      final saved = container.read(companionVoiceSettingsProvider)!;
      expect(saved.preset, 'openai');
      expect(saved.presetKeys, editedKeys);
      expect(saved.presetVoices, voices);
      expect(jsonDecode(prefs.getString('companion_voice_v1')!), saved.plain());
      expect(jsonDecode(secureValues['companion_voice_preset_keys']!), editedKeys);
      expect(secureEntered, beforeWrites + 1, reason: 'the timer has no stale service fields to save');
      expect(secureReturned, secureEntered);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('MiMo cloning: choose a recording, then hear her in that voice', (tester) async {
      tester.view.physicalSize = const Size(1080, 3600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'ready' || 'speak' || 'play' => true,
          _ => null,
        };
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));
      final folder = Directory.systemTemp.createTempSync('companion-voice-clone');
      addTearDown(() {
        try {
          folder.deleteSync(recursive: true);
        } on FileSystemException {
          // The system clears temp.
        }
      });
      final wav = <int>[...'RIFF'.codeUnits, 36, 0, 0, 0, ...'WAVE'.codeUnits, ...List.filled(64, 0)];
      final replacementWav = <int>[...wav, 1];
      late Completer<void> copying;
      final replacement = StreamController<List<int>>(onListen: () => copying.complete());
      var picks = 0;
      addTearDown(() async {
        // Retire the page before releasing a copy held by a failed assertion.
        await tester.pumpWidget(const SizedBox());
        if (!replacement.isClosed) {
          await tester.runAsync(() async {
            final listening = replacement.hasListener;
            replacement.add(replacementWav);
            final closed = replacement.close();
            // An unselected single-subscription stream need not have a listener.
            if (listening) await closed;
          });
        }
      });
      final sent = <http.Request>[];
      final client = MockClient((request) async {
        sent.add(request);
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'audio': {'data': base64.encode(wav)},
                },
              },
            ],
          }),
          200,
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            companionVoiceClientProvider.overrideWithValue(() => client),
            companionVoiceFolderProvider.overrideWithValue(() async => folder),
            companionVoiceSampleFolderProvider.overrideWithValue(() async => folder),
            companionVoicePickerProvider.overrideWithValue(() async {
              picks++;
              return picks == 1
                  ? (Stream.value(wav), wav.length)
                  : (replacement.stream, replacementWav.length);
            }),
          ],
          child: MaterialApp(
            theme: buildDarkTheme(),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            locale: const Locale('en'),
            home: const CompanionVoicePage(),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Popular services'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'sk-…'),
        'mimo-key',
      );
      await tester.tap(find.text('Clone a voice'));
      await tester.pumpAndSettle();
      expect(find.text('No recording yet'), findsOneWidget);
      expect(find.text('Jasmine · female'), findsNothing);

      await tester.tap(find.text('Choose a recording'));
      for (var i = 0; i < 20 && find.textContaining('Uploaded').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(find.textContaining('Uploaded'), findsOneWidget);
      expect(File('${folder.path}/voice-sample.wav').existsSync(), isTrue);

      await tester.tap(find.text('Preview'));
      for (var i = 0; i < 20 && !calls.any((c) => c.method == 'play'); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(find.text('It works. Did you hear her?'), findsOneWidget);
      final body = jsonDecode(sent.single.body) as Map;
      expect(body['model'], 'mimo-v2.5-tts-voiceclone');
      expect((body['audio'] as Map)['voice'], startsWith('data:audio/wav;base64,'));

      final container = ProviderScope.containerOf(tester.element(find.byType(CompanionVoicePage)), listen: false);
      // A public settings write establishes on=true before the tested UI actions.
      await tester.runAsync(
        () => container
            .read(companionVoiceSettingsProvider.notifier)
            .update(container.read(companionVoiceSettingsProvider)!.copyWith(on: true)),
      );
      await tester.pump();
      expect(container.read(companionVoiceSettingsProvider)!.on, isTrue);
      expect(container.read(companionVoiceSettingsProvider)!.cloneOn, isTrue);

      await tester.runAsync(() async {
        copying = Completer<void>();
        await tester.tap(find.text('Replace'));
        await copying.future;
      });
      // The picker has returned and keep is awaiting this recording's bytes.
      expect(picks, 2);
      expect(File('${folder.path}/voice-sample.wav').readAsBytesSync(), wav);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.text('Preset voices'));
      await tester.pump();
      await tester.tap(find.text('OpenAI'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('voice-source-system')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('voice-source-follow')));
      await tester.pump();
      final chosen = container.read(companionVoiceSettingsProvider)!;
      expect((chosen.on, chosen.cloneOn, chosen.source, chosen.follow, chosen.preset),
          (false, false, CompanionVoiceSource.system, true, 'openai'));

      // The filename already exists: observe the real settings commit, not exists().
      await tester.runAsync(() async {
        final committed = Completer<CompanionVoiceSettings>();
        final subscription = container.listen(companionVoiceSettingsProvider, (_, next) {
          if (next != null && !committed.isCompleted) committed.complete(next);
        });
        try {
          replacement.add(replacementWav);
          await replacement.close();
          await committed.future;
          // update entered before this barrier and writes through the same loaded prefs.
          await SharedPreferences.getInstance();
        } finally {
          subscription.close();
        }
      });
      await tester.pump();
      final saved = container.read(companionVoiceSettingsProvider)!;
      expect(saved.on, isFalse);
      expect(saved.plain(), chosen.plain());
      expect(saved.presetKeys, chosen.presetKeys);
      expect(saved.cloneSample, '${folder.path}/voice-sample.wav');
      expect(await tester.runAsync(() => File(saved.cloneSample).readAsBytes()), replacementWav);
      final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
      expect(prefs.getBool('companion_voice_enabled'), isFalse);
      expect(jsonDecode(prefs.getString('companion_voice_v1')!), saved.plain());
      expect(sent, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('an OpenAI-compatible voice: fill it in, hear it, or see why not', (tester) async {
      // Tall enough for the sources list (Same as Read aloud and DeepSeek come first) and the form.
      tester.view.physicalSize = const Size(1080, 3600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'ready' || 'speak' || 'play' => true,
          _ => null,
        };
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));
      final folder = Directory.systemTemp.createTempSync('companion-voice-page');
      addTearDown(() {
        try {
          folder.deleteSync(recursive: true);
        } on FileSystemException {
          // The system clears temp.
        }
      });
      var status = 200;
      final sent = <http.Request>[];
      final client = MockClient((request) async {
        sent.add(request);
        if (status != 200) return http.Response('{"error":"invalid key"}', status);
        // A minimal WAV header with no samples is enough to be audio.
        return http.Response.bytes([...'RIFF'.codeUnits, 36, 0, 0, 0, ...'WAVE'.codeUnits], 200);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            companionVoiceClientProvider.overrideWithValue(() => client),
            companionVoiceFolderProvider.overrideWithValue(() async => folder),
          ],
          child: MaterialApp(
            theme: buildDarkTheme(),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            locale: const Locale('en'),
            home: const CompanionVoicePage(),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenAI-compatible API'));
      await tester.pumpAndSettle();
      Finder field(String hint) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);
      await tester.enterText(field('sk-…'), 'sk-voice');
      await tester.enterText(field('alloy'), 'nova');
      await tester.pump(const Duration(milliseconds: 500));

      // The page builds as it scrolls.
      await tester.scrollUntilVisible(find.text('Preview'), 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview'));
      for (var i = 0; i < 20 && !calls.any((c) => c.method == 'play'); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(find.text('It works. Did you hear her?'), findsOneWidget);
      expect(sent.single.headers['authorization'], 'Bearer sk-voice');
      expect((jsonDecode(sent.single.body) as Map)['voice'], 'nova');

      status = 401;
      await tester.tap(find.text('Preview'));
      for (var i = 0; i < 20 && find.textContaining("Didn't work").evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(find.textContaining("Didn't work: HTTP 401"), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    for (final (os, sources) in [
      ('ohos', ['deepseek', 'system']),
      ('android', ['deepseek', 'system', 'preset', 'openai', 'custom']),
    ]) {
      testWidgets('Read aloud on $os offers the voices it can play: $sources', (tester) async {
        SharedPreferences.setMockInitialValues({});
        // The page saves on its way out, so the container outlives it.
        final container = ProviderContainer(overrides: [operatingSystemProvider.overrideWithValue(os)]);
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildDarkTheme(),
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
              locale: const Locale('en'),
              home: const CompanionVoicePage(shared: true),
            ),
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pumpAndSettle();
        expect([
          for (final source in CompanionVoiceSource.values)
            if (find.byKey(ValueKey('voice-source-${source.name}')).evaluate().isNotEmpty) source.name,
        ], sources);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      });
    }

    testWidgets('her room on ohos offers only the phone voice, whatever was saved', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer(overrides: [operatingSystemProvider.overrideWithValue('ohos')]);
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildDarkTheme(),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            locale: const Locale('en'),
            home: const CompanionVoicePage(),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('voice-source-follow')), findsNothing);
      expect(
        [
          for (final source in CompanionVoiceSource.values)
            if (find.byKey(ValueKey('voice-source-${source.name}')).evaluate().isNotEmpty) source.name,
        ],
        ['system'],
      );

      // A DeepSeek or followed voice saved before still speaks with the phone's.
      for (final saved in const [
        CompanionVoiceSettings(on: true, source: CompanionVoiceSource.deepseek),
        CompanionVoiceSettings(on: true, follow: true),
      ]) {
        await tester.runAsync(() => container.read(companionVoiceSettingsProvider.notifier).update(saved));
        final used = container.read(companionEffectiveVoiceProvider)!;
        expect((used.source, used.follow, used.on), (CompanionVoiceSource.system, false, true));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    });
  });
}
