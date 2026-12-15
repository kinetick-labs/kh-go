// What a few words said over the voice mean: the ones that only keep the
// conversation fillers (mm, yes, okay — they should not stop her), the ones that
// stop her (Stop, wait a moment), and anything else, which is the person taking the turn.
// Practice from voice agents (Volcano RTC, Vapi's acknowledgement phrases, LiveKit's
// false-interruption handling); the word lists are this app's own.

/// How words spoken over the voice are taken.
enum OverWords {
  /// Agreement or a sound: she goes on.
  backchannel,

  /// "Stop": she stops, and nothing is sent.
  stop,

  /// The person takes the turn: she stops, and what they said is the next message.
  speech,
}

const _backchannel = [
  'uh-huh', 'uhhuh', 'hmm', 'oh', 'ah', 'uh', 'right', 'yes', 'ok', 'good', 'got it', 'gotit', 'understood', 'sure', //
  'mhm', 'mmhmm', 'okay', 'yeah', 'yep', 'i see', 'isee',
];

const _stop = [
  'stop', 'pause', 'hold on', 'holdon', 'stop for a moment', 'stopforamoment', 'wait a moment', 'waitamoment', //
  'wait', 'later', 'wait a bit', 'waitabit', 'stop talking', 'stoptalking', 'say no more', 'saynomore',
];

final _noise = RegExp(r'[^\p{L}\p{N} ]', unicode: true);

/// [text] (recognized) taken as said over the voice.
OverWords overWords(String text) {
  final plain = text.toLowerCase().replaceAll(_noise, '').trim();
  if (plain.isEmpty) return OverWords.backchannel;
  final tight = plain.replaceAll(' ', '');
  if (_stop.contains(tight) || _stop.contains(plain)) return OverWords.stop;
  // Made only of agreement sounds, in any run: mm-hmm, right right right, okay okay, ok ok.
  var rest = tight;
  while (rest.isNotEmpty) {
    final matches = _backchannel.map((w) => w.replaceAll(' ', '')).where(rest.startsWith);
    if (matches.isEmpty) return OverWords.speech;
    final word = matches.reduce((a, b) => b.length > a.length ? b : a);
    rest = rest.substring(word.length);
  }
  return OverWords.backchannel;
}
