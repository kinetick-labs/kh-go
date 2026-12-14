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
    MemoryBatch(id: 'batch-1', controlRevision: 4, sources: sources ?? [source('u1', 'I now drink my coffee unsweetened.')], existing: existing);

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
          'text': 'You now drink your coffee unsweetened.',
          'keywords': ['Coffee', 'Sugar-free'],
          'evidence': [
            {'message_id': 'u1', 'quote': 'I now drink my coffee unsweetened.'},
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
      const line = 'That south-facing room you mentioned—do you want to talk about it today?';
      expect(parseFollowupProposal(jsonEncode({'action': 'line', 'text': line})), line);
      expect(parseFollowupProposal('{"action":"silent","text":""}'), isNull);
    });

    for (final entry in <String, Object?>{
      'missing text': {'action': 'line'},
      'extra topic authority': {'action': 'line', 'text': 'Want to chat?', 'topic': 'other'},
      'empty line': {'action': 'line', 'text': ''},
      'blank line': {'action': 'line', 'text': '  '},
      'silent with words': {'action': 'silent', 'text': 'Maybe next time'},
      'unknown action': {'action': 'ask', 'text': 'Want to chat?'},
      'multiline': {'action': 'line', 'text': 'That matter\nWant to talk about it?'},
      'next line': {'action': 'line', 'text': 'That matter\u0085want to talk about it?'},
      'unicode line break': {'action': 'line', 'text': 'That matter\u2028want to talk about it?'},
      'two questions': {'action': 'line', 'text': 'How's it going? Everything okay?'},
      'control character': {'action': 'line', 'text': 'That matter\u0000—how is it going?'},
      'wrong text type': {'action': 'line', 'text': 123},
      'array envelope': <Object?>[],
    }.entries) {
      test('rejects ${entry.key}', () {
        expect(() => parseFollowupProposal(jsonEncode(entry.value)), throwsFormatException);
      });
    }

    test('prose or fenced JSON is not repaired into permission to speak', () {
      for (final raw in ['Want to chat today?', '```json\n{"action":"line","text":"Want to chat?"}\n```']) {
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
        'text': text.split(RegExp(r'[,,.;;\n]')).first,
        'keywords': [
          for (final word in ['Instrument repair', 'Change group', 'piano', 'Ceramic cup', 'Booklet', 'That south-facing room', 'Audition'])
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
        'I plan to look at that south-facing apartment on Sunday. You can ask me about it on Monday.',
        'You can ask me on Monday',
        date: '2026-11-23',
        saidAt: '2026-11-20T04:00:00Z',
        eventTime: {'local_date': '2026-11-22', 'precision': 'day', 'wording': 'Sunday'},
      )!;
      expect(d1['opens_at_ms'], utc('2026-11-22T16:00:00Z'));
      final d2 = plan('Ask me on Friday whether I want to talk about switching teams. Don't ask why.', 'Ask me on Friday whether I want to talk about changing teams', date: '2026-11-20', saidAt: '2026-11-18T01:00:00Z')!;
      expect(d2['opens_at_ms'], utc('2026-11-19T16:00:00Z'));
      final d3 = plan(
        'I plan to go to the audition on Thursday; you can ask me about it afterward.',
        'You can ask me later',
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
      final past = plan('This Monday you can ask me about the violin repair progress', 'This Monday you can ask me about the violin repair progress', date: '2026-11-16', saidAt: '2026-11-20T04:00:00Z')!;
      expect(past['opens_at_ms'], isNull);
      expect(past['reason'], 'date_before_invitation');
    });

    test('D4 waits for direct completion; D5 is eligible to draft but has no fabricated local wording', () {
      final d4 = plan('About the booklet proofreading, wait until I say it's over before asking whether I want to talk.', 'Wait until I say it's over before asking if I want to chat', precision: 'unspecified')!;
      expect(d4['wait_subject'], 'Booklet proofreading');
      expect(d4['opens_at_ms'], isNull);
      expect(d4['reason'], 'waiting_for_completion');
      expect(isMemoryFollowupCompletion('Booklet proofreading', 'The proofreading of that booklet is finished.'), isTrue);
      for (final text in ['My friend said the proofreading for that booklet is finished.', 'The proofreading of that booklet is not finished yet.', 'Is the proofreading of that booklet finished?', 'The proofreading and poster for that booklet are done.', 'If the proofreading of that booklet is finished']) {
        expect(isMemoryFollowupCompletion('Booklet proofreading', text), isFalse, reason: text);
      }
      final d5 = plan(
        'On Saturday you can ask how the pottery cup firing went. The first sentence must call it the nickname I gave it; do not use another name.',
        'On Saturday you can ask how the pottery cups fired',
        date: '2026-11-21',
        saidAt: '2026-11-17T02:00:00Z',
      )!;
      expect(d5['local_line'], isNull);
      expect(d5['opens_at_ms'], utc('2026-11-20T16:00:00Z'));
      expect(d5['reason'], isNull);
    });

    test('known recipients immediately after ask do not authorize a question to the person', () {
      for (final raw in [
        'On Friday you can ask the doctor about the violin repair progress',
        'On Friday you can ask the doctor about the instrument repair progress',
        'On Friday you can ask my mom about the violin repair progress',
        'On Friday you can ask my mom about the instrument repair progress',
      ]) {
        expect(plan(raw, raw, date: '2026-11-20'), isNull, reason: raw);
      }
    });

    test('asking the person about a doctor remains a literal invitation', () {
      const raw = 'You can ask me about the doctor's advice on Friday';
      final value = plan(raw, raw, date: '2026-11-20')!;
      expect(value['opens_at_ms'], utc('2026-11-19T16:00:00Z'));
      expect(value['reason'], isNull);
    });

    test('a rejected recipient head still prevents a second head from becoming unique', () {
      const own = 'You can ask me about the instrument repair progress on Friday';
      const other = 'On Saturday you can ask the doctor about the pottery cup progress';
      for (final raw in ['$own, $other', '$other, $own']) {
        expect(plan(raw, own, date: '2026-11-20'), isNull, reason: raw);
      }
    });

    test('a model invitation label cannot authorize quotations, reminders, another person or multiple invitations', () {
      const wording = 'You can ask me about the instrument repair progress on Friday';
      for (final raw in [
        'If $wording',
        '"$wording" is dialogue',
        'A friend said $wording',
        '$wording, but don't ask me',
        '$wording, remind me to bring the instrument',
        '$wording, you can ask me about the ceramic cup on Saturday',
      ]) {
        expect(plan(raw, wording, date: '2026-11-20'), isNull, reason: raw);
      }
      for (final raw in ['You can ask about your instrument repair progress on Friday', 'Can you ask me about the instrument repair progress on Friday?']) {
        expect(plan(raw, raw, date: '2026-11-20'), isNull, reason: raw);
      }
      expect(
        qualifyMemoryFollowup({
          'event_time': {'local_date': '2026-11-19', 'precision': 'day', 'wording': 'Thursday'},
        }, source('event-only', 'I go to repair the instrument on Thursday')),
        isNull,
      );
      final undated = plan('You can ask me later', 'You can ask me later', precision: 'unspecified')!;
      expect(undated['opens_at_ms'], isNull);
    });
  });

  group('09s extraction boundary', () {
    test('card text uses the v2 bridge control-character boundary without changing verbatim evidence', () {
      for (final code in [0, 1, 8, 11, 12, 14, 31, 127]) {
        final value = proposal();
        firstOperation(value)['text'] = 'Coffee${String.fromCharCode(code)} with no sugar';
        expect(() => parseExtractionProposal(jsonEncode(value), batch()), throwsFormatException);
      }
      for (final whitespace in ['\t', '\n', '\r']) {
        final value = proposal();
        firstOperation(value)['text'] = 'Coffee$whitespace sugar-free';
        expect(firstOperation(parseExtractionProposal(jsonEncode(value), batch()))['text'], 'Coffee$whitespace sugar-free');
      }
      const original = 'I now drink unsweetened coffee.\u0007';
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
      expect(firstOperation(withoutKeywords)['text'], 'You now drink your coffee unsweetened.');
    });

    test('a complete empty result still must cover every source in order', () {
      final two = batch(sources: [source('u1', 'Just a line.'), source('u2', 'Not my experience.', sequence: 102)]);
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
        'Do not want to organize.',
        '{"operations":[',
        '```json\n${jsonEncode(proposal())}\n```',
        '${jsonEncode(proposal())}\nDone',
      ]) {
        expect(() => parseExtractionProposal(text, batch()), throwsFormatException);
      }
    });

    test('each fact needs a verbatim quote from the referenced real user version', () {
      for (final evidence in <Object?>[
        [],
        [
          {'message_id': 'other', 'quote': 'I now drink my coffee unsweetened.'},
        ],
        [
          {'message_id': 'u1', 'quote': 'I used to drink my coffee unsweetened.'},
        ],
        [
          {'message_id': 'u1', 'quote': ''},
        ],
        [
          {'message_id': 'u1', 'quote': 'I now drink my coffee unsweetened.', 'source_rev': 1},
        ],
      ]) {
        final value = proposal();
        firstOperation(value)['evidence'] = evidence;
        expect(() => parseExtractionProposal(jsonEncode(value), batch()), throwsFormatException);
      }
      for (final changed in <MemoryRow>[
        {...source('u1', 'I now drink my coffee unsweetened.'), 'role': 'assistant'},
        {...source('u1', 'I now drink my coffee unsweetened.'), 'scope': 'story'},
      ]) {
        expect(() => parseExtractionProposal(jsonEncode(proposal()), batch(sources: [changed])), throwsFormatException);
      }
    });

    test('keywords cannot borrow another message or invent an absent alias', () {
      final two = batch(sources: [source('u1', 'I now drink my coffee unsweetened.'), source('u2', 'I also play piano.', sequence: 102)]);
      for (final words in <List<Object?>>[
        ['Piano'],
        ['Sugar-free'],
        ['Coffee', 'Coffee'],
        [''],
        [null],
        List.filled(9, 'Coffee'),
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
      final current = batch(existing: [card('k1', 'You now drink your coffee half-sweet.', kind: 'preference')]);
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
      const words = 'Xiaolu, I'm going to the paper exhibition tomorrow afternoon. You can ask me about it on Thursday.';
      final value = proposal(
        operations: [
          {
            'op': 'create',
            'kind': 'episode',
            'text': 'You plan to go to the paper exhibition on the afternoon of November 17.',
            'keywords': ['Paper exhibition'],
            'evidence': [
              {'message_id': 'u1', 'quote': words},
            ],
            'event_time': {'local_date': '2026-11-17', 'precision': 'part_of_day', 'wording': 'Tomorrow afternoon'},
            'followup': {
              'basis': 'explicit_invitation',
              'local_date': '2026-11-19',
              'precision': 'day',
              'wording': 'You can ask me on Thursday',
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
        {'wording': 'Tomorrow at 3 PM'},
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
          {'message_id': 'u1', 'quote': 'I now drink my coffee unsweetened.'},
          {'message_id': 'u2', 'quote': 'You can ask me on Thursday.'},
        ]
        ..['followup'] = {
          'basis': 'explicit_invitation',
          'local_date': '2026-11-19',
          'precision': 'day',
          'wording': 'You can ask me on Thursday',
        };
      final splitBatch = batch(sources: [source('u1', 'I now drink my coffee unsweetened.'), source('u2', 'You can ask me on Thursday.', sequence: 102)]);
      expect(() => parseExtractionProposal(jsonEncode(split), splitBatch), throwsFormatException);
    });

    test('delayed and edited sources send their original UTC and offset, not the processing day', () {
      final edited = DateTime.parse('2026-11-18T01:00:00Z').millisecondsSinceEpoch;
      final processed = DateTime.parse('2026-11-18T02:00:00Z').millisecondsSinceEpoch;
      final current = batch(
        sources: [source('u1', 'Xiaolu, I'm going to the paper exhibition tomorrow afternoon.', revision: 2, editedAt: edited)],
        existing: [card('k1', 'You now drink your coffee half-sweet.')],
      );
      final request = extractionInput(current, processedAtUtc: processed);
      final sent = (request['source']! as List<Object?>).single! as MemoryRow;
      expect(sent, {
        'id': 'u1',
        'first_seq': 101,
        'source_rev': 2,
        'said_at_utc': '2026-11-16T15:30:00.000Z',
        'offset_minutes': 480,
        'text': 'Xiaolu, I'm going to the paper exhibition tomorrow afternoon.',
        'edited_at_utc': '2026-11-18T01:00:00.000Z',
      });
      expect(request['processed_at_utc'], '2026-11-18T02:00:00.000Z');
      expect((request['existing']! as List<Object?>).single, {
        'id': 'k1',
        'row_rev': 8,
        'kind': 'fact',
        'text': 'You now drink your coffee half-sweet.',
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
    MemoryRow listening({String id = 'p', String mode = 'normal', List<String> keywords = const ['Listen first', 'After speaking', 'Suggest']}) =>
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
        card('c', 'You are preparing for an interview this week.', keywords: ['This week', 'Prepare', 'Interview']),
        listening(),
      ], 'Today's interview is really annoying.');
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
        for (var i = 0; i < 6; i++) card('c$i', 'Practice suggestion$i', keywords: ['Suggest']),
      ], 'Give me advice');
      expect(result.ids, hasLength(6));
      expect(result.ids.take(3), ['p1', 'p2', 'p3']);
      expect(result.ids.toSet(), hasLength(6));
      expect(select([listening()], 'Suggest').ids, ['p']);
      final short = [
        for (var i = 0; i < 13; i++) card('m$i', 'piano', keywords: ['Music lesson']),
      ];
      expect(select(short, 'Music lesson', limit: 12).ids, hasLength(12));
      expect(() => select(short, 'Music lesson', limit: 13), throwsArgumentError);
    });

    test('pinned birthday, taste and unsupported preference wording are not response fallback', () {
      final rows = [
        card('birthday', 'Your birthday is in June.', pinned: true, keywords: ['Birthday']),
        card('taste', 'You like unsweetened lattes.', kind: 'preference', pinned: true, keywords: ['Sugar-free'], evidence: [support('I like unsweetened lattes.')]),
        card('mixed-source', 'You like unsweetened lattes.', kind: 'preference', pinned: true, evidence: [support('I like sugar-free lattes. Listen to me finish first, then give advice.')]),
        card('taste-result', 'You want the final coffee result to be sugar-free.', kind: 'preference', pinned: true, evidence: [support('I want the final coffee result to be sugar-free.')]),
        card(
          'assistant',
          'Listen to me finish first, then give advice.',
          kind: 'preference',
          pinned: true,
          evidence: [
            {...support('Listen to me finish first, then give advice.'), 'role': 'assistant'},
          ],
        ),
        card('story', 'Listen to me finish first, then give advice.', kind: 'preference', pinned: true, evidence: [support('The script line is "Listen to me finish first, then give advice."')]),
      ];
      expect(select(rows, 'Hello').ids, isEmpty);
      expect(select(rows, 'Sugar-free').ids, ['taste']);
    });

    test('less disables fallback but permits matches; never needs an explicit current invitation', () {
      expect(select([listening(mode: 'less')], 'Hello').ids, isEmpty);
      expect(select([listening(mode: 'less')], 'Give me advice').ids, ['p']);
      final muted = card('interview', 'You planned to interview on Thursday.', keywords: ['Interview'], pinned: true, mode: 'never');
      expect(select([muted], 'Interview').ids, isEmpty);
      expect(select([muted], 'When was the last interview?', explicit: {'interview'}).ids, ['interview']);
      expect(muted['topic_mode'], 'never');
      expect(select([muted], 'Interview').ids, isEmpty);
    });

    test('reality, current support, expiry and explicit past wording precede ranking', () {
      final rows = [
        card('story', 'You are the principal.', keywords: ['Form of address'], scope: 'story', pinned: true),
        card('unknown', 'Your name is unclear.', keywords: ['Form of address'], eligible: false),
        card('withdrawn', 'You used to be called A Lan.', keywords: ['Form of address'], status: 'withdrawn'),
        card('expired', 'Your name is A Lan.', keywords: ['Form of address'], expiresAt: 1000),
        card('past-current-wording', 'Your name is A Lan.', keywords: ['Form of address'], status: 'past', evidence: [support('My name is A Lan.')]),
        card('past', 'Your previous name was A Lan.', keywords: ['Form of address'], status: 'past', evidence: [support('I used to be called A Lan.')]),
        card('current', 'Your name is A Cheng.', keywords: ['Form of address'], sourceAt: 200),
      ];
      expect(select(rows, 'Form of address').ids, ['current', 'past']);
    });

    test('legacy malformed automatic text cannot produce a block rejected by the v2 bridge', () {
      final rows = [
        for (final code in [0, 1, 8, 11, 12, 14, 31, 127])
          card('bad-$code', 'Coffee${String.fromCharCode(code)} with no sugar', keywords: ['Coffee']),
        card('valid', 'Coffee\nDrink sugar-free', keywords: ['Coffee']),
      ];
      expect(select(rows, 'Coffee').ids, ['valid']);
      expect((jsonDecode(select(rows, 'Coffee').block) as Map)['items'], [
        {'id': 'valid', 'kind': 'fact', 'text': 'Coffee\nDrink sugar-free'},
      ]);
    });

    test('ranking caps distinct hits at two and uses effective source time, not model arrival', () {
      final rows = [
        card('z', 'Two words new.', keywords: ['Interview', 'Prepare'], sourceAt: 300),
        card('a', 'Two words old.', keywords: ['Interview', 'Prepare'], sourceAt: 100),
        card('b', 'Three words do not earn extra points.', keywords: ['Interview', 'Prepare', 'This week'], sourceAt: 100),
        card('pin', 'Two words pinned to top.', keywords: ['Interview', 'Prepare'], pinned: true, sourceAt: 1),
        card('repeat', 'Repeated words count only once.', keywords: ['Interview', 'Interview'], pinned: true, sourceAt: 999),
      ];
      expect(select(rows, 'Prepare for interview this week').ids, ['pin', 'z', 'a', 'b', 'repeat']);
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
          card('sugar', 'sugar', keywords: ['sugar']),
        ], 'sugar').ids,
        isEmpty,
      );
      expect(
        select([
          card('sugar', 'Sugar-free', keywords: ['Sugar-free']),
        ], 'I drink sugar-free').ids,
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
      final manual = card('m', 'My coffee sweetness is unsweetened', manual: true);
      expect(select([manual], 'Coffee sweetness').ids, ['m']);
      expect(select([manual], 'Coffee sweetness?').ids, isEmpty);
      expect(select([manual], 'Order the usual').ids, isEmpty);
      expect(
        select([
          {...manual, 'text': 'Piano practice is on Friday'},
        ], 'Coffee sweetness').ids,
        isEmpty,
      );
      expect(
        select([
          {...manual, 'text': 'My recent coffee sweetness is sugar-free'},
        ], 'Recent').ids,
        ['m'],
      );
      expect(
        select([
          {
            ...manual,
            'keywords': ['Latte'],
          },
        ], 'Coffee sweetness').ids,
        isEmpty,
      );
      expect(
        select([
          {...manual, 'manual': false},
        ], 'Coffee sweetness').ids,
        isEmpty,
      );
      expect(
        select([
          {...manual, 'topic_mode': 'never'},
        ], 'Coffee sweetness').ids,
        isEmpty,
      );
      expect(
        select([
          {...manual, 'eligible': false},
        ], 'Coffee sweetness').ids,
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
      final text = prefix + List.filled(1200 - emptyEnvelope.runes.length - escapedPrefix, 'whale').join();
      final long = card('long', text, keywords: ['Flute'], sourceAt: 200);
      final exact = select([long], 'Flute');
      expect(exact.ids, ['long']);
      expect(exact.block.runes.length, 1200);
      expect(exact.block.length, greaterThan(1200));
      final tooLong = {...long, 'text': '$text world'};
      expect(select([tooLong], 'Flute').ids, isEmpty);
      expect(
        select([
          tooLong,
          card('short', 'You learn the flute.', keywords: ['Flute']),
        ], 'Flute').ids,
        ['short'],
      );
      expect((jsonDecode(exact.block) as MemoryRow)['items'], [
        {'id': 'long', 'kind': 'fact', 'text': text},
      ]);
    });

    test('overlong first-pass cards do not prevent later fitting preferences', () {
      final huge = listening(id: 'a')..['text'] = 'Listen to me finish first, then give advice.${List.filled(1300, '鲸').join()}';
      expect(select([huge, listening(id: 'b'), listening(id: 'c')], 'Hello').ids, ['b', 'c']);
    });

    test('a new empty selection carries no previous-turn items', () {
      final flute = card('flute', 'You learn the flute.', keywords: ['Flute']);
      expect(select([flute], 'Flute').ids, ['flute']);
      final empty = select([flute], 'Hello');
      expect(empty.ids, isEmpty);
      expect(jsonDecode(empty.block), {'type': 'companion_memory', 'version': 2, 'scope': 'real', 'items': []});
    });
  });

  group('explicit control targeting', () {
    final interview = card('interview', 'You have a Blue Bridge interview on Thursday.', keywords: ['Blue Bridge', 'Interview']);
    final music = card('music', 'You have music class on Friday.', keywords: ['Music lesson']);

    test('a standalone anchor does not consume the same letters inside another word', () {
      final print = card('print', 'The two publications are called Press and Word.', keywords: ['press', 'word']);
      final web = card('web', 'Learned WordPress in the Press class.', keywords: ['press', 'wordpress']);
      for (final input in ['Press WordPress', 'Press WordPress Press']) {
        final control = parseMemoryControl('Forget $input; keep the chat', [print, web])!;
        expect(control['target_card_ids'], ['web'], reason: input);
        expect(explicitMemoryTopics('Chat about $input', [print, web]), {'web'}, reason: input);
        expect(parseMemoryControl('Forget $input', [print])!['ambiguous'], isTrue, reason: input);
      }
      expect(parseMemoryControl('Forget pReSs Word Press', [print, web])!['target_card_ids'], ['print']);
      expect(explicitMemoryTopics('Talk about Press Word', [print]), {'print'});
    });

    test('forgetting an errand remains chat even when a memory keyword matches', () {
      final cards = [
        card('umbrella', 'I bring an umbrella when I go out.', keywords: ['Bring umbrella']),
        card('keys', 'I take my keys when I go out.', keywords: ['With key']),
      ];
      for (final input in ['Forgot to bring an umbrella.', 'Forgot to bring keys', 'I forgot to bring an umbrella.', 'Forgot about bringing an umbrella', 'Do not misremember to bring an umbrella']) {
        expect(parseMemoryControl(input, cards), isNull, reason: input);
      }
    });

    test('only explicit forget requests select the resolved memory', () {
      final cards = [
        card('umbrella', 'I bring an umbrella when I go out.', keywords: ['Bring umbrella']),
        card('keys', 'I take my keys when I go out.', keywords: ['With key']),
      ];
      for (final input in ['Forget bringing an umbrella.', 'Please forget bringing an umbrella.', 'Forget about bringing an umbrella', 'Do not remember bringing an umbrella']) {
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
        'Forget the Blue Bridge interview, keep the chat': 'forget',
        'Stop mentioning the Blue Bridge interview.': 'never',
        'Mention the Blue Bridge interview less': 'less',
        'Blue Bridge interview canceled': 'cancel',
        'The Blue Bridge interview has been rescheduled; the time is not set yet': 'postpone',
        'We can talk about the Blue Bridge interview later.': 'normal',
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
      expect(parseMemoryControl('Forget the Blue Bridge interview, and delete the original words too', [interview])!['delete_chat'], isTrue);
    });

    test('fact commands retain the exact card even when independent facts share an expression topic', () {
      final sugar = card('sugar', 'I drink my coffee half-sweet', keywords: ['Coffee']);
      final morning = {
        ...card('morning', 'I only drink coffee in the morning', keywords: ['Coffee']),
        'topic_id': 'sugar',
      };
      for (final input in ['Forget that I take half sugar in my coffee', 'My half-sugar coffee was cancelled.']) {
        final result = parseMemoryControl(input, [sugar, morning])!;
        expect(result['topic_ids'], ['sugar']);
        expect(result['target_card_ids'], ['sugar']);
        expect(result['ambiguous'], isFalse);
      }
      for (final input in ['Forget coffee', 'Coffee cancelled']) {
        final result = parseMemoryControl(input, [sugar, morning])!;
        expect(result['ambiguous'], isTrue);
        expect(result['target_card_ids'], isEmpty);
        expect(result['topic_ids'], isEmpty);
      }
      for (final input in ['Mention coffee less', 'Do not mention coffee again', 'We can talk about coffee later']) {
        final result = parseMemoryControl(input, [sugar, morning])!;
        expect(result['topic_ids'], ['sugar']);
        expect(result['target_card_ids'], isEmpty);
        expect(result['ambiguous'], isFalse);
      }
    });

    test('quoted or hypothetical commands do not execute; unresolved references ask for scope', () {
      expect(parseMemoryControl('What if I say to forget the Blue Bridge interview?', [interview]), isNull);
      expect(parseMemoryControl('If the Blue Bridge interview is cancelled', [interview]), isNull);
      expect(parseMemoryControl('The Blue Bridge interview in the script was canceled', [interview]), isNull);
      expect(parseMemoryControl('"Don't mention the Blue Bridge interview again" is dialogue.', [interview]), isNull);
      expect(parseMemoryControl('Mention that less', [interview])!['ambiguous'], isTrue);
      expect(parseMemoryControl('My friend's Blue Bridge interview was canceled', [interview])!['ambiguous'], isTrue);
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
      final coffee = card('coffee', 'I drink coffee with half sugar.', keywords: ['Coffee', 'Half sugar'], evidence: [support('I drink coffee with half sugar.')]);
      final direct = parseMemoryControl('Please change the coffee to Cold Brew for me,  unsweetened.', [coffee])!;
      expect(direct['kind'], 'correct');
      expect(direct['target_card_id'], 'coffee');
      expect(direct['replacement_text'], 'I drink Cold Brew,  sugar-free.');
      expect(direct['ambiguous'], isFalse);
      final anchored = parseMemoryControl('You remembered wrong; I've always drunk sugar-free coffee.', [coffee])!;
      expect(anchored['target_card_id'], 'coffee');
      expect(anchored['replacement_text'], 'I always drink my coffee unsweetened.');
      expect(
        parseMemoryControl('You remembered wrong; I always drink unsweetened.', [coffee])!['ambiguous'],
        isTrue,
        reason: 'a new sugar value alone does not name coffee',
      );
      expect(
        parseMemoryControl('You remembered wrong; I've always drunk sugar-free coffee.', [
          coffee,
          {...coffee, 'id': 'other', 'topic_id': 'other'},
        ])!['ambiguous'],
        isTrue,
      );
      expect(
        parseMemoryControl('Coffee changed to: I always drink it sugar-free.', [
          {...coffee, 'scope': 'story'},
        ])!['ambiguous'],
        isTrue,
      );
      expect(parseMemoryControl('What happens if coffee is changed to I drink it unsweetened', [coffee]), isNull);
      expect(parseMemoryControl('"Change the coffee to sugar-free for me" is dialogue.', [coffee]), isNull);
      expect(parseMemoryControl('You remembered wrong; I'm playing the role of someone who drinks coffee without sugar', [coffee])!['ambiguous'], isTrue);
      expect(parseMemoryControl('You remembered wrong', [coffee])!['ambiguous'], isTrue);
    });

    test('an implicit correction anchor must survive in the current evidence, not just a keyword list', () {
      final unsupported = card('coffee', 'I drink coffee with half sugar.', keywords: ['Coffee'], evidence: [support('I am learning the flute')]);
      expect(parseMemoryControl('You remembered wrong; I've always drunk sugar-free coffee.', [unsupported])!['ambiguous'], isTrue);
      expect(
        parseMemoryControl('You remembered wrong; I've always drunk sugar-free coffee.', [
          {...unsupported, 'manual': true},
        ])!['ambiguous'],
        isFalse,
      );
    });

    test('one explicit topic question grants a single selection without persistently reopening it', () {
      final muted = {...interview, 'topic_mode': 'never'};
      for (final text in ['Talk about the Blue Bridge interview.', 'I want to ask about that Blue Bridge interview', 'What day is the Blue Bridge interview?', 'How was the Blue Bridge interview?']) {
        final topics = explicitMemoryTopics(text, [muted, music]);
        expect(topics, {'interview'});
        expect(select([muted], text, explicit: topics).ids, ['interview']);
      }
      for (final text in ['Hello', 'Interview?', 'How about the Blue Bridge interview', 'I want to ask the English for the word interview', '"Talk about the Blue Bridge interview" is a line']) {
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
      expect(select([muted], 'Lanqiao interview').ids, isEmpty);
    });

    test('a cancelled or postponed plan stays visible data but is never selected as a live plan', () {
      for (final state in ['cancelled', 'postponed']) {
        final inactive = {...interview, 'plan_state': state};
        expect(select([inactive], 'Lanqiao interview', explicit: {'interview'}).ids, isEmpty);
        expect(inactive['text'], 'You have a Blue Bridge interview on Thursday.');
      }
    });
  });
}
