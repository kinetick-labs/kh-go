import 'dart:async';
import 'dart:typed_data';

import 'package:dsh_app/speech/deepseek_speech.dart';
import 'package:dsh_app/speech/speech_audio.dart';
import 'package:dsh_app/speech/speech_out.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';

import 'speech_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('speakable', () {
    test('drops code, tables, images and link addresses; keeps the words', () {
      const reply = '''## Result First look at the **key point**: the [document](https://example.com/doc) explains it clearly. ```dart print(’skip’); ``` | Column | Value | | --- | --- | | a | 1 | ![Image](x.png) - First item - Second item `inline` is also read''';
      final text = speakable(reply);
      expect(text, contains('Result'));
      expect(text, contains('First look at the key point: the document explains it clearly.'));
      expect(text, contains('First item'));
      expect(text, contains('Second item inline is also read'));
      expect(text, isNot(contains('print')));
      expect(text, isNot(contains('|')));
      expect(text, isNot(contains('example.com')));
      expect(text, isNot(contains('**')));
      expect(text, isNot(contains('#')));
    });

    test('nothing readable is empty', () => expect(speakable('```\ncode\n```'), isEmpty));
  });

  group('SpeechChunker', () {
    test('the first piece is short; later ones are grouped', () {
      final chunker = SpeechChunker(first: 3, target: 20, max: 60);
      chunker.add('Okay. Let me check today’s weather. Beijing is sunny,');
      final now = chunker.take();
      expect(now, ['Okay.']);
      chunker.add('High of twenty degrees. It is rainy in Shanghai, remember to bring an umbrella.');
      final rest = [...now.skip(1), ...chunker.take(final_: true)];
      expect(rest.join(), 'Let me check today’s weather. Beijing is sunny, with a high of twenty degrees. It is rainy in Shanghai, remember to bring an umbrella.');
      for (final piece in rest.take(rest.length - 1)) {
        expect(piece.length, greaterThanOrEqualTo(12));
      }
    });

    test('waits for a sentence end while text is still coming', () {
      final chunker = SpeechChunker(first: 4);
      chunker.add('Today’s weather');
      expect(chunker.take(), isEmpty);
      chunker.add('Very good.');
      expect(chunker.take(), ['The weather is very good today.']);
    });

    test('a very long sentence is cut at a pause before max', () {
      final chunker = SpeechChunker(first: 4, max: 20);
      chunker.add('This is a very, very long sentence with no period and it keeps going and going');
      final pieces = chunker.take();
      expect(pieces.first, endsWith(','));
      expect(pieces.first.length, lessThanOrEqualTo(20));
    });

    test('the first piece goes at a comma once long enough; later ones wait for a sentence', () {
      final chunker = SpeechChunker(first: 8, target: 20, max: 60);
      chunker.add('Okay, Beijing will be mostly sunny this weekend, with a high of twenty degrees on Saturday');
      // 「好的，」 is too short to go alone; the next comma is far enough.
      expect(chunker.take(), ['Okay, Beijing will be mostly sunny this weekend,']);
      chunker.add(', and light rain on Sunday.');
      // Later pieces stop at sentence ends only.
      expect(chunker.take(), isEmpty);
      expect(chunker.take(final_: true), ['Saturday will have a high of twenty degrees, and Sunday will have light rain.']);
    });

    test('a number or a time is not a pause', () {
      final chunker = SpeechChunker(first: 4);
      chunker.add('Tickets are 1,000 yuan, and it opens at 3:30');
      expect(chunker.take(), ['Tickets are 1,000 yuan,']);
    });

    test('pieces with no letters or digits are dropped', () {
      final chunker = SpeechChunker(first: 1);
      chunker.add('……\n好。');
      expect(chunker.take(final_: true), ['Okay.']);
    });
  });

  group('DeepSeekOut', () {
    test('pending diagnostic persistence never reorders synthesis requests', () async {
      const channel = MethodChannel('dsh/diagnostics');
      final writes = Completer<void>();
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => writes.future);
      addTearDown(() {
        if (!writes.isCompleted) writes.complete();
        messenger.setMockMethodCallHandler(channel, null);
      });
      final audio = FakeAudio();
      final speech = FakeDeepSeek();
      final out = DeepSeekOut(() async => speech, audio, call: true);
      out.add('Beijing is sunny today. The high is twenty degrees, good for a walk outside.');
      out.finish();
      await pumpEventQueue();
      expect(speech.asked, ['Beijing is sunny today.', 'The high is twenty degrees, good for a walk outside.']);
      expect(writes.isCompleted, false);
      expect(audio.calls, ['open:${out.id}:call=true', 'end:${out.id}']);
      out.stop();
    });
    test('streams every piece, in order, into one native stream, then ends it', () async {
      final audio = FakeAudio();
      final speech = FakeDeepSeek();
      final out = DeepSeekOut(() async => speech, audio, call: true);
      final events = <SpeechOutEvent>[];
      out.events.listen(events.add);
      out.add('Beijing is sunny today. The high is twenty degrees,');
      out.add('good for a walk outside.');
      out.finish();
      await pumpEventQueue();
      expect(speech.asked.first, 'Beijing is sunny today.');
      expect(speech.asked, ['Beijing is sunny today.', 'The high is twenty degrees, good for a walk outside.']);
      final id = out.id;
      expect(audio.calls, ['open:$id:call=true', 'end:$id']);
      final played = String.fromCharCodes([
        for (var i = 0; i + 1 < audio.written[id]!.length; i += 2)
          audio.written[id]![i] | (audio.written[id]![i + 1] << 8),
      ]);
      expect(played, speech.asked.join());
      audio.emit(PlayEvent(id, PlayPhase.start));
      audio.emit(PlayEvent(id, PlayPhase.done));
      await pumpEventQueue();
      expect(events.first, isA<SpeechOutStarted>());
      expect(events.last, isA<SpeechOutDone>());
      expect(out.ended, isTrue);
    });

    test('what was heard follows playback: whole pieces, then the share of the one playing', () async {
      final audio = FakeAudio();
      final out = DeepSeekOut(() async => _Seconds(), audio, call: true, levels: true);
      out
        ..add('The first sentence is finished.')
        ..add('The second sentence is also very long.')
        ..finish();
      await pumpEventQueue();
      expect(out.heard, '');
      // Each piece is 80 ms of audio here; each level tick is 40 ms heard.
      audio.emit(PlayLevel(out.id, 0.5));
      expect(out.heard, 'The first sentence');
      audio.emit(PlayLevel(out.id, 0.5));
      expect(out.heard, 'The first sentence is finished.');
      audio.emit(PlayLevel(out.id, 0.5));
      expect(out.heard, 'The first sentence is finished. The second sentence is also');
      audio.emit(PlayEvent(out.id, PlayPhase.done));
      expect(out.heard, 'The first sentence is finished. The second sentence is also very long.');
    });

    test('nobody to pay: fails before any sound', () async {
      final audio = FakeAudio();
      final out = DeepSeekOut(() async => null, audio);
      final events = <SpeechOutEvent>[];
      out.events.listen(events.add);
      out
        ..add('Hello.')
        ..finish();
      await pumpEventQueue();
      expect(events.single, isA<SpeechOutFailed>());
      final error = (events.single as SpeechOutFailed).error;
      expect(error, isA<DeepSeekSpeechError>());
      expect((error as DeepSeekSpeechError).failure, DeepSeekSpeechFailure.noCredential);
      expect(audio.calls, isEmpty);
    });

    test('stop silences it and asks for nothing more', () async {
      final audio = FakeAudio();
      final speech = FakeDeepSeek();
      final out = DeepSeekOut(() async => speech, audio);
      final done = Completer<void>();
      out.events.listen((e) {
        if (e is SpeechOutDone) done.complete();
      });
      out.add('The first sentence is already long enough.');
      await pumpEventQueue();
      out.stop();
      out.add('The second sentence is very, very, very, very, very, very, very, very, very, very, very, very long.');
      out.finish();
      await done.future;
      await pumpEventQueue();
      expect(audio.calls, contains('stop'));
      expect(speech.asked, ['The first sentence is already long enough.']);
    });
  });
}

/// Every piece is 80 ms of 24 kHz PCM.
class _Seconds implements DeepSeekSpeech {
  @override
  DeepSeekSpeechRoute get route => DeepSeekSpeechRoute.apiKey;

  @override
  Stream<Uint8List> synthesize(String text, {String voice = 'stella'}) async* {
    yield Uint8List(deepSeekTtsRate * 2 * 80 ~/ 1000);
  }

  @override
  Future<String> transcribe(Uint8List wav) async => '';

  @override
  void close() {}
}
