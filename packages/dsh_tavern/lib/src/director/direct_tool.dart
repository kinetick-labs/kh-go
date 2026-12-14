/// Pure protocol for one director result. Transport, catalogue authorization,
/// persistence and eventual event consumers belong to the owning engine.
library;

import 'dart:convert';

/// Internal shared cadence parsing. The native caller retains its admission,
/// counter, tick write and issue-publication timing.
({int every, bool invalid}) directorEvery({
  Map<String, Object?> settings = const {},
  Map<String, Object?> card = const {},
}) {
  final raw = settings.containsKey('every') ? settings['every'] : card['every'];
  final present = settings.containsKey('every') || card.containsKey('every');
  final valid = raw is int && raw >= 1 && raw <= 1000;
  return (every: valid ? raw : 1, invalid: present && !valid);
}

/// The director plans the next turn; it does not impersonate the player or
/// obtain permission to execute a proposed event by naming it in this tool.
const directorSystemPrompt = '''You are a background story director and only provide structured planning for the next turn.
Call the direct tool exactly once; do not output regular body text, do not write any character dialogue, and do not continue the main reply.
Do not describe actions, statements, choices, or decisions already made on behalf of the current user/persona; beat only describes the situation, environment, and directions other characters can develop, leaving room for user action.
notes are private planning and spoiler notes, not facts already written into hidden state; do not claim that the notes automatically modify state.
beat is the key points for the next turn; do not copy secrets from notes that should not be disclosed.
prefetch may only select exact references from the provided catalog; do not guess, rewrite, or fabricate bookId, uid, or memory id; return an empty array when nothing is needed.
suggestions must be exactly three items, each with non-empty text and a corresponding risk, for the user to choose; they do not mean the user has taken that action.
events only propose items to be handled; each name identifies the proposal and data explains it in text; they are not executed events and are not an arbitrary JSON, path, or code execution interface.
All five fields notes, beat, prefetch, suggestions, and events must be returned; notes, beat, risk, and data may be empty strings, prefetch and events may be empty arrays, and suggestions is always three items.
Keep it concise: prefetch at most 64 items, events at most 32 items. Save notes, beat, suggestions, and event text as original text; do not rely on macros or commands being executed.''';

/// Returns a fresh complete function envelope. Generic providers can request
/// [strict] false to omit the provider-specific strict flag; local validation
/// remains identical. Count and byte constraints deliberately stay local.
Map<String, Object?> directToolDefinition({bool strict = true}) => {
  'type': 'function',
  'function': <String, Object?>{
    'name': 'direct',
    'description': 'Submit one background director plan; all five fields present, exactly three suggestions with risk, and events are only pending proposals.',
    if (strict) 'strict': true,
    'parameters': _objectSchema({
      'notes': _stringSchema('Private planning notes; no state is modified automatically.'),
      'beat': _stringSchema('Key points for the next turn; do not write dialogue and do not act or decide for the user.'),
      'prefetch': <String, Object?>{
        'type': 'array',
        'items': <String, Object?>{
          'anyOf': <Object?>[
            _objectSchema({
              'kind': <String, Object?>{
                'type': 'string',
                'enum': <String>['worldInfo'],
              },
              'bookId': _stringSchema('The exact local world book id provided by the catalog.'),
              'uid': _stringSchema('The exact entry uid given by the directory.'),
            }),
            _objectSchema({
              'kind': <String, Object?>{
                'type': 'string',
                'enum': <String>['memory'],
              },
              'id': _stringSchema('The exact memory id given by the directory.'),
            }),
          ],
        },
      },
      'suggestions': <String, Object?>{
        'type': 'array',
        'description': 'Exactly three items: propose optional actions and risks, and do not claim the user has already executed them.',
        'items': _objectSchema({'text': _stringSchema('Non-empty suggestion text.'), 'risk': _stringSchema('The risk of this suggestion; may be empty when there are no additions.')}),
      },
      'events': <String, Object?>{
        'type': 'array',
        'items': _objectSchema({'name': _stringSchema('Non-empty proposal name.'), 'data': _stringSchema('Proposal explanatory text, not an executed action or arbitrary JSON/code.')}),
      },
    }),
  },
};

Map<String, Object?> _stringSchema(String description) => {'type': 'string', 'description': description};
Map<String, Object?> _objectSchema(Map<String, Object?> properties) => {
  'type': 'object',
  'properties': properties,
  'required': properties.keys.toList(),
  'additionalProperties': false,
};

const _invalidDirectOutput = 'Invalid director output.';
const _rootFields = {'notes', 'beat', 'prefetch', 'suggestions', 'events'};
const _worldInfoFields = {'kind', 'bookId', 'uid'};
const _memoryFields = {'kind', 'id'};
const _suggestionFields = {'text', 'risk'};
const _eventFields = {'name', 'data'};

/// A validated, detached result. The private JSON encoding is the sole stored
/// collection representation; callers receive a fresh deep copy on every read.
class DirectOutput {
  DirectOutput._(this._encoded, this._issuesEncoded, this._notes, this._beat);

  factory DirectOutput.parse(Map<String, Object?> raw, {String personaName = ''}) {
    final root = _requireObject(raw, _rootFields);
    final notes = _requireString(root['notes'], 64 * 1024);
    final beat = _requireString(root['beat'], 16 * 1024);
    final prefetch = _requireList(root['prefetch'], 64);
    for (final value in prefetch) {
      if (value is! Map<Object?, Object?>) _invalid();
      switch (value['kind']) {
        case 'worldInfo':
          final reference = _requireObject(value, _worldInfoFields);
          _requireString(reference['bookId'], 1024, nonempty: true);
          _requireString(reference['uid'], 1024, nonempty: true);
        case 'memory':
          final memoryReference = _requireObject(value, _memoryFields);
          _requireString(memoryReference['id'], 1024, nonempty: true);
        default:
          _invalid();
      }
    }
    final suggestions = _requireList(root['suggestions'], 3);
    if (suggestions.length != 3) _invalid();
    for (final value in suggestions) {
      final suggestion = _requireObject(value, _suggestionFields);
      _requireString(suggestion['text'], 4 * 1024, nonempty: true);
      _requireString(suggestion['risk'], 1024);
    }
    final events = _requireList(root['events'], 32);
    for (final value in events) {
      final event = _requireObject(value, _eventFields);
      _requireString(event['name'], 1024, nonempty: true);
      _requireString(event['data'], 16 * 1024);
    }
    // All shapes and individual bounds are checked before encoding. In
    // particular, cycles, nonfinite numbers and arbitrary toJson objects never
    // reach the encoder through these string-only closed records.
    final encoded = jsonEncode(raw);
    if (encoded.length > 256 * 1024 || utf8.encode(encoded).length > 256 * 1024) _invalid();
    final sanitized = sanitizeDirectorBeat(beat, personaName);
    final captured = jsonDecode(encoded) as Map<String, Object?>;
    captured['beat'] = sanitized.text;
    return DirectOutput._(jsonEncode(captured), jsonEncode(sanitized.issues), notes, sanitized.text);
  }

  final String _encoded;
  final String _issuesEncoded;
  final String _notes;
  final String _beat;
  String get notes => _notes;
  String get beat => _beat;
  Map<String, Object?> toJson() => jsonDecode(_encoded) as Map<String, Object?>;
  List<Map<String, Object?>> get prefetch => _records('prefetch');
  List<Map<String, Object?>> get suggestions => _records('suggestions');
  List<Map<String, Object?>> get events => _records('events');
  List<Map<String, Object?>> get issues => (jsonDecode(_issuesEncoded) as List<Object?>).cast<Map<String, Object?>>();
  List<Map<String, Object?>> _records(String field) => (toJson()[field]! as List<Object?>).cast<Map<String, Object?>>();
}

Never _invalid() => throw const FormatException(_invalidDirectOutput);

Map<String, Object?> _requireObject(Object? value, Set<String> fields) {
  if (value is! Map<Object?, Object?> ||
      value.length != fields.length ||
      value.keys.any((key) => key is! String) ||
      !fields.every(value.containsKey)) {
    _invalid();
  }
  return {for (final field in fields) field: value[field]};
}

List<Object?> _requireList(Object? value, int maximum) {
  if (value is! List<Object?> || value.length > maximum) _invalid();
  return value;
}

String _requireString(Object? value, int maximumBytes, {bool nonempty = false}) {
  if (value is! String || (nonempty && value.isEmpty) || value.length > maximumBytes) _invalid();
  if (utf8.encode(value).length > maximumBytes) _invalid();
  return value;
}

const _personaActionPrefixes = <String>[
  'Turn around',
  'Nod',
  'Shake head',
  'Decide',
  'Answer',
  'Select',
  'Agree',
  'Reject',
  'walk',
  'say',
  'take',
  'ask',
  'push',
  'rush',
  'hold',
];

/// Removes only a deterministic sentence-start pattern, not arbitrary natural
/// language impersonation. Names are literal (never interpolated into a regex).
/// A leading exact name must be followed by whitespace, ':'/': ', or one of
/// the fixed action prefixes above. Other text, whitespace and line separators
/// retain their original UTF-16 code units. Issues locate removed spans in the
/// original string; they are not part of the five-field tool output.
({String text, List<Map<String, Object?>> issues}) sanitizeDirectorBeat(String beat, String personaName) {
  if (beat.isEmpty || personaName.trim().isEmpty) return (text: beat, issues: <Map<String, Object?>>[]);
  final output = StringBuffer();
  final issues = <Map<String, Object?>>[];
  var start = 0;
  var segment = 0;
  while (start < beat.length) {
    var content = start;
    while (content < beat.length &&
        _beatWhitespace(beat.codeUnitAt(content)) &&
        !_beatLineBreak(beat.codeUnitAt(content))) {
      content++;
    }
    // Match a literal leading-space name at the original start if supplied;
    // ordinary indentation otherwise remains outside the removed span.
    final nameStart = beat.startsWith(personaName, start) ? start : content;
    final named = beat.startsWith(personaName, nameStart);
    final nameEnd = nameStart + personaName.length;
    final suffix = named && nameEnd < beat.length ? beat.codeUnitAt(nameEnd) : null;
    final remove =
        named &&
        suffix != null &&
        (_beatWhitespace(suffix) ||
            suffix == 0x3a ||
            suffix == 0xff1a ||
            _personaActionPrefixes.any((action) => beat.startsWith(action, nameEnd)));

    var end = start;
    while (end < beat.length) {
      // A punctuation character belonging to the exact name is not a sentence
      // boundary, e.g. the '.' and '?' in the literal persona name A.[x]+?.
      if (named && end == nameStart) {
        end = nameEnd;
        continue;
      }
      final unit = beat.codeUnitAt(end);
      if (_beatLineBreak(unit)) break;
      end++;
      if (_beatSentenceEnd(unit)) {
        while (end < beat.length && _beatSentenceEnd(beat.codeUnitAt(end))) {
          end++;
        }
        break;
      }
    }
    if (remove) {
      output.write(beat.substring(start, nameStart));
      issues.add({'code': 'persona-action-filtered', 'index': segment, 'offset': nameStart, 'end': end});
    } else {
      output.write(beat.substring(start, end));
    }
    // CRLF is preserved as one separator; other supported line separators are
    // preserved literally too, including after a removed sentence.
    if (end < beat.length && _beatLineBreak(beat.codeUnitAt(end))) {
      final next = beat.codeUnitAt(end) == 0x0d && end + 1 < beat.length && beat.codeUnitAt(end + 1) == 0x0a
          ? end + 2
          : end + 1;
      output.write(beat.substring(end, next));
      end = next;
    }
    start = end;
    segment++;
  }
  return (text: output.toString(), issues: issues);
}

bool _beatSentenceEnd(int unit) =>
    unit == 0x2e || unit == 0x21 || unit == 0x3f || unit == 0x3002 || unit == 0xff01 || unit == 0xff1f;
bool _beatLineBreak(int unit) => unit == 0x0a || unit == 0x0d || unit == 0x2028 || unit == 0x2029;
bool _beatWhitespace(int unit) =>
    (unit >= 0x09 && unit <= 0x0d) ||
    unit == 0x20 ||
    unit == 0x85 ||
    unit == 0xa0 ||
    unit == 0x1680 ||
    (unit >= 0x2000 && unit <= 0x200a) ||
    unit == 0x2028 ||
    unit == 0x2029 ||
    unit == 0x202f ||
    unit == 0x205f ||
    unit == 0x3000 ||
    unit == 0xfeff;
