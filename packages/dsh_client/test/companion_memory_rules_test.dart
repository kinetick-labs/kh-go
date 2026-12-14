import 'dart:convert';

import 'package:dsh_client/src/companion_memory_rules.dart';
import 'package:test/test.dart';

MemoryRow source(String id, String text, {int sequence = 101, int revision = 1, int? editedAt}) => {
  'id': id,
  'session_id': 'room',
  'first_seq': sequence,
  'source_rev': revision,
  'event_seq': editedAt == null ? sequence : sequence + 10,
  'role': 'user',
  'scope': 'real',
  'text': text,
  'said_at_utc': DateTime.parse('2026-11-16T15:30:00Z').millisecondsSinceEpoch,
  'offset_minutes': 480,
  'edited_at_utc': editedAt,
};

MemoryRow card(
  String id,
  String text, {
  List<String> keywords = const [],
  String kind = 'fact',
  bool pinned = false,
  bool manual = false,
  bool eligible = true,
  String scope = 'real',
  String status = 'current',
  String mode = 'normal',
  int sourceAt = 100,
  int? expiresAt,
  String? topic,
  List<MemoryRow> evidence = const [],
}) => {
  'id': id,
  'row_rev': 8,
  'kind': kind,
  'text': text,
  'keywords': keywords,
  'pinned': pinned,
  'manual': manual,
  'eligible': eligible,
  'scope': scope,
  'status': status,
  'topic_id': topic ?? id,
  'topic_mode': mode,
  'current_basis_seq': 102,
  'source_at_ms': sourceAt,
  'created_at_ms': sourceAt,
  'updated_at_ms': 999999,
  'expires_at_ms': expiresAt,
  'evidence': evidence,
};

MemoryRow support(String quote) => {
  'message_id': 'support',
  'source_rev': 1,
  'quote': quote,
  'role': 'user',
  'scope': 'real',
};

MemoryBatch batch({List<MemoryRow>? sources, List<MemoryRow> existing = const []}) =>
    MemoryBatch(id: 'batch-1', controlRevision: 4, sources: sources ?? [source('u1', 'I now drink my coffee sugar-free.')], existing: existing);

MemoryRow proposal({List<MemoryRow>? operations, List<String> covered = const ['u1']}) => {
  'schema_version': 2,
  'batch_id': 'batch-1',
  'covered_message_ids': covered,
  'operations':
      operations ??
      <MemoryRow>[
        {
          'op': 'create',
          'kind': 'preference',
          'text': 'You now drink your coffee sugar-free.',
          'keywords': ['coffee', 'sugar-free'],
          'evidence': [
            {'message_id': 'u1', 'quote': 'I now drink my coffee sugar-free.'},
          ],
        },
      ],
  'completion': 'complete',
};

MemoryRow copy(MemoryRow value) => jsonDecode(jsonEncode(value)) as MemoryRow;
MemoryRow firstOperation(MemoryRow value) => (value['operations']! as List<Object?>).first! as MemoryRow;

MemorySelection select(List<MemoryRow> cards, String input, {Set<String> explicit = const {}, int limit = 6}) =>
    selectMemoryContext(cards, input: input, nowMs: 1000, controlRevision: 4, explicitTopicIds: explicit, limit: limit);

void main() {
  group('09s D followup response envelope', () {
    test('a single line is returned verbatim and silent is distinct from an empty line', () {
      const line = 'The south-facing room you mentioned, do you want to talk about it today?';
      expect(parseFollowupProposal(jsonEncode({'action': 'line', 'text': line})), line);
      expect(parseFollowupProposal('{"action":"silent","text":""}'), isNull);
    });

    for (final entry in <String, Object?>{
      'missing text': {'action': 'line'},
      'extra topic authority': {'action': 'line', 'text': 'Want to talk about it?', 'topic': 'other'},
      'empty line': {'action': 'line', 'text': ''},
      'blank line': {'action': 'line', 'text': '  '},
      'silent with words': {'action': 'silent', 'text': 'maybe next time'},
      'unknown action': {'action': 'ask', 'text': 'Want to talk about it?'},
      'multiline': {'action': 'line', 'text': 'That matter\nWant to talk about it?'},
      'next line': {'action': 'line', 'text': 'That matter\u0085want to talk about it?'},
      'unicode line break': {'action': 'line', 'text': 'That matter\u2028want to talk about it?'},
      'two questions': {'action': 'line', 'text': 'How did it go? Did it go well?'},
      'control character': {'action': 'line', 'text': 'That matter\u0000how is it going?'},
      'wrong text type': {'action': 'line', 'text': 123},
      'array envelope': <Object?>[],
    }.entries) {
      test('rejects ${entry.key}', () {
        expect(() => parseFollowupProposal(jsonEncode(entry.value)), throwsFormatException);
      });
    }

    test('prose or fenced JSON is not repaired into permission to speak', () {
      for (final raw in ['Do you want to talk about it today?', '```json\n{"action":"line","text":"Want to talk about it?"}\n```']) {
        expect(() => parseFollowupProposal(raw), throwsFormatException);
      }
    });
  });

  group('B literal invitation and original local date', () {
    MemoryRow? plan(
      String text,
      String wording, {
      String? date,
      String precision = 'day',
      String saidAt = '2026-11-16T04:00:00Z',
      MemoryRow? eventTime,
      int? editedAt,
    }) => qualifyMemoryFollowup(
      {
        'text': text.split(RegExp(r'[,.!?;\n]')).first,
        'keywords': [
          for (final word in ['instrument repair', 'changing teams', 'instrument', 'ceramic cup', 'booklet', 'that south-facing room', 'audition'])
            if (text.contains(word)) word,
        ],
        'event_time': eventTime,
        'followup': {'basis': 'explicit_invitation', 'wording': wording, 'local_date': date, 'precision': precision},
      },
      {...source('invitation', text, editedAt: editedAt), 'said_at_utc': DateTime.parse(saidAt).millisecondsSinceEpoch},
    );
    int utc(String value) => DateTime.parse(value).millisecondsSinceEpoch;

    test('D1 and D2 use the invitation day; D3 with only an event day starts the following local day', () {
      final d1 = plan(
        'I plan to look at that south-facing room on Sunday. You can ask me about it on Monday.',
        'You can ask me about it on Monday',
        date: '2026-11-23',
        saidAt: '2026-11-20T04:00:00Z',
        eventTime: {'local_date': '2026-11-22', 'precision': 'day', 'wording': 'Sunday'},
      )!;
      expect(d1['opens_at_ms'], utc('2026-11-22T16:00:00Z'));
      final d2 = plan('On Friday, ask me whether I want to talk about changing teams. Don’t ask why.', 'On Friday, ask me whether I want to talk about changing teams', date: '2026-11-20', saidAt: '2026-11-18T01:00:00Z')!;
      expect(d2['opens_at_ms'], utc('2026-11-19T16:00:00Z'));
      final d3 = plan(
        'I plan to go to the audition on Thursday; you can ask me about it afterward.',
        'You can ask me about it afterward',
        precision: 'unspecified',
        saidAt: '2026-11-16T02:00:00Z',
        eventTime: {'local_date': '2026-11-19', 'precision': 'day', 'wording': 'Thursday'},
      )!;
      expect(d3['opens_at_ms'], utc('2026-11-19T16:00:00Z'));
      for (final value in [d1, d2, d3]) {
        expect(value['expires_at_ms'], (value['opens_at_ms'] as int) + memoryFollowupWindowMs);
        expect(value['local_line'], isNull);
      }
    });

    test('late extraction and source edits cannot move tomorrow to the processing date', () {
      const raw = 'You can ask me about the instrument repair progress tomorrow';
      final edited = utc('2026-11-20T02:00:00Z');
      final value = plan(raw, 'You can ask me about the instrument repair progress tomorrow', date: '2026-11-17', saidAt: '2026-11-16T15:55:00Z', editedAt: edited)!;
      expect(value['opens_at_ms'], utc('2026-11-16T16:00:00Z'));
      final mismatch = plan(raw, 'You can ask me about the instrument repair progress tomorrow', date: '2026-11-21', saidAt: '2026-11-16T15:55:00Z', editedAt: edited)!;
      expect(mismatch['opens_at_ms'], isNull);
      expect(mismatch['reason'], 'date_mismatch');
    });

    test('vague time of day is never assigned 15:00 or opened early by a model day label', () {
      const raw = 'You can ask me about the instrument repair progress tomorrow afternoon';
      for (final precision in ['part_of_day', 'day']) {
        final value = plan(raw, raw, date: '2026-11-17', precision: precision)!;
        expect(value['opens_at_ms'], utc('2026-11-17T16:00:00Z'));
        expect(value['time_key'], 'day:2026-11-18');
      }
      final today = plan('You can ask me about the instrument repair progress today', 'You can ask me about the instrument repair progress today', date: '2026-11-16')!;
      expect(
        today['opens_at_ms'],
        utc('2026-11-16T04:00:00Z'),
        reason: 'permission cannot open before the person said it',
      );
      final past = plan('You can ask me about the instrument repair progress this Monday', 'You can ask me about the instrument repair progress this Monday', date: '2026-11-16', saidAt: '2026-11-20T04:00:00Z')!;
      expect(past['opens_at_ms'], isNull);
      expect(past['reason'], 'date_before_invitation');
    });

    test('D4 waits for direct completion; D5 is eligible to draft but has no fabricated local wording', () {
      final d4 = plan('About the booklet proofreading, wait until I say it is finished before asking whether I want to talk about it.', 'wait until I say it is finished before asking whether I want to talk about it', precision: 'unspecified')!;
      expect(d4['wait_subject'], 'booklet proofreading');
      expect(d4['opens_at_ms'], isNull);
      expect(d4['reason'], 'waiting_for_completion');
      expect(isMemoryFollowupCompletion('booklet proofreading', 'The proofreading of that booklet is finished.'), isTrue);
      for (final text in ['My friend said the proofreading of that booklet is finished.', 'The proofreading of that booklet is not finished yet.', 'Is the proofreading of that booklet finished?', 'The proofreading of that booklet and the poster are finished.', 'if the proofreading of that booklet is finished']) {
        expect(isMemoryFollowupCompletion('booklet proofreading', text), isFalse, reason: text);
      }
      final d5 = plan(
        'On Saturday you can ask how the ceramic cup firing is going. The first sentence must use the nickname I gave it; do not make up another name.',
        'On Saturday you can ask how the ceramic cup firing is going',
        date: '2026-11-21',
        saidAt: '2026-11-17T02:00:00Z',
      )!;
      expect(d5['local_line'], isNull);
      expect(d5['opens_at_ms'], utc('2026-11-20T16:00:00Z'));
      expect(d5['reason'], isNull);
    });

    test('known recipients immediately after ask do not authorize a question to the person', () {
      for (final raw in [
        'On Friday you can ask the doctor about the instrument repair progress',
        'On Friday you can ask the doctor about the instrument repair progress',
        'On Friday you can ask my mom about the instrument repair progress',
        'On Friday you can ask my mom about the instrument repair progress',
      ]) {
        expect(plan(raw, raw, date: '2026-11-20'), isNull, reason: raw);
      }
    });

    test('asking the person about a doctor remains a literal invitation', () {
      const raw = 'On Friday you can ask me for the doctor’s advice';
      final value = plan(raw, raw, date: '2026-11-20')!;
      expect(value['opens_at_ms'], utc('2026-11-19T16:00:00Z'));
      expect(value['reason'], isNull);
    });

    test('a rejected recipient head still prevents a second head from becoming unique', () {
      const own = 'On Friday you can ask me about the instrument repair progress';
      const other = 'On Saturday you can ask the doctor about the ceramic cup progress';
      for (final raw in ['$own. $other', '$other. $own']) {
        expect(plan(raw, own, date: '2026-11-20'), isNull, reason: raw);
      }
    });

    test('a model invitation label cannot authorize quotations, reminders, another person or multiple invitations', () {
      const wording = 'On Friday you can ask me about the instrument repair progress';
      for (final raw in [
        'If $wording',
        '“$wording” is a script line',
        'My friend said $wording',
        '$wording, but do not ask me',
        '$wording, remind me to bring my instrument',
        '$wording. On Saturday you can ask me about the ceramic cup',
      ]) {
        expect(plan(raw, wording, date: '2026-11-20'), isNull, reason: raw);
      }
      for (final raw in ['On Friday I can ask you about the instrument repair progress', 'Can you ask me about the instrument repair progress on Friday?']) {
        expect(plan(raw, raw, date: '2026-11-20'), isNull, reason: raw);
      }
      expect(
        qualifyMemoryFollowup({
          'event_time': {'local_date': '2026-11-19', 'precision': 'day', 'wording': 'Thursday'},
        }, source('event-only', 'I am going to repair my instrument on Thursday')),
        isNull,
      );
      final undated = plan('You can ask me about it afterward', 'You can ask me about it afterward', precision: 'unspecified')!;
      expect(undated['opens_at_ms'], isNull);
    });
  });

  group('09s extraction boundary', () {
    test('card text uses the v2 bridge control-character boundary without changing verbatim evidence', () {
      for (final code in [0, 1, 8, 11, 12, 14, 31, 127]) {
        final value = proposal();
        firstOperation(value)['text'] = 'Coffee${String.fromCharCode(code)}sugar-free';
        expect(() => parseExtractionProposal(jsonEncode(value), batch()), throwsFormatException);
      }
      for (final whitespace in ['\t', '\n', '\r']) {
        final value = proposal();
        firstOperation(value)['text'] = 'Coffee$whitespace sugar-free';
        expect(firstOperation(parseExtractionProposal(jsonEncode(value), batch()))['text'], 'Coffee$whitespace sugar-free');
      }
      const original = 'I now drink my coffee sugar-free.\u0007';
      final value = proposal();
      firstOperation(value)['evidence'] = [
        {'message_id': 'u1', 'quote': original},
      ];
      final kept = parseExtractionProposal(jsonEncode(value), batch(sources: [source('u1', original)]));
      expect(firstOperation(kept)['evidence'], [
        {'message_id': 'u1', 'quote': original},
      ]);
    });

    test('valid complete proposals retain their wording; omitted keywords stay empty', () {
      final value = proposal();
      final parsed = parseExtractionProposal(jsonEncode(value), batch());
      expect(parsed, value);
      firstOperation(value).remove('keywords');
      final withoutKeywords = parseExtractionProposal(jsonEncode(value), batch());
      expect(firstOperation(withoutKeywords)['keywords'], isEmpty);
      expect(firstOperation(withoutKeywords)['text'], 'You now drink your coffee sugar-free.');
    });

    test('a complete empty result still must cover every source in order', () {
      final two = batch(sources: [source('u1', 'It is just a line.'), source('u2', 'It is not my experience.', sequence: 102)]);
      expect(
        parseExtractionProposal(jsonEncode(proposal(operations: [], covered: ['u1', 'u2'])), two)['operations'],
        isEmpty,
      );
      for (final covered in <List<String>>[
        [],
        ['u1'],
        ['u2', 'u1'],
        ['u1', 'u1'],
      ]) {
        expect(
          () => parseExtractionProposal(jsonEncode(proposal(operations: [], covered: covered)), two),
          throwsFormatException,
        );
      }
    });

    test('unknown fields, incomplete results and non-JSON responses never become empty success', () {
      final invalid = <MemoryRow>[
        {...proposal(), 'schema_version': 2.0},
        {...proposal(), 'batch_id': 'different'},
        {...proposal(), 'completion': 'needs_more'},
        {...proposal(), 'cursor': 200},
        {...proposal(), 'covered_message_ids': 'u1'},
        {...proposal(), 'operations': null},
      ];
      for (final value in invalid) {
        expect(() => parseExtractionProposal(jsonEncode(value), batch()), throwsFormatException);
      }
      for (final text in [
        '',
        'I don’t want to organize it.',
        '{"operations":[',
        '```json\n${jsonEncode(proposal())}\n```',
        '${jsonEncode(proposal())}\nOkay',
      ]) {
        expect(() => parseExtractionProposal(text, batch()), throwsFormatException);
      }
    });

    test('each fact needs a verbatim quote from the referenced real user version', () {
      for (final evidence in <Object?>[
        [],
        [
          {'message_id': 'other', 'quote': 'I now drink my coffee sugar-free.'},
        ],
        [
          {'message_id': 'u1', 'quote': 'I used to drink my coffee without sugar.'},
        ],
        [
          {'message_id': 'u1', 'quote': ''},
        ],
        [
          {'message_id': 'u1', 'quote': 'I now drink my coffee sugar-free.', 'source_rev': 1},
        ],
      ]) {
        final value = proposal();
        firstOperation(value)['evidence'] = evidence;
        expect(() => parseExtractionProposal(jsonEncode(value), batch()), throwsFormatException);
      }
      for (final changed in <MemoryRow>[
        {...source('u1', 'I now drink my coffee sugar-free.'), 'role': 'assistant'},
        {...source('u1', 'I now drink my coffee sugar-free.'), 'scope': 'story'},
      ]) {
        expect(() => parseExtractionProposal(jsonEncode(proposal()), batch(sources: [changed])), throwsFormatException);
      }
    });

    test('keywords cannot borrow another message or invent an absent alias', () {
      final two = batch(sources: [source('u1', 'I now drink my coffee sugar-free.'), source('u2', 'I still play the piano.', sequence: 102)]);
      for (final words in <List<Object?>>[
        ['piano'],
        ['unsweetened'],
        ['coffee', 'coffee'],
        [''],
        [null],
        List.filled(9, 'coffee'),
      ]) {
        final value = proposal(covered: ['u1', 'u2']);
        firstOperation(value)['keywords'] = words;
        expect(() => parseExtractionProposal(jsonEncode(value), two), throwsFormatException);
      }
      final ascii = proposal();
      firstOperation(ascii)
        ..['text'] = 'You like coffee.'
        ..['keywords'] = ['coffee']
        ..['evidence'] = [
          {'message_id': 'u1', 'quote': 'I like COFFEE.'},
        ];
      expect(parseExtractionProposal(jsonEncode(ascii), batch(sources: [source('u1', 'I like COFFEE.')])), ascii);
    });

    test('create cannot carry replacement authority or set controls and pinning', () {
      for (final extra in <MemoryRow>[
        {'target_id': 'k1'},
        {'expected_row_rev': 8},
        {'change_kind': 'new_current_value'},
        {'pinned': true},
        {'topic_mode': 'never'},
        {'scope': 'story'},
      ]) {
        final value = proposal();
        firstOperation(value).addAll(extra);
        expect(() => parseExtractionProposal(jsonEncode(value), batch()), throwsFormatException);
      }
      for (final change in <MemoryRow>[
        {'op': 'delete'},
        {'kind': 'identity'},
        {'text': String.fromCharCode(0xd800)},
      ]) {
        final value = proposal();
        firstOperation(value).addAll(change);
        expect(() => parseExtractionProposal(jsonEncode(value), batch()), throwsFormatException);
      }
    });

    test('replace targets the captured row revision; the store must recheck its current revision', () {
      final current = batch(existing: [card('k1', 'You now drink your coffee with half sugar.', kind: 'preference')]);
      final value = proposal();
      firstOperation(
        value,
      ).addAll({'op': 'replace', 'target_id': 'k1', 'expected_row_rev': 8, 'change_kind': 'correction_of_error'});
      expect(parseExtractionProposal(jsonEncode(value), current), value);
      for (final change in <MemoryRow>[
        {'target_id': 'missing'},
        {'expected_row_rev': 7},
        {'expected_row_rev': 8.0},
        {'change_kind': 'mark_historical'},
      ]) {
        final changed = copy(value);
        firstOperation(changed).addAll(change);
        expect(() => parseExtractionProposal(jsonEncode(changed), current), throwsFormatException);
      }
      final repeated = copy(value);
      (repeated['operations']! as List<Object?>).add(copy(firstOperation(value)));
      expect(() => parseExtractionProposal(jsonEncode(repeated), current), throwsFormatException);
    });

    test('event and invitation wording anchor to the first quote and preserve vague time', () {
      const words = 'Xiaolu, I am going to the paper exhibition tomorrow afternoon. You can ask me about it on Thursday.';
      final value = proposal(
        operations: [
          {
            'op': 'create',
            'kind': 'episode',
            'text': 'You plan to go to the paper exhibition on the afternoon of November 17.',
            'keywords': ['paper exhibition'],
            'evidence': [
              {'message_id': 'u1', 'quote': words},
            ],
            'event_time': {'local_date': '2026-11-17', 'precision': 'part_of_day', 'wording': 'tomorrow afternoon'},
            'followup': {
              'basis': 'explicit_invitation',
              'local_date': '2026-11-19',
              'precision': 'day',
              'wording': 'You can ask me about it on Thursday',
            },
          },
        ],
      );
      final current = batch(sources: [source('u1', words)]);
      expect(parseExtractionProposal(jsonEncode(value), current), value);
      for (final date in ['2026-02-29', '2026-13-01', '2026-11-00', '2026-1-17', 'null']) {
        final changed = copy(value);
        (firstOperation(changed)['event_time']! as MemoryRow)['local_date'] = date;
        expect(() => parseExtractionProposal(jsonEncode(changed), current), throwsFormatException);
      }
      final unknown = copy(value);
      (firstOperation(unknown)['event_time']! as MemoryRow)['local_date'] = null;
      expect(parseExtractionProposal(jsonEncode(unknown), current), unknown);
      for (final change in <MemoryRow>[
        {'wording': 'tomorrow at three in the afternoon'},
        {'precision': 'hour'},
        {'hour': 15},
      ]) {
        final changed = copy(value);
        (firstOperation(changed)['event_time']! as MemoryRow).addAll(change);
        expect(() => parseExtractionProposal(jsonEncode(changed), current), throwsFormatException);
      }
      final changed = copy(value);
      (firstOperation(changed)['followup']! as MemoryRow)['basis'] = 'date_only';
      expect(() => parseExtractionProposal(jsonEncode(changed), current), throwsFormatException);

      final split = proposal(covered: ['u1', 'u2']);
      firstOperation(split)
        ..['evidence'] = [
          {'message_id': 'u1', 'quote': 'I now drink my coffee sugar-free.'},
          {'message_id': 'u2', 'quote': 'You can ask me about it on Thursday.'},
        ]
        ..['followup'] = {
          'basis': 'explicit_invitation',
          'local_date': '2026-11-19',
          'precision': 'day',
          'wording': 'You can ask me about it on Thursday',
        };
      final splitBatch = batch(sources: [source('u1', 'I now drink my coffee sugar-free.'), source('u2', 'You can ask me about it on Thursday.', sequence: 102)]);
      expect(() => parseExtractionProposal(jsonEncode(split), splitBatch), throwsFormatException);
    });

    test('delayed and edited sources send their original UTC and offset, not the processing day', () {
      final edited = DateTime.parse('2026-11-18T01:00:00Z').millisecondsSinceEpoch;
      final processed = DateTime.parse('2026-11-18T02:00:00Z').millisecondsSinceEpoch;
      final current = batch(
        sources: [source('u1', 'Xiaolu, I am going to the paper exhibition tomorrow afternoon.', revision: 2, editedAt: edited)],
        existing: [card('k1', 'You now drink your coffee with half sugar.')],
      );
      final request = extractionInput(current, processedAtUtc: processed);
      final sent = (request['source']! as List<Object?>).single! as MemoryRow;
      expect(sent, {
        'id': 'u1',
        'first_seq': 101,
        'source_rev': 2,
        'said_at_utc': '2026-11-16T15:30:00.000Z',
        'offset_minutes': 480,
        'text': 'Xiaolu, I am going to the paper exhibition tomorrow afternoon.',
        'edited_at_utc': '2026-11-18T01:00:00.000Z',
      });
      expect(request['processed_at_utc'], '2026-11-18T02:00:00.000Z');
      expect((request['existing']! as List<Object?>).single, {
        'id': 'k1',
        'row_rev': 8,
        'kind': 'fact',
        'text': 'You now drink your coffee with half sugar.',
        'current_basis_seq': 102,
      });
      expect(request.containsKey('control_revision'), isFalse);
    });

    test('current-value order distinguishes old edits, hand edits and later independent statements', () {
      expect(canApplyMemoryCurrentValue(proposedBasisSeq: 101, currentBasisSeq: 102), isFalse);
      expect(canApplyMemoryCurrentValue(proposedBasisSeq: 104, currentBasisSeq: 102), isTrue);
      expect(canApplyMemoryCurrentValue(proposedBasisSeq: 101, currentBasisSeq: 101), isTrue);
      expect(canApplyMemoryCurrentValue(proposedBasisSeq: 101, currentBasisSeq: null), isTrue);
    });
  });

  group('09e-r2 two-pass recall', () {
    MemoryRow listening({String id = 'p', String mode = 'normal', List<String> keywords = const ['listen first', 'finish speaking', 'advice']}) =>
        card(
          id,
          'Listen to me finish first, then give advice.',
          kind: 'preference',
          pinned: true,
          keywords: keywords,
          mode: mode,
          evidence: [support('Listen to me finish first, then give advice.')],
        );

    test('a zero-hit response preference remains before a matching topic', () {
      final result = select([
        card('c', 'You are preparing for an interview this week.', keywords: ['this week', 'prepare', 'interview']),
        listening(),
      ], 'Today’s interview is really annoying.');
      expect(result.ids, ['p', 'c']);
      expect(result.controlRevision, 4);
      expect(jsonDecode(result.block), {
        'type': 'companion_memory',
        'version': 2,
        'scope': 'real',
        'items': [
          {'id': 'p', 'kind': 'preference', 'text': 'Listen to me finish first, then give advice.'},
          {'id': 'c', 'kind': 'fact', 'text': 'You are preparing for an interview this week.'},
        ],
      });
    });

    test('both passes share six slots; a third matching preference can join pass two once', () {
      final result = select([
        listening(id: 'p1'),
        listening(id: 'p2'),
        listening(id: 'p3'),
        for (var i = 0; i < 6; i++) card('c$i', 'Practice advice $i', keywords: ['advice']),
      ], 'give me advice');
      expect(result.ids, hasLength(6));
      expect(result.ids.take(3), ['p1', 'p2', 'p3']);
      expect(result.ids.toSet(), hasLength(6));
      expect(select([listening()], 'advice').ids, ['p']);
      final short = [
        for (var i = 0; i < 13; i++) card('m$i', 'instrument', keywords: ['music lesson']),
      ];
      expect(select(short, 'music lesson', limit: 12).ids, hasLength(12));
      expect(() => select(short, 'music lesson', limit: 13), throwsArgumentError);
    });

    test('pinned birthday, taste and unsupported preference wording are not response fallback', () {
      final rows = [
        card('birthday', 'Your birthday is in June.', pinned: true, keywords: ['birthday']),
        card('taste', 'You like sugar-free lattes.', kind: 'preference', pinned: true, keywords: ['sugar-free'], evidence: [support('I like sugar-free lattes.')]),
        card('mixed-source', 'You like sugar-free lattes.', kind: 'preference', pinned: true, evidence: [support('I like sugar-free lattes. Listen to me finish first, then give advice.')]),
        card('taste-result', 'You hope the final result for the coffee is sugar-free.', kind: 'preference', pinned: true, evidence: [support('I hope the final result for the coffee is sugar-free.')]),
        card(
          'assistant',
          'Listen to me finish first, then give advice.',
          kind: 'preference',
          pinned: true,
          evidence: [
            {...support('Listen to me finish first, then give advice.'), 'role': 'assistant'},
          ],
        ),
        card('story', 'Listen to me finish first, then give advice.', kind: 'preference', pinned: true, evidence: [support('The script line is ’Listen to me finish first, then give advice.’')]),
      ];
      expect(select(rows, 'hello').ids, isEmpty);
      expect(select(rows, 'sugar-free').ids, ['taste']);
    });

    test('less disables fallback but permits matches; never needs an explicit current invitation', () {
      expect(select([listening(mode: 'less')], 'hello').ids, isEmpty);
      expect(select([listening(mode: 'less')], 'give me advice').ids, ['p']);
      final muted = card('interview', 'You planned to have an interview on Thursday then.', keywords: ['interview'], pinned: true, mode: 'never');
      expect(select([muted], 'interview').ids, isEmpty);
      expect(select([muted], 'What day was the last interview?', explicit: {'interview'}).ids, ['interview']);
      expect(muted['topic_mode'], 'never');
      expect(select([muted], 'interview').ids, isEmpty);
    });

    test('reality, current support, expiry and explicit past wording precede ranking', () {
      final rows = [
        card('story', 'You are the principal.', keywords: ['form of address'], scope: 'story', pinned: true),
        card('unknown', 'Your form of address is unknown.', keywords: ['form of address'], eligible: false),
        card('withdrawn', 'You were formerly called A Lan.', keywords: ['form of address'], status: 'withdrawn'),
        card('expired', 'Your form of address is A Lan.', keywords: ['form of address'], expiresAt: 1000),
        card('past-current-wording', 'Your form of address is A Lan.', keywords: ['form of address'], status: 'past', evidence: [support('My name is A Lan.')]),
        card('past', 'Your former form of address was A Lan.', keywords: ['form of address'], status: 'past', evidence: [support('I was formerly called A Lan.')]),
        card('current', 'Your form of address is A Cheng.', keywords: ['form of address'], sourceAt: 200),
      ];
      expect(select(rows, 'form of address').ids, ['current', 'past']);
    });

    test('legacy malformed automatic text cannot produce a block rejected by the v2 bridge', () {
      final rows = [
        for (final code in [0, 1, 8, 11, 12, 14, 31, 127])
          card('bad-$code', 'Coffee${String.fromCharCode(code)}sugar-free', keywords: ['coffee']),
        card('valid', 'Coffee\nsugar-free', keywords: ['coffee']),
      ];
      expect(select(rows, 'coffee').ids, ['valid']);
      expect((jsonDecode(select(rows, 'coffee').block) as Map)['items'], [
        {'id': 'valid', 'kind': 'fact', 'text': 'Coffee\nsugar-free'},
      ]);
    });

    test('ranking caps distinct hits at two and uses effective source time, not model arrival', () {
      final rows = [
        card('z', 'Two new words.', keywords: ['interview', 'prepare'], sourceAt: 300),
        card('a', 'Two old words.', keywords: ['interview', 'prepare'], sourceAt: 100),
        card('b', 'Three words do not add extra points.', keywords: ['interview', 'prepare', 'this week'], sourceAt: 100),
        card('pin', 'Two words are pinned to the top.', keywords: ['interview', 'prepare'], pinned: true, sourceAt: 1),
        card('repeat', 'Repeated words count only once.', keywords: ['interview', 'interview'], pinned: true, sourceAt: 999),
      ];
      expect(select(rows, 'Prepare for an interview this week').ids, ['pin', 'z', 'a', 'b', 'repeat']);
    });

    test('matching only folds whitespace and ASCII case, with ASCII word boundaries', () {
      final coffee = card('coffee', 'coffee', keywords: ['COFFEE']);
      expect(select([coffee], 'Have\n COFFEE today').ids, ['coffee']);
      expect(select([coffee], 'coffees').ids, isEmpty);
      expect(select([coffee], 'noncoffee').ids, isEmpty);
      expect(select([coffee], 'ＣＯＦＦＥＥ').ids, isEmpty);
      expect(normalizeMemoryText('  A\u3000Ｂ\nÉ '), 'a Ｂ É');
      expect(
        select([
          card('sugar', 's', keywords: ['s']),
        ], 's').ids,
        isEmpty,
      );
      expect(
        select([
          card('sugar', 'sugar-free', keywords: ['sugar-free']),
        ], 'I drink it sugar-free').ids,
        ['sugar'],
      );
      expect(
        select([
          card('punctuation', '??', keywords: ['??']),
        ], '??').ids,
        isEmpty,
      );
    });

    test('keywordless manual cards use the entire literal input only in pass two', () {
      final manual = card('m', 'My coffee sweetness is sugar-free', manual: true);
      expect(select([manual], 'coffee sweetness').ids, ['m']);
      expect(select([manual], 'Coffee sweetness?').ids, isEmpty);
      expect(select([manual], 'Order the usual').ids, isEmpty);
      expect(
        select([
          {...manual, 'text': 'Piano practice is on Friday'},
        ], 'coffee sweetness').ids,
        isEmpty,
      );
      expect(
        select([
          {...manual, 'text': 'My recent coffee sweetness is sugar-free'},
        ], 'recent').ids,
        ['m'],
      );
      expect(
        select([
          {
            ...manual,
            'keywords': ['latte'],
          },
        ], 'coffee sweetness').ids,
        isEmpty,
      );
      expect(
        select([
          {...manual, 'manual': false},
        ], 'coffee sweetness').ids,
        isEmpty,
      );
      expect(
        select([
          {...manual, 'topic_mode': 'never'},
        ], 'coffee sweetness').ids,
        isEmpty,
      );
      expect(
        select([
          {...manual, 'eligible': false},
        ], 'coffee sweetness').ids,
        isEmpty,
      );
      expect(
        select([
          {...manual, 'pinned': true},
        ], 'Hello').ids,
        isEmpty,
      );
    });

    test('the serialized block accepts 1200 scalars including emoji and escaping; 1201 skips the whole card', () {
      const prefix = '😀"e\u0301';
      final emptyEnvelope = jsonEncode({
        'type': 'companion_memory',
        'version': 2,
        'scope': 'real',
        'items': [
          {'id': 'long', 'kind': 'fact', 'text': ''},
        ],
      });
      final escapedPrefix = jsonEncode(prefix).runes.length - 2;
      final text = prefix + List.filled(1200 - emptyEnvelope.runes.length - escapedPrefix, 'x').join();
      final long = card('long', text, keywords: ['flute'], sourceAt: 200);
      final exact = select([long], 'flute');
      expect(exact.ids, ['long']);
      expect(exact.block.runes.length, 1200);
      expect(exact.block.length, greaterThan(1200));
      final tooLong = {...long, 'text': '${text}x'};
      expect(select([tooLong], 'flute').ids, isEmpty);
      expect(
        select([
          tooLong,
          card('short', 'You are learning the flute.', keywords: ['flute']),
        ], 'flute').ids,
        ['short'],
      );
      expect((jsonDecode(exact.block) as MemoryRow)['items'], [
        {'id': 'long', 'kind': 'fact', 'text': text},
      ]);
    });

    test('overlong first-pass cards do not prevent later fitting preferences', () {
      final huge = listening(id: 'a')..['text'] = 'Listen to me finish first, then give advice.${List.filled(1300, 'x').join()}';
      expect(select([huge, listening(id: 'b'), listening(id: 'c')], 'Hello').ids, ['b', 'c']);
    });

    test('a new empty selection carries no previous-turn items', () {
      final flute = card('flute', 'You are learning the flute.', keywords: ['flute']);
      expect(select([flute], 'flute').ids, ['flute']);
      final empty = select([flute], 'Hello');
      expect(empty.ids, isEmpty);
      expect(jsonDecode(empty.block), {'type': 'companion_memory', 'version': 2, 'scope': 'real', 'items': []});
    });
  });

  group('explicit control targeting', () {
    final interview = card('interview', 'You have a Blue Bridge interview on Thursday.', keywords: ['Blue Bridge', 'interview']);
    final music = card('music', 'You have a piano lesson on Friday.', keywords: ['piano lesson']);

    test('a standalone anchor does not consume the same letters inside another word', () {
      final print = card('print', 'Two publications are called Press and Word.', keywords: ['press', 'word']);
      final web = card('web', 'Learn WordPress in the Press class.', keywords: ['press', 'wordpress']);
      for (final input in ['Press WordPress', 'Press WordPress Press']) {
        final control = parseMemoryControl('Forget $input, keep the chat', [print, web])!;
        expect(control['target_card_ids'], ['web'], reason: input);
        expect(explicitMemoryTopics('Talk about $input', [print, web]), {'web'}, reason: input);
        expect(parseMemoryControl('Forget $input', [print])!['ambiguous'], isTrue, reason: input);
      }
      expect(parseMemoryControl('Forget pReSs Word Press', [print, web])!['target_card_ids'], ['print']);
      expect(explicitMemoryTopics('Talk about Press Word', [print]), {'print'});
    });

    test('forgetting an errand remains chat even when a memory keyword matches', () {
      final cards = [
        card('umbrella', 'I take an umbrella when I go out.', keywords: ['taking an umbrella']),
        card('keys', 'I take keys when I go out.', keywords: ['take keys']),
      ];
      for (final input in ['Forgot to take an umbrella.', 'Forgot to take keys', 'I forgot to take an umbrella.', 'I forgot about taking an umbrella.', 'Do not misremember taking an umbrella.']) {
        expect(parseMemoryControl(input, cards), isNull, reason: input);
      }
    });

    test('only explicit forget requests select the resolved memory', () {
      final cards = [
        card('umbrella', 'I take an umbrella when I go out.', keywords: ['taking an umbrella']),
        card('keys', 'I take keys when I go out.', keywords: ['take keys']),
      ];
      for (final input in ['Forget taking an umbrella.', 'Please forget taking an umbrella.', 'Forget about taking an umbrella.', 'Do not remember taking an umbrella.']) {
        final result = parseMemoryControl(input, cards)!;
        expect(result['kind'], 'forget', reason: input);
        expect(result['topic_ids'], ['umbrella'], reason: input);
        expect(result['target_card_ids'], ['umbrella'], reason: input);
        expect(result['ambiguous'], isFalse, reason: input);
        expect(result['delete_chat'], isFalse, reason: input);
      }
    });

    test('forget, never, less, cancel and reopen remain separate operations', () {
      for (final entry in {
        'Forget the Blue Bridge interview, keep the chat.': 'forget',
        'Do not mention the Blue Bridge interview again.': 'never',
        'Mention the Blue Bridge interview less.': 'less',
        'The Blue Bridge interview was canceled.': 'cancel',
        'The Blue Bridge interview was rescheduled; the time is not set yet.': 'postpone',
        'You can talk about the Blue Bridge interview later.': 'normal',
      }.entries) {
        final result = parseMemoryControl(entry.key, [interview, music])!;
        expect(result['kind'], entry.value);
        expect(result['topic_ids'], ['interview']);
        expect(result['ambiguous'], isFalse);
        expect(result['delete_chat'], isFalse);
        expect(
          result['target_card_ids'],
          const ['forget', 'cancel', 'postpone'].contains(entry.value) ? ['interview'] : isEmpty,
        );
      }
      expect(parseMemoryControl('Forget the Blue Bridge interview and delete the original words too.', [interview])!['delete_chat'], isTrue);
    });

    test('fact commands retain the exact card even when independent facts share an expression topic', () {
      final sugar = card('sugar', 'I take half sugar in my coffee.', keywords: ['coffee']);
      final morning = {
        ...card('morning', 'I only drink coffee in the morning.', keywords: ['coffee']),
        'topic_id': 'sugar',
      };
      for (final input in ['Forget that I take half sugar in my coffee.', 'I take half sugar in my coffee is canceled.']) {
        final result = parseMemoryControl(input, [sugar, morning])!;
        expect(result['topic_ids'], ['sugar']);
        expect(result['target_card_ids'], ['sugar']);
        expect(result['ambiguous'], isFalse);
      }
      for (final input in ['Forget coffee', 'Coffee is canceled.']) {
        final result = parseMemoryControl(input, [sugar, morning])!;
        expect(result['ambiguous'], isTrue);
        expect(result['target_card_ids'], isEmpty);
        expect(result['topic_ids'], isEmpty);
      }
      for (final input in ['Mention coffee less.', 'Do not mention coffee again.', 'You can talk about coffee later.']) {
        final result = parseMemoryControl(input, [sugar, morning])!;
        expect(result['topic_ids'], ['sugar']);
        expect(result['target_card_ids'], isEmpty);
        expect(result['ambiguous'], isFalse);
      }
    });

    test('quoted or hypothetical commands do not execute; unresolved references ask for scope', () {
      expect(parseMemoryControl('What happens if I say forget the Blue Bridge interview?', [interview]), isNull);
      expect(parseMemoryControl('If the Blue Bridge interview is canceled', [interview]), isNull);
      expect(parseMemoryControl('The Blue Bridge interview in the script is canceled.', [interview]), isNull);
      expect(parseMemoryControl('’Do not mention the Blue Bridge interview again’ is a line.', [interview]), isNull);
      expect(parseMemoryControl('Mention that matter less.', [interview])!['ambiguous'], isTrue);
      expect(parseMemoryControl('My friend’s Blue Bridge interview was canceled.', [interview])!['ambiguous'], isTrue);
      expect(parseMemoryControl('Forget mine', [interview])!['ambiguous'], isTrue);
      expect(
        parseMemoryControl('Forget the Blue Bridge interview', [
          interview,
          {...interview, 'id': 'other', 'topic_id': 'other'},
        ])!['topic_ids'],
        isEmpty,
      );
      expect(parseMemoryControl('Forget travel', [interview])!['ambiguous'], isTrue);
    });

    test('explicit corrections keep the exact new wording and require one known target', () {
      final coffee = card('coffee', 'I take half sugar in my coffee.', keywords: ['coffee', 'half sugar'], evidence: [support('I take half sugar in my coffee.')]);
      final direct = parseMemoryControl('Please change coffee to I drink Cold Brew, sugar-free.', [coffee])!;
      expect(direct['kind'], 'correct');
      expect(direct['target_card_id'], 'coffee');
      expect(direct['replacement_text'], 'I drink Cold Brew, sugar-free.');
      expect(direct['ambiguous'], isFalse);
      final anchored = parseMemoryControl('You remembered wrong; I always drink my coffee sugar-free.', [coffee])!;
      expect(anchored['target_card_id'], 'coffee');
      expect(anchored['replacement_text'], 'I always drink my coffee sugar-free.');
      expect(
        parseMemoryControl('You remembered wrong; I always drink sugar-free.', [coffee])!['ambiguous'],
        isTrue,
        reason: 'a new sugar value alone does not name coffee',
      );
      expect(
        parseMemoryControl('You remembered wrong; I always drink my coffee sugar-free.', [
          coffee,
          {...coffee, 'id': 'other', 'topic_id': 'other'},
        ])!['ambiguous'],
        isTrue,
      );
      expect(
        parseMemoryControl('Change coffee to I always drink sugar-free.', [
          {...coffee, 'scope': 'story'},
        ])!['ambiguous'],
        isTrue,
      );
      expect(parseMemoryControl('What happens if coffee is changed to I drink sugar-free', [coffee]), isNull);
      expect(parseMemoryControl('’Change coffee to I drink sugar-free’ is a line.', [coffee]), isNull);
      expect(parseMemoryControl('You remembered wrong; I am playing a role that drinks sugar-free coffee.', [coffee])!['ambiguous'], isTrue);
      expect(parseMemoryControl('You remembered wrong', [coffee])!['ambiguous'], isTrue);
    });

    test('an implicit correction anchor must survive in the current evidence, not just a keyword list', () {
      final unsupported = card('coffee', 'I take half sugar in my coffee.', keywords: ['coffee'], evidence: [support('I am learning the flute')]);
      expect(parseMemoryControl('You remembered wrong; I always drink my coffee sugar-free.', [unsupported])!['ambiguous'], isTrue);
      expect(
        parseMemoryControl('You remembered wrong; I always drink my coffee sugar-free.', [
          {...unsupported, 'manual': true},
        ])!['ambiguous'],
        isFalse,
      );
    });

    test('one explicit topic question grants a single selection without persistently reopening it', () {
      final muted = {...interview, 'topic_mode': 'never'};
      for (final text in ['Talk about the Blue Bridge interview.', 'I want to ask about that Blue Bridge interview', 'What day is the Blue Bridge interview?', 'How is the Blue Bridge interview?']) {
        final topics = explicitMemoryTopics(text, [muted, music]);
        expect(topics, {'interview'});
        expect(select([muted], text, explicit: topics).ids, ['interview']);
      }
      for (final text in ['Hello', 'Interview?', 'What if the Blue Bridge interview?', 'I want to ask the English for the word interview', '’Talk about the Blue Bridge interview’ is a line']) {
        expect(explicitMemoryTopics(text, [muted]), isEmpty);
      }
      expect(
        explicitMemoryTopics('Talk about the Blue Bridge interview', [
          muted,
          {...muted, 'id': 'second', 'topic_id': 'second'},
        ]),
        isEmpty,
      );
      expect(muted['topic_mode'], 'never');
      expect(select([muted], 'Blue Bridge interview').ids, isEmpty);
    });

    test('a cancelled or postponed plan stays visible data but is never selected as a live plan', () {
      for (final state in ['cancelled', 'postponed']) {
        final inactive = {...interview, 'plan_state': state};
        expect(select([inactive], 'Blue Bridge interview', explicit: {'interview'}).ids, isEmpty);
        expect(inactive['text'], 'You have a Blue Bridge interview on Thursday.');
      }
    });
  });
}
