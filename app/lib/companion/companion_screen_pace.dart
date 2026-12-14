import 'package:dsh_client/companion.dart' show companionGraphemePrefix, companionScalarText, companionScreenLineWords;
import 'package:flutter/widgets.dart' show StringCharacters;

import '../pets/pet_name_alias.dart' show unicodeNfc;
import 'companion_reply.dart' show companionEmotionName, companionWithoutMarks;

export 'package:dsh_client/companion.dart' show companionScreenLineWords;

/// What each frequency the person picks means, in one place. [glance]: how
/// often she looks (ms); [aside]: how often she may speak up properly (ms);
/// [salience]: the least that is worth that aside; [mindsBusy]: she waits
/// while the person types; [backsOff]: unanswered lines slow her down.
typedef CompanionScreenTempo = ({int glance, int aside, double salience, bool mindsBusy, bool backsOff});

const companionScreenTempos = <String, CompanionScreenTempo>{
  'quiet': (glance: 60000, aside: 180000, salience: .8, mindsBusy: true, backsOff: true),
  'normal': (glance: 20000, aside: 60000, salience: .7, mindsBusy: true, backsOff: false),
  'chatty': (glance: 10000, aside: 30000, salience: .6, mindsBusy: false, backsOff: false),
  'live': (glance: 5000, aside: 12000, salience: .5, mindsBusy: false, backsOff: false),
};

const companionScreenRepeatWindow = 30 * 60 * 1000;

/// Local timing policy for optional screen companionship. It never sends a
/// request, displays a line, or writes a memory. The person's hourly limit,
/// if they set one, is counted by the native observer after an actual line.
class CompanionScreenPace {
  String frequency = 'normal';
  int? _cheapAt;
  int? _seriousAt;
  int? _userAt;
  int _unanswered = 0;
  final List<CompanionDisplayedScreenLine> _recentQuips = [];

  /// Salience at which she speaks up even while the person is busy.
  static const busySalience = .85;

  int get unanswered => _unanswered;

  CompanionScreenTempo get _tempo => companionScreenTempos[frequency] ?? companionScreenTempos['normal']!;

  void userSpoke(int? at) {
    if (at == null || (_userAt != null && at <= _userAt!)) return;
    _userAt = at;
    _unanswered = 0;
  }

  bool _repliedRecently(int now) => _userAt != null && now >= _userAt! && now - _userAt! <= 120000;

  double _factor(int now) {
    // Quiet only: lines nobody answered slow her a quarter each, to twice at most.
    final backoff = _tempo.backsOff ? (1 + (_unanswered - 1) * .25).clamp(1.0, 2.0).toDouble() : 1.0;
    final replied = _repliedRecently(now) ? .8 : 1.0;
    return backoff * replied;
  }

  bool cheapDue(int now) => _cheapAt == null || glanceDueSince(now, _cheapAt!);

  bool glanceDueSince(int now, int since) => now >= since && now - since >= (_tempo.glance * _factor(now)).ceil();

  /// A displayed or deliberately skipped reading starts the next glance wait.
  void cheapStarted(int now) {
    _cheapAt = now;
  }

  bool quipDue(int now, CompanionScreenReading reading, {required bool userBusy}) {
    if (frequency == 'chatty' || frequency == 'live') return true;
    if (reading.salience < _tempo.salience) return false;
    if (_userAt != null && (now < _userAt! || now - _userAt! < 3000)) return false;
    if (waitsForIdle(reading) && (userBusy || reading.busy)) return false;
    return _seriousAt == null || now >= _seriousAt! && now - _seriousAt! >= (_tempo.aside * _factor(now)).ceil();
  }

  bool seriousDue(int now, CompanionScreenReading reading, {required bool userBusy}) {
    if (frequency == 'chatty' || frequency == 'live') return false;
    if (!_repliedRecently(now) && (_hasQuipWords(reading.quip) || reading.salience < busySalience)) return false;
    return quipDue(now, reading, userBusy: userBusy);
  }

  /// Whether her line must find the person idle: only where busy matters.
  bool waitsForIdle(CompanionScreenReading reading) => _tempo.mindsBusy && reading.salience < busySalience;

  bool quipIsNew(String text, {
    int? now,
    bool Function()? earlierRepeats,
    bool Function(List<CompanionDisplayedScreenLine>)? historyRepeats,
  }) {
    if (now != null) _recentQuips.removeWhere((line) => now - line.at > companionScreenRepeatWindow);
    if (!_hasQuipWords(text)) return false;
    if (historyRepeats != null) return !historyRepeats(_recentQuips);
    return !(_repeats(text, _recentQuips.map((line) => line.text)) ?? earlierRepeats?.call() ?? false);
  }

  /// A different history retires only its cached words, keeping the real pace.
  void clearQuips() => _recentQuips.clear();

  /// Only an actual visible presentation creates an unanswered opportunity.
  void shown(int now, CompanionScreenReading reading, {required bool quip, String? text, String? id, int? nextSeq}) {
    _seriousAt = now;
    _unanswered++;
    _recentQuips.removeWhere((line) => now - line.at > companionScreenRepeatWindow);
    final words = text ?? (quip ? reading.quip : null);
    if (words != null) {
      _recentQuips.add((text: words, at: now, id: id, nextSeq: nextSeq));
    }
  }

  static final _quipContent = RegExp(r'[^\s\p{Cc}\p{Default_Ignorable_Code_Point}]', unicode: true);
  static bool _hasQuipWords(String text) => _quipContent.hasMatch(_normalize(text));

  static String _normalize(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'''[\s,.!?;:'"()\[\]—…\-]+'''), '');

  static const _ones = {
    'zero': 0,
    'oh': 0,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'thirteen': 13,
    'fourteen': 14,
    'fifteen': 15,
    'sixteen': 16,
    'seventeen': 17,
    'eighteen': 18,
    'nineteen': 19,
  };
  static const _tens = {
    'twenty': 20,
    'thirty': 30,
    'forty': 40,
    'fifty': 50,
    'sixty': 60,
    'seventy': 70,
    'eighty': 80,
    'ninety': 90,
  };
  static final _numberWordSeq = RegExp(
    r'\b(?:zero|oh|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|'
    r'fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|'
    r'seventy|eighty|ninety|hundred|thousand)(?:[-\s]+(?:zero|oh|one|two|three|four|five|six|'
    r'seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|'
    r'nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand))*\b',
    unicode: true,
    caseSensitive: false,
  );
  static final _spokenScore = RegExp(r'\b([0-9]+)[ \t]+to[ \t]+([0-9]+)\b', unicode: true);

  // Spoken numbers and "X to Y" scores become the same printed form as digits
  // so the rest of the comparison has one grammar.
  static String _spellNumbers(String text) {
    final numeric = text.replaceAllMapped(_numberWordSeq, (match) {
      final words = match[0]!.toLowerCase().split(RegExp(r'[-\s]+'));
      var total = 0;
      var current = 0;
      var seen = false;
      for (final word in words) {
        if (_ones[word] case final value?) {
          current += value;
          seen = true;
        } else if (_tens[word] case final value?) {
          current += value;
          seen = true;
        } else if (word == 'hundred') {
          current = (current == 0 ? 1 : current) * 100;
          seen = true;
        } else if (word == 'thousand') {
          total += (current == 0 ? 1 : current) * 1000;
          current = 0;
          seen = true;
        }
      }
      return seen ? '${total + current}' : match[0]!;
    });
    return numeric.replaceAllMapped(_spokenScore, (match) => '${match[1]}:${match[2]}');
  }

  static final _nonAsciiDigit = RegExp(r'\p{Nd}(?<![0-9])', unicode: true);
  static final _numberChar = RegExp(r'[＋－](?=[.．٫]?[0-9])|[．٫](?=[0-9])|(?<=[0-9])٬(?=[0-9])');

  static final _timeToken =
      r'(?:[01]?[0-9]|2[0-3]):[0-5][0-9](?::[0-5][0-9])?|(?<![0-9])(?:[01]?[0-9]|2[0-3])(?![0-9:.])';
  static final _clockShows = RegExp(
    r'(\b(?:clock|watch)\b[^.!?;\n]{0,60}?\bshows?\b[\p{Zs}\t]*:?[\p{Zs}\t]*)(' + _timeToken + r')',
    unicode: true,
    caseSensitive: false,
  );
  static final _timeIsAlready = RegExp(
    r'(\bthe time is already(?![A-Za-z])[\p{Zs}\t]*:?[\p{Zs}\t]*)(' + _timeToken + r')',
    unicode: true,
    caseSensitive: false,
  );
  static final _currentTimeIs = RegExp(
    r'(\bthe current time is(?![A-Za-z])[\p{Zs}\t]*:?[\p{Zs}\t]*)(' + _timeToken + r')',
    unicode: true,
    caseSensitive: false,
  );
  static final _timeIsOrWas = RegExp(
    r'(\bthe time (?:is|was)(?![A-Za-z])[\p{Zs}\t]*(?::[\p{Zs}\t]*)?)(' + _timeToken + r')',
    unicode: true,
    caseSensitive: false,
  );
  static final _clockPeriodAfter = RegExp(
    r'(' + _timeToken + r''')(?=\s*(?:in the (?:morning|afternoon|evening)|at night|late at night|a\.m\.?|p\.m\.?|o[’']?clock)(?![A-Za-z]))''',
    unicode: true,
    caseSensitive: false,
  );
  static final _clockPeriodBefore = RegExp(
    r'((?:\bin the (?:morning|afternoon|evening)|\bat night|\blate at night|\bmidnight|\bnoon|\ba\.m\.?|\bp\.m\.?)(?![A-Za-z])\s+(?:at\s+)?)(' +
        _timeToken +
        r')',
    unicode: true,
    caseSensitive: false,
  );
  static final _sentenceBoundary = RegExp(r'(?:[!?\n]|\.(?=\s|$))');
  static final _lapResultLabel = RegExp(
    r'''^[\p{Zs}\t]*,[\p{Zs}\t]*(?:this is )?(?:the result for this lap|this lap’s result|this lap's result)[\p{Zs}\t]*[.!?]*$''',
    unicode: true,
    caseSensitive: false,
  );
  static final _labeledScore = RegExp(
    r'''(\b(?:scoreboard|score)\b[^.!?;\n]{0,80}?[ \t\p{Zs}]*:?[ \t\p{Zs}]*)([0-9]+)[ \t\p{Zs}]*:[ \t\p{Zs}]*([0-9]+)(?![0-9:]|\\.[0-9])''',
    unicode: true,
    caseSensitive: false,
  );
  static final _scorePadding = RegExp(r'^0+(?=[0-9])');

  static bool _isDurationContext(String before) {
    final boundaries = _sentenceBoundary.allMatches(before).toList();
    final segment = (boundaries.isEmpty ? before : before.substring(boundaries.last.end))
        .trim()
        .toLowerCase()
        .replaceAll('’', "'");
    if (RegExp(r'\b(?:clock|watch)\b').hasMatch(segment)) return false;
    if (RegExp(r'\b(?:elapsed\s+time|total\s+elapsed\s+time|time\s+just\s+now)\b').hasMatch(segment)) return true;
    if (RegExp(r"\blaps?\b|\blap's\b").hasMatch(segment)) return true;
    if (RegExp(r'\b(?:timer|countdown)\b').hasMatch(segment)) {
      if (RegExp(r'\bno\s+(?:unfinished\s+|running\s+)?(?:timer|countdown)\b').hasMatch(segment)) return false;
      if (RegExp(r'\bnot\s+(?:a|an|any)\b[^.!?;\n]{0,50}?\b(?:timer|countdown)\b').hasMatch(segment)) return false;
      if (RegExp(r"\b(?:has not|hasn't|not|never)\s+(?:ended|stopped|finished|reached\s+(?:zero|0))\b").hasMatch(segment)) {
        return true;
      }
      if (RegExp(r'\b(?:ended|stopped|finished)\b|\breached\s+(?:zero|0)\b').hasMatch(segment)) return false;
      return true;
    }
    return false;
  }

  static bool _isLapResultAfter(String suffix) => _lapResultLabel.hasMatch(suffix);

  static String _withoutClockTimes(String text) {
    final digits = text.replaceAllMapped(_nonAsciiDigit, (match) {
      final code = match[0]!.runes.single;
      var first = code;
      while (_nonAsciiDigit.hasMatch(String.fromCharCode(first - 1))) {
        first--;
      }
      return ((code - first) % 10).toString();
    });
    final narrow = digits
        .replaceAll('\uFF1A', ':')
        .replaceAllMapped(
          _numberChar,
          (match) => switch (match[0]!) {
            '٫' => '.',
            '٬' => ',',
            final fullwidth => String.fromCharCode(fullwidth.codeUnitAt(0) - 0xfee0),
          },
        )
        .replaceFirst(RegExp(r'^[\s\u2009]+'), ' ');
    final spoken = _spellNumbers(narrow);
    const mark = 'clocktime';
    var clocked = spoken
        .replaceAllMapped(_clockShows, (match) => '${match[1]}$mark')
        .replaceAllMapped(_timeIsAlready, (match) => '${match[1]}$mark')
        .replaceAllMapped(_currentTimeIs, (match) => '${match[1]}$mark')
        .replaceAllMapped(_clockPeriodAfter, (match) => mark)
        .replaceAllMapped(_clockPeriodBefore, (match) => '${match[1]}$mark');
    clocked = clocked.replaceAllMapped(_timeIsOrWas, (match) {
      final before = clocked.substring(0, match.start);
      final after = clocked.substring(match.end);
      if (_isDurationContext(before) || _isLapResultAfter(after)) return match[0]!;
      return '${match[1]}$mark';
    });
    return clocked.replaceAllMapped(
      _labeledScore,
      (match) =>
          '${match[1]}${match[2]!.replaceFirst(_scorePadding, '')}:${match[3]!.replaceFirst(_scorePadding, '')}',
    );
  }

  /// The words of [text] with every number as one mark, so 18 and 1.8 read alike here.
  static String _words(String text) => _normalize(unicodeNfc(text.replaceAll(_number, '#')));

  static final _number = RegExp(
    r'[+−-]?(?:[0-9]+(?:[.,:][0-9]+)*|(?<![.．])\.[0-9]+)',
    unicode: true,
  );

  static String _numbers(String text) => _number
      .allMatches(text)
      .map((match) => match[0]!)
      .join(' ')
      .replaceAll('−', '-');

  static bool _alike(String left, String right) {
    if (left == right) return true;
    Set<String> pairs(String text) {
      final chars = text.runes.toList();
      return {
        for (var i = 0; i + 1 < chars.length; i++) String.fromCharCodes([chars[i], chars[i + 1]]),
      };
    }

    final a = pairs(left), b = pairs(right);
    return a.isNotEmpty && b.isNotEmpty && 2 * a.intersection(b).length / (a.length + b.length) >= .8;
  }

  /// Whether [line] is nearly the same words as [earlier] (oldest first). The
  /// newest such line decides: its numbers again say nothing new, a changed one
  /// is news (18 failing, then 1, then 18 again; 1.8% then 18%). A clock ticking
  /// forward is still the same observation, not that kind of progress. Null
  /// means no related line here, so the caller may consult earlier history.
  static bool? _repeats(String line, Iterable<String> earlier) {
    if (!_hasQuipWords(line)) return null;
    final current = _withoutClockTimes(line);
    final words = _words(current);
    for (final old in earlier.toList().reversed) {
      if (!_hasQuipWords(old)) continue;
      final previous = _withoutClockTimes(old);
      if (_alike(_words(previous), words)) {
        return _numbers(previous) == _numbers(current);
      }
    }
    return null;
  }
}

/// A line she said about the screen, kept in the conversation on this phone,
/// and when she said it (ms on the caller's clock).
typedef CompanionScreenLine = ({String text, int at});

/// A local display can precede its durable receipt or survive a failed write.
typedef CompanionDisplayedScreenLine = ({String text, int at, String? id, int? nextSeq});

/// [stored] is in original archive sequence order. Interleave each local display
/// at the archive frontier it actually observed. A delayed save of the same id
/// is a receipt for that display, not another time that the person saw it.
bool companionOrderedScreenLineRepeats(
  String text,
  List<CompanionDisplayedScreenLine> displayed,
  Iterable<({String id, String text, int seq})> stored,
) {
  final localIds = {for (final line in displayed) ?line.id};
  final rows = stored.where((row) => !localIds.contains(row.id)).iterator;
  Iterable<String> words() sync* {
    var available = rows.moveNext();
    for (final line in displayed) {
      final next = line.nextSeq;
      while (available && (next == null || rows.current.seq < next)) {
        yield rows.current.text;
        available = rows.moveNext();
      }
      yield line.text;
    }
    while (available) {
      yield rows.current.text;
      available = rows.moveNext();
    }
  }
  return CompanionScreenPace._repeats(text, words()) ?? false;
}

/// Whether [line] says again, in nearly the same words, what she said lately.
/// The same thing in other words is the model's call: it is shown [earlier].
bool companionScreenLineRepeats(String line, Iterable<CompanionScreenLine> earlier) =>
    CompanionScreenPace._repeats(line, earlier.map((old) => old.text)) ?? false;

/// [lines] for her model: what she said and how many minutes ago.
List<Map<String, Object?>> companionScreenLinesInput(List<CompanionScreenLine> lines, {required int now}) => [
  for (final line in lines) {'text': line.text, 'minutes_ago': now > line.at ? (now - line.at) ~/ 60000 : 0},
];

/// [lines] as her aside is told them: ’…’ (N minutes ago) each.
String companionScreenLinesSaid(List<CompanionScreenLine> lines, {required int now}) =>
    [for (final line in companionScreenLinesInput(lines, now: now)) '’${line['text']}’ (${line['minutes_ago']} minutes ago)']
        .join(' ');

/// Model detail is a small piece of screen data, never another spoken line.
String companionScreenSaw(Object? value) {
  if (value is! String || !companionScalarText(value, controls: true)) return '';
  var words = value;
  for (;;) {
    final clean = companionWithoutMarks(words.replaceAll(RegExp(r'[\x00-\x1f\x7f-\x9f\s]+'), ' '));
    if (clean == words) break;
    words = clean;
  }
  return companionGraphemePrefix(words, 20).trim();
}

final _quipSentenceEnd = RegExp(r'[!?]|\.(?!\d)');

String _screenQuip(String raw) {
  final words = companionScreenLineWords(raw);
  var used = 0;
  var end = 0;
  var beforeEllipsis = 0;
  var sentenceEnd = 0;
  for (final glyph in words.characters) {
    used += glyph.runes.length;
    if (used > 45) break;
    final start = end;
    end += glyph.length;
    if (used < 45) beforeEllipsis = end;
    if (_quipSentenceEnd.matchAsPrefix(words, start) != null) sentenceEnd = end;
  }
  if (end == words.length) return words;
  if (sentenceEnd > 0) return words.substring(0, sentenceEnd).trimRight();
  return '${words.substring(0, beforeEllipsis)}…';
}

class CompanionScreenReading {
  const CompanionScreenReading({
    required this.scene,
    required this.mood,
    required this.salience,
    required this.busy,
    required this.quip,
    required this.emotion,
    this.saw = '',
  });
  final String scene;
  final String mood;
  final double salience;
  final bool busy;
  final String quip;
  final String emotion;
  final String saw;

  static const _fields = {'scene', 'mood', 'salience', 'busy', 'quip', 'emotion'};

  /// A wrong field keeps the rest; an object with none of them is no reading.
  static CompanionScreenReading? parse(Map<String, Object?>? value) {
    if (value == null || !value.keys.any(_fields.contains)) return null;
    String text(String key, [String fallback = '']) => switch (value[key]) {
      final String word => word.trim(),
      _ => fallback,
    };
    final scene = text('scene').toLowerCase();
    final salience = switch (value['salience']) {
      final num number => number.toDouble(),
      final String number => double.tryParse(number.trim()) ?? 0.0,
      _ => 0.0,
    };
    final quip = text('quip');
    const scenes = {'gaming', 'coding', 'video', 'reading', 'chatting', 'idle', 'other'};
    return CompanionScreenReading(
      scene: scenes.contains(scene) ? scene : 'other',
      mood: String.fromCharCodes(text('mood', 'calm').runes.take(40)),
      salience: salience.isFinite ? salience.clamp(0.0, 1.0).toDouble() : 0.0,
      busy: value['busy'] == true || text('busy').toLowerCase() == 'true',
      quip: _screenQuip(quip),
      saw: companionScreenSaw(value['saw']),
      emotion: companionEmotionName(text('emotion')) ?? 'calm',
    );
  }
}
