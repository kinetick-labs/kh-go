import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/companion.dart';
import 'package:fake_async/fake_async.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support/old_memory_schema.dart';

const manualCard = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

int estimate(String text) => (text.runes.length / 4).ceil();

MemoryRow create(MemoryRow source, {String? text, String? quote, List<String>? keywords}) => {
  'op': 'create',
  'kind': 'fact',
  'text': text ?? source['text'],
  'keywords': ?keywords,
  'evidence': [
    {'message_id': source['id'], 'quote': quote ?? source['text']},
  ],
};

MemoryRow parsed(MemoryBatch batch, [List<MemoryRow> operations = const []]) => parseExtractionProposal(
  jsonEncode({
    'schema_version': 2,
    'batch_id': batch.id,
    'covered_message_ids': [for (final source in batch.sources) source['id']],
    'operations': operations,
    'completion': 'complete',
  }),
  batch,
);

MemoryRow usage({int? input, int? read, int? write, int? output, bool complete = true}) => {
  'provider': 'deepseek',
  'model': 'deepseek-flash',
  'start_usage': {'input_tokens': 999, 'output_tokens': 1},
  'final_usage': {
    'input_tokens': ?input,
    'cache_read_input_tokens': ?read,
    'cache_creation_input_tokens': ?write,
    'output_tokens': ?output,
    'vendor_extension': {'counter': 7},
  },
  'start_event': 'message_start',
  'final_event': 'message_delta',
  'usage_semantics': 'cumulative',
  'input_uncached': input,
  'input_cache_read': read,
  'input_cache_write': write,
  'output_tokens': output,
  'stop_reason': 'end_turn',
  'terminal': complete ? 'complete' : 'incomplete',
  'complete': complete,
  'http_status': 200,
};

MemoryRow normalizedUsage(List<MemoryRow> events) => {
  'provider': 'deepseek',
  'model': 'deepseek-flash',
  'start_usage': null,
  'final_usage': null,
  'start_event': null,
  'final_event': null,
  'usage_semantics': 'unknown',
  'input_uncached': null,
  'input_cache_read': null,
  'input_cache_write': null,
  'output_tokens': null,
  'stop_reason': null,
  'terminal': 'incomplete',
  'complete': false,
  'http_status': null,
  'runtime_normalized_usage': events,
  'runtime_normalized_usage_semantics': 'runtime-normalized-events',
};

MemoryRow hostReceipt({
  String id = 'physical-1',
  String call = 'call-1',
  int revision = 2,
  List<String> requestIds = const ['rpc-1'],
  String phase = 'finished',
  String observation = 'fetch-invoked',
  MemoryRow? raw,
}) {
  final data = raw ?? usage(input: 100, read: 25, write: 0, output: 37);
  return {
    'receiptId': id,
    'callId': call,
    'revision': revision,
    'requestIds': requestIds,
    'provider': data['provider'],
    'model': data['model'],
    'phase': phase,
    'observation': observation,
    'dispatched': observation == 'adapter-invoked' ? null : observation == 'fetch-invoked',
    'dispatchAtMs': observation == 'fetch-invoked' ? 900000 : null,
    'handoffAtMs': 899000,
    'physicalRequests': observation == 'adapter-invoked'
        ? null
        : observation == 'fetch-invoked'
        ? 1
        : 0,
    'terminal': data['terminal'],
    'complete': data['complete'],
    'httpStatus': data['http_status'],
    'errorCode': null,
    'usage': data,
  };
}

MemoryRow hostSnapshot(
  MemoryRow delivery,
  List<MemoryRow> receipts, {
  int revision = 5,
  String state = 'settled',
  List<String> gaps = const [],
}) {
  final calls = receipts.map((row) => row['callId']).toSet();
  final active = receipts.where((row) => row['phase'] == 'active').map((row) => row['callId']).toSet();
  final physical = gaps.isNotEmpty || receipts.any((row) => row['physicalRequests'] == null)
      ? null
      : receipts.fold<int>(0, (sum, row) => sum + (row['physicalRequests'] as int));
  return {
    'v': 1,
    'instanceId': delivery['instance_id'],
    'sessionId': delivery['session_id'],
    'requestId': delivery['request_id'],
    'binding': {
      'archiveId': delivery['archive_id'],
      'controlRevision': delivery['control_revision'],
      'historyAfterSeq': delivery['history_after_seq'],
    },
    'state': state,
    'complete': state == 'settled' && calls.isNotEmpty && gaps.isEmpty && physical != null,
    'revision': revision,
    'gaps': gaps,
    'observedAdapterCalls': calls.length,
    'activeCalls': active.length,
    'physicalRequests': physical,
    'receipts': receipts,
  };
}

MemoryRow unknownHostSnapshot(MemoryRow delivery, {String? instanceId, String gap = 'not-retained'}) => {
  'v': 1,
  'instanceId': instanceId ?? delivery['instance_id'],
  'sessionId': delivery['session_id'],
  'requestId': delivery['request_id'],
  'binding': null,
  'state': 'unknown',
  'complete': false,
  'revision': 0,
  'gaps': [gap],
  'observedAdapterCalls': 0,
  'activeCalls': 0,
  'physicalRequests': null,
  'receipts': <MemoryRow>[],
};

void main() {
  test('confirmed screen usage survives an older reader consuming its receipt', () {
    final directory = Directory.systemTemp.createTempSync('screen-usage-downgrade-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = '${directory.path}/memory.sqlite';
    CompanionMemoryStore open() => CompanionMemoryStore(sqlite3.open(path), nowMilliseconds: () => 8000);
    final store = open();
    const usage = {'terminal': 'complete', 'input_uncached': 2, 'output_tokens': 3};
    late final String id;
    try {
      id = store.reserveRequest(category: 'chat', provider: 'owner', model: 'screen', inputTokens: 2, outputTokens: 3)!;
      store.markRequestUncertain(id);
      expect(store.deferScreenUsage(archiveId: store.archive['id']! as String, requestId: id,
          provider: 'owner', model: 'screen', usage: usage, observedSentAtMs: 6900), isTrue);
      // An earlier version reads the supplier's object, records it, then removes this row.
      final journal = sqlite3.open('$path.screen-usage.sqlite');
      try {
        final saved = journal.select('SELECT * FROM receipts WHERE request_id=?', [id]).single;
        final raw = jsonDecode(saved['raw_usage'] as String);
        expect(raw, usage);
        store.recordUsage(id, raw as Map<String, Object?>);
        journal.execute('DELETE FROM receipts WHERE request_id=?', [id]);
      } finally {
        journal.close();
      }
      expect(store.requests().single['terminal'], 'dispatch_unknown');
    } finally {
      store.close();
    }
    for (var i = 0; i < 2; i++) {
      final reopened = open();
      try {
        final row = reopened.requests().single;
        expect([row['id'], row['sent_at_ms'], row['terminal'], row['raw_usage']],
            [id, 6900, 'complete', usage]);
      } finally {
        reopened.close();
      }
    }
  });

  late Directory directory;
  late Database database;
  late CompanionMemoryStore store;
  var now = 1000000;
  var nextId = 0;
  var requestBudget = const CompanionMemoryBudget();
  final forcedIds = <String>[];
  String id() =>
      forcedIds.isEmpty ? '00000000-0000-4000-8000-${(++nextId).toString().padLeft(12, '0')}' : forcedIds.removeAt(0);
  void open() {
    database = sqlite3.open('${directory.path}/memory.sqlite');
    store = CompanionMemoryStore(database, nowMilliseconds: () => now, createId: id, requestBudget: requestBudget);
  }

  void reopen() {
    store.close();
    open();
  }

  MemoryRow submit(
    String messageId,
    String text, {
    String session = 'room-a',
    String role = 'user',
    String scope = 'real',
    int? saidAt,
    int offset = 480,
  }) => store.submitMessage(
    id: messageId,
    sessionId: session,
    text: text,
    role: role,
    scope: scope,
    saidAtUtc: saidAt ?? now,
    offsetMinutes: offset,
  );
  MemoryBatch batch() => store.nextBatch(forceTail: true, estimateTokens: estimate)!;
  List<MemoryRow> events() => [
    for (final row in database.select('SELECT * FROM memory_events ORDER BY seq')) {...row},
  ];
  String? reserve({
    String category = 'extract',
    String provider = 'deepseek',
    String model = 'deepseek-flash',
    int input = 6000,
    int output = 800,
  }) => store.reserveRequest(
    category: category,
    provider: provider,
    model: model,
    inputTokens: input,
    outputTokens: output,
  );

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('companion-memory-flow-');
    now = 1000000;
    nextId = 0;
    requestBudget = const CompanionMemoryBudget();
    forcedIds.clear();
    open();
  });
  tearDown(() async {
    store.close();
    await directory.delete(recursive: true);
  });

  group('durable source and ordered queue', () {
    for (final host in [false, true]) {
      for (final after in ['same', 'edit', 'delete', 'later control']) {
        test('cold reply after an in-turn forget: host=$host, $after', () {
          store.saveManual(const CompanionMemory(id: manualCard, text: 'I used to like red.'),
              expectedRowRev: null, currentValueChange: true, realityKnown: true);
          final source = submit('question', 'Forget that color preference, keep the original chat text.');
          final turn = store.beginAgentTurn(messageId: 'question', expectedSourceRev: 1,
              shownCardRevisions: {manualCard: store.cards().single['row_rev']! as int});
          final forgotten = store.applyAgentMemoryTool(turnId: turn['id']! as String, callId: 'forget-color',
              toolName: 'forget', input: {'card': manualCard});
          expect(forgotten.applied, isTrue);
          expect(store.archive['history_after_seq']! as int, greaterThanOrEqualTo(source['first_seq']! as int));
          final request = host ? 'host-1' : reserve(category: 'chat', input: 2, output: 1)!;
          if (!host) store.markRequestSent(request);
          final when = DateTime.fromMillisecondsSinceEpoch(now, isUtc: true);
          const words = 'Okay, that preference has been forgotten.';
          final replyId = 'reply:question:$request';
          final lock = sqlite3.open(store.databasePath)..execute('BEGIN IMMEDIATE');
          database.execute('PRAGMA busy_timeout=0');
          try {
            expect(() => store.submitMessage(id: replyId, role: 'assistant', text: words, sessionId: 'room-a',
                saidAtUtc: now, offsetMinutes: 0, expectedControlRevision: forgotten.controlRevision),
                throwsA(isA<SqliteException>().having((e) => e.resultCode, 'SQLite result', SqlError.SQLITE_BUSY)));
            final kept = host
                ? store.deferConfirmedHostReply(source: source, requestId: request,
                    controlRevision: forgotten.controlRevision, text: words, saidAt: when)
                : store.deferCompletedChatReply(source: source, requestId: request,
                    controlRevision: forgotten.controlRevision, text: words, saidAt: when,
                    provider: 'deepseek', model: 'deepseek-flash', usage: usage(input: 2, output: 1));
            expect(kept, isTrue);
          } finally {
            lock.close();
          }
          if (after == 'edit') store.editMessage(id: 'question', expectedSourceRev: 1, text: 'I changed this question.');
          if (after == 'delete') store.deleteMessage(id: 'question', expectedSourceRev: 1);
          if (after == 'later control') {
            store.saveManual(CompanionMemory(id: id(), text: 'Another preference.'),
                expectedRowRev: null, currentValueChange: true, realityKnown: true);
          }
          reopen();
          expect(store.messages().where((m) => m['id'] == replyId).map((m) => m['text']),
              after == 'same' ? [words] : isEmpty);
          expect(store.cards().where((c) => c['id'] == manualCard), isEmpty);
        });
      }
    }

    test('a new light conversation persists its identity and keeps old visible history out of the model', () {
      final first = store.lightSessionId;
      expect(first, startsWith('light:'));
      submit('u1', 'Previous chat', session: first);
      final next = store.startLightConversation();
      expect(next, isNot(first));
      expect(store.messages(sessionId: next, forModel: true), isEmpty);
      expect(store.messages().single['text'], 'Previous chat');
      reopen();
      expect(store.lightSessionId, next);
      expect(store.messages(sessionId: first).single['id'], 'u1');
    });

    test('a stable send and its claimed batch survive reopen without duplicating a statement', () {
      final source = submit('u1', 'I switched to learning the flute');
      expect(submit('u1', 'I switched to learning the flute'), source);
      expect(store.archive['next_seq'], 2);
      expect(() => submit('u1', 'Swap the same ID for different words'), throwsA(isA<DshRemoteException>()));
      final first = batch();
      reopen();
      final restored = store.nextBatch(estimateTokens: estimate)!;
      expect(restored.id, first.id);
      expect(restored.sources, first.sources);
      expect(store.messages().single['text'], 'I switched to learning the flute');
      expect(
        store.commitExtraction(
          restored,
          parsed(restored, [
            create(restored.sources.single, keywords: ['flute']),
          ]),
        ),
        isTrue,
      );
      expect(store.commitExtraction(restored, parsed(restored)), isFalse);
      reopen();
      expect(store.cards(), hasLength(1));
      expect(store.cards().single['evidence'], [containsPair('message_id', 'u1')]);
      expect(events().single['state'], 'done');
    });

    test('source save failure rolls back the message and sequence before any request can leave', () {
      database.execute("""
        CREATE TRIGGER fail_event BEFORE INSERT ON memory_events BEGIN SELECT RAISE(ABORT,'fixture'); END
      """);
      expect(() => submit('u1', 'Not saved locally yet'), throwsA(isA<SqliteException>()));
      expect(store.messages(), isEmpty);
      expect(store.archive['next_seq'], 1);
      expect(store.requests(), isEmpty);
      expect(store.nextBatch(forceTail: true, estimateTokens: estimate), isNull);
    });

    test('malformed source text or an unavailable clock does not allocate an event', () {
      for (final text in ['  ', 'bad\u0000text', String.fromCharCode(0xd800)]) {
        expect(() => submit('bad', text), throwsA(isA<DshRemoteException>()));
      }
      now = -1;
      expect(() => submit('clock', 'Still kept in the input box', saidAt: 1), throwsA(isA<DshRemoteException>()));
      expect(store.messages(), isEmpty);
      expect(store.archive['next_seq'], 1);
    });

    test('editing preserves first identity, original clock and offset while superseding the event', () {
      final original = DateTime.utc(2026, 11, 2, 15, 55).millisecondsSinceEpoch;
      now = original;
      final first = submit('u1', 'Xiaolu, let’s go to the paper exhibition tomorrow', saidAt: original);
      now = DateTime.utc(2026, 11, 4, 1).millisecondsSinceEpoch;
      final edited = store.editMessage(id: 'u1', expectedSourceRev: 1, text: 'Xiaolu, let’s go to the paper exhibition tomorrow.');
      expect(edited['first_seq'], first['first_seq']);
      expect(edited['said_at_utc'], original);
      expect(edited['offset_minutes'], 480);
      expect(edited['source_rev'], 2);
      expect(edited['event_seq'], greaterThan(first['event_seq'] as int));
      expect(edited['edited_at_utc'], now);
      expect(events().map((event) => event['state']), ['superseded', 'pending']);
      final outgoing = extractionInput(batch(), processedAtUtc: now);
      final sent = (outgoing['source'] as List).single as Map;
      expect(sent['said_at_utc'], '2026-11-02T15:55:00.000Z');
      expect(sent['edited_at_utc'], '2026-11-04T01:00:00.000Z');
      expect(sent['offset_minutes'], 480);
      expect(() => store.editMessage(id: 'u1', expectedSourceRev: 1, text: 'Expired edit'), throwsA(isA<DshRemoteException>()));
    });

    test('editing one member removes its whole support group and retains an independent complete group', () {
      final a = submit('a', 'I live in Shanghai');
      final b = submit('b', 'I drink sugar-free coffee');
      submit('c', 'I live in Shanghai and drink sugar-free coffee');
      final claimed = batch();
      expect(
        store.commitExtraction(
          claimed,
          parsed(claimed, [
            {
              'op': 'create',
              'kind': 'fact',
              'text': 'Live in Shanghai, drink sugar-free coffee',
              'keywords': ['Shanghai', 'coffee'],
              'evidence': [
                {'message_id': a['id'], 'quote': a['text']},
                {'message_id': b['id'], 'quote': b['text']},
              ],
            },
          ]),
        ),
        isTrue,
      );
      final cardId = store.cards().single['id'];
      // A frozen second proof group, as a later merge would retain; the action
      // under test is the production source-edit invalidation, not merge.
      database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [
        cardId,
        'independent',
        'c',
        1,
        'I live in Shanghai and drink sugar-free coffee',
      ]);
      store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I moved to Hangzhou');
      final remaining = store.cards().single;
      expect(remaining['eligible'], isTrue);
      expect((remaining['evidence'] as List).map((entry) => (entry as Map)['message_id']), ['c']);
      expect(
        database.select('SELECT * FROM memory_card_sources WHERE message_id=?', ['b']),
        isEmpty,
        reason: 'the surviving half of an invalid proof is not an independent proof',
      );
      store.editMessage(id: 'c', expectedSourceRev: 1, text: 'That part was remembered wrong');
      expect(store.cards(), isEmpty);
      expect(store.cards(includeInactive: true).single['eligible'], isFalse);
      expect(store.cards(includeInactive: true).single['status'], 'withdrawn');
    });

    test('removing the newest proof recalculates the current basis, recency and supported keywords', () {
      final originalAt = now;
      submit('a', 'I drink my coffee sugar-free.');
      now += 100;
      submit('middle', 'I now switched to half-sugar coffee.');
      now += 100;
      submit('newest', 'I drink my coffee sugar-free and also learn the flute.');
      final first = batch();
      final newest = first.sources.last;
      store.commitExtraction(
        first,
        parsed(first, [
          create(newest, text: 'Coffee sugar-free', keywords: ['coffee', 'flute']),
        ]),
      );
      final cardId = store.cards().single['id'];
      database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [cardId, 'older-proof', 'a', 1, 'I drink my coffee sugar-free.']);
      expect(store.cards().single['current_basis_seq'], 3);
      now += 100;
      store.editMessage(id: 'newest', expectedSourceRev: 1, text: 'That statement doesn’t hold');
      final remaining = store.cards().single;
      expect(remaining['current_basis_seq'], 1);
      expect(remaining['source_at_ms'], originalAt);
      expect(remaining['keywords'], ['coffee']);
      expect(
        selectMemoryContext(
          store.cards(),
          input: 'flute',
          nowMs: now,
          controlRevision: store.archive['control_revision'] as int,
        ).ids,
        isEmpty,
      );
      store.editMessage(id: 'middle', expectedSourceRev: 1, text: 'Xiaolu, I now switched to half-sugar coffee.');
      final next = batch();
      final middle = next.sources.singleWhere((source) => source['id'] == 'middle');
      expect(
        store.commitExtraction(
          next,
          parsed(next, [
            {
              ...create(middle, text: 'Coffee now half-sugar', keywords: ['coffee']),
              'op': 'replace',
              'target_id': cardId,
              'expected_row_rev': remaining['row_rev'],
              'change_kind': 'new_current_value',
            },
          ]),
        ),
        isTrue,
      );
      expect(store.cards().single['current_basis_seq'], 2);
      expect(store.cards().single['text'], 'Coffee now half-sugar');
    });

    test('only real user inputs count toward eight, and a 1500-token source also triggers', () {
      for (var n = 0; n < 7; n++) {
        submit('u$n', 'Short sentence $n');
      }
      submit('assistant', 'What the assistant said', role: 'assistant');
      submit('story', 'In the story they call me principal', scope: 'story');
      expect(store.nextBatch(estimateTokens: estimate), isNull);
      submit('u7', 'The eighth sentence');
      final eight = store.nextBatch(estimateTokens: estimate)!;
      expect(eight.sources.map((source) => source['id']), List.generate(8, (n) => 'u$n'));
      expect(store.commitExtraction(eight, parsed(eight)), isTrue);
      submit('long', List.filled(6000, 'x').join());
      expect(store.nextBatch(estimateTokens: estimate)!.sources.single['id'], 'long');
    });

    test('the two-minute quiet tail uses queue time, not an old statement date', () {
      submit('u1', 'I learn the flute', saidAt: 1);
      now += 119999;
      expect(store.nextBatch(estimateTokens: estimate), isNull);
      submit('assistant', 'Hmm', role: 'assistant');
      now++;
      final tail = store.nextBatch(estimateTokens: estimate)!;
      expect(tail.sources.single['id'], 'u1');
      expect(tail.sources.single['said_at_utc'], 1);
    });

    test('a batch has at most 32 intact sources and advances across manual sequence gaps', () {
      submit('first', 'The first sentence');
      store.saveManual(
        const CompanionMemory(id: manualCard, text: 'Current value manually edited by me'),
        expectedRowRev: null,
        currentValueChange: true,
        realityKnown: true,
      );
      for (var n = 1; n < 40; n++) {
        submit('u$n', 'Complete original words $n');
      }
      final claimed = store.nextBatch(estimateTokens: estimate)!;
      expect(claimed.sources, hasLength(32));
      expect(claimed.sources[1]['first_seq'], 3);
      expect(store.commitExtraction(claimed, parsed(claimed)), isTrue);
      expect(store.archive['cursor_seq'], 33);
      final next = store.nextBatch(estimateTokens: estimate)!;
      expect(next.sources, hasLength(8));
      expect(store.commitExtraction(next, parsed(next)), isTrue);
      expect(store.archive['cursor_seq'], 41);
    });

    test('optional existing context cannot make a short source look oversized', () {
      for (var n = 0; n < 12; n++) {
        store.saveManual(
          CompanionMemory(id: id(), text: 'Card $n ${List.filled(490, 'x').join()}'),
          expectedRowRev: null,
          currentValueChange: true,
          realityKnown: true,
        );
      }
      submit('short', 'I learn the flute');
      final inspected = <String>[];
      int conservative(String text) {
        inspected.add(text);
        return text.runes.length;
      }

      final claimed = store.nextBatch(forceTail: true, estimateTokens: conservative)!;
      expect(claimed.sources.single['id'], 'short');
      expect(claimed.existing.length, lessThan(12));
      expect(events().single['state'], 'pending');
      final whole = '$companionMemoryExtractionPrompt\n${jsonEncode(extractionInput(claimed, processedAtUtc: now))}';
      expect(whole.runes.length, lessThanOrEqualTo(6000));
      expect(inspected, contains(whole));
    });

    for (final invalidFirst in [false, true]) {
      test(
        'expired existing context is not restored after ${invalidFirst ? 'a format failure' : 'a wait and restart'}',
        () {
          store.saveManual(
            CompanionMemory(
              id: manualCard,
              text: 'Temporarily drink half-sugar coffee',
              keywords: const ['coffee'],
              expiresAt: DateTime.fromMillisecondsSinceEpoch(now + 1000, isUtc: true),
            ),
            expectedRowRev: null,
            currentValueChange: true,
            realityKnown: true,
          );
          submit('u1', 'Practice the flute today');
          final first = batch();
          expect(first.existing.single['id'], manualCard);
          if (invalidFirst) {
            store.recordInvalidProposal(first);
          } else {
            store.releaseBatch(first, reason: 'waiting_network');
          }
          now += 1000; // Equality is expired; no row revision changed.
          reopen();
          final reclaimed = batch();
          expect(reclaimed.id, isNot(first.id));
          expect(reclaimed.sources.single['id'], 'u1');
          expect(reclaimed.existing, isEmpty);
          expect(store.cards().single['row_rev'], 1);
          expect(events().single['format_failures'], invalidFirst ? 1 : 0);
          expect(store.isBatchCurrent(first), isFalse);
          if (invalidFirst) {
            store.recordInvalidProposal(reclaimed);
            expect(events().single['state'], 'skipped');
            expect(events().single['format_failures'], 2);
          } else {
            expect(store.commitExtraction(reclaimed, parsed(reclaimed)), isTrue);
          }
        },
      );
    }

    test('an expired later value cannot permanently skip a supported older create', () {
      final old = submit('old', 'I drink sugar-free coffee');
      store.saveManual(
        CompanionMemory(
          id: manualCard,
          text: 'Temporarily drink half-sugar coffee',
          keywords: const ['coffee'],
          expiresAt: DateTime.fromMillisecondsSinceEpoch(now + 1000, isUtc: true),
        ),
        expectedRowRev: null,
        currentValueChange: true,
        realityKnown: true,
      );
      now += 1000;
      final claimed = batch();
      expect(claimed.existing, isEmpty);
      expect(
        store.commitExtraction(
          claimed,
          parsed(claimed, [
            create(old, keywords: ['coffee']),
          ]),
        ),
        isTrue,
      );
      expect(store.cards().where((card) => card['id'] != manualCard).single['text'], 'I drink sugar-free coffee');
      expect(events().single['reason'], isNull);
      expect(
        selectMemoryContext(
          store.cards(),
          input: 'coffee',
          nowMs: now,
          controlRevision: store.archive['control_revision'] as int,
        ).ids,
        isNot(contains(manualCard)),
      );
    });

    test('a replacement target expiring during the request cannot be revived by its old snapshot', () {
      store.saveManual(
        CompanionMemory(
          id: manualCard,
          text: 'Temporarily drink half-sugar coffee',
          keywords: const ['coffee'],
          expiresAt: DateTime.fromMillisecondsSinceEpoch(now + 1000, isUtc: true),
        ),
        expectedRowRev: null,
        currentValueChange: true,
        realityKnown: true,
      );
      final source = submit('u1', 'I now drink my coffee sugar-free');
      final claimed = batch();
      final result = parsed(claimed, [
        {
          ...create(source, keywords: ['coffee']),
          'op': 'replace',
          'target_id': manualCard,
          'expected_row_rev': 1,
        },
      ]);
      now += 1000;
      expect(store.commitExtraction(claimed, result), isFalse);
      expect(store.cards().single['text'], 'Temporarily drink half-sugar coffee');
      expect(store.cards().single['expires_at_ms'], now);
      expect(events().single['state'], 'pending');
      expect(events().single['format_failures'], 0);
      store.releaseBatch(claimed, reason: 'stale_target');
      final reclaimed = batch();
      expect(reclaimed.id, isNot(claimed.id));
      expect(reclaimed.existing, isEmpty);
      expect(events().single['format_failures'], 0);
    });

    test('one individually oversized source is visibly skipped without blocking the next source', () {
      final tooLong = List.filled(25000, 'x').join();
      submit('long', tooLong);
      submit('short', 'I switched to learning the flute');
      final claimed = store.nextBatch(estimateTokens: estimate)!;
      expect(claimed.sources.single['id'], 'short');
      expect(events().first['state'], 'skipped');
      expect(events().first['reason'], 'input_too_long');
      expect(store.messages().first['text'], tooLong);
      expect(store.archive['cursor_seq'], 1);
      expect(store.commitExtraction(claimed, parsed(claimed)), isTrue);
      expect(store.archive['cursor_seq'], 2);
    });

    test('a full input cap leaves the next intact source pending instead of truncating it', () {
      final long = List.filled(9500, 'x').join();
      for (var n = 0; n < 3; n++) {
        submit('u$n', '$n$long');
      }
      final first = store.nextBatch(estimateTokens: estimate)!;
      expect(first.sources.map((row) => row['id']), ['u0', 'u1']);
      expect(first.sources.last['text'], '1$long');
      expect(
        estimate('$companionMemoryExtractionPrompt\n${jsonEncode(extractionInput(first, processedAtUtc: now))}'),
        lessThanOrEqualTo(6000),
      );
      expect(events().last['state'], 'pending');
      expect(events().last['reason'], isNull);
      expect(store.commitExtraction(first, parsed(first)), isTrue);
      expect(store.nextBatch(estimateTokens: estimate)!.sources.single['text'], '2$long');
    });

    test('a bad proposal retries the same batch once; newer input cannot reset its failures', () {
      submit('old', 'I learn the flute');
      final first = batch();
      expect(() => parseExtractionProposal('{', first), throwsFormatException);
      store.recordInvalidProposal(first);
      store.recordInvalidProposal(first);
      expect(events().single['format_failures'], 1, reason: 'the same settled attempt is not a second attempt');
      submit('new', 'A later sentence');
      reopen();
      final retry = store.nextBatch(estimateTokens: estimate)!;
      expect(retry.id, first.id);
      expect(retry.sources.map((source) => source['id']), ['old']);
      expect(() => parseExtractionProposal('{', retry), throwsFormatException);
      store.recordInvalidProposal(retry);
      expect(events().first['format_failures'], 2);
      expect(events().first['state'], 'skipped');
      expect(events().first['reason'], 'invalid_proposal');
      expect(events().last['format_failures'], 0);
      expect(batch().sources.single['id'], 'new');
    });

    test('network waiting preserves the head and does not consume format retries', () {
      submit('head', 'I learn the flute');
      final first = batch();
      store.releaseBatch(first, reason: 'network');
      store.releaseBatch(first, reason: 'network');
      submit('later', 'Said later');
      final retry = store.nextBatch(estimateTokens: estimate)!;
      expect(retry.id, first.id);
      expect(retry.sources.map((source) => source['id']), ['head']);
      expect(events().first['format_failures'], 0);
      expect(events().first['state'], 'pending');
      expect(store.archive['cursor_seq'], 0);
      expect(store.commitExtraction(retry, parsed(retry)), isTrue);
      expect(batch().sources.single['id'], 'later');
    });

    test('source or control changes before an invalid response do not spend a format attempt', () {
      submit('u1', 'I learn the flute');
      final first = batch();
      store.editMessage(id: 'u1', expectedSourceRev: 1, text: 'I switched to learning the bamboo flute');
      store.recordInvalidProposal(first);
      expect(events().map((event) => event['format_failures']), [0, 0]);
      expect(store.commitExtraction(first, parsed(first)), isFalse);
      final second = batch();
      database.execute('UPDATE memory_archive SET control_revision=control_revision+1');
      store.recordInvalidProposal(second);
      expect(events().last['format_failures'], 0);
      expect(store.commitExtraction(second, parsed(second)), isFalse);
    });

    test('model history cutoff leaves unrelated pending extraction intact across rooms', () {
      submit('kept', 'I learn the flute');
      final initial = batch();
      expect(
        store.commitExtraction(
          initial,
          parsed(initial, [
            create(initial.sources.single, keywords: ['flute']),
          ]),
        ),
        isTrue,
      );
      submit('old', 'Go to the park tomorrow', session: 'room-b');
      submit('control', 'Forget that previous thing', session: 'room-b');
      database.execute('UPDATE memory_archive SET control_revision=control_revision+1,history_after_seq=3');
      store.editMessage(id: 'old', expectedSourceRev: 1, text: 'Go to the park the day after tomorrow');
      submit('new', 'Go to the bookstore today', session: 'room-a');
      expect(store.messages(), hasLength(4));
      expect(store.messages(forModel: true).map((row) => row['id']), ['new']);
      expect(store.messages(sessionId: 'room-b', limit: 1).single['id'], 'control');
      expect(batch().sources.map((row) => row['id']), ['control', 'old', 'new']);
      expect(
        store.cards().single['text'],
        'I learn the flute',
        reason: 'the cutoff does not invalidate an independent existing card',
      );
    });
  });

  group('current values and atomic proposal commit', () {
    test('illegal generated controls fail before commit; old malformed cards are excluded from selection', () {
      submit('u1', 'I learn the flute\u0007');
      final claimed = batch();
      for (final code in [0, 8, 11, 12, 31, 127]) {
        expect(
          () => parsed(claimed, [create(claimed.sources.single, text: 'Flute${String.fromCharCode(code)}')]),
          throwsFormatException,
        );
      }
      expect(store.cards(), isEmpty);
      expect(events().single['state'], 'pending');
      expect(store.messages().single['text'], 'I learn the flute\u0007');
      expect(
        store.commitExtraction(
          claimed,
          parsed(claimed, [
            create(claimed.sources.single, text: 'I learn the flute', keywords: ['flute']),
          ]),
        ),
        isTrue,
      );
      expect((store.cards().single['evidence'] as List).single, containsPair('quote', 'I learn the flute\u0007'));
      // Frozen pre-fix persisted row: exercise store read -> production selector.
      database.execute('UPDATE memory_cards SET text=?', ['Flute\u0000']);
      expect(
        selectMemoryContext(
          store.cards(),
          input: 'flute',
          nowMs: now,
          controlRevision: store.archive['control_revision'] as int,
        ).ids,
        isEmpty,
      );
    });

    test('automatic cards do not inherit the old manual 512-scalar write limit', () {
      final text = 'flute ${List.filled(594, 'x').join()}';
      submit('u1', text);
      final claimed = batch();
      expect(
        store.commitExtraction(
          claimed,
          parsed(claimed, [
            create(claimed.sources.single, keywords: ['flute']),
          ]),
        ),
        isTrue,
      );
      expect((store.cards().single['text'] as String).runes.length, 600);
      expect(
        selectMemoryContext(
          store.cards(),
          input: 'flute',
          nowMs: now,
          controlRevision: store.archive['control_revision'] as int,
        ).ids,
        [store.cards().single['id']],
      );
    });

    for (final wording in ['I will review the materials again before my interview tomorrow.', 'I used to drink half-sugar, but now before my interview I switched to sugar-free.']) {
      test('episode wording never grants an old targetless create a current-value bypass: $wording', () {
        submit('old', wording);
        store.saveManual(
          const CompanionMemory(id: manualCard, text: 'My interview plan has changed', keywords: ['interview']),
          expectedRowRev: null,
          currentValueChange: true,
          realityKnown: true,
        );
        final claimed = batch();
        final operation = {
          ...create(claimed.sources.single, keywords: ['interview']),
          'kind': 'episode',
        };
        expect(store.commitExtraction(claimed, parsed(claimed, [operation])), isTrue);
        expect(store.cards(), hasLength(1));
        expect(store.cards().single['id'], manualCard);
        expect(events().single['reason'], contains('possible_current_conflict'));
      });
    }

    test('an independent supported episode remains current without guessing tense from its words', () {
      submit('u1', 'I will review the materials again before my interview tomorrow.');
      final claimed = batch();
      store.commitExtraction(
        claimed,
        parsed(claimed, [
          {
            ...create(claimed.sources.single, keywords: ['interview']),
            'kind': 'episode',
          },
        ]),
      );
      expect(store.cards().single['status'], 'current');
      expect(store.cards().single['text'], 'I will review the materials again before my interview tomorrow.');
    });

    test('editing an old statement cannot undo a later independent current value', () {
      submit('m', 'Xiaolu, I now want my coffee sugar-free.');
      final original = batch();
      store.commitExtraction(
        original,
        parsed(original, [
          create(original.sources.single, text: 'Coffee should be sugar-free', keywords: ['coffee']),
        ]),
      );
      submit('n', 'I now switched to half-sugar coffee.');
      final newer = batch();
      final card = newer.existing.single;
      MemoryRow replacement(MemoryBatch input, String text) => {
        ...create(input.sources.single, text: text, keywords: ['coffee']),
        'op': 'replace',
        'target_id': card['id'],
        'expected_row_rev': input.existing.single['row_rev'],
        'change_kind': 'new_current_value',
      };
      store.commitExtraction(newer, parsed(newer, [replacement(newer, 'Coffee switched to half-sugar')]));
      final half = store.cards().single;
      store.editMessage(id: 'm', expectedSourceRev: 1, text: 'Xiaolu, I now want my coffee sugar-free!');
      final oldEdit = batch();
      expect(store.commitExtraction(oldEdit, parsed(oldEdit, [replacement(oldEdit, 'Coffee should be sugar-free')])), isTrue);
      expect(store.cards().single['text'], 'Coffee switched to half-sugar');
      expect(store.cards().single['current_basis_seq'], half['current_basis_seq']);
      expect(events().last['reason'], contains('older_than_current'));
      submit('p', 'Xiaolu, I now want my coffee sugar-free.');
      final newStatement = batch();
      expect(store.commitExtraction(newStatement, parsed(newStatement, [replacement(newStatement, 'Coffee should be sugar-free')])), isTrue);
      expect(store.cards().single['text'], 'Coffee should be sugar-free');
      expect(store.cards().single['current_basis_seq'], newStatement.sources.single['first_seq']);
    });

    for (final manualBeforeClaim in [true, false]) {
      test('A3 create without proposed keywords cannot bypass a later manual value ($manualBeforeClaim)', () {
        submit('u3', 'I drink sugar-free coffee and am also learning the accordion.');
        void changeCurrent() => store.saveManual(
          const CompanionMemory(id: manualCard, text: 'I now drink half-sugar coffee', keywords: ['coffee']),
          expectedRowRev: null,
          currentValueChange: true,
          realityKnown: true,
        );
        if (manualBeforeClaim) changeCurrent();
        var claimed = batch();
        if (!manualBeforeClaim) {
          changeCurrent();
          expect(
            store.commitExtraction(claimed, parsed(claimed)),
            isFalse,
            reason: 'a current manual edit invalidates all already prepared replies and extraction',
          );
          claimed = batch();
        }
        final source = claimed.sources.single;
        expect(
          store.commitExtraction(
            claimed,
            parsed(claimed, [
              create(source, text: 'Coffee should be sugar-free', quote: 'I drink sugar-free coffee'),
              create(source, text: 'Learning the accordion', quote: 'learning the accordion', keywords: ['accordion']),
            ]),
          ),
          isTrue,
        );
        expect(store.cards().map((card) => card['text']), unorderedEquals(['I now drink half-sugar coffee', 'Learning the accordion']));
        expect(events().single['reason'], contains('possible_current_conflict'));
        expect(events().single['reason'], isNot(contains('accordion')));
      });
    }

    test('a captured target revision changed by a manual edit makes the whole result obsolete', () {
      submit('u1', 'Coffee is sugar-free');
      store.saveManual(
        const CompanionMemory(id: manualCard, text: 'Coffee is half-sugar', keywords: ['coffee']),
        expectedRowRev: null,
        currentValueChange: true,
        realityKnown: true,
      );
      final claimed = batch();
      final proposal = parsed(claimed, [
        {
          ...create(claimed.sources.single, keywords: ['coffee']),
          'op': 'replace',
          'target_id': manualCard,
          'expected_row_rev': 1,
        },
      ]);
      store.saveManual(
        const CompanionMemory(id: manualCard, text: 'Coffee is full-sugar', keywords: ['coffee']),
        expectedRowRev: 1,
        currentValueChange: true,
        realityKnown: true,
      );
      expect(store.commitExtraction(claimed, proposal), isFalse);
      expect(store.cards().single['text'], 'Coffee is full-sugar');
      expect(events().single['state'], 'pending');
      expect(events().single['format_failures'], 0);
    });

    test('a write failure rolls back cards, complete proof groups, coverage and cursor together', () {
      submit('u1', 'I learn the flute');
      final claimed = batch();
      final proposal = parsed(claimed, [
        create(claimed.sources.single, keywords: ['flute']),
      ]);
      database.execute("""
        CREATE TRIGGER fail_finish BEFORE UPDATE OF state ON memory_events
        WHEN NEW.state='done' BEGIN SELECT RAISE(ABORT,'fixture'); END
      """);
      expect(() => store.commitExtraction(claimed, proposal), throwsA(isA<SqliteException>()));
      expect(store.cards(), isEmpty);
      expect(database.select('SELECT * FROM memory_topics'), isEmpty);
      expect(database.select('SELECT * FROM memory_card_sources'), isEmpty);
      expect(events().single['state'], 'pending');
      expect(store.archive['cursor_seq'], 0);
      expect(store.archive['memory_revision'], 0);
      expect(store.isBatchCurrent(claimed), isTrue);
      database.execute('DROP TRIGGER fail_finish');
      expect(store.commitExtraction(claimed, proposal), isTrue);
      expect(store.cards(), hasLength(1));
      expect(events().single['state'], 'done');
    });

    for (final correction in [false, true]) {
      test('09s A4 exact proposal retains u4 evidence without inventing a past card ($correction)', () {
        now = DateTime.utc(2026, 11, 19, 2).millisecondsSinceEpoch;
        database.execute("INSERT INTO memory_topics(id) VALUES('coffee')");
        database.execute('''INSERT INTO memory_cards(id,row_rev,kind,text,keywords,eligible,manual,topic_id,current_basis_seq, source_at_ms,created_at_ms,updated_at_ms) VALUES('k3',8,'preference','You now drink half-sugar coffee.','["coffee"]',1,1,'coffee',102,1,1,1)''');
        database.execute('UPDATE memory_archive SET next_seq=104');
        final wording = correction ? 'I’ve always drunk my coffee sugar-free; I remembered it wrong before.' : 'I used to drink half-sugar, but now I switched my coffee to sugar-free.';
        submit('u4', wording, saidAt: DateTime.utc(2026, 11, 19, 1).millisecondsSinceEpoch);
        forcedIds.add('a4');
        final claimed = batch();
        const exactA4 = '''{"schema_version": 2, "batch_id": "a4", "covered_message_ids": ["u4"], "operations": [ { "op": "replace", "kind": "preference", "text": "You now drink sugar-free coffee.", "keywords": ["coffee","sugar-free"], "evidence": [{"message_id":"u4","quote":"I used to drink half-sugar, but now I switched my coffee to sugar-free."}], "target_id": "k3", "expected_row_rev": 8, "change_kind": "new_current_value" } ], "completion": "complete" }''';
        final raw = correction
            ? exactA4.replaceAll('I used to drink half-sugar, but now I switched my coffee to sugar-free.', wording).replaceAll('new_current_value', 'correction_of_error')
            : exactA4;
        expect(store.commitExtraction(claimed, parseExtractionProposal(raw, claimed)), isTrue);
        final current = store.cards().single;
        expect(current['text'], 'You now drink sugar-free coffee.');
        expect(current['current_basis_seq'], 104);
        expect(current['row_rev'], 9);
        expect(current['status'], 'current');
        expect(current['source_at_ms'], DateTime.utc(2026, 11, 19, 1).millisecondsSinceEpoch);
        expect((current['evidence'] as List).single, containsPair('quote', wording));
        expect(store.cards(includeInactive: true), hasLength(1));
        if (correction) expect(jsonEncode(current['evidence']), isNot(contains('half-sugar')));
      });
    }
  });

  group('immediate controls and deletion', () {
    MemoryRow remember(
      String messageId,
      String text, {
      List<String> keywords = const [],
      String? cardText,
      String kind = 'fact',
      MemoryRow? followup,
    }) {
      final source = submit(messageId, text);
      final claimed = batch();
      expect(
        store.commitExtraction(
          claimed,
          parsed(claimed, [
            {...create(source, text: cardText, keywords: keywords), 'kind': kind, 'followup': ?followup},
          ]),
        ),
        isTrue,
      );
      return store.cards().singleWhere(
        (card) => (card['evidence'] as List).any((value) => (value as Map)['message_id'] == messageId),
      );
    }

    MemorySelection select(String input, {Set<String> explicit = const {}}) => selectMemoryContext(
      store.cards(),
      input: input,
      nowMs: now,
      controlRevision: store.archive['control_revision'] as int,
      explicitTopicIds: explicit,
    );

    CompanionMigrationSnapshot legacy() => CompanionMigrationSnapshot.fromJson({
      'v': 1,
      'storeId': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      'revision': 2,
      'memoryRevision': 2,
      'memories': [
        {
          'id': manualCard,
          'kind': 'fact',
          'text': 'Go to a performance tomorrow',
          'keywords': <String>[],
          'pinned': false,
          'source': {'kind': 'manual'},
          'expiresAt': null,
          'createdAt': 1000,
          'updatedAt': 2000,
        },
      ],
    });

    test('an explicit correction replaces the wrong fact and its derivatives with the whole new source', () {
      final before = remember('wrong', 'I drink my coffee half-sugar.', keywords: ['coffee', 'half-sugar']);
      database.execute(
        '''INSERT INTO memory_cards(id,row_rev,kind,text,eligible,manual,topic_id,source_at_ms,created_at_ms,updated_at_ms) SELECT 'wrong-derived',1,'fact','I drink my coffee half-sugar. Incorrect derivation of the half-sugar taste',1,0,topic_id,source_at_ms,created_at_ms,updated_at_ms FROM memory_cards WHERE id=?''',
        [before['id']],
      );
      database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [
        'wrong-derived',
        'derived-proof',
        'wrong',
        1,
        'I drink my coffee half-sugar.',
      ]);
      submit('waiting', 'Practice the flute today');
      final late = batch();
      final originalControl = store.archive['control_revision'] as int;
      const statement = 'Change coffee to I’ve always drunk my coffee sugar-free.';
      final correction = submit('correction', statement);
      store.correctFromMessage(
        cardId: before['id'] as String,
        expectedRowRev: 1,
        messageId: 'correction',
        expectedSourceRev: 1,
        text: 'I’ve always drunk my coffee sugar-free.',
      );
      final changed = store.cards().single;
      expect(changed['text'], 'I’ve always drunk my coffee sugar-free.');
      expect(changed['status'], 'current');
      expect(changed['manual'], isFalse);
      expect(changed['current_basis_seq'], correction['first_seq']);
      expect(changed['keywords'], ['coffee']);
      expect(changed['followup'], isNull);
      expect(changed['evidence'], [allOf(containsPair('message_id', 'correction'), containsPair('quote', statement))]);
      expect(database.select('SELECT * FROM memory_card_sources WHERE message_id=?', ['wrong']), isEmpty);
      expect(store.messages().first['text'], 'I drink my coffee half-sugar.', reason: 'a correction is not an unrequested raw-chat deletion');
      expect(store.messages().last['extraction_state'], 'done');
      expect(store.archive['control_revision'], originalControl + 1);
      expect(store.commitExtraction(late, parsed(late)), isFalse);
      expect(batch().sources.map((source) => source['id']), ['waiting']);
      expect(select('coffee').ids, [changed['id']]);
      // Re-delivery of the same command is idempotent, despite its old row CAS.
      store.correctFromMessage(
        cardId: before['id'] as String,
        expectedRowRev: 1,
        messageId: 'correction',
        expectedSourceRev: 1,
        text: 'I’ve always drunk my coffee sugar-free.',
      );
      expect(store.cards().single['row_rev'], changed['row_rev']);
      expect(store.archive['control_revision'], originalControl + 1);
    });

    test('correction rejects stale versions, an older logical statement and unproved scope', () {
      submit('old-correction', 'Change coffee to I’ve always drunk my coffee sugar-free.');
      store.saveManual(
        const CompanionMemory(id: manualCard, text: 'I now drink my coffee half-sugar.', keywords: ['coffee']),
        expectedRowRev: null,
        currentValueChange: true,
        realityKnown: true,
      );
      final originalControl = store.archive['control_revision'];
      expect(
        () => store.correctFromMessage(
          cardId: manualCard,
          expectedRowRev: 1,
          messageId: 'old-correction',
          expectedSourceRev: 1,
          text: 'I’ve always drunk my coffee sugar-free.',
        ),
        throwsA(isA<DshRemoteException>()),
      );
      submit('ambiguous', 'You remembered wrong; I’ve always drunk sugar-free.');
      expect(
        () => store.correctFromMessage(
          cardId: manualCard,
          expectedRowRev: 1,
          messageId: 'ambiguous',
          expectedSourceRev: 1,
          text: 'I’ve always drunk sugar-free.',
        ),
        throwsA(isA<DshRemoteException>()),
      );
      submit('current', 'Change coffee to I’ve always drunk my coffee sugar-free.');
      expect(
        () => store.correctFromMessage(
          cardId: manualCard,
          expectedRowRev: 2,
          messageId: 'current',
          expectedSourceRev: 1,
          text: 'I’ve always drunk my coffee sugar-free.',
        ),
        throwsA(isA<DshRemoteException>()),
      );
      expect(
        () => store.correctFromMessage(
          cardId: manualCard,
          expectedRowRev: 1,
          messageId: 'current',
          expectedSourceRev: 2,
          text: 'I’ve always drunk my coffee sugar-free.',
        ),
        throwsA(isA<DshRemoteException>()),
      );
      expect(
        () => store.correctFromMessage(
          cardId: manualCard,
          expectedRowRev: 1,
          messageId: 'current',
          expectedSourceRev: 1,
          text: 'The source doesn’t have this sentence',
        ),
        throwsA(isA<DshRemoteException>()),
      );
      for (final scope in ['assistant', 'story']) {
        submit(
          scope,
          'Change coffee to I’ve always drunk my coffee sugar-free.',
          role: scope == 'assistant' ? 'assistant' : 'user',
          scope: scope == 'story' ? 'story' : 'real',
        );
        expect(
          () => store.correctFromMessage(
            cardId: manualCard,
            expectedRowRev: 1,
            messageId: scope,
            expectedSourceRev: 1,
            text: 'I’ve always drunk my coffee sugar-free.',
          ),
          throwsA(isA<DshRemoteException>()),
        );
      }
      expect(store.cards().single['text'], 'I now drink my coffee half-sugar.');
      expect(store.archive['control_revision'], originalControl);
      expect(
        () => store.correctFromMessage(
          cardId: manualCard,
          expectedRowRev: 1,
          messageId: 'current',
          expectedSourceRev: 1,
          text: 'I drink my coffee\u0007',
        ),
        throwsFormatException,
      );
    });

    test('cancellation blocks a late reply and old re-extraction while a later independent plan can be created', () {
      submit('old', 'Xiaolu, I have an interview on Thursday.');
      final plan = remember(
        'plan',
        'I have an interview on Thursday; ask me about it afterward.',
        keywords: ['interview'],
        kind: 'episode',
        followup: {'local_date': null, 'precision': 'unspecified', 'wording': 'ask me about it afterward', 'basis': 'explicit_invitation'},
      );
      store.editMessage(id: 'old', expectedSourceRev: 1, text: 'Xiaolu, I have an interview on Thursday!');
      final late = batch();
      final cancellation = submit('cancel', 'The interview was canceled');
      store.applyControl(topicIds: [plan['topic_id'] as String], kind: 'cancel', controlMessageId: 'cancel');
      final cancelled = store.cards().single;
      expect(cancelled['text'], plan['text']);
      expect(cancelled['plan_state'], 'cancelled');
      expect(cancelled['followup'], isNull);
      expect(cancelled['current_basis_seq'], cancellation['first_seq']);
      expect(cancelled['evidence'], plan['evidence']);
      expect(store.archive['history_after_seq'], 0);
      expect(store.commitExtraction(late, parsed(late)), isFalse);
      expect(select('interview', explicit: {plan['topic_id'] as String}).ids, isEmpty);
      final retry = batch();
      expect(retry.existing, isEmpty, reason: '09s has no cancellation field, so the old future wording is not sent');
      expect(
        store.commitExtraction(
          retry,
          parsed(retry, [
            create(retry.sources.single, keywords: ['interview']),
          ]),
        ),
        isTrue,
      );
      expect(store.cards(), hasLength(1));
      expect(
        events().firstWhere((event) => event['seq'] == retry.sources.single['event_seq'])['reason'],
        contains('possible_current_conflict'),
      );
      final fresh = remember(
        'new-plan',
        'I rescheduled the interview to next week; ask me about it afterward.',
        keywords: ['interview'],
        kind: 'episode',
        followup: {'local_date': null, 'precision': 'unspecified', 'wording': 'ask me about it afterward', 'basis': 'explicit_invitation'},
      );
      expect(fresh['id'], isNot(plan['id']));
      expect(fresh['plan_state'], isNull);
      expect(select('interview').ids, [fresh['id']]);
      expect(store.cards().firstWhere((card) => card['id'] == plan['id'])['plan_state'], 'cancelled');
    });

    test('removing one proof group cannot erase a later explicit cancellation order', () {
      submit('early', 'I have an interview on Thursday');
      now += 100;
      final plan = remember('later', 'I have an interview on Thursday', keywords: ['interview']);
      // Frozen independent group, representing a completed earlier merge.
      database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [
        plan['id'],
        'independent-early',
        'early',
        1,
        'I have an interview on Thursday',
      ]);
      store.applyControl(topicIds: [plan['topic_id'] as String], kind: 'cancel');
      final cancelBasis = store.cards().single['current_basis_seq'];
      now += 100;
      store.editMessage(id: 'later', expectedSourceRev: 1, text: 'Xiaolu, I have an interview on Thursday');
      final remaining = store.cards().single;
      expect(remaining['current_basis_seq'], cancelBasis);
      expect(remaining['source_at_ms'], 1000000);
      expect(remaining['plan_state'], 'cancelled');
      expect((remaining['evidence'] as List).single, containsPair('message_id', 'early'));
      final claimed = batch();
      expect(claimed.existing, isEmpty);
      store.commitExtraction(
        claimed,
        parsed(claimed, [
          create(claimed.sources.single, keywords: ['interview']),
        ]),
      );
      expect(store.cards(), hasLength(1));
      expect(select('interview').ids, isEmpty);
    });

    test('less, never and explicit reopening retain distinct persistent behavior', () {
      store.saveManual(
        const CompanionMemory(
          id: manualCard,
          text: 'I hope you listen to me finish before giving advice',
          kind: 'preference',
          pinned: true,
          keywords: ['listen first', 'finish speaking', 'advice'],
        ),
        expectedRowRev: null,
        currentValueChange: true,
        realityKnown: true,
      );
      final topic = store.cards().single['topic_id'] as String;
      expect(select('Hello').ids, [manualCard]);
      store.applyControl(topicIds: [topic], kind: 'less');
      expect(store.archive['history_after_seq'], 0);
      expect(select('Hello').ids, isEmpty);
      expect(select('Give me advice').ids, [manualCard]);
      store.applyControl(topicIds: [topic], kind: 'never');
      expect(store.archive['history_after_seq'], greaterThan(0));
      expect(select('Give me advice').ids, isEmpty);
      expect(select('Talk about advice', explicit: explicitMemoryTopics('Talk about advice', store.cards())).ids, [manualCard]);
      reopen();
      expect(store.cards().single['topic_mode'], 'never');
      expect(select('Give me advice').ids, isEmpty);
      final boundary = store.archive['history_after_seq'];
      store.applyControl(topicIds: [topic], kind: 'normal');
      expect(store.archive['history_after_seq'], boundary);
      expect(select('Hello').ids, [manualCard]);
    });

    for (final mode in ['less', 'never']) {
      test('a new create inherits a unique $mode topic without taking an independent fact from the same source', () {
        final clinic = remember('old-clinic', 'I have a follow-up visit on Friday.', keywords: ['follow-up visit']);
        store.applyControl(topicIds: [clinic['topic_id'] as String], kind: mode);
        final source = submit('new', 'I have a follow-up visit on Saturday and also go to the park.');
        final claimed = batch();
        store.commitExtraction(
          claimed,
          parsed(claimed, [
            create(source, text: 'I have a follow-up visit on Saturday', quote: 'I have a follow-up visit on Saturday'), // Omitted keywords cannot bypass control.
            create(source, text: 'Also go to the park', quote: 'also go to the park', keywords: ['park']),
          ]),
        );
        final newClinic = store.cards().singleWhere((card) => card['text'] == 'I have a follow-up visit on Saturday');
        final park = store.cards().singleWhere((card) => card['text'] == 'Also go to the park');
        expect(newClinic['topic_id'], clinic['topic_id']);
        expect(newClinic['topic_mode'], mode);
        expect(park['topic_id'], isNot(clinic['topic_id']));
        expect(park['topic_mode'], 'normal');
        expect(select('park').ids, [park['id']]);
        if (mode == 'never') expect(select('follow-up visit').ids, isEmpty);
      });
    }

    test('a create matching multiple controlled topics is skipped without skipping disjoint operations', () {
      final clinic = remember('clinic', 'I have a follow-up visit on Friday', keywords: ['follow-up visit']);
      final music = remember('music', 'I have a music lesson on Friday', keywords: ['music lesson']);
      store.applyControl(topicIds: [clinic['topic_id'] as String], kind: 'never');
      store.applyControl(topicIds: [music['topic_id'] as String], kind: 'less');
      final source = submit('new', 'After my follow-up visit I have a music lesson, and I’ll also go to the park.');
      final claimed = batch();
      store.commitExtraction(
        claimed,
        parsed(claimed, [
          create(source, text: 'Music lesson after follow-up visit', quote: 'After my follow-up visit I have a music lesson'),
          create(source, text: 'Will also go to the park', quote: 'also go to the park', keywords: ['park']),
        ]),
      );
      expect(store.cards(), hasLength(3));
      expect(events().last['reason'], contains('ambiguous_controlled_topic'));
      expect(store.cards().any((card) => card['text'] == 'Music lesson after follow-up visit'), isFalse);
      expect(select('park').ids, hasLength(1));
    });

    test(
      'forget removes controlled working copies, retains disjoint proof and cuts global history through the command',
      () {
        final mixed = submit('mixed', 'I have a follow-up visit on Friday, go to the park on Saturday, and I drink sugar-free coffee.', session: 'room-a');
        final independent = submit('independent', 'I drink sugar-free coffee.', session: 'room-b');
        final initial = batch();
        store.commitExtraction(
          initial,
          parsed(initial, [
            create(mixed, text: 'I have a follow-up visit on Friday', quote: 'I have a follow-up visit on Friday', keywords: ['follow-up visit']),
            create(mixed, text: 'Go to the park on Saturday', quote: 'go to the park on Saturday', keywords: ['park']),
            create(mixed, text: 'I have a follow-up visit on Friday and go to the park on Saturday', keywords: ['follow-up visit', 'park']),
            create(independent, keywords: ['coffee']),
          ]),
        );
        final clinic = store.cards().singleWhere((card) => card['text'] == 'I have a follow-up visit on Friday');
        final coffee = store.cards().singleWhere((card) => card['text'] == 'I drink sugar-free coffee.');
        // A broad quote can support an independent fact. Keeping the original
        // chat must not withdraw this group's authentic proof of coffee.
        database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [
          coffee['id'],
          'broad-coffee-proof',
          'mixed',
          1,
          mixed['text'],
        ]);
        final coffeeBefore = store.cards().singleWhere((card) => card['id'] == coffee['id']);
        store.setRequestBudget(const CompanionMemoryBudget(dailyOutputTokens: 3000));
        for (var i = 0; i < 3; i++) {
          expect(reserve(), isNotNull);
        }
        expect(reserve(), isNull);
        submit('waiting', 'The previous one hasn’t been fully extracted yet', session: 'room-b');
        final late = batch();
        // The short keyword also names the composite card. Select the exact
        // clinic fact; cleanup must discover its dependent working copies.
        final command = submit('forget', 'Forget that I have a follow-up visit on Friday, keep the chat', session: 'room-a');
        expect(parseMemoryControl(command['text'] as String, store.cards())!['target_card_ids'], [clinic['id']]);
        submit('after', 'This is the flute mentioned independently after the control', session: 'room-b');
        store.applyControl(topicIds: [clinic['topic_id'] as String], kind: 'forget', controlMessageId: 'forget');
        expect(store.cards().map((card) => card['text']), unorderedEquals(['Go to the park on Saturday', 'I drink sugar-free coffee.']));
        expect(
          database
              .select("SELECT card_id FROM memory_card_sources WHERE instr(quote,'follow-up visit')>0")
              .map((row) => row['card_id']),
          [coffee['id']],
        );
        expect(store.cards().singleWhere((card) => card['id'] == coffee['id']), coffeeBefore);
        expect(select('coffee').block, isNot(contains('follow-up visit')));
        expect(store.requests(), hasLength(3), reason: 'immediate control is not an auxiliary model request');
        expect(store.messages().first['text'], mixed['text']);
        expect(store.archive['history_after_seq'], command['first_seq']);
        expect(store.messages(forModel: true).map((source) => source['id']), ['after']);
        expect(store.commitExtraction(late, parsed(late)), isFalse);
        expect(
          select('coffee').ids,
          hasLength(1),
          reason: 'the archive history boundary does not invalidate independent cards',
        );
        final revision = store.archive['control_revision'];
        reopen();
        store.applyControl(topicIds: [clinic['topic_id'] as String], kind: 'forget', controlMessageId: 'forget');
        expect(store.archive['control_revision'], revision);
        final edited = store.editMessage(id: 'mixed', expectedSourceRev: 1, text: 'I have a follow-up visit on Friday and go to the park on Sunday.');
        expect(edited['first_seq'], mixed['first_seq']);
        expect(store.messages().first['text'], 'I have a follow-up visit on Friday and go to the park on Sunday.');
        expect(store.messages().first['extraction_reason'], 'history_cutoff');
        expect(batch().sources.map((source) => source['id']), ['waiting', 'after']);
        expect(select('coffee').ids, hasLength(1));
      },
    );

    test(
      'forget with raw deletion removes whole source groups before foreign keys and preserves independent proof',
      () {
        final mixed = submit('mixed', 'I have a follow-up visit on Friday and also go to the park.');
        submit('independent-park', 'I go to the park.');
        final claimed = batch();
        store.commitExtraction(
          claimed,
          parsed(claimed, [
            create(mixed, text: 'I have a follow-up visit on Friday', quote: 'I have a follow-up visit on Friday', keywords: ['follow-up visit']),
            create(mixed, text: 'I go to the park', quote: 'also go to the park', keywords: ['park']),
          ]),
        );
        final clinic = store.cards().singleWhere((card) => card['text'] == 'I have a follow-up visit on Friday');
        final park = store.cards().singleWhere((card) => card['text'] == 'I go to the park');
        database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [
          park['id'],
          'independent-park-proof',
          'independent-park',
          1,
          'I go to the park.',
        ]);
        submit('forget', 'Forget the follow-up visit, and delete the original words too');
        store.applyControl(
          topicIds: [clinic['topic_id'] as String],
          kind: 'forget',
          controlMessageId: 'forget',
          deleteChat: true,
        );
        expect(store.messages().map((source) => source['id']), ['independent-park', 'forget']);
        expect(store.cards().single['id'], park['id']);
        expect((store.cards().single['evidence'] as List).single, containsPair('message_id', 'independent-park'));
        expect(database.select('SELECT * FROM memory_events WHERE message_id=?', ['mixed']), isEmpty);
        expect(
          () => submit('mixed', 'I have a follow-up visit on Friday and also go to the park.'),
          throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/deleted-source')),
        );
        expect(store.messages(forModel: true), isEmpty);
        expect(select('park').ids, [park['id']]);
      },
    );

    for (final hasIndependentProof in [false, true]) {
      for (final deleteChat in [false, true]) {
        test('forget follows a known composite to another source ($hasIndependentProof, raw=$deleteChat)', () {
          final m1 = submit('m1', 'I have a follow-up visit on Friday');
          final m2 = submit('m2', 'I have a follow-up visit on Friday and also go to the park');
          final m3 = submit('m3', 'I go to the park');
          final claimed = batch();
          store.commitExtraction(
            claimed,
            parsed(claimed, [
              create(m1, keywords: ['follow-up visit']),
              create(m2, keywords: ['follow-up visit', 'park']),
              create(m2, text: 'I go to the park', keywords: ['park']),
            ]),
          );
          final a = store.cards().singleWhere((card) => card['text'] == m1['text']);
          final c = store.cards().singleWhere((card) => card['text'] == 'I go to the park');
          if (hasIndependentProof) {
            // As retained by a merge: this group is sufficient by itself.
            database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [
              c['id'],
              'independent-park',
              m3['id'],
              1,
              m3['text'],
            ]);
          }
          if (deleteChat) {
            store.applyControl(topicIds: [a['topic_id'] as String], kind: 'forget', deleteChat: true);
          } else {
            store.deleteCard(id: a['id'] as String, expectedRowRev: a['row_rev'] as int);
          }
          expect(store.cards().map((card) => card['id']), hasIndependentProof || !deleteChat ? [c['id']] : isEmpty);
          expect(
            database
                .select("SELECT card_id FROM memory_card_sources WHERE instr(quote,'follow-up visit')>0")
                .map((row) => row['card_id']),
            deleteChat ? isEmpty : [c['id']],
          );
          if (deleteChat && hasIndependentProof) {
            expect((store.cards().single['evidence'] as List).single, containsPair('message_id', 'm3'));
          }
          if (!deleteChat) {
            expect(
              (store.cards().single['evidence'] as List).map((proof) => (proof as Map)['message_id']),
              unorderedEquals(['m2', if (hasIndependentProof) 'm3']),
              reason: 'the park fact is independent of the removed composite, even when both quote m2',
            );
          }
          expect(store.messages().map((source) => source['id']), deleteChat ? ['m3'] : ['m1', 'm2', 'm3']);
          expect(database.select('SELECT * FROM memory_deleted_messages'), hasLength(deleteChat ? 2 : 0));
          reopen();
          expect(
            database
                .select("SELECT card_id FROM memory_card_sources WHERE instr(quote,'follow-up visit')>0")
                .map((row) => row['card_id']),
            deleteChat ? isEmpty : [c['id']],
          );
        });
      }
    }

    for (final deleteChat in [false, true]) {
      test('a composite AND proof does not contaminate its independent unrelated member (raw=$deleteChat)', () {
        final x = submit('x', 'I have a follow-up appointment on Friday');
        final y = submit('y', 'I am going to the park');
        final claimed = batch();
        store.commitExtraction(
          claimed,
          parsed(claimed, [
            create(x, keywords: ['follow-up appointment']),
            {
              'op': 'create',
              'kind': 'fact',
              'text': 'I have a follow-up appointment on Friday and I am also going to the park',
              'keywords': ['follow-up appointment', 'park'],
              'evidence': [
                {'message_id': 'x', 'quote': x['text']},
                {'message_id': 'y', 'quote': y['text']},
              ],
            },
            create(y, keywords: ['park']),
          ]),
        );
        final a = store.cards().singleWhere((card) => card['text'] == x['text']);
        final independent = store.cards().singleWhere((card) => card['text'] == y['text']);
        store.applyControl(topicIds: [a['topic_id'] as String], kind: 'forget', deleteChat: deleteChat);
        expect(store.cards(), [independent], reason: 'sharing only Y is not sharing the complete X+Y proof');
        expect(store.messages().map((source) => source['id']), deleteChat ? ['y'] : ['x', 'y']);
        expect(database.select('SELECT * FROM memory_card_sources WHERE message_id=?', ['y']), hasLength(1));
      });
    }

    test('independent groups cannot be combined to manufacture a copied AND proof', () {
      final x = submit('x', 'I have a follow-up appointment on Friday');
      final y = submit('y', 'I am going to the park');
      final claimed = batch();
      store.commitExtraction(
        claimed,
        parsed(claimed, [
          // Establish the older X-only fact before the newer X+Y composite,
          // so the current-value collision guard does not skip this fixture.
          create(x, text: 'I have plans to go out', keywords: []),
          {
            'op': 'create',
            'kind': 'fact',
            'text': 'I have a follow-up appointment on Friday and I am also going to the park',
            'keywords': ['follow-up appointment', 'park'],
            'evidence': [
              {'message_id': 'x', 'quote': x['text']},
              {'message_id': 'y', 'quote': y['text']},
            ],
          },
        ]),
      );
      final composite = store.cards().singleWhere((card) => card['text'] == 'I have a follow-up appointment on Friday and I am also going to the park');
      final independent = store.cards().singleWhere((card) => card['text'] == 'I have plans to go out');
      database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [
        independent['id'],
        'independent-y',
        'y',
        1,
        y['text'],
      ]);
      final before = store.cards().singleWhere((card) => card['id'] == independent['id']);
      store.deleteCard(id: composite['id'] as String, expectedRowRev: composite['row_rev'] as int);
      expect(store.cards(), [before]);
      expect((store.cards().single['evidence'] as List), hasLength(2));
    });

    test('a removed old source revision is not used to delete its independently corrected current version', () {
      final x = submit('x', 'I have a follow-up appointment on Friday');
      final mixed = submit('mixed', 'I have a follow-up appointment on Friday and I am also going to the park');
      final independent = submit('independent', 'I am going to the park');
      final initial = batch();
      store.commitExtraction(
        initial,
        parsed(initial, [
          create(x, keywords: ['follow-up appointment']),
          create(mixed, keywords: ['follow-up appointment', 'park']),
          create(mixed, text: 'I am going to the park', keywords: ['park']),
        ]),
      );
      final a = store.cards().singleWhere((card) => card['text'] == x['text']);
      final park = store.cards().singleWhere((card) => card['text'] == 'I am going to the park');
      database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [
        park['id'],
        'independent-park',
        'independent',
        1,
        independent['text'],
      ]);
      store.editMessage(id: 'mixed', expectedSourceRev: 1, text: 'I am learning the flute now');
      final updated = batch();
      store.commitExtraction(
        updated,
        parsed(updated, [
          create(updated.sources.single, keywords: ['flute']),
        ]),
      );
      final keep = store.cards().where((card) => card['id'] != a['id']).toList();
      expect(keep, hasLength(2));
      final beforeCards = store.cards(includeInactive: true);
      final beforeMessages = store.messages();
      final beforeArchive = store.archive;
      final beforeControls = store.topicControls();
      // A new fact from the edited ID does not prove its withdrawn old role.
      expect(
        () => store.applyControl(topicIds: [a['topic_id'] as String], kind: 'forget', deleteChat: true),
        throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown')),
      );
      expect(store.cards(includeInactive: true), beforeCards);
      expect(store.messages(), beforeMessages);
      expect(store.archive, beforeArchive);
      expect(store.topicControls(), beforeControls);
      expect(store.cards().where((card) => card['id'] != a['id']).toList(), keep);
      expect(store.messages().singleWhere((source) => source['id'] == 'mixed')['source_rev'], 2);
      expect(store.messages().singleWhere((source) => source['id'] == 'mixed')['text'], 'I am learning the flute now');
      expect(
        database.select('SELECT * FROM memory_card_sources WHERE message_id=? AND source_rev=1', ['mixed']),
        isEmpty,
      );
    });

    for (final correction in [false, true]) {
      test(
        'changing a current value keeps independent facts sharing its controlled topic (correction=$correction)',
        () {
          final sugar = remember('sugar', 'I drink my coffee with half sugar.', keywords: ['coffee']);
          store.applyControl(topicIds: [sugar['topic_id'] as String], kind: 'less');
          final morning = remember('morning', 'I only drink coffee in the morning.', keywords: ['coffee']);
          final alreadyNew = remember('already-new', 'I drink my coffee without sugar.', keywords: ['coffee']);
          expect(morning['topic_id'], sugar['topic_id']);
          expect(alreadyNew['topic_id'], sugar['topic_id']);
          if (correction) {
            submit('correct', 'Change I drink my coffee with half sugar to I drink my coffee without sugar.');
            store.correctFromMessage(
              cardId: sugar['id'] as String,
              expectedRowRev: sugar['row_rev'] as int,
              messageId: 'correct',
              expectedSourceRev: 1,
              text: 'I drink my coffee without sugar.',
            );
          } else {
            store.saveManual(
              CompanionMemory(id: sugar['id'] as String, text: 'I drink my coffee without sugar.', keywords: const ['coffee']),
              expectedRowRev: sugar['row_rev'] as int,
              currentValueChange: true,
              realityKnown: true,
            );
          }
          expect(store.cards(), hasLength(3));
          expect(
            store.cards().singleWhere((card) => card['id'] == morning['id']),
            morning,
            reason: 'topic controls expression; it does not prove fact dependence',
          );
          expect(
            store.cards().singleWhere((card) => card['id'] == alreadyNew['id']),
            alreadyNew,
            reason: 'cleanup must inspect the old value, not expand from the newly written text',
          );
          expect(store.cards().every((card) => card['topic_mode'] == 'less'), isTrue);
          expect(store.cards().singleWhere((card) => card['id'] == sugar['id'])['text'], 'I drink my coffee without sugar.');
        },
      );
    }

    test('deleting one explicit card does not forget every independent fact in its expression topic', () {
      final sugar = remember('sugar', 'I drink my coffee with half sugar.', keywords: ['coffee']);
      store.applyControl(topicIds: [sugar['topic_id'] as String], kind: 'less');
      final morning = remember('morning', 'I only drink coffee in the morning.', keywords: ['coffee']);
      expect(morning['topic_id'], sugar['topic_id']);
      store.deleteCard(id: sugar['id'] as String, expectedRowRev: sugar['row_rev'] as int);
      expect(store.cards(), [morning]);
      expect(store.cards().single['topic_mode'], 'less');

      // Removing the last fact does not release its separate expression control.
      final topic = morning['topic_id'] as String;
      final lessControls = store.topicControls();
      final lessMessages = store.messages();
      expect(lessControls.single['anchors'], ['coffee']);
      store.deleteCard(id: morning['id'] as String, expectedRowRev: morning['row_rev'] as int);
      expect(store.cards(), isEmpty);
      expect(store.topicControls(), lessControls);
      expect(store.messages(), lessMessages);
      reopen();
      expect(store.topicControls(), lessControls);
      final freshLess = remember('fresh-less', 'I drink coffee on weekends.', keywords: ['coffee']);
      expect(freshLess['topic_id'], topic);
      expect(freshLess['topic_mode'], 'less');
      expect(select('coffee').ids, [freshLess['id']]);

      store.applyControl(topicIds: [topic], kind: 'never');
      final neverControls = store.topicControls();
      final neverMessages = store.messages();
      expect(neverControls.single['anchors'], ['coffee']);
      store.deleteCard(id: freshLess['id'] as String, expectedRowRev: freshLess['row_rev'] as int);
      expect(store.cards(), isEmpty);
      expect(store.topicControls(), neverControls);
      expect(store.messages(), neverMessages);
      reopen();
      expect(store.topicControls(), neverControls);
      final freshNever = remember('fresh-never', 'I drink coffee in the afternoon.', keywords: ['coffee']);
      expect(freshNever['topic_id'], topic);
      expect(freshNever['topic_mode'], 'never');
      expect(select('coffee').ids, isEmpty);

      final boundary = store.archive['history_after_seq'];
      store.applyControl(topicIds: [topic], kind: 'normal');
      final normal = store.cards().single;
      expect(normal['topic_mode'], 'normal');
      expect(store.topicControls(), isEmpty);
      expect(store.archive['history_after_seq'], boundary);
      expect(select('coffee').ids, [freshNever['id']]);

      // Both topics exist before either control; the composite is a literal
      // dependency in another topic, not another fact in the root's topic.
      final home = remember('home', 'I live in Hangzhou.', keywords: ['Hangzhou']);
      final composite = remember('home-and-cat', 'I live in Hangzhou. I also have a cat.', keywords: ['have a cat']);
      expect(composite['topic_id'], isNot(home['topic_id']));
      store.applyControl(topicIds: [home['topic_id'] as String], kind: 'less');
      store.applyControl(topicIds: [composite['topic_id'] as String], kind: 'never');
      final closureControls = store.topicControls();
      final closureMessages = store.messages();
      expect(
        closureControls.map((control) => control['topic_id']),
        unorderedEquals([home['topic_id'], composite['topic_id']]),
      );
      store.deleteCard(id: home['id'] as String, expectedRowRev: home['row_rev'] as int);
      expect(store.cards(), [normal]);
      expect(store.topicControls(), closureControls);
      expect(store.messages(), closureMessages);
      reopen();
      expect(store.topicControls(), closureControls);
      final freshHome = remember('fresh-home', 'I often go to Hangzhou on weekends.', keywords: ['Hangzhou']);
      final freshCat = remember('fresh-cat', 'I will continue to have a cat.', keywords: ['have a cat']);
      expect(freshHome['topic_id'], home['topic_id']);
      expect(freshHome['topic_mode'], 'less');
      expect(freshCat['topic_id'], composite['topic_id']);
      expect(freshCat['topic_mode'], 'never');
      expect(select('Hangzhou').ids, [freshHome['id']]);
      expect(select('have a cat').ids, isEmpty);
    });

    for (final action in ['delete', 'forget', 'correct']) {
      test('shared full-statement proof keeps independent facts and removes complete body clauses ($action)', () {
        final mixed = submit('mixed', 'I live in Hangzhou and also have a cat.');
        final prefix = submit('prefix', 'I live in Hangzhou Bay.');
        final claimed = batch();
        expect(
          store.commitExtraction(
            claimed,
            parsed(claimed, [
              create(mixed, text: 'I live in Hangzhou.', keywords: ['Hangzhou']),
              create(mixed, text: 'I have a cat.', keywords: ['have a cat']),
              for (final text in ['I live in Hangzhou. I also have a cat.', 'I live in Hangzhou. I also have a cat today.', 'I live in Hangzhou. I also have a cat, too.'])
                create(mixed, text: text, keywords: ['Hangzhou', 'have a cat']),
              create(prefix, keywords: ['Hangzhou Bay']),
            ]),
          ),
          isTrue,
        );
        expect(store.cards(), hasLength(6));
        final home = store.cards().singleWhere((card) => card['text'] == 'I live in Hangzhou.');
        final cat = store.cards().singleWhere((card) => card['text'] == 'I have a cat.');
        final bay = store.cards().singleWhere((card) => card['text'] == prefix['text']);
        final originals = store.messages();
        expect(
          (cat['evidence'] as List).single,
          allOf(containsPair('message_id', 'mixed'), containsPair('quote', mixed['text'])),
        );
        if (action == 'delete') {
          store.deleteCard(id: home['id'] as String, expectedRowRev: home['row_rev'] as int);
        } else if (action == 'forget') {
          final command = submit('control', 'Forget that I live in Hangzhou, keep the chat');
          final control = parseMemoryControl(command['text'] as String, store.cards())!;
          expect(control['ambiguous'], isFalse);
          expect(control['target_card_ids'], [home['id']]);
          store.applyControl(
            topicIds: (control['topic_ids'] as List<Object?>).cast<String>(),
            kind: 'forget',
            controlMessageId: 'control',
          );
        } else {
          submit('control', 'Change I live in Hangzhou to I live in Suzhou.');
          store.correctFromMessage(
            cardId: home['id'] as String,
            expectedRowRev: home['row_rev'] as int,
            messageId: 'control',
            expectedSourceRev: 1,
            text: 'I live in Suzhou.',
          );
        }
        expect(
          store.cards().map((card) => card['id']),
          unorderedEquals([cat['id'], bay['id'], if (action == 'correct') home['id']]),
        );
        expect(store.cards().singleWhere((card) => card['id'] == cat['id']), cat);
        expect(
          store.cards().singleWhere((card) => card['id'] == bay['id']),
          bay,
          reason: 'a prefix inside a different complete clause is not the selected fact',
        );
        expect(store.messages().where((row) => const ['mixed', 'prefix'].contains(row['id'])), originals);
        expect(database.select('SELECT * FROM memory_deleted_messages'), isEmpty);
        expect(select('have a cat').ids, [cat['id']]);
        expect(select('have a cat').block, isNot(contains('I live in Hangzhou')));
        if (action == 'correct') {
          final corrected = store.cards().singleWhere((card) => card['id'] == home['id']);
          expect(corrected['text'], 'I live in Suzhou.');
          expect((corrected['evidence'] as List).single, containsPair('message_id', 'control'));
        }
        final after = store.cards();
        reopen();
        expect(store.cards(), after);
        expect(store.messages().where((row) => const ['mixed', 'prefix'].contains(row['id'])), originals);
      });
    }

    for (final deleteChat in [false, true]) {
      test('a precise spoken forget retains the independent fact sharing its topic (raw=$deleteChat)', () {
        final sugar = remember('sugar', 'I drink my coffee with half sugar', keywords: ['coffee']);
        final topic = sugar['topic_id'] as String;
        store.applyControl(topicIds: [topic], kind: 'less');
        final morning = remember('morning', 'I only drink coffee in the morning', keywords: ['coffee']);
        expect(morning['topic_id'], topic);
        final command = submit('forget', 'Forget that I drink my coffee with half sugar${deleteChat ? ', and delete the original words too' : ''}');
        final parsedControl = parseMemoryControl(command['text'] as String, store.cards())!;
        expect(parsedControl['target_card_ids'], [sugar['id']]);
        store.applyControl(topicIds: [topic], kind: 'forget', controlMessageId: 'forget', deleteChat: deleteChat);
        expect(store.cards(), [morning]);
        expect(store.messages().any((row) => row['id'] == 'morning'), isTrue);
        expect(store.messages().any((row) => row['id'] == 'sugar'), !deleteChat);
        expect(store.archive['history_after_seq'], command['first_seq']);
        final meta = store.archive;
        reopen();
        store.applyControl(
          topicIds: [topic],
          kind: 'forget',
          controlMessageId: 'forget',
          deleteChat: deleteChat,
          targetCardIds: [sugar['id'] as String],
        );
        expect(store.archive, meta, reason: 'an exact replay stays idempotent after the selected card was removed');
        expect(
          () => store.applyControl(
            topicIds: [topic],
            kind: 'forget',
            controlMessageId: 'forget',
            deleteChat: deleteChat,
            targetCardIds: [morning['id'] as String],
          ),
          throwsA(isA<DshRemoteException>()),
        );
        expect(store.cards(), [morning]);
      });
    }

    for (final scope in ['spoken', 'selected-card', 'explicit-topic']) {
      test('cancellation uses the actual explicit target scope ($scope)', () {
        final first = remember('first-plan', 'Cafe plan on Friday', keywords: ['cafe'], kind: 'episode');
        final topic = first['topic_id'] as String;
        store.applyControl(topicIds: [topic], kind: 'less');
        final second = remember('second-plan', 'I am meeting a friend at the cafe on Saturday', keywords: ['cafe'], kind: 'episode');
        expect(second['topic_id'], topic);
        if (scope == 'spoken') submit('cancel', 'I canceled Cafe plan on Friday.');
        store.applyControl(
          topicIds: [topic],
          kind: 'cancel',
          controlMessageId: scope == 'spoken' ? 'cancel' : null,
          targetCardIds: scope == 'selected-card' ? [first['id'] as String] : null,
        );
        expect(store.cards().singleWhere((row) => row['id'] == first['id'])['plan_state'], 'cancelled');
        final remaining = store.cards().singleWhere((row) => row['id'] == second['id']);
        if (scope == 'explicit-topic') {
          expect(remaining['plan_state'], 'cancelled');
        } else {
          expect(remaining, second);
        }
      });
    }

    test('fact control reparses an edited command and cannot expand its original selected IDs', () {
      final sugar = remember('sugar', 'I drink my coffee with half sugar', keywords: ['coffee']);
      final topic = sugar['topic_id'] as String;
      store.applyControl(topicIds: [topic], kind: 'less');
      final morning = remember('morning', 'I only drink coffee in the morning', keywords: ['coffee']);
      submit('forget', 'Forget that I drink my coffee with half sugar');
      final original = parseMemoryControl('Forget that I drink my coffee with half sugar', store.cards())!;
      store.editMessage(id: 'forget', expectedSourceRev: 1, text: 'Forget that I only drink coffee in the morning');
      final before = store.cards(), meta = store.archive;
      expect(
        () => store.applyControl(
          topicIds: [topic],
          kind: 'forget',
          controlMessageId: 'forget',
          targetCardIds: (original['target_card_ids'] as List).cast<String>(),
        ),
        throwsA(isA<DshRemoteException>()),
      );
      expect(
        () => store.applyControl(
          topicIds: [topic],
          kind: 'forget',
          controlMessageId: 'forget',
          targetCardIds: [sugar['id'] as String, morning['id'] as String],
        ),
        throwsA(isA<DshRemoteException>()),
      );
      expect(store.cards(), before);
      expect(store.archive, meta);
      expect(store.messages().last['extraction_state'], 'pending');
    });

    test('current card changes and shared-topic ambiguity are rechecked before fact control', () {
      final sugar = remember('sugar', 'I drink my coffee with half sugar', keywords: ['coffee']);
      final topic = sugar['topic_id'] as String;
      store.applyControl(topicIds: [topic], kind: 'less');
      final morning = remember('morning', 'I only drink coffee in the morning', keywords: ['coffee']);
      submit('forget', 'Forget that I drink my coffee with half sugar');
      store.saveManual(
        CompanionMemory(id: sugar['id'] as String, text: 'I drink my coffee without sugar', keywords: const ['coffee']),
        expectedRowRev: sugar['row_rev'] as int,
        currentValueChange: true,
        realityKnown: true,
      );
      final before = store.cards(), meta = store.archive;
      expect(
        () => store.applyControl(
          topicIds: [topic],
          kind: 'forget',
          controlMessageId: 'forget',
          targetCardIds: [sugar['id'] as String],
        ),
        throwsA(isA<DshRemoteException>()),
      );
      submit('ambiguous-forget', 'Forget coffee');
      expect(parseMemoryControl('Forget coffee', store.cards())!['ambiguous'], isTrue);
      expect(
        () => store.applyControl(topicIds: [topic], kind: 'forget', controlMessageId: 'ambiguous-forget'),
        throwsA(isA<DshRemoteException>()),
      );
      expect(
        () => store.applyControl(topicIds: [topic], kind: 'cancel', targetCardIds: ['missing']),
        throwsA(isA<DshRemoteException>()),
      );
      expect(
        () => store.applyControl(topicIds: [topic], kind: 'less', targetCardIds: [morning['id'] as String]),
        throwsArgumentError,
      );
      expect(store.cards(), before);
      expect(store.archive['control_revision'], meta['control_revision']);
    });

    test('selected-card controls reject a target from another explicit topic', () {
      final coffee = remember('coffee', 'I am going to the cafe on Friday', keywords: ['cafe'], kind: 'episode');
      final flute = remember('flute', 'I have a flute lesson on Saturday', keywords: ['flute'], kind: 'episode');
      final before = store.cards(), meta = store.archive;
      expect(
        () => store.applyControl(
          topicIds: [coffee['topic_id'] as String],
          kind: 'cancel',
          targetCardIds: [flute['id'] as String],
        ),
        throwsA(isA<DshRemoteException>()),
      );
      expect(store.cards(), before);
      expect(store.archive, meta);
    });

    test('deleting one source withdraws a complete AND group rather than promoting its surviving half', () {
      final a = submit('a', 'I live in Shanghai');
      final b = submit('b', 'I drink sugar-free coffee');
      submit('independent', 'I live in Shanghai and drink sugar-free coffee');
      final claimed = batch();
      store.commitExtraction(
        claimed,
        parsed(claimed, [
          {
            'op': 'create',
            'kind': 'fact',
            'text': 'live in Shanghai, drink sugar-free coffee',
            'keywords': ['Shanghai', 'coffee'],
            'evidence': [
              {'message_id': a['id'], 'quote': a['text']},
              {'message_id': b['id'], 'quote': b['text']},
            ],
          },
          create(a, text: 'a Shanghai card that depends only on a', keywords: ['Shanghai']),
        ]),
      );
      final combined = store.cards().singleWhere((card) => card['text'] == 'live in Shanghai, drink sugar-free coffee');
      database.execute('INSERT INTO memory_card_sources VALUES(?,?,?,?,?)', [
        combined['id'],
        'independent-proof',
        'independent',
        1,
        'I live in Shanghai and drink sugar-free coffee',
      ]);
      final beforeControl = store.archive['control_revision'] as int;
      expect(() => store.deleteMessage(id: 'a', expectedSourceRev: 2), throwsA(isA<DshRemoteException>()));
      expect(store.archive['control_revision'], beforeControl);
      store.deleteMessage(id: 'a', expectedSourceRev: 1);
      expect(store.cards().single['id'], combined['id']);
      expect((store.cards().single['evidence'] as List).single, containsPair('message_id', 'independent'));
      expect(database.select('SELECT * FROM memory_card_sources WHERE message_id=?', ['b']), isEmpty);
      expect(store.messages().map((source) => source['id']), ['b', 'independent']);
      expect(store.messages(forModel: true), isEmpty);
      expect(store.archive['control_revision'], beforeControl + 1);
    });

    test('a forgotten migrated card cannot be reimported and leaves only an identity cleanup receipt', () {
      final read = legacy();
      store.importLegacy(read);
      final card = store.cards().single;
      expect(() => store.deleteCard(id: card['id'] as String, expectedRowRev: 2), throwsA(isA<DshRemoteException>()));
      store.deleteCard(id: card['id'] as String, expectedRowRev: 1);
      store.importLegacy(read);
      expect(store.cards(includeInactive: true), isEmpty);
      expect(store.migrationCleanup().single['result'], 'forgotten');
      expect(store.verifyLegacyImport(read, [manualCard]), isTrue);
      expect(jsonEncode(store.migrationCleanup()), isNot(contains('going to a performance tomorrow')));
      reopen();
      store.importLegacy(read);
      expect(store.cards(includeInactive: true), isEmpty);
    });

    test('only an explicit legacy reality confirmation changes display-only eligibility', () {
      store.importLegacy(legacy());
      final old = store.cards().single;
      expect(old['reality_unconfirmed'], isTrue);
      final beforePin = store.archive['control_revision'];
      store.setPinned(id: old['id'] as String, expectedRowRev: 1, pinned: true);
      final pinned = store.cards().single;
      expect(pinned['eligible'], isFalse);
      expect(pinned['current_basis_seq'], isNull);
      expect(pinned['source_at_ms'], 2000);
      expect(store.archive['control_revision'], beforePin);
      store.confirmReality(id: old['id'] as String, expectedRowRev: 2);
      final confirmed = store.cards().single;
      expect(confirmed['eligible'], isTrue);
      expect(confirmed['reality_unconfirmed'], isFalse);
      expect(confirmed['current_basis_seq'], isNull);
      expect(confirmed['source_at_ms'], 2000);
      expect(confirmed['event_time'], isNull);
      expect(confirmed['followup'], isNull);
      expect(confirmed['evidence'], isEmpty);
      expect(store.migrationCleanup().single['result'], 'imported');
      expect(
        () => store.confirmReality(id: old['id'] as String, expectedRowRev: 3),
        throwsA(isA<DshRemoteException>()),
      );
    });

    test('pinning a long automatic card does not turn it into a manual statement or apply the legacy text limit', () {
      final text = 'flute ${List.filled(594, 'x').join()}';
      final card = remember('long', text, keywords: ['flute']);
      final control = store.archive['control_revision'];
      final sequence = store.archive['next_seq'];
      store.setPinned(id: card['id'] as String, expectedRowRev: 1, pinned: true);
      final pinned = store.cards().single;
      expect(pinned['pinned'], isTrue);
      expect(pinned['row_rev'], 2);
      expect(pinned['text'], text);
      for (final field in [
        'manual',
        'eligible',
        'status',
        'current_basis_seq',
        'source_at_ms',
        'evidence',
        'updated_at_ms',
      ]) {
        expect(pinned[field], card[field], reason: 'pinning does not change $field');
      }
      expect(store.archive['control_revision'], control);
      expect(store.archive['next_seq'], sequence);
      expect(select('flute').ids, [card['id']]);
      expect(select('hello').ids, isEmpty);
      expect(
        () => store.setPinned(id: card['id'] as String, expectedRowRev: 1, pinned: false),
        throwsA(isA<DshRemoteException>()),
      );
    });

    test('an unresolved control completes its own event without changing topics, cards, history or retry count', () {
      remember('u1', 'I am learning the flute', keywords: ['flute']);
      final source = submit('ambiguous', 'Forget that matter');
      final claimed = batch();
      store.recordInvalidProposal(claimed);
      final beforeCards = store.cards();
      final beforeControl = store.archive['control_revision'] as int;
      store.finishUnresolvedControl(messageId: 'ambiguous', expectedSourceRev: 1);
      expect(store.cards(), beforeCards);
      expect(store.archive['history_after_seq'], 0);
      expect(store.archive['control_revision'], beforeControl + 1);
      final done = events().singleWhere((event) => event['seq'] == source['event_seq']);
      expect(done['state'], 'done');
      expect(done['reason'], 'ambiguous_control');
      expect(done['format_failures'], 1);
      expect(store.nextBatch(forceTail: true, estimateTokens: estimate), isNull);
      store.finishUnresolvedControl(messageId: 'ambiguous', expectedSourceRev: 1);
      expect(store.archive['control_revision'], beforeControl + 1);
      submit('ordinary', 'I am going to the park');
      expect(
        () => store.finishUnresolvedControl(messageId: 'ordinary', expectedSourceRev: 1),
        throwsA(isA<DshRemoteException>()),
      );
      expect(store.messages().last['extraction_state'], 'pending');
    });

    test('deleted stable source identities cannot be resubmitted after restart as new statements', () {
      final source = submit('old', 'I have a follow-up appointment on Friday');
      store.deleteMessage(id: 'old', expectedSourceRev: 1);
      final sequence = store.archive['next_seq'];
      reopen();
      expect(
        database.select('SELECT * FROM memory_deleted_messages').single,
        allOf(containsPair('id', 'old'), containsPair('first_seq', source['first_seq'])),
      );
      expect(
        () => submit('old', 'I have a follow-up appointment on Friday'),
        throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/deleted-source')),
      );
      expect(() => submit('old', 'Changing the wording must not substitute the same deleted identity'), throwsA(isA<DshRemoteException>()));
      expect(store.archive['next_seq'], sequence);
      expect(store.messages(), isEmpty);
      submit('new-independent', 'I have a follow-up appointment on Friday');
      expect(batch().sources.single['id'], 'new-independent');
    });

    test('opening a v2 database adds deletion identities without replacing its original data', () {
      final card = remember('u1', 'I am learning the flute', keywords: ['flute']);
      final originalArchive = store.archive;
      restoreOldMemorySchema(database, 2);
      reopen();
      expect(database.select('PRAGMA user_version').single['user_version'], 25);
      expect(store.archive, originalArchive);
      expect(store.cards().single, {...card, 'cleanup_history_complete': 0});
      expect(store.messages().single['text'], 'I am learning the flute');
      store.deleteMessage(id: 'u1', expectedSourceRev: 1);
      expect(store.messages(), isEmpty);
      expect(database.select('SELECT id FROM memory_deleted_messages').single['id'], 'u1');
    });

    test('widget clears are acknowledged only at the exact current control revision', () {
      final card = remember('u1', 'I am learning the flute', keywords: ['flute']);
      store.applyControl(topicIds: [card['topic_id'] as String], kind: 'less');
      final older = store.archive['control_revision'] as int;
      expect(store.archive['widget_clear_pending'], 1);
      store.acknowledgeWidgetClear(controlRevision: older);
      expect(store.archive['widget_clear_pending'], 0);
      store.applyControl(topicIds: [card['topic_id'] as String], kind: 'never');
      final current = store.archive['control_revision'] as int;
      store.acknowledgeWidgetClear(controlRevision: older);
      expect(store.archive['widget_clear_pending'], 1);
      reopen();
      expect(store.archive['widget_clear_pending'], 1);
      store.acknowledgeWidgetClear(controlRevision: current);
      expect(store.archive['widget_clear_pending'], 0);
    });

    test('a control transaction failure rolls back deleted data, versions, queue and pending widget clear', () {
      final card = remember('u1', 'I am learning the flute', keywords: ['flute']);
      submit('waiting', 'next original utterance');
      final claimed = batch();
      final before = store.archive;
      final cards = store.cards();
      database.execute("""
        CREATE TRIGGER fail_control BEFORE UPDATE OF control_revision ON memory_archive
        BEGIN SELECT RAISE(ABORT,'fixture'); END
      """);
      expect(
        () => store.applyControl(topicIds: [card['topic_id'] as String], kind: 'forget'),
        throwsA(isA<SqliteException>()),
      );
      expect(store.archive, before);
      expect(store.cards(), cards);
      expect(store.isBatchCurrent(claimed), isTrue);
      expect(store.messages().last['extraction_state'], 'pending');
      database.execute('DROP TRIGGER fail_control');
      store.applyControl(topicIds: [card['topic_id'] as String], kind: 'forget');
      expect(store.cards(), isEmpty);
      expect(store.archive['widget_clear_pending'], 1);
    });

    test('ordinary extraction does not invalidate a prepared chat, but real edits and manual changes do', () {
      final initial = store.archive['control_revision'] as int;
      final card = remember('u1', 'I am learning the flute', keywords: ['flute']);
      expect(store.archive['control_revision'], initial);
      store.editMessage(id: 'u1', expectedSourceRev: 1, text: 'I switched to learning piano');
      final edited = store.archive['control_revision'] as int;
      expect(edited, initial + 1);
      final claimed = batch();
      store.commitExtraction(
        claimed,
        parsed(claimed, [
          create(claimed.sources.single, keywords: ['piano']),
        ]),
      );
      expect(store.archive['control_revision'], edited);
      final current = store.cards().single;
      store.saveManual(
        CompanionMemory(id: current['id'] as String, text: 'I am learning the accordion now', keywords: const ['accordion']),
        expectedRowRev: current['row_rev'] as int,
        currentValueChange: true,
        realityKnown: true,
      );
      expect(store.archive['control_revision'], edited + 1);
      expect(store.cards(includeInactive: true).firstWhere((row) => row['id'] == card['id'])['status'], 'withdrawn');
    });
  });

  group('durable ordinary host chat receipts', () {
    MemoryRow delivery({
      String host = 'host-a',
      String instance = 'instance-a',
      String session = 'session-a',
      String request = 'rpc-1',
    }) => store.rememberHostChatDelivery(
      hostKey: host,
      instanceId: instance,
      sessionId: session,
      requestId: request,
      archiveId: store.archive['id'] as String,
      controlRevision: store.archive['control_revision'] as int,
      historyAfterSeq: store.archive['history_after_seq'] as int,
      observedAt: now,
    );

    void settle(MemoryRow row) {
      store.importHostChatUsage(
        deliveryId: row['id'] as String,
        snapshot: hostSnapshot(row, [], gaps: const ['no-call-observed']),
      );
    }

    test('a damaged Host checksum index does not hold later usage behind it', () {
      final first = delivery(), second = delivery(request: 'rpc-2');
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: first['id']! as String,
        snapshot: hostSnapshot(first, [hostReceipt(id: 'older')]), delivery: first), isTrue);
      final journal = File('${store.databasePath}.host-usage.sqlite');
      final db = sqlite3.open(journal.path);
      const index = 'sqlite_autoindex_observed_host_usage_1';
      final indexPage = db.select("SELECT rootpage FROM sqlite_schema WHERE name=?", [index]).single['rootpage'] as int;
      final size = db.select('PRAGMA page_size').single.values.single as int;
      db.close();
      final handle = journal.openSync(mode: FileMode.writeOnlyAppend);
      try {
        handle.setPositionSync((indexPage - 1) * size);
        handle.writeByteSync(0xa5);
      } finally {
        handle.closeSync();
      }
      final probe = sqlite3.open(journal.path, mode: OpenMode.readOnly);
      try {
        expect(() => probe.select('SELECT checksum FROM observed_host_usage INDEXED BY $index'),
            throwsA(isA<SqliteException>().having((error) => error.resultCode, 'checksum index', SqlError.SQLITE_CORRUPT)));
        expect(probe.select('SELECT delivery_id FROM observed_host_usage NOT INDEXED').single['delivery_id'], first['id']);
      } finally {
        probe.close();
      }
      store.retryDeferredHostChatUsage();
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: second['id']! as String,
        snapshot: hostSnapshot(second, [hostReceipt(id: 'newer', requestIds: ['rpc-2'])]), delivery: second), isTrue);
      store.retryDeferredHostChatUsage();
      expect(store.requests().map((row) => row['receipt_id']), containsAll(['older', 'newer']));
    });

    for (final kind in ['wording', 'maintenance', 'unsent']) {
      test('a broken $kind receipt body leaves its independently readable sibling recoverable', () {
        final archive = store.archiveId;
        const provider = 'local', model = 'model';
        final ordinary = {'terminal': 'complete', 'output_tokens': 8};
        final large = {...ordinary, 'provider_detail': 'x' * 64000};
        late final String table, first, second;
        late final void Function(String, Map<String, Object?>) save;
        switch (kind) {
          case 'wording':
            table = 'wording_receipts';
            String reserve(String batch) {
              final id = store.reserveRequest(category: 'followup', batchId: batch, provider: provider, model: model,
                  inputTokens: 1, outputTokens: 1)!;
              store.markRequestSent(id);
              return id;
            }
            first = reserve('followup:a:1');
            second = reserve('followup:b:1');
            save = (id, usage) => store.deferWordingUsage(archiveId: archive, requestId: id,
                batchId: id == first ? 'followup:a:1' : 'followup:b:1', provider: provider, model: model, usage: usage);
          case 'maintenance':
            table = 'maintenance_receipts';
            submit('user::harbor', 'The lights by the sea came on.');
            final claim = store.nextAgentMaintenance(kind: 'extract', offsetMinutes: 0, forceTail: true, estimateTokens: estimate)!;
            final turn = store.beginAgentMaintenance(kind: 'extract', claimId: claim['id']! as String)['id']! as String;
            first = 'retired-older-request';
            second = store.reserveAgentMaintenanceRequest(turnId: turn, provider: provider, model: model,
                inputTokens: 1, outputTokens: 1)!;
            store.markRequestSent(second);
            save = (id, usage) => store.deferAgentMaintenanceUsage(archiveId: archive, requestId: id, turnId: turn,
                provider: provider, model: model, usage: usage);
          default:
            table = 'receipts';
            String reserve() => store.reserveRequest(category: 'chat', provider: provider, model: model,
                inputTokens: 1, outputTokens: 1)!;
            first = reserve();
            second = reserve();
            save = (id, usage) => store.deferScreenUsage(archiveId: archive, requestId: id, provider: provider,
                model: model, usage: usage, notSent: id == second);
        }
        save(first, large);
        final path = '${store.databasePath}.screen-usage.sqlite';
        final old = sqlite3.open(path, mode: OpenMode.readOnly);
        final pages = old.select('PRAGMA page_count').single.values.single as int;
        final size = old.select('PRAGMA page_size').single.values.single as int;
        old.close();
        save(second, kind == 'unsent' ? {'terminal': 'preflight_error', 'output_tokens': 0} : ordinary);
        store.close();
        // The large payload has multiple overflow pages before its small sibling is appended.
        final file = File(path).openSync(mode: FileMode.writeOnlyAppend);
        try {
          file.setPositionSync((pages - 2) * size);
          file.writeFromSync(List.filled(4, 0xff));
        } finally {
          file.closeSync();
        }
        final peer = sqlite3.open(path, mode: OpenMode.readOnly);
        try {
          expect(() => peer.select('SELECT * FROM $table WHERE request_id=?', [first]),
              throwsA(isA<SqliteException>().having((e) => e.resultCode, 'overflow', SqlError.SQLITE_CORRUPT)));
          expect(peer.select('SELECT * FROM $table WHERE request_id=?', [second]), hasLength(1));
        } finally {
          peer.close();
        }
        open();
        final row = store.requests().singleWhere((r) => r['id'] == second);
        expect([row['terminal'], row['output_tokens']], kind == 'unsent' ? ['not_sent', 0] : ['complete', 8]);
        if (kind == 'unsent' && File(path).existsSync()) {
          final current = sqlite3.open(path, mode: OpenMode.readOnly);
          try {
            if (current.select("SELECT 1 FROM sqlite_schema WHERE name='unsent_receipts'").isNotEmpty) {
              expect(current.select('SELECT request_id FROM unsent_receipts WHERE request_id=?', [second]), isEmpty);
            }
          } finally {
            current.close();
          }
        }
      });
    }

    test('a caller sees the disk receipt even when its new observation fits neither file', () {
      final older = delivery(), newer = delivery(request: 'rpc-2');
      expect(store.deferHostChatUsage(
        archiveId: store.archiveId, deliveryId: older['id']! as String,
        snapshot: hostSnapshot(older, [hostReceipt(id: 'disk-first')]), delivery: older,
      ), isTrue);
      final side = sqlite3.open('${store.databasePath}.host-usage.sqlite');
      addTearDown(side.close);
      for (final (db, table, condition) in [
        (database, 'memory_host_chat_receipts', "NEW.receipt_id = 'disk-second'"),
        (side, 'observed_host_usage', '1'),
      ]) {
        db.execute('''
          CREATE TABLE blocked(id INTEGER PRIMARY KEY AUTOINCREMENT);
          INSERT INTO blocked VALUES(9223372036854775807);
          CREATE TRIGGER block_current BEFORE INSERT ON $table WHEN $condition BEGIN
            INSERT INTO blocked VALUES(NULL);
          END;
        ''');
      }
      var notices = 0;
      final result = store.retainObservedHostChatUsage(
        newer, hostSnapshot(newer, [hostReceipt(id: 'disk-second', requestIds: ['rpc-2'])]), now,
        onPartialCommit: () => notices++,
      );
      expect(result, isNull);
      expect(store.hasUnwrittenHostChatUsage, isTrue);
      expect(store.requests().map((row) => row['receipt_id']), ['disk-first']);
      expect(notices, 1);
      database.execute('DROP TRIGGER block_current');
      side.execute('DROP TRIGGER block_current');
      expect(store.retryDeferredHostChatUsage(), isTrue);
      expect(store.requests().map((row) => row['receipt_id']), containsAll(['disk-first', 'disk-second']));
    });

    test('a caller sees the earlier disk receipt when its own Host write fails', () {
      final earlier = delivery(), current = delivery(request: 'rpc-2');
      expect(store.deferHostChatUsage(
        archiveId: store.archiveId, deliveryId: earlier['id']! as String,
        snapshot: hostSnapshot(earlier, [hostReceipt(id: 'disk-first')]), delivery: earlier,
      ), isTrue);
      database.execute("""
        CREATE TRIGGER reject_current BEFORE INSERT ON memory_host_chat_receipts WHEN NEW.receipt_id='disk-second'
        BEGIN SELECT RAISE(ABORT, 'rejected current receipt'); END;
      """);
      var notifications = 0;
      expect(() => store.retainObservedHostChatUsage(
        current, hostSnapshot(current, [hostReceipt(id: 'disk-second', requestIds: ['rpc-2'])]), now,
        onPartialCommit: () => notifications++,
      ), throwsA(isA<SqliteException>().having((e) => e.resultCode, 'resultCode', SqlError.SQLITE_CONSTRAINT)));
      expect(store.requests().map((r) => r['receipt_id']), ['disk-first']);
      expect(notifications, 1);
    });


    test('a first Host write that isolates its journal preserves the observed receipt and its error', () {
      final row = delivery();
      final snapshot = hostSnapshot(row, [hostReceipt(id: 'first-attempt')]);
      final observed = now;
      final path = store.databasePath;
      final old = sqlite3.open('$path.screen-usage.sqlite');
      try {
        old.execute('CREATE TABLE unrelated(value INTEGER)');
        old.select('PRAGMA locking_mode=EXCLUSIVE');
        old.execute('BEGIN EXCLUSIVE');
        final broken = File('$path.host-usage.sqlite')..writeAsStringSync('an incomplete journal');
        expect(() => store.retainObservedHostChatUsage(row, snapshot, observed), throwsA(
          isA<SqliteException>().having((e) => e.resultCode, 'first write still fails', SqlError.SQLITE_NOTADB),
        ));
        expect(broken.existsSync(), isFalse);
        expect(store.requests(), isEmpty);
        expect(store.hasUnwrittenHostChatUsage, isTrue);
      } finally {
        old.close();
      }
      now += 60000;
      expect(store.retryDeferredHostChatUsage(), isTrue);
      final saved = store.requests().single;
      expect(saved['receipt_id'], 'first-attempt');
      expect(saved['observed_at_ms'], observed);
      expect(store.hasPendingHostChatUsage, isFalse);
    });

    test('an unreadable Host snapshot body does not hold later usage behind it', () {
      final first = delivery(), second = delivery(request: 'rpc-2');
      final large = hostSnapshot(first, [
        for (var i = 0; i < 60; i++) hostReceipt(id: 'older-$i', call: 'call-$i'),
      ]);
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: first['id']! as String,
        snapshot: large, delivery: first), isTrue);
      final journal = File('${store.databasePath}.host-usage.sqlite');
      final db = sqlite3.open(journal.path);
      final size = db.select('PRAGMA page_size').single.values.single as int;
      final pages = db.select('PRAGMA page_count').single.values.single as int;
      db.close();
      // The last pages hold the overflow of the large snapshot.
      final file = journal.openSync(mode: FileMode.writeOnlyAppend);
      try {
        file.setPositionSync((pages - 2) * size);
        file.writeFromSync(List.filled(4, 0xff));
      } finally {
        file.closeSync();
      }
      store.retryDeferredHostChatUsage();
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: second['id']! as String,
        snapshot: hostSnapshot(second, [hostReceipt(id: 'newer', requestIds: ['rpc-2'])]), delivery: second), isTrue);
      store.retryDeferredHostChatUsage();
      expect(store.requests().map((row) => row['receipt_id']), ['newer']);
      expect(directory.listSync().where((f) => f.path.contains('.unreadable-')), isNotEmpty);
    });

    test('a broken Host table leaf does not hide observations on other leaves', () {
      final first = delivery(), last = delivery(request: 'rpc-last');
      final path = '${store.databasePath}.host-usage.sqlite';
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: first['id']! as String,
          snapshot: hostSnapshot(first, [hostReceipt(id: 'older')]), delivery: first), isTrue);
      final filler = sqlite3.open(path);
      for (var i = 0; i < 32; i++) {
        filler.execute('INSERT INTO observed_host_usage VALUES(?,?,?,?,?)',
            ['obsolete-$i', store.archiveId, first['id'], 'x' * 900, now]);
      }
      filler.close();
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: last['id']! as String,
          snapshot: hostSnapshot(last, [hostReceipt(id: 'later', requestIds: ['rpc-last'])]), delivery: last), isTrue);
      final db = sqlite3.open(path);
      final size = db.select('PRAGMA page_size').single.values.single as int;
      final leaves = db.select("SELECT pageno FROM dbstat WHERE name='observed_host_usage' AND pagetype='leaf' ORDER BY path");
      expect(leaves.length, greaterThan(2));
      final firstPage = leaves.first['pageno'] as int;
      final lastSlot = db.select('SELECT rowid FROM observed_host_usage WHERE delivery_id=?', [last['id']]).single['rowid'];
      db.close();

      final file = File(path).openSync(mode: FileMode.writeOnlyAppend);
      try {
        file.setPositionSync((firstPage - 1) * size);
        file.writeByteSync(0xa5);
      } finally {
        file.closeSync();
      }
      final reader = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        expect(() => reader.select('SELECT rowid FROM observed_host_usage NOT INDEXED ORDER BY rowid'),
            throwsA(isA<SqliteException>().having((e) => e.resultCode, 'table scan', SqlError.SQLITE_CORRUPT)));
        expect(reader.select('SELECT delivery_id FROM observed_host_usage WHERE rowid=?', [lastSlot]).single['delivery_id'], last['id']);
      } finally {
        reader.close();
      }
      store.retryDeferredHostChatUsage();
      expect(store.requests().map((r) => r['receipt_id']), ['later']);
    });

    test('partial table and key scans preserve sparse Host observations on separate leaves', () {
      final first = delivery(), middle = delivery(request: 'rpc-middle'), last = delivery(request: 'rpc-last');
      final path = '${store.databasePath}.host-usage.sqlite';
      const table = 'observed_host_usage', key = 'sqlite_autoindex_observed_host_usage_1';
      void observe(MemoryRow row, String id, String request) {
        expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: row['id']! as String,
          snapshot: hostSnapshot(row, [hostReceipt(id: id, requestIds: [request])]), delivery: row), isTrue);
      }
      void fill(int start, int end) {
        final db = sqlite3.open(path);
        try {
          db.execute('BEGIN');
          for (var i = start; i <= end; i++) {
            db.execute('INSERT INTO $table(rowid,checksum,archive_id,delivery_id,snapshot,observed_at_ms) VALUES(?,?,?,?,?,?)',
                [i * 1000000000000, 'z${'x' * 100}-$i', 'expired', 'old-$i', 'x' * 900, now]);
          }
          db.execute('COMMIT');
        } finally {
          db.close();
        }
      }

      observe(first, 'first-sound', 'rpc-1');
      fill(1, 60);
      observe(middle, 'middle-sound', 'rpc-middle');
      fill(61, 120);
      observe(last, 'last-sound', 'rpc-last');

      final db = sqlite3.open(path);
      late int size;
      late List<int> brokenPages, validSlots;
      try {
        size = db.select('PRAGMA page_size').single.values.single as int;
        List<int> leaves(String name) => db.select(
          "SELECT pageno FROM dbstat WHERE name=? AND pagetype='leaf' ORDER BY path", [name],
        ).map((r) => r['pageno'] as int).toList();
        final data = leaves(table), keys = leaves(key);
        expect(data.length, greaterThan(8));
        expect(keys.length, greaterThan(2));
        brokenPages = [data[data.length ~/ 4], data[3 * data.length ~/ 4], keys[keys.length ~/ 2]];
        validSlots = db.select('SELECT rowid FROM $table WHERE archive_id=? ORDER BY rowid', [store.archiveId])
            .map((row) => row['rowid'] as int).toList();
        expect(validSlots, hasLength(3));
      } finally {
        db.close();
      }
      final file = File(path).openSync(mode: FileMode.writeOnlyAppend);
      try {
        for (final page in brokenPages) {
          file.setPositionSync((page - 1) * size);
          file.writeByteSync(0xa5);
        }
      } finally {
        file.closeSync();
      }
      final probe = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        // The two physical orders expose different surviving fragments.
        List<int> partial(String sql) {
          final statement = probe.prepare(sql);
          final slots = <int>[];
          try {
            final cursor = statement.selectCursor();
            expect(() {
              while (cursor.moveNext()) {
                slots.add(cursor.current['rowid'] as int);
              }
            }, throwsA(isA<SqliteException>().having((e) => e.resultCode, 'damaged page', SqlError.SQLITE_CORRUPT)));
          } finally {
            statement.close();
          }
          return slots;
        }
        final forward = partial('SELECT rowid FROM $table NOT INDEXED ORDER BY rowid');
        final backward = partial('SELECT rowid FROM $table NOT INDEXED ORDER BY rowid DESC');
        expect(forward.where(validSlots.contains), [validSlots.first]);
        expect(backward.where(validSlots.contains), [validSlots.last]);
        expect(partial('SELECT rowid FROM $table INDEXED BY "$key" ORDER BY checksum'), contains(validSlots[1]));
        for (final slot in validSlots) {
          expect(probe.select('SELECT snapshot FROM $table WHERE rowid=?', [slot]), hasLength(1));
        }
      } finally {
        probe.close();
      }
      for (var retry = 0; retry < 2; retry++) {
        store.retryDeferredHostChatUsage();
        expect(store.requests().map((row) => row['receipt_id']), unorderedEquals(['first-sound', 'middle-sound', 'last-sound']));
      }
    });

    test('a readable Host observation survives a broken overflow page in another observation', () {
      final broken = delivery(), healthy = delivery(request: 'rpc-2');
      final large = hostSnapshot(broken, [
        for (var i = 0; i < 60; i++) hostReceipt(id: 'old-$i', call: 'call-$i'),
      ]);
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: broken['id']! as String,
        snapshot: large, delivery: broken), isTrue);
      final path = '${store.databasePath}.host-usage.sqlite';
      final db = sqlite3.open(path);
      final size = db.select('PRAGMA page_size').single.values.single as int;
      final pages = db.select('PRAGMA page_count').single.values.single as int;
      db.close();
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: healthy['id']! as String,
        snapshot: hostSnapshot(healthy, [hostReceipt(id: 'sound', requestIds: ['rpc-2'])]), delivery: healthy), isTrue);
      final handle = File(path).openSync(mode: FileMode.writeOnlyAppend);
      try {
        handle.setPositionSync((pages - 2) * size);
        handle.writeFromSync(List.filled(4, 0xff));
      } finally {
        handle.closeSync();
      }
      final probe = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        expect(() => probe.select('SELECT * FROM observed_host_usage WHERE delivery_id=?', [broken['id']]),
            throwsA(isA<SqliteException>().having((e) => e.resultCode, 'code', SqlError.SQLITE_CORRUPT)));
        expect(probe.select('SELECT * FROM observed_host_usage WHERE delivery_id=?', [healthy['id']]), hasLength(1));
      } finally {
        probe.close();
      }
      store.retryDeferredHostChatUsage();
      expect(store.requests().map((r) => r['receipt_id']), ['sound']);
      store.retryDeferredHostChatUsage();
      expect(store.requests(), hasLength(1));
    });

    for (final damage in [false, true]) {
      test('new Host usage waits until its older journal is read or moved (damaged: $damage)', () async {
        database.select('PRAGMA journal_mode=WAL');
        final first = delivery(), second = delivery(request: 'rpc-2');
        void defer(MemoryRow row, String id) {
          expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: row['id']! as String,
            snapshot: hostSnapshot(row, [hostReceipt(id: id, requestIds: [row['request_id']! as String])]),
            delivery: row), isTrue);
        }
        final legacy = File('${store.databasePath}.screen-usage.sqlite');
        final recent = File('${store.databasePath}.host-usage.sqlite');
        defer(first, 'older');
        recent.renameSync(legacy.path);
        defer(second, 'newer');
        // Keep the later WAL open so revoking directory writes only prevents
        // moving the older database. The newer receipts can still be replayed.
        final reader = sqlite3.open(recent.path);
        reader.select('SELECT * FROM observed_host_usage');
        addTearDown(reader.close);
        if (damage) legacy.writeAsBytesSync(utf8.encode('damaged journal'));
        final restricted = damage ? directory.path : legacy.path;
        final mode = FileStat.statSync(restricted).mode & 511;
        expect((await Process.run('chmod', [damage ? '0500' : '0000', restricted])).exitCode, 0);
        try {
          if (damage) {
            final probe = File('${directory.path}/write-probe');
            try {
              probe.createSync();
            } on FileSystemException {
              // This account cannot move a damaged database out of this directory.
            }
            if (probe.existsSync()) {
              markTestSkipped('The account bypasses the directory write restriction');
              return;
            }
          } else {
            try {
              sqlite3.open(legacy.path, mode: OpenMode.readWrite).close();
              markTestSkipped('The account can still open the restricted file');
              return;
            } on SqliteException catch (error) {
              expect(error.resultCode, SqlError.SQLITE_CANTOPEN);
            }
          }
          expect(store.retryDeferredHostChatUsage(), isFalse);
          expect(store.requests(), isEmpty, reason: 'the newer journal must wait');
        } finally {
          expect((await Process.run('chmod', [mode.toRadixString(8), restricted])).exitCode, 0);
        }
        expect(store.retryDeferredHostChatUsage(), isTrue);
        expect(store.requests(), hasLength(damage ? 1 : 2));
        expect(store.retryDeferredHostChatUsage(), isFalse);
        if (damage) {
          final aside = directory.listSync().whereType<File>().singleWhere((f) => f.path.contains('.unreadable-'));
          expect(aside.readAsStringSync(), 'damaged journal');
        }
      }, skip: Platform.isWindows ? 'Uses POSIX filesystem permissions' : false);
    }

    void damageTable(File file, String table) {
      final db = sqlite3.open(file.path);
      final page = db.select("SELECT rootpage FROM sqlite_schema WHERE name=?", [table]).single['rootpage'] as int;
      final size = db.select('PRAGMA page_size').single.values.single as int;
      db.close();
      final handle = file.openSync(mode: FileMode.writeOnlyAppend);
      try {
        handle.setPositionSync((page - 1) * size);
        handle.writeByteSync(0xa5);
      } finally {
        handle.closeSync();
      }
      final probe = sqlite3.open(file.path, mode: OpenMode.readOnly);
      try {
        expect(() => probe.select('SELECT * FROM $table NOT INDEXED'),
            throwsA(isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_CORRUPT)));
        final siblings = probe.select("SELECT name FROM sqlite_schema WHERE type='table' AND name!=?", [table]);
        for (final sibling in siblings) {
          expect(() => probe.select('SELECT * FROM ${sibling['name']} NOT INDEXED'), returnsNormally);
        }
      } finally {
        probe.close();
      }
    }

    for (final obstacle in ['DELETE', 'WAL', 'recovery guard']) {
      test('a readable Host receipt stays unique while recovery waits for $obstacle', () async {
        final first = delivery(), second = delivery(request: 'rpc-2');
        expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: first['id']! as String,
            snapshot: hostSnapshot(first, [hostReceipt(id: 'legacy-one')]), observedAtMs: now), isTrue);
        final host = File('${store.databasePath}.host-usage.sqlite');
        final legacy = File('${store.databasePath}.screen-usage.sqlite');
        host.renameSync(legacy.path);
        expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: second['id']! as String,
            snapshot: hostSnapshot(second, [hostReceipt(id: 'new-two', requestIds: ['rpc-2'])]), observedAtMs: now), isTrue);
        final db = sqlite3.open(legacy.path);
        final mode = obstacle == 'WAL' ? 'wal' : 'delete';
        try {
          db.execute('CREATE TABLE IF NOT EXISTS host_chat_snapshots(archive_id TEXT)');
          expect(db.select('PRAGMA journal_mode=$mode').single.values.single, mode);
        } finally {
          db.close();
        }
        final peer = await Process.start(Platform.resolvedExecutable,
            ['run', 'test/support/idle_journal_reader.dart', legacy.path]);
        final diagnostics = peer.stderr.transform(utf8.decoder).join();
        Database? guard;
        try {
          expect(await peer.stdout.transform(utf8.decoder).transform(const LineSplitter()).first
              .timeout(const Duration(seconds: 20)), 'ready');
          damageTable(legacy, 'host_chat_snapshots');
          if (obstacle == 'recovery guard') {
            guard = sqlite3.open('${legacy.path}.recovery-lock')..execute('BEGIN IMMEDIATE');
          }
          reopen();
          for (var attempt = 0; attempt < 2; attempt++) {
            expect(store.requests().map((row) => row['receipt_id']), ['legacy-one']);
            expect(store.hasPendingHostChatUsage, isTrue);
            store.retryDeferredHostChatUsage();
          }
        } finally {
          guard?.close();
          await peer.stdin.close();
          final status = await peer.exitCode.timeout(const Duration(seconds: 10), onTimeout: () {
            peer.kill(ProcessSignal.sigkill);
            return peer.exitCode;
          });
          expect(status, 0, reason: await diagnostics);
        }
        expect(store.retryDeferredHostChatUsage(), isTrue);
        expect(store.hasPendingHostChatUsage, isFalse);
        expect(store.retryDeferredHostChatUsage(), isFalse);
        reopen();
        expect(store.requests().map((row) => row['receipt_id']), unorderedEquals(['legacy-one', 'new-two']));
      }, skip: Platform.isLinux ? false : 'Observes a real Linux reader handle');
    }

    test('an idle reader postpones isolation but keeps the later Host journal pending', () async {
      final row = delivery(), snapshot = hostSnapshot(row, [hostReceipt(id: 'waiting-for-peer')]);
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: row['id']! as String,
          snapshot: snapshot, observedAtMs: now), isTrue);
      final legacy = File('${store.databasePath}.screen-usage.sqlite');
      final side = sqlite3.open(legacy.path);
      side.execute('CREATE TABLE observed_host_usage(checksum TEXT, archive_id TEXT, delivery_id TEXT, snapshot TEXT, observed_at_ms INTEGER)');
      side.close();
      final existing = legacy.readAsBytesSync();
      final peer = await Process.start(Platform.resolvedExecutable,
          ['run', 'test/support/idle_journal_reader.dart', legacy.path]);
      final diagnostics = peer.stderr.transform(utf8.decoder).join();
      try {
        expect(await peer.stdout.transform(utf8.decoder).transform(const LineSplitter()).first
            .timeout(const Duration(seconds: 20)), 'ready');
        // The peer already completed its SQLite read. Damage the header between owners.
        existing[0] ^= 0xff;
        legacy.writeAsBytesSync(existing, flush: true);
        reopen();
        expect(store.requests(), isEmpty);
        expect(store.hasPendingHostChatUsage, isTrue, reason: 'the legacy reader can release a waiting Host receipt');
      } finally {
        await peer.stdin.close();
        final status = await peer.exitCode.timeout(const Duration(seconds: 10), onTimeout: () {
          peer.kill(ProcessSignal.sigkill);
          return peer.exitCode;
        });
        expect(status, 0, reason: await diagnostics);
      }
      expect(store.retryDeferredHostChatUsage(), isTrue);
      expect(store.requests().map((r) => r['receipt_id']), ['waiting-for-peer']);
      expect(store.hasPendingHostChatUsage, isFalse);
    }, skip: Platform.isLinux ? false : 'Uses a visible Linux reader handle');


    for (final wording in [true, false]) {
      test('a settled background receipt can retire a damaged index (wording: $wording)', () {
        const provider = 'local', model = 'tiny';
        final usage = {'terminal': 'complete', 'output_tokens': 8};
        final String request, table;
        if (wording) {
          table = 'wording_receipts';
          const batch = 'followup:lamp:1';
          request = store.reserveRequest(category: 'followup', batchId: batch, provider: provider, model: model,
              inputTokens: 1, outputTokens: 1)!;
          store.markRequestSent(request);
          store.deferWordingUsage(archiveId: store.archiveId, requestId: request, batchId: batch,
              provider: provider, model: model, usage: usage);
        } else {
          table = 'maintenance_receipts';
          submit('user::shore', 'The lights on the shore came on.');
          final claim = store.nextAgentMaintenance(kind: 'extract', offsetMinutes: 0,
              forceTail: true, estimateTokens: estimate)!;
          final turn = store.beginAgentMaintenance(kind: 'extract', claimId: claim['id']! as String)['id']! as String;
          request = store.reserveAgentMaintenanceRequest(turnId: turn, provider: provider, model: model,
              inputTokens: 1, outputTokens: 1)!;
          store.markRequestSent(request);
          store.deferAgentMaintenanceUsage(archiveId: store.archiveId, requestId: request,
              turnId: turn, provider: provider, model: model, usage: usage);
        }
        final path = '${store.databasePath}.screen-usage.sqlite';
        final db = sqlite3.open(path);
        final page = db.select("SELECT rootpage FROM sqlite_schema WHERE type='index' AND tbl_name=?", [table]).single['rootpage'] as int;
        final size = db.select('PRAGMA page_size').single.values.single as int;
        db.close();
        final file = File(path).openSync(mode: FileMode.writeOnlyAppend);
        try {
          file.setPositionSync((page - 1) * size);
          file.writeByteSync(0xa5);
        } finally {
          file.closeSync();
        }
        reopen();
        expect(store.requests().singleWhere((r) => r['id'] == request)['output_tokens'], 8);
        expect(File(path).existsSync(), isFalse);
        expect(directory.listSync().where((f) => f.path.contains('.screen-usage.sqlite.unreadable-')), isNotEmpty);
      });
    }

    for (final original in [false, true]) {
      test('a mixed journal retires settled Host and screen receipts (original: $original)', () {
        final source = original ? submit('user::question', 'What is on the shore?') : null;
        final first = delivery();
        final req = store.reserveRequest(category: 'chat', provider: 'local', model: 'tiny', inputTokens: 1, outputTokens: 1)!;
        store.markRequestSent(req);
        final mainPath = store.databasePath;
        expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: first['id']! as String,
          snapshot: hostSnapshot(first, [hostReceipt(id: 'from-mixed')]), delivery: first), isTrue);
        final mixed = File('$mainPath.screen-usage.sqlite');
        File('$mainPath.host-usage.sqlite').renameSync(mixed.path);
        if (original) {
          expect(store.deferShownScreenOriginal((
            history: (id: store.archiveId, cutoff: store.archive['history_after_seq']! as int),
            id: 'screen::one', sessionId: store.lightSessionId, characterId: null, hostKey: null,
            words: 'Lights came on by the river.', saidAtUtc: now, offsetMinutes: 0, saw: null, appLabel: null,
          )), isTrue);
          expect(store.deferCompletedChatReply(source: source!, requestId: req, controlRevision: store.archive['control_revision']! as int,
              text: 'Old sentence.', saidAt: DateTime.fromMillisecondsSinceEpoch(now, isUtc: true),
              provider: 'local', model: 'tiny', usage: {'terminal': 'complete', 'output_tokens': 4}), isTrue);
        } else {
          expect(store.deferScreenUsage(archiveId: store.archiveId, requestId: req, provider: 'local', model: 'tiny',
              usage: {'terminal': 'complete', 'output_tokens': 4}), isTrue);
        }
        final side = sqlite3.open(mixed.path);
        final target = original ? "name='completed_chat_replies'" : "type='index' AND tbl_name='receipts'";
        final pages = side.select("SELECT rootpage FROM sqlite_schema WHERE (type='index' AND tbl_name='observed_host_usage') OR ($target)");
        final blockSize = side.select('PRAGMA page_size').single.values.single as int;
        side.close();
        expect(pages, hasLength(2));
        final file = mixed.openSync(mode: FileMode.writeOnlyAppend);
        try {
          for (final row in pages) {
            file.setPositionSync(((row['rootpage'] as int) - 1) * blockSize);
            file.writeByteSync(0xa5);
          }
        } finally {
          file.closeSync();
        }
        for (var i = 0; i < 3; i++) {
          reopen();
          if (original) {
            expect(store.messages().where((r) => r['id'] == 'screen::one'), hasLength(1));
          }
          expect(store.requests().where((r) => r['receipt_id'] == 'from-mixed'), hasLength(1));
          final row = store.requests().singleWhere((r) => r['id'] == req);
          expect(row['terminal'], 'complete');
          expect(row['output_tokens'], 4);
        }
        expect(mixed.existsSync(), isFalse);
        final next = store.reserveRequest(category: 'chat', provider: 'local', model: 'tiny', inputTokens: 1, outputTokens: 1)!;
        store.markRequestSent(next);
        final saved = store.deferScreenUsage(archiveId: store.archiveId, requestId: next, provider: 'local', model: 'tiny',
          usage: {'terminal': 'complete', 'output_tokens': 8});
        expect(saved, isTrue);
        reopen();
        expect(store.requests().singleWhere((r) => r['id'] == next)['output_tokens'], 8);
      });
    }

    for (final original in [true, false]) {
      test('a previous archive cannot hold the replacement archive behind damaged receipts (original: $original)', () {
        final archive = store.archiveId;
        final path = store.databasePath;
        final side = File('$path.screen-usage.sqlite');
        if (original) {
          expect(store.deferShownScreenOriginal((
            history: (id: archive, cutoff: store.archive['history_after_seq']! as int),
            id: 'screen::previous', sessionId: store.lightSessionId, characterId: null, hostKey: null,
            words: 'The lights at the port came on.', saidAtUtc: now, offsetMinutes: 0, saw: null, appLabel: null,
          )), isTrue);
        } else {
          final first = delivery();
          expect(store.deferHostChatUsage(archiveId: archive, deliveryId: first['id']! as String,
              snapshot: hostSnapshot(first, [hostReceipt(id: 'previous')]), delivery: first), isTrue);
          File('$path.host-usage.sqlite').renameSync(side.path);
        }
        final db = sqlite3.open(side.path);
        db.execute('CREATE TABLE host_chat_snapshots(archive_id TEXT)');
        db.close();
        damageTable(side, 'host_chat_snapshots');
        store.close();
        File(path).renameSync('$path.previous');
        open();

        expect(store.archiveId, isNot(archive));
        expect(store.messages(), isEmpty);
        expect(store.requests(), isEmpty);
        expect(side.existsSync(), isFalse);
        final next = delivery(request: 'rpc-new');
        expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: next['id']! as String,
            snapshot: hostSnapshot(next, [hostReceipt(id: 'new', requestIds: ['rpc-new'])]), delivery: next), isTrue);
        reopen();
        expect(store.requests().map((r) => r['receipt_id']), ['new']);
      });
    }

    test('a damaged legacy Host table leaves both readable observation queues reachable', () {
      final first = delivery(), second = delivery(request: 'rpc-2');
      void defer(MemoryRow row, String id) {
        expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: row['id']! as String,
          snapshot: hostSnapshot(row, [hostReceipt(id: id, requestIds: [row['request_id']! as String])]),
          delivery: row), isTrue);
      }
      final regular = File('${store.databasePath}.host-usage.sqlite');
      final mixed = File('${store.databasePath}.screen-usage.sqlite');
      defer(first, 'older');
      regular.renameSync(mixed.path);
      defer(second, 'newer');
      final db = sqlite3.open(mixed.path);
      db.execute('CREATE TABLE host_chat_snapshots(archive_id TEXT)');
      db.close();
      damageTable(mixed, 'host_chat_snapshots');
      store.retryDeferredHostChatUsage();
      expect(store.hostChatDeliveries().map((r) => r['state']), ['settled', 'settled']);
      expect(store.requests(), hasLength(2));
      expect(store.retryDeferredHostChatUsage(), isFalse);
    });

    for (final legacy in [false, true]) {
      for (final target in ['saved journal', 'missing', 'cycle']) {
        test('cold Host replay handles a link to $target (legacy: $legacy)', () {
          final regular = File('${store.databasePath}.host-usage.sqlite');
          final link = Link(legacy ? '${store.databasePath}.screen-usage.sqlite' : regular.path);
          final hasObservation = legacy || target == 'saved journal';
          if (hasObservation) {
            final row = delivery();
            expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: row['id']! as String,
                snapshot: hostSnapshot(row, [hostReceipt()]), delivery: row), isTrue);
          }
          final destination = File('${directory.path}/other.sqlite');
          if (target == 'saved journal') regular.renameSync(destination.path);
          link.createSync(target == 'cycle' ? link.path : destination.path);
          reopen();
          expect(store.requests(), hasLength(hasObservation ? 1 : 0));
          expect(store.hasPendingHostChatUsage, isFalse);
          expect(store.retryDeferredHostChatUsage(), isFalse);
          expect(store.hasPendingHostChatUsage, isFalse);
          expect(link.existsSync(), isTrue);
        }, skip: Platform.isWindows ? 'Requires POSIX symbolic links' : false);
      }
    }

    test('cold transcript recovery keeps a readable Host observation in the mixed journal', () {
      final first = delivery();
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: first['id']! as String,
        snapshot: hostSnapshot(first, [hostReceipt()]), delivery: first), isTrue);
      final path = store.databasePath;
      final mixed = File('$path.screen-usage.sqlite');
      File('$path.host-usage.sqlite').renameSync(mixed.path);
      expect(store.deferShownScreenOriginal((
        history: (id: store.archiveId, cutoff: store.archive['history_after_seq']! as int),
        id: 'screen::damaged', sessionId: store.lightSessionId, characterId: null, hostKey: null,
        words: 'Lights came on by the river.', saidAtUtc: now, offsetMinutes: 0, saw: null, appLabel: null,
      )), isTrue);
      damageTable(mixed, 'shown_screen_lines');
      final cold = CompanionMemoryStore(sqlite3.open(path), nowMilliseconds: () => now);
      try {
        cold.retryDeferredHostChatUsage();
        expect(cold.hostChatDeliveries().single['state'], 'settled');
        expect(cold.requests(), hasLength(1));
        expect(cold.retryDeferredHostChatUsage(), isFalse);
      } finally {
        cold.close();
      }
    });

    test('a screen receipt with a bad checksum cannot strand the newer Host usage journal', () {
      final request = store.reserveRequest(category: 'chat', provider: 'p', model: 'm', inputTokens: 1, outputTokens: 1)!;
      expect(store.deferScreenUsage(archiveId: store.archiveId, requestId: request, provider: 'p', model: 'm',
        usage: {'terminal': 'complete', 'output_tokens': 7}), isTrue);
      final mixed = File('${store.databasePath}.screen-usage.sqlite');
      final db = sqlite3.open(mixed.path);
      db.execute("UPDATE receipts SET checksum='damaged'");
      db.execute('CREATE TABLE host_chat_snapshots(archive_id TEXT)');
      db.close();
      damageTable(mixed, 'host_chat_snapshots');
      final next = delivery();
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: next['id']! as String,
        snapshot: hostSnapshot(next, [hostReceipt(id: 'later-valid')]), delivery: next), isTrue);
      store.retryDeferredHostChatUsage();
      expect(store.requests().where((row) => row['receipt_id'] == 'later-valid'), hasLength(1));
      expect(directory.listSync().where((f) => f.path.contains('.unreadable-')), isNotEmpty);
    });

    for (final table in ['shown_screen_lines', 'completed_chat_replies', 'confirmed_host_replies']) {
      test('an invalid $table receipt does not keep a damaged mixed journal in use', () {
        expect(store.deferShownScreenOriginal((id: 'screen::light', history: (id: store.archiveId, cutoff: 0),
          sessionId: store.lightSessionId, characterId: null, hostKey: null, words: 'The lights came on.', saidAtUtc: now,
          offsetMinutes: 0, saw: null, appLabel: null)), isTrue);
        final side = File('${store.databasePath}.screen-usage.sqlite');
        final db = sqlite3.open(side.path);
        if (table == 'shown_screen_lines') {
          db.execute("UPDATE shown_screen_lines SET checksum='invalid'");
        } else {
          db.execute('DELETE FROM shown_screen_lines');
          db.execute('INSERT INTO $table VALUES(?,?,?,?,?,?,?,?,?)',
              [store.archiveId, 'test-source', 'test-request', 1, 0, 'The lights came on.', now, 0, 'invalid']);
        }
        db.execute('CREATE TABLE host_chat_snapshots(archive_id TEXT)');
        db.close();
        damageTable(side, 'host_chat_snapshots');
        store.retryDeferredHostChatUsage();
        expect(side.existsSync(), isFalse);
        expect(directory.listSync().where((f) => f.path.contains('.unreadable-')), isNotEmpty);
      });
    }

    test('the same notice receipt is saved once when its damaged side table is isolated', () {
      const model = 'deepseek-flash';
      String reserve() {
        final id = store.reserveRequest(category: 'notice', provider: 'deepseek', model: model,
            inputTokens: 1, outputTokens: 1)!;
        store.markRequestSent(id);
        return id;
      }
      final earlier = reserve(), next = reserve();
      final raw = usage(input: 12, read: 0, write: 0, output: 8);
      expect(store.deferNoticeUsage(requestId: earlier, provider: 'deepseek', model: model, usage: raw), isTrue);
      final journal = File('${store.databasePath}.screen-usage.sqlite');
      damageTable(journal, 'notice_receipts');
      expect(store.deferNoticeUsage(requestId: next, provider: 'deepseek', model: model, usage: raw), isTrue);
      expect(store.deferNoticeUsage(requestId: next, provider: 'deepseek', model: model, usage: raw), isTrue);
      final saved = sqlite3.open(journal.path, mode: OpenMode.readOnly);
      try {
        final entries = saved.select('SELECT request_id,model,raw_usage FROM notice_receipts');
        expect(entries, hasLength(1));
        expect([entries.single['request_id'], entries.single['model']], [next, model]);
        expect(jsonDecode(entries.single['raw_usage'] as String), raw);
      } finally {
        saved.close();
      }
      store.retryDeferredScreenUsage();
      final row = store.requests().singleWhere((row) => row['id'] == next);
      expect([row['category'], row['terminal'], row['output_tokens']], ['notice', 'complete', 8]);
    });

    test('a retained screen receipt keeps its journal when a notice write meets damage', () {
      const model = 'deepseek-flash';
      final screen = store.reserveRequest(category: 'chat', provider: 'p', model: 'm',
          inputTokens: 1, outputTokens: 1)!;
      final notice = store.reserveRequest(category: 'notice', provider: 'deepseek', model: model,
          inputTokens: 1, outputTokens: 1)!;
      store.markRequestSent(screen);
      store.markRequestSent(notice);
      expect(store.deferScreenUsage(archiveId: store.archiveId, requestId: screen, provider: 'p', model: 'm',
          usage: {'terminal': 'complete', 'output_tokens': 6}), isTrue);
      final raw = usage(input: 12, read: 0, write: 0, output: 8);
      expect(store.deferNoticeUsage(requestId: 'old-notice', provider: 'deepseek', model: model, usage: raw), isTrue);
      final path = File('${store.databasePath}.screen-usage.sqlite');
      damageTable(path, 'notice_receipts');
      database.execute('PRAGMA query_only=ON');
      try {
        expect(store.deferNoticeUsage(requestId: notice, provider: 'deepseek', model: model, usage: raw), isFalse);
        expect(directory.listSync().where((entry) => entry.path.contains('.unreadable-')), isEmpty);
        final readable = sqlite3.open(path.path, mode: OpenMode.readOnly);
        try {
          final only = readable.select('SELECT request_id,raw_usage FROM receipts').single;
          expect(only['request_id'], screen);
          expect(jsonDecode(only['raw_usage'] as String)['output_tokens'], 6);
        } finally {
          readable.close();
        }
      } finally {
        database.execute('PRAGMA query_only=OFF');
      }
      store.retryDeferredScreenUsage();
      final rows = {for (final row in store.requests()) row['id']: row};
      expect([rows[screen]!['terminal'], rows[screen]!['output_tokens']], ['complete', 6]);
      expect(rows[notice]!['raw_usage'], isNull);
    });

    for (final kind in ['valid', 'bad checksum', 'missing terminal', 'invalid usage semantics', 'valid after invalid']) {
      test('a mixed journal retains only recoverable notice usage: $kind', () {
        const model = 'deepseek-flash';
        final id = store.reserveRequest(category: 'notice', provider: 'deepseek', model: model,
            inputTokens: 1, outputTokens: 1)!;
        store.markRequestSent(id);
        final raw = usage(input: 12, read: 0, write: 0, output: 8);
        if (kind == 'missing terminal' || kind == 'valid after invalid') raw.remove('terminal');
        if (kind == 'invalid usage semantics') raw['usage_semantics'] = false;
        expect(store.deferNoticeUsage(requestId: id, provider: 'deepseek', model: model, usage: raw), isTrue);
        String? sibling;
        if (kind == 'valid after invalid') {
          sibling = store.reserveRequest(category: 'notice', provider: 'deepseek', model: model,
              inputTokens: 1, outputTokens: 1)!;
          store.markRequestSent(sibling);
          expect(store.deferNoticeUsage(requestId: sibling, provider: 'deepseek', model: model,
              usage: usage(input: 3, read: 0, write: 0, output: 2)), isTrue);
        }
        final mixed = File('${store.databasePath}.screen-usage.sqlite');
        final db = sqlite3.open(mixed.path);
        db.execute('CREATE TABLE host_chat_snapshots(archive_id TEXT)');
        if (kind == 'bad checksum') {
          db.execute("UPDATE notice_receipts SET checksum='incomplete' WHERE request_id=?", [id]);
        }
        db.close();
        damageTable(mixed, 'host_chat_snapshots');
        store.retryDeferredHostChatUsage();
        expect(mixed.existsSync(), kind == 'valid' || sibling != null);
        final cold = CompanionMemoryStore(sqlite3.open(store.databasePath), nowMilliseconds: () => now);
        try {
          final row = cold.requests().singleWhere((row) => row['id'] == id);
          if (kind == 'valid') {
            expect([row['category'], row['terminal'], row['output_tokens']], ['notice', 'complete', 8]);
          } else {
            expect(row['raw_usage'], isNull);
          }
          if (sibling != null) {
            final other = cold.requests().singleWhere((row) => row['id'] == sibling);
            expect([other['category'], other['terminal'], other['output_tokens']], ['notice', 'complete', 2]);
          }
        } finally {
          cold.close();
        }
      });
    }

    for (final table in ['receipts', 'confirmed_receipts', 'unsent_receipts']) {
      test('Host recovery keeps the last readable $table row in a mixed journal', () {
        final id = store.reserveRequest(category: 'chat', provider: 'p', model: 'm', inputTokens: 1, outputTokens: 1)!;
        final unsent = table == 'unsent_receipts';
        if (!unsent) {
          store.markRequestUncertain(id);
        }
        final raw = {'terminal': unsent ? 'not_sent' : 'complete', 'output_tokens': unsent ? 0 : 7};
        expect(store.deferScreenUsage(archiveId: store.archiveId, requestId: id, provider: 'p', model: 'm',
          usage: raw, observedSentAtMs: table == 'confirmed_receipts' ? now : null, notSent: unsent), isTrue);
        final mixed = File('${store.databasePath}.screen-usage.sqlite');
        final db = sqlite3.open(mixed.path);
        if (table != 'receipts') {
          db.execute('DELETE FROM receipts');
        }
        db.execute('CREATE TABLE host_chat_snapshots(archive_id TEXT)');
        db.close();
        damageTable(mixed, 'host_chat_snapshots');
        store.retryDeferredHostChatUsage();
        store.retryDeferredScreenUsage();
        final row = store.requests().single;
        expect(row['raw_usage'], raw);
        if (table == 'confirmed_receipts') {
          expect(row['sent_at_ms'], now);
        }
        if (unsent) {
          expect(row['state'], 'released');
        }
      });
    }

    for (final route in ['wording', 'maintenance', 'unsent maintenance']) {
      test('Host recovery leaves the pending $route receipt for its ordinary cold replay', () {
        final host = delivery();
        expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: host['id']! as String,
          snapshot: hostSnapshot(host, [hostReceipt(id: 'before-reopen')]), delivery: host), isTrue);
        final mixed = File('${store.databasePath}.screen-usage.sqlite');
        File('${store.databasePath}.host-usage.sqlite').renameSync(mixed.path);
        final unsent = route == 'unsent maintenance';
        final raw = {'terminal': unsent ? 'preflight_error' : 'complete', 'output_tokens': unsent ? 0 : 8};
        late String id;
        if (route == 'wording') {
          const batchId = 'followup:fixture:1';
          id = store.reserveRequest(category: 'followup', batchId: batchId, provider: 'p', model: 'm',
            inputTokens: 1, outputTokens: 1)!;
          store.markRequestSent(id);
          store.deferWordingUsage(archiveId: store.archiveId, requestId: id, batchId: batchId,
            provider: 'p', model: 'm', usage: raw);
        } else {
          submit('river', 'I walked along the river today.');
          final claim = store.nextAgentMaintenance(kind: 'extract', offsetMinutes: 0, forceTail: true,
            estimateTokens: estimate)!;
          final turn = store.beginAgentMaintenance(kind: 'extract', claimId: claim['id']! as String)['id']! as String;
          id = store.reserveAgentMaintenanceRequest(turnId: turn, provider: 'p', model: 'm',
            inputTokens: 1, outputTokens: 1)!;
          if (unsent) {
            store.markRequestUncertain(id);
          } else {
            store.markRequestSent(id);
          }
          store.deferAgentMaintenanceUsage(archiveId: store.archiveId, requestId: id, turnId: turn,
            provider: 'p', model: 'm', usage: raw, notSent: unsent);
        }
        final db = sqlite3.open(mixed.path);
        db.execute('CREATE TABLE host_chat_snapshots(archive_id TEXT)');
        db.close();
        damageTable(mixed, 'host_chat_snapshots');
        expect(store.requests().where((row) => row['receipt_id'] == 'before-reopen'), isEmpty);
        store.retryDeferredHostChatUsage();
        expect(store.requests().where((row) => row['receipt_id'] == 'before-reopen'), hasLength(1));
        expect(store.requests().singleWhere((row) => row['id'] == id)['raw_usage'], isNull);
        final saved = sqlite3.open(mixed.path, mode: OpenMode.readOnly);
        try {
          final table = route == 'wording' ? 'wording_receipts' : unsent ? 'maintenance_unsent_receipts' : 'maintenance_receipts';
          final pending = saved.select('SELECT raw_usage FROM $table WHERE request_id=?', [id]).single;
          expect(jsonDecode(pending['raw_usage'] as String), raw);
        } finally {
          saved.close();
        }
        reopen();
        expect(store.requests().where((row) => row['receipt_id'] == 'before-reopen'), hasLength(1));
        final row = store.requests().singleWhere((row) => row['id'] == id);
        expect(row['raw_usage'], raw);
        expect(row['state'], unsent ? 'released' : 'finished');
      });
    }

    test('an open main archive waits for Host observations hidden by directory permissions', () async {
      database.select('PRAGMA journal_mode=WAL');
      final first = delivery(), second = delivery(request: 'rpc-2');
      MemoryRow snapshot(MemoryRow row, String id) =>
          hostSnapshot(row, [hostReceipt(id: id, requestIds: [row['request_id']! as String])]);
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: first['id']! as String,
          snapshot: snapshot(first, 'older'), delivery: first), isTrue);
      final legacy = File('${store.databasePath}.screen-usage.sqlite');
      File('${store.databasePath}.host-usage.sqlite').renameSync(legacy.path);
      final mode = directory.statSync().mode & 511;
      expect((await Process.run('chmod', ['0000', directory.path])).exitCode, 0);
      try {
        if (legacy.existsSync()) {
          markTestSkipped('The account can traverse the restricted directory');
          return;
        }
        expect(() => legacy.openSync(), throwsA(isA<PathAccessException>()));
        expect(store.retainObservedHostChatUsage(second, snapshot(second, 'newer'), now), isNull);
        expect(store.requests(), isEmpty);
      } finally {
        expect((await Process.run('chmod', [mode.toRadixString(8), directory.path])).exitCode, 0);
      }
      expect(store.retryDeferredHostChatUsage(), isTrue);
      expect(store.requests().map((row) => row['receipt_id']), unorderedEquals(['older', 'newer']));
    }, skip: Platform.isWindows ? 'Uses POSIX filesystem permissions' : false);

    test('a read-only archive directory still saves Host usage to an open journal', () async {
      final row = delivery(), observed = now;
      final snapshot = hostSnapshot(row, [hostReceipt()]);
      final path = '${store.databasePath}.host-usage.sqlite';
      final journal = sqlite3.open(path);
      final mode = FileStat.statSync(directory.path).mode & 511;
      try {
        // Pin a writable WAL while the primary can no longer create its rollback journal.
        journal.select('PRAGMA journal_mode=WAL');
        journal.execute('CREATE TABLE probe(value INTEGER)');
        expect((await Process.run('chmod', ['0555', directory.path])).exitCode, 0);
        try {
          store.importHostChatUsage(deliveryId: row['id']! as String, snapshot: snapshot, observedAtMs: observed);
          markTestSkipped('The account bypasses the directory write restriction');
          return;
        } on SqliteException catch (error) {
          expect(error.resultCode, SqlError.SQLITE_READONLY);
        }
        final peer = sqlite3.open(path);
        try {
          peer.execute('INSERT INTO probe VALUES(1)');
        } finally {
          peer.close();
        }
        expect(store.retainObservedHostChatUsage(row, snapshot, observed), isFalse);
        final saved = journal.select('SELECT delivery_id,observed_at_ms FROM observed_host_usage').single;
        expect([saved['delivery_id'], saved['observed_at_ms']], [row['id'], observed]);
      } finally {
        await Process.run('chmod', [mode.toRadixString(8), directory.path]);
        journal.close();
      }
      now += 60000;
      reopen();
      final saved = store.requests().single;
      expect([saved['delivery_ids'], saved['observed_at_ms']], [[row['id']], observed]);
      expect(store.pendingHostChatDeliveries('host-a'), isEmpty);
    }, skip: Platform.isWindows ? 'Uses POSIX directory permissions' : false);

    test('a full fallback journal retains the observed Host snapshot for retry', () {
      final seed = delivery(request: 'empty'), incoming = delivery();
      expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: seed['id']! as String,
          snapshot: hostSnapshot(seed, [], gaps: const ['no-call-observed']), delivery: seed), isTrue);
      store.retryDeferredHostChatUsage();
      final observed = now, receipt = hostReceipt(id: 'waiting');
      final snapshot = hostSnapshot(incoming, [receipt]);
      final side = sqlite3.open('${store.databasePath}.host-usage.sqlite');
      addTearDown(side.close);
      // The next automatic rowid exceeds SQLite's signed range. The fallback
      // opens a separate connection and receives a real SQLITE_FULL on INSERT.
      side.execute('''
        CREATE TABLE saturated(id INTEGER PRIMARY KEY AUTOINCREMENT);
        INSERT INTO saturated VALUES(9223372036854775807);
        CREATE TRIGGER no_space BEFORE INSERT ON observed_host_usage BEGIN
          INSERT INTO saturated VALUES(NULL);
        END;
      ''');
      expect(() => side.execute('INSERT INTO saturated VALUES(NULL)'),
          throwsA(isA<SqliteException>().having((e) => e.resultCode, 'SQLite code', SqlError.SQLITE_FULL)));
      final writer = sqlite3.open(store.databasePath);
      try {
        writer.execute('BEGIN IMMEDIATE');
        expect(store.retainObservedHostChatUsage(incoming, snapshot, observed), isNull);
        expect(store.requests(), isEmpty);
        side.execute('DROP TRIGGER no_space');
        expect(store.retainObservedHostChatUsage(incoming, snapshot, observed), isFalse);
        expect(side.select('SELECT observed_at_ms FROM observed_host_usage').single['observed_at_ms'], observed);
      } finally {
        writer.close();
      }
      now += 60000;
      reopen();
      store.retryDeferredHostChatUsage();
      final saved = store.requests().single;
      expect([saved['receipt_id'], saved['observed_at_ms'], saved['raw_usage']], ['waiting', observed, receipt['usage']]);
      expect(store.retryDeferredHostChatUsage(), isFalse);
    });

    for (final link in [false, true]) {
      test('an unopenable journal retains both Host observations after main unlocks (link: $link)', () {
        final a = delivery();
        final b = delivery(request: 'rpc-2');
        final path = store.databasePath;
        if (link) {
          final target = Directory('${directory.path}/journal-dir')..createSync();
          Link('$path.host-usage.sqlite').createSync(target.path);
        } else {
          Directory('$path.host-usage.sqlite').createSync();
        }
        final main = sqlite3.open(path);
        try {
          database.execute('PRAGMA busy_timeout=0');
          main.execute('BEGIN IMMEDIATE');
          final seenFirst = hostSnapshot(a, [hostReceipt(id: 'first')]);
          expect(store.deferHostChatUsage(archiveId: store.archiveId, deliveryId: a['id'] as String,
              snapshot: seenFirst, observedAtMs: now, delivery: a), isFalse);
          expect(store.retainObservedHostChatUsage(a, seenFirst, now), isNull);
          expect(store.requests(), isEmpty);
          main.execute('COMMIT');
          final seen = hostSnapshot(b, [hostReceipt(id: 'second', requestIds: ['rpc-2'])]);
          expect(store.retainObservedHostChatUsage(b, seen, now + 1), isTrue);
          reopen();
          expect({for (final row in store.requests()) row['receipt_id']: row['observed_at_ms']},
              {'first': now, 'second': now + 1});
          expect(store.pendingHostChatDeliveries('host-a'), isEmpty);
        } finally {
          main.close();
        }
      }, skip: link && Platform.isWindows ? 'Uses POSIX directory symlinks' : false);
    }

    for (final lockJournal in [false, true]) {
      test('a full main archive retains Host usage with the journal locked: $lockJournal', () {
        final first = delivery(), journal = sqlite3.open('${store.databasePath}.host-usage.sqlite');
        final snapshot = hostSnapshot(first, [hostReceipt(id: 'before-full')]);
        journal.select('PRAGMA journal_mode=WAL');
        database.execute('PRAGMA busy_timeout=0');
        database.execute('CREATE TABLE full_pages(payload BLOB NOT NULL)');
        database.execute('''CREATE TEMP TRIGGER exhaust_primary BEFORE INSERT ON memory_host_chat_receipts
          BEGIN INSERT INTO full_pages VALUES(zeroblob(1048576)); END''');
        final pages = database.select('PRAGMA page_count').single.values.single;
        database.execute('PRAGMA max_page_count=$pages');
        if (lockJournal) journal.execute('BEGIN IMMEDIATE');
        try {
          expect(
            () => store.importHostChatUsage(deliveryId: first['id']! as String, snapshot: snapshot, observedAtMs: now),
            throwsA(isA<SqliteException>().having((e) => e.resultCode, 'primary SQLite code', SqlError.SQLITE_FULL)),
          );
          expect(store.retainObservedHostChatUsage(first, snapshot, now), lockJournal ? isNull : isFalse);
          expect(store.requests(), isEmpty);
          if (lockJournal) journal.execute('COMMIT');
          database.execute('DROP TRIGGER exhaust_primary');
          database.execute('PRAGMA max_page_count=2147483646');
          expect(store.retryDeferredHostChatUsage(), isTrue);
          expect(store.requests().single['receipt_id'], 'before-full');
          expect(store.requests().single['observed_at_ms'], now);
        } finally {
          if (!journal.autocommit) journal.execute('ROLLBACK');
          journal.close();
          database.execute('DROP TRIGGER IF EXISTS exhaust_primary');
          database.execute('PRAGMA max_page_count=2147483646');
        }
      });
    }

    test('an existing sibling observes a retired owner parking the only Host read', () async {
      final first = delivery();
      final path = store.databasePath;
      final sibling = CompanionMemoryStore(sqlite3.open(path), nowMilliseconds: () => now);
      final main = sqlite3.open(path), side = sqlite3.open('$path.host-usage.sqlite');
      addTearDown(sibling.close);
      bool closed = false;
      try {
        expect(sibling.hasPendingHostChatUsage, isFalse);
        main.execute('BEGIN IMMEDIATE');
        side.execute('BEGIN EXCLUSIVE');
        expect(store.retainObservedHostChatUsage(
          first, hostSnapshot(first, [hostReceipt(id: 'only-observation')]), now,
        ), isNull);
        expect(sibling.hasPendingHostChatUsage, isTrue);
        store.close();
        closed = true;
        main.execute('COMMIT');
        side.execute('COMMIT');
        final clock = Stopwatch()..start();
        while (sibling.hasUnwrittenHostChatUsage && clock.elapsed < const Duration(seconds: 5)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(side.select('SELECT delivery_id FROM observed_host_usage').single['delivery_id'], first['id']);
        expect(sibling.requests(), isEmpty);
        expect(sibling.hasPendingHostChatUsage, isTrue, reason: 'the live sibling can still schedule its room refresh');
      } finally {
        if (!main.autocommit) main.execute('ROLLBACK');
        if (!side.autocommit) side.execute('ROLLBACK');
        main.close();
        side.close();
        if (closed) open();
      }
    });

    test('a temporarily uninitialized archive cannot consume a parked Host observation', () => fakeAsync((time) {
      final first = delivery(), path = store.databasePath, archive = store.archiveId;
      final main = sqlite3.open(path), side = sqlite3.open('$path.host-usage.sqlite');
      database.execute('PRAGMA busy_timeout=0');
      main.execute('BEGIN IMMEDIATE');
      side.execute('BEGIN EXCLUSIVE');
      final saved = Directory('${directory.path}/previous')..createSync();
      void moveFiles(Directory from, Directory to) {
        for (final file in from.listSync().whereType<File>()) {
          file.renameSync('${to.path}/${file.uri.pathSegments.last}');
        }
      }
      try {
        expect(store.retainObservedHostChatUsage(first, hostSnapshot(first, [hostReceipt()]), now), isNull);
        store.close();
        main.execute('COMMIT');
        side.execute('COMMIT');
      } finally {
        main.close();
        side.close();
      }
      try {
        moveFiles(directory, saved);
        final unopened = sqlite3.open(path);
        unopened.execute('CREATE TABLE memory_archive(singleton INTEGER PRIMARY KEY, id TEXT)');
        unopened.close();
        time.elapse(const Duration(seconds: 1));
        expect(File('$path.host-usage.sqlite').existsSync(), isFalse);
        File(path).deleteSync();
        moveFiles(saved, directory);
        final journal = sqlite3.open('$path.host-usage.sqlite', mode: OpenMode.readOnly);
        try {
          List<List<Object?>> parked() => journal.select(
              "SELECT 1 FROM sqlite_schema WHERE name='observed_host_usage'").isEmpty
              ? []
              : journal.select('SELECT archive_id,delivery_id FROM observed_host_usage')
                  .map((row) => row.values).toList();
          expect(parked(), isEmpty);
          time.elapse(const Duration(seconds: 14));
          expect(parked(), isEmpty);
          time.elapse(const Duration(seconds: 1));
          expect(parked(), [[archive, first['id']]]);
        } finally {
          journal.close();
        }
      } finally {
        if (saved.listSync().isNotEmpty) {
          final temporary = File(path);
          if (temporary.existsSync()) temporary.deleteSync();
          moveFiles(saved, directory);
        }
        open();
      }
    }));

    test('a parked Host observation cannot enter a replacement archive at the same path', () => fakeAsync((time) {
      final first = delivery(), path = store.databasePath, oldArchive = store.archiveId;
      final main = sqlite3.open(path), side = sqlite3.open('$path.host-usage.sqlite');
      database.execute('PRAGMA busy_timeout=0');
      main.execute('BEGIN IMMEDIATE');
      side.execute('BEGIN EXCLUSIVE');
      try {
        expect(store.retainObservedHostChatUsage(first, hostSnapshot(first, [hostReceipt()]), now), isNull);
        store.close();
        main.execute('COMMIT');
        side.execute('COMMIT');
      } finally {
        main.close();
        side.close();
      }
      final saved = Directory('${directory.path}/previous')..createSync();
      for (final file in directory.listSync().whereType<File>()) {
        file.renameSync('${saved.path}/${file.uri.pathSegments.last}');
      }
      open();
      expect(store.archiveId, isNot(oldArchive));
      time.elapse(const Duration(seconds: 1));
      expect(store.requests(), isEmpty);
      expect(File('$path.host-usage.sqlite').existsSync(), isFalse);
      store.close();
      final replacement = Directory('${directory.path}/replacement')..createSync();
      for (final file in directory.listSync().whereType<File>()) {
        file.renameSync('${replacement.path}/${file.uri.pathSegments.last}');
      }
      for (final file in saved.listSync().whereType<File>()) {
        file.renameSync('${directory.path}/${file.uri.pathSegments.last}');
      }
      final journal = sqlite3.open('$path.host-usage.sqlite', mode: OpenMode.readOnly);
      try {
        List<(Object?, Object?)> committed() {
          if (journal.select("SELECT 1 FROM sqlite_schema WHERE name='observed_host_usage'").isEmpty) {
            return [];
          }
          return [for (final row in journal.select('SELECT archive_id,delivery_id FROM observed_host_usage'))
            (row['archive_id'], row['delivery_id'])];
        }
        expect(committed(), isEmpty);
        time.elapse(const Duration(seconds: 15));
        expect(committed(), [(oldArchive, first['id'])]);
      } finally {
        journal.close();
        open();
      }
    }));

    test('a closed store journals the original Host observation when the local files recover', () async {
      final first = delivery();
      final path = store.databasePath, archive = store.archiveId;
      final observed = hostSnapshot(first, [hostReceipt()]);
      final main = sqlite3.open(path), side = sqlite3.open('$path.host-usage.sqlite');
      database.execute('PRAGMA busy_timeout=0');
      main.execute('BEGIN IMMEDIATE');
      side.execute('BEGIN EXCLUSIVE');
      var closed = false;
      try {
        expect(store.retainObservedHostChatUsage(first, observed, now), isNull);
        store.close();
        closed = true;
        main.execute('COMMIT');
        side.execute('COMMIT');
        final clock = Stopwatch()..start();
        bool durable() =>
            side.select("SELECT 1 FROM sqlite_schema WHERE name='observed_host_usage'").isNotEmpty &&
            side.select('SELECT 1 FROM observed_host_usage WHERE archive_id=? AND delivery_id=?',
                [archive, first['id']]).isNotEmpty;
        while (!durable() && clock.elapsed < const Duration(seconds: 5)) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        expect(durable(), isTrue, reason: 'the owner is closed and there is no new bridge or database reader');
      } finally {
        if (!main.autocommit) main.execute('ROLLBACK');
        if (!side.autocommit) side.execute('ROLLBACK');
        main.close();
        side.close();
        if (closed) open();
      }
      expect(store.requests().single['delivery_ids'], [first['id']]);
    });

    for (final recovery in ['local retry', 'reopen', 'next observation']) {
      test('Host usage outlives a caller that stopped retrying both locked files: $recovery', () {
        final first = delivery();
        final second = delivery(request: 'rpc-2');
        final receipt = hostReceipt(requestIds: ['rpc-1', 'rpc-2']);
        final earlier = hostSnapshot(first, [receipt]);
        final main = sqlite3.open(store.databasePath), side = sqlite3.open('${store.databasePath}.host-usage.sqlite');
        addTearDown(main.close);
        addTearDown(side.close);
        database.execute('PRAGMA busy_timeout=0');
        main.execute('BEGIN IMMEDIATE');
        side.execute('BEGIN EXCLUSIVE');
        try {
          for (var attempt = 0; attempt < 15; attempt++) {
            expect(store.retainObservedHostChatUsage(first, earlier, now), isNull);
          }
        } finally {
          main.execute('COMMIT');
          side.execute('COMMIT');
        }
        earlier['receipts'] = [];
        if (recovery == 'reopen') {
          reopen();
        } else if (recovery == 'next observation') {
          expect(store.retainObservedHostChatUsage(second, hostSnapshot(second, [receipt]), now - 20), isTrue);
        } else {
          expect(store.retryDeferredHostChatUsage(), isTrue);
          expect(store.retryDeferredHostChatUsage(), isFalse);
        }
        final row = store.requests().single;
        expect(row['observed_at_ms'], now);
        expect(row['delivery_ids'], unorderedEquals([first['id'], if (recovery == 'next observation') second['id']]));
        expect(row['output_tokens'], 37);
        reopen();
        expect(store.requests(), [row]);
      });
    }

    for (final keepOne in [false, true]) {
      test('reconnect reads ${keepOne ? 'one old' : 'no'} pending root without visiting settled history', () {
        final wanted = [if (keepOne) delivery()];
        int pages() =>
            database.status(StatusParameter.cacheHit).current + database.status(StatusParameter.cacheMiss).current;
        int readQueue() {
          final start = pages();
          final rows = store.pendingHostChatDeliveries('host-a');
          final reads = pages() - start;
          expect(rows, wanted);
          return reads;
        }

        final small = readQueue();
        for (var i = 0; i < 256; i++) {
          now++;
          settle(delivery(request: 'closed-$i'));
          delivery(host: 'host-b', request: 'open-$i');
        }
        expect(readQueue(), lessThanOrEqualTo(small + 12));
      });
    }

    test('reconnect keeps host, all open states, observation time and ID after cold open', () {
      forcedIds.addAll(['z-first', 'a-running', 'b-unknown', 'c-other']);
      final first = delivery();
      now--;
      final running = delivery(request: 'running');
      now++;
      final unknown = delivery(request: 'unknown');
      final other = delivery(host: 'host-b');
      store.importHostChatUsage(
        deliveryId: running['id'] as String,
        snapshot: hostSnapshot(running, [], state: 'running', revision: 4),
      );
      store.importHostChatUsage(deliveryId: unknown['id'] as String, snapshot: unknownHostSnapshot(unknown));
      final rows = store.pendingHostChatDeliveries('host-a');
      expect(rows.map((row) => row['id']), [running['id'], unknown['id'], first['id']]);
      expect(rows.map((row) => row['state']), ['running', 'unknown', 'pending']);
      settle(running);
      reopen();
      expect(store.pendingHostChatDeliveries('host-a').map((row) => row['id']), [unknown['id'], first['id']]);
      expect(store.pendingHostChatDeliveries('host-b'), [other]);
    });

    test('a body-free delivery survives restart without inventing one charged request', () {
      final first = delivery();
      expect(first['state'], 'pending');
      expect(store.requests(), isEmpty);
      now += 500;
      expect(delivery(), first, reason: 'idempotent delivery keeps its original observation and binding');
      reopen();
      expect(store.pendingHostChatDeliveries('host-a'), [first]);
      expect(store.pendingHostChatDeliveries('host-b'), isEmpty);
      expect(
        () => store.rememberHostChatDelivery(
          hostKey: 'host-a',
          instanceId: 'instance-a',
          sessionId: 'session-a',
          requestId: 'rpc-1',
          archiveId: store.archive['id'] as String,
          controlRevision: 1,
          historyAfterSeq: 0,
          observedAt: now,
        ),
        throwsA(isA<DshRemoteException>()),
      );
      expect(store.requests(), isEmpty);
      expect(database.select('PRAGMA user_version').single['user_version'], 25);
    });

    test('v3 upgrade preserves sources and existing once-only local receipts', () {
      submit('u1', 'the original local text');
      final request = reserve(category: 'chat')!;
      store.markRequestSent(request);
      store.recordUsage(request, usage(input: 2, read: 0, write: 0, output: 1));
      store.finishRequest(request, terminal: 'complete');
      final before = store.requests(), originalArchive = store.archive;
      restoreOldMemorySchema(database, 3);
      reopen();
      expect(store.requests(), before);
      expect(store.archive, originalArchive);
      expect(store.messages().single['text'], 'the original local text');
      expect(store.pendingHostChatDeliveries('host-a'), isEmpty);
      expect(delivery()['state'], 'pending');
    });

    test('settled coverage with no retained receipt remains visibly unknown instead of becoming zero fees', () {
      final owner = delivery();
      store.importHostChatUsage(
        deliveryId: owner['id'] as String,
        snapshot: hostSnapshot(owner, [], gaps: const ['no-call-observed']),
      );
      expect(store.requests(), isEmpty);
      expect(store.pendingHostChatDeliveries('host-a'), isEmpty);
      final coverage = store.hostChatDeliveries().single;
      expect(coverage['state'], 'settled');
      expect(coverage['receipt_ids'], isEmpty);
      expect(
        coverage['snapshot_metadata'],
        allOf(
          containsPair('complete', false),
          containsPair('physicalRequests', null),
          containsPair('gaps', ['no-call-observed']),
        ),
      );
      reopen();
      expect(store.hostChatDeliveries(), [coverage]);
    });

    test('one prompt with two physical fetches keeps two exact raw receipts and no auxiliary reservation', () {
      final owner = delivery();
      final first = hostReceipt(
        id: 'physical-1',
        raw: usage(input: 100, read: 25, write: 0, output: 37, complete: false),
      );
      final second = hostReceipt(
        id: 'physical-2',
        call: 'call-2',
        revision: 3,
        raw: usage(input: 7, read: 0, write: 0, output: 5),
      );
      final snapshot = {
        ...hostSnapshot(owner, [first, second]),
        'prompt': 'not retained',
        'binding': {...(hostSnapshot(owner, [])['binding'] as Map), 'responseBody': 'not retained'},
      };
      expect(store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: snapshot), isTrue);
      expect(store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: snapshot), isFalse);
      reopen();
      final rows = store.requests();
      expect(rows, hasLength(2));
      expect(rows.map((row) => row['receipt_id']), ['physical-1', 'physical-2']);
      expect(rows.map((row) => row['output_tokens']), [37, 5]);
      expect(rows.first['raw_usage'], first['usage']);
      expect(rows.first['complete'], isFalse, reason: 'final cumulative counters survive a missing message_stop');
      expect(rows.first['input_uncached'], 100, reason: 'start input=999 is never added to final input');
      expect(rows.first['estimated_cny'], closeTo((100 * 2 + 25 * .04 + 37 * 8) / 1000000, 1e-12));
      for (final row in rows) {
        expect(row['origin'], 'host-chat');
        expect(row['category'], 'chat');
        expect(row['physical_requests'], 1);
        expect(row['reserved_input'], isNull);
        expect(row['reserved_output'], isNull);
        expect(row['sent_at_ms'], isNull);
        expect(row['host_dispatch_at_ms'], 900000);
      }
      expect(store.pendingHostChatDeliveries('host-a'), isEmpty);
      expect(
        database.select('SELECT snapshot_metadata FROM memory_host_chat_deliveries').single['snapshot_metadata'],
        isNot(contains('not retained')),
      );
      expect(reserve(), isNotNull, reason: 'ordinary chat does not spend extraction budgets');
    });

    test('same-turn roots share one global physical receipt instead of charging it twice', () {
      final first = delivery(), second = delivery(request: 'rpc-2');
      final receipt = hostReceipt(requestIds: const ['rpc-1', 'rpc-2']);
      expect(
        store.importHostChatUsage(deliveryId: first['id'] as String, snapshot: hostSnapshot(first, [receipt])),
        isTrue,
      );
      expect(
        store.importHostChatUsage(deliveryId: second['id'] as String, snapshot: hostSnapshot(second, [receipt])),
        isTrue,
      );
      expect(store.requests(), hasLength(1));
      expect(store.requests().single['delivery_ids'], unorderedEquals([first['id'], second['id']]));
      expect(
        store.importHostChatUsage(deliveryId: second['id'] as String, snapshot: hostSnapshot(second, [receipt])),
        isFalse,
      );
      final otherHost = delivery(host: 'host-b');
      store.importHostChatUsage(deliveryId: otherHost['id'] as String, snapshot: hostSnapshot(otherHost, [receipt]));
      expect(store.requests(), hasLength(2), reason: 'a distinct host is a distinct receipt identity');
      final otherInstance = delivery(instance: 'instance-b');
      store.importHostChatUsage(
        deliveryId: otherInstance['id'] as String,
        snapshot: hostSnapshot(otherInstance, [receipt]),
      );
      expect(store.requests(), hasLength(3), reason: 'a restarted bridge has a new receipt namespace');
    });

    test('a globally identified receipt cannot be relabelled onto a different session', () {
      final first = delivery(), otherSession = delivery(session: 'session-b', request: 'rpc-2');
      final receipt = hostReceipt(requestIds: const ['rpc-1', 'rpc-2']);
      store.importHostChatUsage(deliveryId: first['id'] as String, snapshot: hostSnapshot(first, [receipt]));
      expect(
        () => store.importHostChatUsage(
          deliveryId: otherSession['id'] as String,
          snapshot: hostSnapshot(otherSession, [receipt]),
        ),
        throwsA(isA<DshRemoteException>()),
      );
      expect(store.requests().single['delivery_ids'], [first['id']]);
      expect(store.pendingHostChatDeliveries('host-a'), [otherSession]);
    });

    test('active revisions replace one receipt, older snapshots do not overwrite and finished cannot change', () {
      final owner = delivery();
      final startOnly = {...usage(complete: false), 'final_usage': null, 'final_event': null, 'stop_reason': null};
      final active = hostReceipt(revision: 2, phase: 'active', raw: startOnly);
      final initial = hostSnapshot(owner, [active], revision: 2, state: 'running');
      store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: initial);
      expect(store.requests().single['output_tokens'], isNull);
      expect(store.requests().single['raw_usage'], startOnly);
      final finalReceipt = hostReceipt(
        revision: 4,
        raw: usage(input: 9, read: 3, write: 0, output: 8, complete: false),
      );
      final settled = hostSnapshot(owner, [finalReceipt], revision: 5);
      store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: settled);
      final finished = store.requests().single;
      expect(finished['output_tokens'], 8);
      expect(finished['complete'], isFalse);
      expect(store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: initial), isFalse);
      expect(store.requests().single, finished);
      final changedSameRevision = hostReceipt(revision: 4, raw: usage(input: 9, read: 3, write: 0, output: 9));
      expect(
        () => store.importHostChatUsage(
          deliveryId: owner['id'] as String,
          snapshot: hostSnapshot(owner, [changedSameRevision], revision: 6),
        ),
        throwsA(isA<DshRemoteException>()),
      );
      expect(
        () => store.importHostChatUsage(
          deliveryId: owner['id'] as String,
          snapshot: hostSnapshot(owner, [hostReceipt(revision: 5)], revision: 6),
        ),
        throwsA(isA<DshRemoteException>()),
      );
      expect(store.requests().single, finished);
    });

    test('an unknown revision-zero coverage gap preserves old receipt evidence and the original instance', () {
      final owner = delivery();
      final raw = usage(input: 9, read: 3, write: 0, output: 8, complete: false);
      final active = hostReceipt(revision: 4, phase: 'active', raw: raw);
      final known = hostSnapshot(owner, [active], revision: 5, state: 'running');
      store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: known);
      final rows = store.requests();
      final unknown = unknownHostSnapshot(owner, instanceId: 'next-instance', gap: 'instance-changed');
      expect(store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: unknown), isTrue);
      expect(store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: unknown), isFalse);
      reopen();
      final pending = store.pendingHostChatDeliveries('host-a').single;
      expect(pending['instance_id'], 'instance-a');
      expect(pending['unknown_instance_id'], 'next-instance');
      expect(pending['state'], 'unknown');
      expect(pending['snapshot_revision'], 5);
      expect(pending['unknown_gaps'], ['instance-changed']);
      expect(store.requests(), rows);
      expect(store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: known), isFalse);
      expect(
        store.pendingHostChatDeliveries('host-a').single['state'],
        'unknown',
        reason: 'an equivalent old reply does not erase a later coverage gap',
      );
    });

    test('a late unknown response cannot requeue a settled Host delivery', () {
      final owner = delivery();
      final id = owner['id'] as String;
      final settled = hostSnapshot(owner, [hostReceipt()], revision: 5);
      expect(store.importHostChatUsage(deliveryId: id, snapshot: settled), isTrue);
      final coverage = store.hostChatDeliveries().single;
      final receipts = store.requests();
      for (final late in [
        unknownHostSnapshot(owner),
        unknownHostSnapshot(owner, instanceId: 'next-instance', gap: 'instance-changed'),
      ]) {
        expect(store.importHostChatUsage(deliveryId: id, snapshot: late), isFalse);
        reopen();
        expect(store.hostChatDeliveries().single, coverage);
        expect(store.pendingHostChatDeliveries('host-a'), isEmpty);
        expect(store.requests(), receipts);
      }
    });

    test('a repeated settled snapshot restores a previously requeued delivery', () {
      final owner = delivery();
      final id = owner['id'] as String;
      final settled = hostSnapshot(owner, [hostReceipt()], revision: 5);
      store.importHostChatUsage(deliveryId: id, snapshot: settled);
      final receipts = store.requests();
      // Older versions kept the positive snapshot but requeued it on a late read.
      database.execute(
        "UPDATE memory_host_chat_deliveries SET state='unknown',unknown_gaps=?,unknown_instance_id=? WHERE id=?",
        ['["instance-changed"]', 'next-instance', id],
      );
      reopen();
      expect(store.importHostChatUsage(deliveryId: id, snapshot: settled), isTrue);
      expect(store.importHostChatUsage(deliveryId: id, snapshot: settled), isFalse);
      reopen();
      final coverage = store.hostChatDeliveries().single;
      expect(coverage['state'], 'settled');
      expect(coverage['unknown_gaps'], isNull);
      expect(coverage['unknown_instance_id'], isNull);
      expect(store.pendingHostChatDeliveries('host-a'), isEmpty);
      expect(store.requests(), receipts);
    });

    test('generic normalized observations keep physical count and raw charge components unknown', () {
      final owner = delivery();
      final generic = hostReceipt(
        observation: 'adapter-invoked',
        raw: normalizedUsage([
          {'inputTokens': 4, 'outputTokens': 99999, 'totalTokens': 100003},
        ]),
      );
      store.importHostChatUsage(
        deliveryId: owner['id'] as String,
        snapshot: hostSnapshot(owner, [generic], gaps: const ['physical-count-unknown']),
      );
      final row = store.requests().single;
      expect(row['dispatched'], isNull);
      expect(row['physical_requests'], isNull);
      expect(row['output_tokens'], isNull);
      expect(row['estimated_cny'], isNull);
      expect(row['raw_usage'], generic['usage']);
      expect(reserve(), isNotNull, reason: 'ordinary generic chat never spends auxiliary output quota');
    });

    test('preflight and an observed HTTP failure are distinct while missing usage remains unknown', () {
      final owner = delivery();
      final base = {
        ...usage(complete: false),
        'final_usage': null,
        'final_event': null,
        'start_usage': null,
        'start_event': null,
        'stop_reason': null,
      };
      final preflight = hostReceipt(
        id: 'preflight',
        raw: {...base, 'terminal': 'preflight_error', 'http_status': null},
        observation: 'preflight',
      );
      final sent = hostReceipt(
        id: 'http-401',
        call: 'call-2',
        raw: {...base, 'terminal': 'http_error', 'http_status': 401},
      );
      store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: hostSnapshot(owner, [preflight, sent]));
      final rows = {for (final row in store.requests()) row['receipt_id']: row};
      expect(rows['preflight']!['dispatched'], isFalse);
      expect(rows['preflight']!['physical_requests'], 0);
      expect(rows['http-401']!['dispatched'], isTrue);
      expect(rows['http-401']!['physical_requests'], 1);
      expect(rows.values.every((row) => row['output_tokens'] == null && row['estimated_cny'] == null), isTrue);
    });

    test('late usage retains its original control binding after current memory changes', () {
      final owner = delivery();
      store.saveManual(
        const CompanionMemory(id: manualCard, text: 'I am learning the flute', keywords: ['flute']),
        expectedRowRev: null,
        currentValueChange: true,
        realityKnown: true,
      );
      final currentControl = store.archive['control_revision'];
      expect(currentControl, isNot(owner['control_revision']));
      store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: hostSnapshot(owner, [hostReceipt()]));
      expect(store.archive['control_revision'], currentControl);
      expect(store.cards().single['text'], 'I am learning the flute');
      expect(store.requests(), hasLength(1));
      expect(
        database.select('SELECT control_revision FROM memory_host_chat_deliveries').single['control_revision'],
        owner['control_revision'],
      );
    });

    test('binding, ownership and receipt identity conflicts reject the complete snapshot atomically', () {
      final owner = delivery();
      final active = hostReceipt(phase: 'active', raw: usage(complete: false));
      store.importHostChatUsage(
        deliveryId: owner['id'] as String,
        snapshot: hostSnapshot(owner, [active], state: 'running'),
      );
      final rows = store.requests(), pending = store.pendingHostChatDeliveries('host-a');
      expect(
        () => store.importHostChatUsage(
          deliveryId: owner['id'] as String,
          snapshot: hostSnapshot(owner, [active], state: 'running', gaps: const ['capacity']),
        ),
        throwsA(isA<DshRemoteException>()),
        reason: 'the same root revision cannot change its coverage metadata',
      );
      final valid = hostSnapshot(owner, [
        hostReceipt(id: 'new-physical', call: 'new-call', revision: 3),
        hostReceipt(revision: 3, call: 'different-call'),
      ], revision: 6);
      expect(
        () => store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: valid),
        throwsA(isA<DshRemoteException>()),
      );
      for (final changed in [
        {
          ...hostSnapshot(owner, [active], state: 'running'),
          'sessionId': 'other-session',
        },
        {
          ...hostSnapshot(owner, [active], state: 'running'),
          'instanceId': 'other-instance',
        },
        {
          ...hostSnapshot(owner, [active], state: 'running'),
          'binding': {'archiveId': owner['archive_id'], 'controlRevision': 99, 'historyAfterSeq': 0},
        },
      ]) {
        expect(
          () => store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: changed),
          throwsA(isA<DshRemoteException>()),
        );
      }
      expect(store.requests(), rows);
      expect(store.pendingHostChatDeliveries('host-a'), pending);
      expect(database.select('SELECT * FROM memory_host_chat_receipts'), hasLength(1));
    });

    test('a database failure cannot leave an imported receipt without its delivery linkage', () {
      final owner = delivery();
      database.execute("""
        CREATE TRIGGER fail_usage_link BEFORE INSERT ON memory_host_chat_delivery_receipts
        BEGIN SELECT RAISE(ABORT,'fixture'); END
      """);
      expect(
        () => store.importHostChatUsage(
          deliveryId: owner['id'] as String,
          snapshot: hostSnapshot(owner, [hostReceipt()]),
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(store.requests(), isEmpty);
      expect(store.pendingHostChatDeliveries('host-a'), [owner]);
      database.execute('DROP TRIGGER fail_usage_link');
      expect(
        store.importHostChatUsage(deliveryId: owner['id'] as String, snapshot: hostSnapshot(owner, [hostReceipt()])),
        isTrue,
      );
    });
  });

  group('default maintenance allowance', () {
    test('multi-round extraction keeps room for later conversations in the same day', () {
      for (var conversation = 0; conversation < 8; conversation++) {
        for (final input in [6000, 12000, 12000]) {
          final request = reserve(input: input);
          expect(request, isNotNull, reason: 'conversation $conversation still needs its complete tool loop');
          store.markRequestSent(request!);
          store.finishRequest(request, terminal: 'complete');
        }
      }
      expect(store.requests(), hasLength(24));
      expect(store.requests().fold<int>(0, (sum, row) => sum + (row['reserved_input'] as int)), 240000);
    });

    test('previously observed auxiliary spend does not silently block the rest of the month', () {
      final request = reserve()!;
      store.markRequestSent(request);
      store.recordUsage(request, usage(input: 1500000, read: 0, write: 0, output: 0));
      store.finishRequest(request, terminal: 'complete');
      now += 86400000;
      expect(reserve(), isNotNull, reason: 'the old three-yuan ceiling must not stop later memory work');
      expect(store.requests().first['estimated_cny'], 3);
    });

    test('changing the allowance applies to new requests and keeps existing receipts', () {
      store.setRequestBudget(const CompanionMemoryBudget(dailyInputTokens: 6000, dailyOutputTokens: 800));
      final request = reserve()!;
      store.markRequestSent(request);
      store.finishRequest(request, terminal: 'complete');
      final before = store.requests();
      expect(reserve(), isNull);
      store.setRequestBudget(const CompanionMemoryBudget(dailyInputTokens: 12000, dailyOutputTokens: 1600));
      expect(reserve(), isNotNull);
      expect(store.requests().first, before.single);
      expect(reserve(input: 1, output: 0), isNull);
      expect(reserve(input: 0, output: 1), isNull);
      expect(reserve(category: 'chat'), isNotNull);
    });

    for (final (limit, dispatch, days) in [
      ('calls', 'sent', 1), ('tokens', 'uncertain', 1), ('cost', 'confirmed by host', 30),
    ]) {
      test('a clock correction keeps the physical request allowance for $limit', () {
        const day = Duration.millisecondsPerDay;
        final observed = DateTime.utc(2026, 12, 4, 14).millisecondsSinceEpoch;
        final window = days * day;
        final early = observed - window - 2 * day;
        requestBudget = switch (limit) {
          'calls' => const CompanionMemoryBudget(dailyExtractRequests: 1),
          'tokens' => const CompanionMemoryBudget(dailyOutputTokens: 12),
          _ => const CompanionMemoryBudget(monthlyCny: 1),
        };
        store.setRequestBudget(requestBudget);
        String? request() => reserve(
          category: limit == 'calls' ? 'extract' : 'notice',
          input: 10,
          output: limit == 'cost' ? 65000 : 10,
        );

        now = observed - 2000;
        final original = request()!;
        if (dispatch == 'confirmed by host') {
          now = observed;
          store.markRequestUncertain(original);
        }
        now = early;
        if (dispatch == 'uncertain') {
          store.markRequestUncertain(original);
        } else {
          store.markRequestSent(original);
          store.finishRequest(original, terminal: 'complete');
        }
        final first = store.requests().single;
        reopen();
        // If the correction lasts, the earlier clock can serve a fresh request after its window.
        now = early + window;
        store.finishRequest(request()!, terminal: 'not_sent');
        // When the clock returns, the original reservation or later Host handoff is recent again.
        now = observed + 1000;
        expect(request(), isNull);
        final last = dispatch == 'confirmed by host' ? observed : observed - 2000;
        now = last + window - 1;
        expect(request(), isNull);
        now++;
        expect(request(), isNotNull);
        expect(store.requests().singleWhere((row) => row['id'] == original), first);
      });
    }

    test('an invalid settings value leaves the current allowance in place', () {
      final before = store.requestBudget;
      for (final invalid in [
        const CompanionMemoryBudget(dailyExtractRequests: -1),
        const CompanionMemoryBudget(dailyInputTokens: -1),
        const CompanionMemoryBudget(dailyOutputTokens: -1),
        const CompanionMemoryBudget(monthlyCny: -1),
      ]) {
        expect(() => store.setRequestBudget(invalid), throwsArgumentError);
        expect(store.requestBudget, same(before));
      }
    });
  });

  group('request receipts and rolling reservations', () {
    setUp(() {
      // Keep these receipt/window boundary cases small and independent of the
      // default capacity for a full day of multi-round maintenance.
      requestBudget = const CompanionMemoryBudget(
        dailyExtractRequests: 10,
        dailyInputTokens: 24000,
        dailyOutputTokens: 3000,
        monthlyCny: 3,
      );
      store.setRequestBudget(requestBudget);
    });

    test('normalized output overrun closes the actual auxiliary budget without pretending raw usage is known', () {
      final request = reserve()!;
      store.markRequestUncertain(request);
      final raw = normalizedUsage([
        {'inputTokens': 7, 'outputTokens': 99999},
      ]);
      store.recordUsage(request, raw);
      store.finishRequest(request, terminal: 'incomplete');
      reopen();
      final row = store.requests().single;
      expect(row['raw_usage'], raw);
      for (final key in ['input_uncached', 'input_cache_read', 'input_cache_write', 'output_tokens', 'estimated_cny']) {
        expect(row[key], isNull);
      }
      expect(reserve(input: 0, output: 0), isNull);
      now += 86400000;
      expect(reserve(), isNotNull);
    });

    test('normalized observations use per-field maxima rather than adding event totals', () {
      final request = reserve()!;
      store.markRequestSent(request);
      store.recordUsage(
        request,
        normalizedUsage([
          {'inputTokens': 1, 'outputTokens': 1200},
          {'inputTokens': 2, 'outputTokens': 1400},
          {'inputTokens': 1, 'outputTokens': 1300},
        ]),
      );
      store.finishRequest(request, terminal: 'complete');
      expect(reserve(input: 0, output: 1601), isNull);
      expect(reserve(input: 0, output: 1600), isNotNull);
    });

    test('unverified normalized input partitions and reasoning are not added to one another', () {
      final request = reserve()!;
      store.markRequestSent(request);
      store.recordUsage(
        request,
        normalizedUsage([
          {
            'inputTokens': 10000,
            'cacheReadTokens': 14000,
            'cacheWriteTokens': 12000,
            'outputTokens': 10,
            'totalTokens': 99999,
            'reasoningTokens': 99999,
          },
          {'inputTokens': 13000, 'outputTokens': 11},
        ]),
      );
      store.finishRequest(request, terminal: 'complete');
      expect(reserve(input: 10001, output: 0), isNull);
      expect(
        reserve(input: 10000, output: 0),
        isNotNull,
        reason: 'the maximum supported input component is 14000; no disjoint producer proof was assumed',
      );
    });

    test('normalized default zero and malformed counters never release unknown reservations', () {
      for (var index = 0; index < 3; index++) {
        final request = reserve()!;
        store.markRequestSent(request);
        store.recordUsage(
          request,
          normalizedUsage([
            {'inputTokens': 0, 'outputTokens': 0},
            {'inputTokens': -1, 'outputTokens': '90000'},
            {'inputTokens': 9007199254740992, 'outputTokens': 9007199254740992},
            {'inputTokens': 3.5, 'outputTokens': 4.5},
          ]),
        );
        store.finishRequest(request, terminal: 'complete');
      }
      expect(reserve(), isNull);
      expect(store.requests().every((row) => row['output_tokens'] == null), isTrue);
      expect(() => reserve(category: 'chat', input: 9007199254740992), throwsArgumentError);
    });

    test('known raw cumulative usage and normalized lower bounds both constrain the next request', () {
      final request = reserve()!;
      store.markRequestSent(request);
      store.recordUsage(request, {
        ...usage(input: 1, read: 0, write: 0, output: 1),
        'runtime_normalized_usage': [
          {'outputTokens': 4000},
        ],
        'runtime_normalized_usage_semantics': 'runtime-normalized-events',
      });
      store.finishRequest(request, terminal: 'complete');
      expect(store.requests().single['output_tokens'], 1);
      expect(reserve(input: 0, output: 0), isNull);
    });

    test('normalized lower bounds reserve the verified peak estimate but never fabricate an actual price', () {
      final request = reserve()!;
      store.markRequestSent(request);
      store.recordUsage(
        request,
        normalizedUsage([
          {'inputTokens': 2000000, 'outputTokens': 0},
        ]),
      );
      store.finishRequest(request, terminal: 'complete');
      expect(store.requests().single['estimated_cny'], isNull);
      now += 86400000;
      expect(reserve(), isNull);
      final unknownPrice = reserve(provider: 'configured-provider', model: 'configured-model')!;
      expect(store.requests().last['reserved_cny'], isNull);
      store.finishRequest(unknownPrice, terminal: 'not_sent');
      now += 29 * 86400000;
      expect(reserve(), isNotNull);
    });

    test('a maximum safe normalized counter cannot overflow into an available monetary budget', () {
      final request = reserve()!;
      store.markRequestSent(request);
      store.recordUsage(
        request,
        normalizedUsage([
          {'inputTokens': 9007199254740991, 'outputTokens': 9007199254740991},
        ]),
      );
      store.finishRequest(request, terminal: 'complete');
      now += 86400000;
      expect(reserve(input: 0, output: 0), isNull);
    });

    test('known-unsent release and observed HTTP failure have distinct costs and request times', () {
      final notSent = reserve()!;
      store.finishRequest(notSent, terminal: 'no_key');
      expect(store.requests().single['state'], 'released');
      expect(store.requests().single['sent_at_ms'], isNull);
      final request = reserve()!;
      now += 5000;
      store.markRequestSent(request);
      final sentAt = now;
      now++;
      store.markRequestSent(request);
      store.finishRequest(request, terminal: 'http_error');
      final receipt = store.requests().last;
      expect(receipt['sent_at_ms'], sentAt);
      expect(receipt['state'], 'finished');
      expect(receipt['terminal'], 'http_error');
      expect(receipt['input_uncached'], isNull);
      expect(receipt['output_tokens'], isNull);
      expect(receipt['estimated_cny'], isNull);
      expect(store.localRequestCost(request), {
        for (final key in ['sent_at_ms', 'uncertain_at_ms', 'state', 'reserved_at_ms', 'estimated_cny', 'reserved_cny'])
          key: receipt[key],
      });
      expect(store.localRequestCost('missing'), isNull);
    });

    test('frozen final SSE usage survives storage unchanged, even without stop, and a replay is idempotent', () {
      final request = reserve()!;
      store.markRequestSent(request);
      final raw = usage(input: 100, read: 25, write: 0, output: 37, complete: false);
      store.recordUsage(request, raw);
      store.recordUsage(request, raw);
      store.finishRequest(request, terminal: 'incomplete');
      store.finishRequest(request, terminal: 'incomplete');
      reopen();
      final receipt = store.requests().single;
      expect(receipt['raw_usage'], raw);
      expect(receipt['usage_semantics'], 'cumulative');
      expect(receipt['input_uncached'], 100);
      expect(receipt['input_cache_read'], 25);
      expect(receipt['input_cache_write'], 0);
      expect(receipt['output_tokens'], 37);
      expect(receipt['terminal'], 'incomplete');
      expect(receipt['estimated_cny'], closeTo((100 * 2 + 25 * .04 + 37 * 8) / 1000000, 1e-12));
      final retry = reserve()!;
      store.markRequestSent(retry);
      expect(store.requests(), hasLength(2));
      expect(
        () => store.recordUsage(request, usage(input: 0, read: 0, write: 0, output: 0)),
        throwsA(isA<DshRemoteException>()),
      );
    });

    test('a cancelled chat accepts its once-only late finally usage without losing its terminal state', () {
      final request = reserve(category: 'chat', input: 10000)!;
      store.markRequestSent(request);
      store.finishRequest(request, terminal: 'cancelled');
      final raw = {...usage(input: 10, read: 0, write: 0, output: 1, complete: false), 'terminal': 'cancelled'};
      store.recordUsage(request, raw);
      expect(store.requests().single['terminal'], 'cancelled');
      expect(store.requests().single['raw_usage'], raw);
      expect(store.requests().single['output_tokens'], 1);
      expect(store.requests().single['estimated_cny'], closeTo(.000028, 1e-12));
    });

    test('start-only and missing final components keep reservations instead of becoming free', () {
      final startOnly = {...usage(complete: false), 'final_usage': null, 'final_event': null};
      for (var i = 0; i < 3; i++) {
        final request = reserve()!;
        store.markRequestSent(request);
        store.recordUsage(request, i == 0 ? startOnly : usage(input: 0, read: 0, output: 0));
        store.finishRequest(request, terminal: 'incomplete');
      }
      expect(store.requests().first['raw_usage'], startOnly);
      expect(store.requests().first['output_tokens'], isNull);
      expect(store.requests().last['input_cache_write'], isNull);
      expect(reserve(), isNull, reason: 'three 800-output reservations leave only 600, despite partial zero reports');
      now += 86400000;
      expect(reserve(), isNotNull);
    });

    test('ten real extraction attempts include retries and failures even when actual usage is zero', () {
      for (var i = 0; i < 10; i++) {
        final request = reserve()!;
        store.markRequestSent(request);
        store.recordUsage(request, usage(input: 0, read: 0, write: 0, output: 0));
        store.finishRequest(request, terminal: i.isEven ? 'invalid_proposal' : 'complete');
      }
      expect(reserve(input: 0, output: 0), isNull);
      now += 86400000 - 1;
      expect(reserve(input: 0, output: 0), isNull);
      now++;
      expect(reserve(), isNotNull);
      expect(store.requests().where((row) => row['sent_at_ms'] != null), hasLength(10));
    });

    test('extraction and organization share token reservations, while chat retains a separate receipt', () {
      for (final setting in [
        (category: 'extract', input: 6000, output: 800),
        (category: 'organize', input: 6000, output: 800),
        (category: 'extract', input: 6000, output: 800),
        (category: 'extract', input: 6000, output: 600),
      ]) {
        final request = reserve(category: setting.category, input: setting.input, output: setting.output)!;
        store.markRequestSent(request);
        store.finishRequest(request, terminal: 'network_error');
      }
      expect(reserve(input: 1, output: 0), isNull);
      expect(reserve(input: 0, output: 1), isNull);
      expect(reserve(category: 'organize', input: 0, output: 0), isNull);
      final chat = reserve(category: 'chat', input: 100000, output: 10000);
      expect(chat, isNotNull);
      store.markRequestSent(chat!);
      expect(store.requests().last['category'], 'chat');
    });

    test('the verified default peak estimate has a rolling 30-day cap and unknown providers remain unknown', () {
      final request = reserve()!;
      expect(store.requests().single['reserved_cny'], closeTo(.0184, 1e-12));
      store.markRequestSent(request);
      // A frozen reported overrun exercises the monetary gate independently
      // of the lower normal daily token allowance; it is not a model run.
      store.recordUsage(request, usage(input: 1500000, read: 0, write: 0, output: 0));
      store.finishRequest(request, terminal: 'complete');
      expect(store.requests().single['estimated_cny'], 3);
      now += 86400000;
      expect(reserve(), isNull);
      final other = reserve(provider: 'configured-provider', model: 'configured-model');
      expect(other, isNotNull);
      store.markRequestSent(other!);
      store.recordUsage(other, {
        ...usage(input: 10, read: 0, write: 0, output: 2),
        'provider': 'configured-provider',
        'model': 'configured-model',
      });
      store.finishRequest(other, terminal: 'complete');
      expect(store.requests().last['reserved_cny'], isNull);
      expect(store.requests().last['estimated_cny'], isNull);
      now += 29 * 86400000;
      expect(reserve(), isNotNull);
    });

    test('restart releases an unsent reservation but retains observed and uncertain attempts', () {
      final unsent = reserve()!;
      final sent = reserve()!;
      store.markRequestSent(sent);
      final unknown = reserve()!;
      now += 100;
      store.markRequestUncertain(unknown);
      final uncertainAt = now;
      reopen();
      final receipts = {for (final row in store.requests()) row['id']: row};
      expect(receipts[unsent]!['state'], 'released');
      expect(receipts[unsent]!['sent_at_ms'], isNull);
      expect(receipts[sent]!['terminal'], 'interrupted');
      expect(receipts[sent]!['sent_at_ms'], isNotNull);
      expect(receipts[unknown]!['terminal'], 'dispatch_unknown');
      expect(receipts[unknown]!['sent_at_ms'], isNull);
      expect(receipts[unknown]!['uncertain_at_ms'], uncertainAt);
      final third = reserve();
      expect(third, isNotNull);
      expect(reserve(), isNull);
      store.finishRequest(unknown, terminal: 'not_sent');
      expect(reserve(), isNotNull, reason: 'an explicit dispatched=false acknowledgement releases the unknown attempt');
    });

    for (final (label, finished, sent, expected) in [
      ('complete', true, true, 'complete'),
      ('max_tokens', true, true, 'max_tokens'),
      ('refusal', true, true, 'refusal'),
      ('tool_calls', true, true, 'tool_calls'),
      ('tool-calls', true, true, 'tool-calls'),
      ('tool-calls', false, true, 'interrupted'),
      ('tool-calls', true, false, 'dispatch_unknown'),
      ('incomplete', false, true, 'interrupted'),
      ('complete', true, false, 'dispatch_unknown'),
    ]) {
      test('cold open respects the stored final outcome $label (sent: $sent, complete: $finished)', () {
        final request = reserve(category: 'chat')!;
        if (sent) {
          store.markRequestSent(request);
        } else {
          store.markRequestUncertain(request);
        }
        final raw = {...usage(input: 12, read: 0, write: 0, output: 8, complete: finished),
          'terminal': label, 'stop_reason': label == 'complete' ? 'end_turn' : label};
        store.recordUsage(request, raw);
        final original = store.requests().single;
        // The process stopped after committing the usage, before finishing the request.
        for (var i = 0; i < 2; i++) {
          reopen();
          final row = store.requests().single;
          expect(row, {...original,
            'state': finished && sent ? 'finished' : 'interrupted', 'terminal': expected,
          });
        }
      });
    }

    test('cold open repairs a complete Host tool receipt marked interrupted by an older reader', () {
      final id = reserve(category: 'chat')!;
      store.markRequestSent(id);
      final raw = {...usage(input: 12, read: 0, write: 0, output: 8), 'terminal': 'tool-calls', 'stop_reason': 'tool_use'};
      store.recordUsage(id, raw);
      database.execute("UPDATE memory_requests SET state='interrupted',terminal='interrupted' WHERE id=?", [id]);
      final old = store.requests().single;
      for (var i = 0; i < 2; i++) {
        reopen();
        expect(store.requests().single, {...old, 'state': 'finished', 'terminal': 'tool-calls'});
      }
    });

    test('an unreadable old receipt leaves saved chat accessible on cold open', () {
      submit('saved-message', 'Last time I read up to here.');
      final request = reserve(category: 'chat')!;
      store.markRequestSent(request);
      database.execute("UPDATE memory_requests SET raw_usage=x'FF' WHERE id=?", [request]);
      reopen();
      expect(store.messages().single['text'], 'Last time I read up to here.');
      final receipt = database.select('SELECT state,terminal,hex(raw_usage) AS raw FROM memory_requests').single;
      expect([receipt['state'], receipt['terminal'], receipt['raw']], ['interrupted', 'interrupted', 'FF']);
    });

    test('unknown dispatch can gain observed-send evidence without inventing an earlier send time', () {
      final request = reserve()!;
      store.markRequestUncertain(request);
      final uncertainAt = now;
      store.finishRequest(request, terminal: 'network_error');
      expect(store.requests().single['terminal'], 'dispatch_unknown');
      now += 200;
      store.markRequestSent(request);
      expect(store.requests().single['sent_at_ms'], now);
      expect(store.requests().single['uncertain_at_ms'], uncertainAt);
      expect(store.requests().single['terminal'], isNull);
      expect(() => store.finishRequest(request, terminal: 'not_sent'), throwsA(isA<DshRemoteException>()));
      store.recordUsage(request, usage(input: 2, read: 0, write: 0, output: 1));
      store.finishRequest(request, terminal: 'complete');
      expect(store.requests().single['state'], 'finished');
      expect(store.requests().single['terminal'], 'complete');
    });
  });
}
