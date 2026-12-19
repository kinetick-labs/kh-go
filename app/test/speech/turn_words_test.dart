import 'package:dsh_app/speech/call/turn_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('agreement sounds, alone or in a run, let her go on', () {
    for (final said in ['hmm', 'Uh-huh.', 'Yes yes yes', 'Okay, okay', 'Yes', 'OK', 'ok ok', 'Got it.', '', '…']) {
      expect(overWords(said), OverWords.backchannel, reason: said);
    }
  });

  test('stop words stop her without sending anything', () {
    for (final said in ['stop', 'Wait a moment!', 'Stop talking', 'Stop.', 'hold on']) {
      expect(overWords(said), OverWords.stop, reason: said);
    }
  });

  test('anything else is the person taking the turn', () {
    for (final said in ['Right, but what if it rains tomorrow?', 'Okay, then switch to Saturday', 'Where is the parking lot', 'Hmm, I want to change it', 'wait for me']) {
      expect(overWords(said), OverWords.speech, reason: said);
    }
  });
}
