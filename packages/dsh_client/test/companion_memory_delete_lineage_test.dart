import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/companion.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'companion_memory_flow_test.dart' as fixture;
import 'companion_memory_store_test.dart' as legacy;
import 'support/old_memory_schema.dart';

void main() {
  late Directory directory;
  late Database database;
  late CompanionMemoryStore store;
  final now = DateTime.utc(2026, 11, 21, 2).millisecondsSinceEpoch;

  void open() {
    database = sqlite3.open('${directory.path}/memory.sqlite');
    store = CompanionMemoryStore(database, nowMilliseconds: () => now);
  }

  void reopen() {
    store.close();
    open();
  }

  MemoryRow say(String id, String text) =>
      store.submitMessage(id: id, sessionId: 'room', text: text, saidAtUtc: now, offsetMinutes: 480);

  void extract(List<MemoryRow> operations) {
    final batch = store.nextBatch(forceTail: true, estimateTokens: fixture.estimate)!;
    expect(store.commitExtraction(batch, fixture.parsed(batch, operations)), isTrue);
  }

  List<String> origins(String id) => [
    for (final row in database.select(
      'SELECT message_id FROM memory_card_cleanup_sources WHERE card_id=? ORDER BY message_id',
      [id],
    ))
      row['message_id'] as String,
  ];

  int withdrawn(String cardId, String messageId) =>
      database.select('SELECT proof_withdrawn FROM memory_card_cleanup_sources WHERE card_id=? AND message_id=?', [
            cardId,
            messageId,
          ]).single['proof_withdrawn']
          as int;

  MemoryRow remember(String id, String text, {List<String> words = const ['coffee']}) {
    final source = say(id, text);
    extract([fixture.create(source, keywords: words)]);
    return store.cards().singleWhere(
      (card) => (card['evidence'] as List<Object?>).cast<MemoryRow>().any((proof) => proof['message_id'] == id),
    );
  }

  MemoryRow merge(MemoryRow target, MemoryRow from) {
    final batch = store.nextMergeBatch(estimateTokens: fixture.estimate)!;
    final a = batch.rows.singleWhere((row) => row['id'] == target['id']);
    final b = batch.rows.singleWhere((row) => row['id'] == from['id']);
    final proposal = parseMergeProposal(
      jsonEncode({
        'schema_version': 2,
        'batch_id': batch.id,
        'completion': 'complete',
        'operations': [
          {
            'op': 'merge',
            'target_id': a['id'],
            'expected_row_rev': a['row_rev'],
            'text': a['text'],
            'from': [
              {'id': b['id'], 'expected_row_rev': b['row_rev']},
            ],
            'evidence': [
              for (final row in [a, b])
                for (final proof in (row['evidence'] as List<Object?>).cast<MemoryRow>())
                  {'message_id': proof['message_id'], 'quote': proof['quote']},
            ],
          },
        ],
      }),
      batch,
    );
    expect(store.commitMerge(batch, proposal), isTrue);
    return store.cards().singleWhere((row) => row['id'] == a['id']);
  }

  void forget(String id, String text) {
    final source = say(id, text);
    final control = parseMemoryControl(text, store.cards(includeInactive: true), topicControls: store.topicControls())!;
    expect(control['ambiguous'], isFalse);
    store.applyControl(
      topicIds: (control['topic_ids'] as List<Object?>).cast<String>(),
      kind: 'forget',
      controlMessageId: source['id'] as String,
      deleteChat: control['delete_chat'] == true,
    );
  }

  ({MemoryRow derived, MemoryRow root, MemoryRow edited}) copiedRoot({bool legacyHistory = false}) {
    const x = 'I only drink sugar-free coffee.';
    const y = 'I drink my coffee without sugar.';
    final a = say('a', x);
    extract([
      fixture.create(a, text: y, keywords: ['coffee']),
    ]);
    final first = store.cards().single;
    if (legacyHistory) {
      restoreOldMemorySchema(database, 9);
      reopen();
    }
    final m = say('m', x);
    extract([
      fixture.create(m, text: y, keywords: ['coffee']),
      fixture.create(m, text: x, keywords: ['coffee']),
    ]);
    final second = store.cards().singleWhere((row) => row['text'] == y && row['id'] != first['id']);
    final root = store.cards().singleWhere((row) => row['text'] == x);
    final combined = merge(first, second);
    final edited = store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I only drink sugar-free coffee. The sunshine is lovely today.');
    final derived = store.cards().singleWhere((row) => row['id'] == combined['id']);
    expect((derived['evidence'] as List<Object?>).cast<MemoryRow>().map((row) => row['message_id']), ['m']);
    return (derived: derived, root: root, edited: edited);
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('companion-delete-lineage-');
    open();
  });
  tearDown(() async {
    store.close();
    await directory.delete(recursive: true);
  });

  test(
    'deleting an edited original removes its withdrawn facts and final control while preserving independent coffee',
    () {
      final mixed = say('mixed', 'I have a follow-up appointment on Friday and I’m going to the park on Saturday.');
      final coffeeSource = say('coffee', 'I only pick sugar-free when I drink coffee.');
      extract([
        fixture.create(mixed, text: 'You have a follow-up appointment on Friday.', quote: 'I have a follow-up appointment on Friday', keywords: ['follow-up appointment']),
        fixture.create(mixed, text: 'You’re going to the park on Saturday.', quote: 'going to the park on Saturday', keywords: ['park']),
        fixture.create(coffeeSource, keywords: ['coffee']),
      ]);
      final clinic = store.cards().singleWhere((row) => row['text'] == 'You have a follow-up appointment on Friday.');
      final coffee = store.cards().singleWhere((row) => row['text'] == coffeeSource['text']);
      final command = say('control', 'Don’t bring up the follow-up appointment on your own');
      final control = parseMemoryControl(
        command['text'] as String,
        store.cards(),
        topicControls: store.topicControls(),
      )!;
      expect(control['ambiguous'], isFalse);
      store.applyControl(
        topicIds: (control['topic_ids'] as List<Object?>).cast<String>(),
        kind: control['kind'] as String,
        controlMessageId: 'control',
      );
      store.editMessage(id: 'mixed', expectedSourceRev: 1, text: 'I have a follow-up appointment on Friday and I’m going to the park on Sunday.');
      expect(store.cards().map((row) => row['id']), [coffee['id']]);
      expect(store.cards(includeInactive: true), hasLength(3));
      reopen();
      store.deleteMessage(id: 'mixed', expectedSourceRev: 2);
      reopen();
      // This is the existing v9 failure: current proof rows no longer identify
      // the two withdrawn cards after editing, but raw deletion must clean them.
      expect(store.cards(includeInactive: true).map((row) => row['id']), [coffee['id']]);
      expect(database.select('SELECT id FROM memory_topics WHERE id=?', [clinic['topic_id']]), isEmpty);
      expect(store.topicControls(), isEmpty);
      expect(store.messages().any((row) => row['id'] == 'mixed'), isFalse);
      final fresh = say('fresh', 'I have a follow-up appointment on Saturday.');
      extract([
        fixture.create(fresh, keywords: ['follow-up appointment']),
      ]);
      final current = store.cards().singleWhere((row) => row['text'] == fresh['text']);
      expect(current['topic_mode'], 'normal');
      expect(current['topic_id'], isNot(clinic['topic_id']));
      final selected = selectMemoryContext(
        store.cards(),
        input: 'follow-up appointment and coffee',
        nowMs: now,
        controlRevision: store.archive['control_revision'] as int,
      );
      expect(selected.ids, unorderedEquals([coffee['id'], current['id']]));
      expect(selected.block, isNot(contains('Friday')));
      expect(selected.block, isNot(contains('park')));
    },
  );

  test('forgetting the compound name preserves the independently sourced word after reopening', () {
    const printText = 'The two publications are called Press and Word.';
    const webText = 'Learned WordPress in the Press class.';
    final print = remember('paper', printText, words: ['press', 'word']);
    final web = remember('site', webText, words: ['press', 'wordpress']);
    reopen();
    say('command', 'Forget Press WordPress, keep the chat');
    store.applyControl(
      kind: 'forget',
      topicIds: [web['topic_id'] as String],
      targetCardIds: [web['id'] as String],
      controlMessageId: 'command',
    );
    reopen();
    expect(store.cards().map((row) => row['id']), [print['id']]);
    expect(store.messages().map((row) => row['text']), containsAll([printText, webText]));
  });

  test('an edited member withdraws its whole AND proof and deleting the other original cleans the card', () {
    final day = say('day', 'I have a follow-up appointment on Friday.');
    final place = say('place', 'The follow-up appointment is at the East Gate.');
    extract([
      {
        ...fixture.create(day, text: 'Your follow-up appointment on Friday is at the East Gate.', keywords: ['follow-up appointment']),
        'evidence': [
          {'message_id': day['id'], 'quote': day['text']},
          {'message_id': place['id'], 'quote': place['text']},
        ],
      },
    ]);
    final id = store.cards().single['id'] as String;
    store.editMessage(id: 'day', expectedSourceRev: 1, text: 'I have a follow-up appointment on Saturday.');
    expect(store.cards(), isEmpty);
    expect(origins(id), ['day', 'place']);
    reopen();
    store.deleteMessage(id: 'place', expectedSourceRev: 1);
    expect(store.cards(includeInactive: true), isEmpty);
    expect(store.messages().single['id'], 'day');
  });

  test('deleting a historical source keeps a complete independent OR proof', () {
    final a = remember('a', 'I only drink sugar-free coffee.');
    final b = remember('b', 'I only pick sugar-free when I drink coffee.');
    final kept = merge(a, b);
    store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I’m not drinking coffee today.');
    reopen();
    store.deleteMessage(id: 'a', expectedSourceRev: 2);
    final card = store.cards().single;
    expect(card['id'], kept['id']);
    expect(card['eligible'], isTrue);
    expect((card['evidence'] as List<Object?>).cast<MemoryRow>().map((row) => row['message_id']), ['b']);
    expect(origins(card['id'] as String), ['b']);
  });

  test('merge transfers the removed card cleanup identity before its cascade', () {
    final a = remember('a', 'I only drink sugar-free coffee.');
    final b = remember('b', 'I only pick sugar-free when I drink coffee.');
    final kept = merge(a, b);
    expect(origins(kept['id'] as String), ['a', 'b']);
    store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I’m not drinking coffee today.');
    store.editMessage(id: 'b', expectedSourceRev: 1, text: 'I’m not drinking coffee today either.');
    reopen();
    store.deleteMessage(id: 'b', expectedSourceRev: 2);
    expect(store.cards(includeInactive: true), isEmpty);
    expect(database.select('SELECT * FROM memory_card_cleanup_sources'), isEmpty);
  });

  test('replace and a separately sourced past sentence keep only their own new source identities', () {
    final old = remember('old', 'I drink my coffee half-sweet.');
    final current = say('current', 'I used to drink it half-sweet, but now I’ve switched to sugar-free coffee.');
    extract([
      {
        ...fixture.create(current, text: 'You now drink sugar-free coffee.', keywords: ['coffee']),
        'op': 'replace',
        'target_id': old['id'],
        'expected_row_rev': old['row_rev'],
        'change_kind': 'new_current_value',
      },
      fixture.create(current, text: 'You used to drink half-sweet coffee.', keywords: ['coffee']),
    ]);
    expect(store.cards(), hasLength(2));
    for (final card in store.cards()) {
      expect(origins(card['id'] as String), ['current']);
    }
    store.editMessage(id: 'current', expectedSourceRev: 1, text: 'I have always drunk sugar-free coffee.');
    store.deleteMessage(id: 'old', expectedSourceRev: 1);
    expect(store.cards(includeInactive: true), hasLength(2));
    store.deleteMessage(id: 'current', expectedSourceRev: 2);
    expect(store.cards(includeInactive: true), isEmpty);
  });

  test('an explicit correction replaces its cleanup source as well as its factual proof', () {
    final old = remember('old', 'I drink my coffee half-sweet.');
    say('correction', 'Change coffee to I drink sugar-free coffee.');
    store.correctFromMessage(
      cardId: old['id'] as String,
      expectedRowRev: old['row_rev'] as int,
      messageId: 'correction',
      expectedSourceRev: 1,
      text: 'I drink sugar-free coffee.',
    );
    expect(origins(old['id'] as String), ['correction']);
    store.deleteMessage(id: 'old', expectedSourceRev: 1);
    expect(store.cards().single['text'], 'I drink sugar-free coffee.');
    store.editMessage(id: 'correction', expectedSourceRev: 1, text: 'Change coffee to I drink half-sweet coffee.');
    store.deleteMessage(id: 'correction', expectedSourceRev: 2);
    expect(store.cards(includeInactive: true), isEmpty);
  });

  test('manual current wording is independent of the former automatic source', () {
    final old = remember('old', 'I drink my coffee half-sweet.');
    store.saveManual(
      CompanionMemory(id: old['id'] as String, text: 'I drink green tea now.', keywords: ['green tea']),
      expectedRowRev: old['row_rev'] as int,
      currentValueChange: true,
      realityKnown: true,
    );
    expect(origins(old['id'] as String), isEmpty);
    store.deleteMessage(id: 'old', expectedSourceRev: 1);
    expect(store.cards().single['text'], 'I drink green tea now.');
    expect(store.cards().single['manual'], isTrue);
  });

  for (final deleteChat in [false, true]) {
    test('exact withdrawn forget deletes one fact and only deletes its original when requested (raw=$deleteChat)', () {
      final mixed = say('mixed', 'I have a follow-up appointment on Friday and I’m going to the park on Saturday.');
      final coffee = say('coffee', 'I pick sugar-free when I drink coffee.');
      extract([
        fixture.create(mixed, text: 'You have a follow-up appointment on Friday.', quote: 'I have a follow-up appointment on Friday', keywords: ['follow-up appointment']),
        fixture.create(mixed, text: 'You’re going to the park on Saturday.', quote: 'going to the park on Saturday', keywords: ['park']),
        fixture.create(coffee, keywords: ['coffee']),
      ]);
      final clinic = store.cards().singleWhere((row) => row['text'] == 'You have a follow-up appointment on Friday.');
      store.applyControl(topicIds: [clinic['topic_id'] as String], kind: 'never');
      store.editMessage(id: 'mixed', expectedSourceRev: 1, text: 'I have a follow-up appointment on Friday and I’m going to the park on Sunday.');
      reopen();
      forget('forget', 'Forget that you have a follow-up appointment on Friday${deleteChat ? ', and delete the original words too' : ', keep the chat'}');
      expect(store.cards(includeInactive: true).any((row) => row['id'] == clinic['id']), isFalse);
      expect(store.cards().single['text'], coffee['text']);
      expect(store.cards(includeInactive: true).any((row) => row['text'] == 'You’re going to the park on Saturday.'), !deleteChat);
      expect(store.messages().any((row) => row['id'] == 'mixed'), !deleteChat);
      expect(store.topicControls(), isEmpty);
    });
  }

  test('raw forget plans its root before an earlier sorted withdrawn derivative', () {
    store.close();
    database = sqlite3.open('${directory.path}/memory.sqlite');
    var nextId = 0;
    store = CompanionMemoryStore(
      database,
      nowMilliseconds: () => now,
      createId: () => '00000000-0000-4000-8000-${(++nextId).toString().padLeft(12, '0')}',
    );
    final mixed = say('mixed', 'I have a follow-up appointment on Friday and I’m going to the park on Saturday.');
    extract([
      fixture.create(mixed, text: 'You have a follow-up appointment on Friday. You’re going to the park on Saturday.', keywords: ['follow-up appointment', 'park']),
      fixture.create(mixed, text: 'You have a follow-up appointment on Friday.', quote: 'I have a follow-up appointment on Friday', keywords: ['follow-up appointment']),
    ]);
    final derivative = store.cards().singleWhere((row) => row['text'] == 'You have a follow-up appointment on Friday. You’re going to the park on Saturday.');
    final root = store.cards().singleWhere((row) => row['text'] == 'You have a follow-up appointment on Friday.');
    expect((derivative['id'] as String).compareTo(root['id'] as String), lessThan(0));
    store.editMessage(id: 'mixed', expectedSourceRev: 1, text: 'I have a follow-up appointment on Friday and I’m going to the park on Sunday.');
    reopen();
    expect(store.cards(), isEmpty);
    expect(origins(root['id'] as String), ['mixed']);
    expect(withdrawn(derivative['id'] as String, 'mixed'), 1);
    forget('forget', 'Forget that you have a follow-up appointment on Friday, delete the original words too');
    expect(store.cards(includeInactive: true), isEmpty);
    expect(store.messages().any((row) => row['id'] == 'mixed'), isFalse);
    expect(store.messages().singleWhere((row) => row['id'] == 'forget')['extraction_state'], 'done');
  });

  test('an active and withdrawn fact with the same full sentence are two ambiguous forget targets', () {
    remember('a', 'I have a follow-up appointment on Friday.', words: ['follow-up appointment']);
    remember('b', 'I have a follow-up appointment on Friday.', words: ['follow-up appointment']);
    store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I have a follow-up appointment on Saturday.');
    final parsed = parseMemoryControl(
      'Forget that I have a follow-up appointment on Friday.',
      store.cards(includeInactive: true),
      topicControls: store.topicControls(),
    )!;
    expect(parsed['ambiguous'], isTrue);
    expect(parsed['target_card_ids'], isEmpty);
  });

  test('withdrawn cleanup wording does not become a cancellation correction or topic-word forget target', () {
    remember('old', 'I have a follow-up appointment on Friday.', words: ['follow-up appointment']);
    store.editMessage(id: 'old', expectedSourceRev: 1, text: 'I have a follow-up appointment on Saturday.');
    for (final text in ['Forget the follow-up appointment', 'My Friday follow-up appointment is canceled', 'Change my Friday follow-up appointment to my Sunday follow-up appointment']) {
      final parsed = parseMemoryControl(
        text,
        store.cards(includeInactive: true),
        topicControls: store.topicControls(),
      )!;
      expect(parsed['ambiguous'], isTrue, reason: text);
    }
  });

  test('real v9 migration backfills current identities before a later edit and raw deletion', () {
    final old = remember('old', 'I drink sugar-free coffee.');
    restoreOldMemorySchema(database, 9);
    expect(database.select("SELECT name FROM sqlite_master WHERE name='memory_card_cleanup_sources'"), isEmpty);
    reopen();
    expect(database.select('PRAGMA user_version').single['user_version'], 25);
    expect(origins(old['id'] as String), ['old']);
    store.editMessage(id: 'old', expectedSourceRev: 1, text: 'I’m not drinking coffee today.');
    store.deleteMessage(id: 'old', expectedSourceRev: 2);
    expect(store.cards(includeInactive: true), isEmpty);
  });

  test('lost v9 original identity cannot be invented or reported as a successful raw deletion', () {
    final old = remember('old', 'I have a follow-up appointment on Friday.', words: ['follow-up appointment']);
    store.editMessage(id: 'old', expectedSourceRev: 1, text: 'I have a follow-up appointment on Saturday.');
    restoreOldMemorySchema(database, 9);
    reopen();
    expect(origins(old['id'] as String), isEmpty);
    expect(
      () => forget('raw-forget', 'Forget that I have a follow-up appointment on Friday, delete the original words too'),
      throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown')),
    );
    expect(store.cards(includeInactive: true), hasLength(1));
    expect(store.messages().any((row) => row['id'] == 'old'), isTrue);
    forget('fact-forget', 'Forget that I have a follow-up appointment on Friday, keep the chat');
    expect(store.cards(includeInactive: true), isEmpty);
    expect(store.messages().any((row) => row['id'] == 'old'), isTrue);
  });

  test('v9 partial OR history backfill does not invent its previously removed source edge', () {
    final a = remember('a', 'I only drink sugar-free coffee.');
    final b = remember('b', 'I only pick sugar-free when I drink coffee.');
    final kept = merge(a, b);
    store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I’m not drinking coffee today.');
    expect(origins(kept['id'] as String), ['a', 'b']);
    restoreOldMemorySchema(database, 9);
    reopen();
    expect(origins(kept['id'] as String), ['b']);
    expect(store.cards().single['eligible'], isTrue);
    expect(store.cards().single['cleanup_history_complete'], 0);
    // A nonempty backfill is not proof that every historical origin survived.
  });

  test('partial legacy OR loss rejects natural raw forget without deleting cards sources or recording success', () {
    final a = remember('a', 'I only drink sugar-free coffee.');
    final b = remember('b', 'I only pick sugar-free when I drink coffee.');
    final kept = merge(a, b);
    // v9 could lose A's identity while A still contained the original fact.
    store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I only drink sugar-free coffee. The sunshine is lovely today.');
    restoreOldMemorySchema(database, 9);
    reopen();
    expect(origins(kept['id'] as String), ['b']);
    final command = say('raw-forget', 'Forget that I only drink sugar-free coffee, delete the original words too');
    final parsed = parseMemoryControl(
      command['text'] as String,
      store.cards(includeInactive: true),
      topicControls: store.topicControls(),
    )!;
    expect(parsed['ambiguous'], isFalse);
    final beforeCards = jsonEncode(store.cards(includeInactive: true));
    final beforeSources = jsonEncode(store.messages());
    final beforeArchive = jsonEncode(store.archive);
    expect(
      () => store.applyControl(
        topicIds: (parsed['topic_ids'] as List<Object?>).cast<String>(),
        kind: 'forget',
        controlMessageId: 'raw-forget',
        deleteChat: true,
      ),
      throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown')),
    );
    expect(jsonEncode(store.cards(includeInactive: true)), beforeCards);
    expect(jsonEncode(store.messages()), beforeSources);
    expect(jsonEncode(store.archive), beforeArchive);
    expect(store.messages().singleWhere((row) => row['id'] == 'raw-forget')['extraction_state'], 'pending');
    expect(store.requests(), isEmpty);
    forget('fact-forget', 'Forget that I only drink sugar-free coffee, keep the chat');
    expect(store.cards(includeInactive: true), isEmpty);
    expect(store.messages().where((row) => const ['a', 'b'].contains(row['id'])), hasLength(2));
  });

  test('merge preserves incomplete history and pinning cannot certify it', () {
    final a = remember('a', 'I only drink sugar-free coffee.');
    restoreOldMemorySchema(database, 9);
    reopen();
    expect(store.cards().single['cleanup_history_complete'], 0);
    final b = remember('b', 'I only pick sugar-free when I drink coffee.');
    expect(b['cleanup_history_complete'], 1);
    final kept = merge(a, b);
    expect(kept['cleanup_history_complete'], 0);
    store.saveManual(
      CompanionMemory(id: kept['id'] as String, text: kept['text'] as String, keywords: ['coffee'], pinned: true),
      expectedRowRev: kept['row_rev'] as int,
      currentValueChange: false,
      realityKnown: true,
    );
    expect(store.cards().single['cleanup_history_complete'], 0);
  });

  for (final method in ['replace', 'correct', 'manual']) {
    test('a $method with its own new basis can replace incomplete legacy history', () {
      final old = remember('old', 'I drink my coffee half-sweet.');
      restoreOldMemorySchema(database, 9);
      reopen();
      expect(store.cards().single['cleanup_history_complete'], 0);
      if (method == 'manual') {
        store.saveManual(
          CompanionMemory(id: old['id'] as String, text: 'I drink my coffee sugar-free.', keywords: ['coffee']),
          expectedRowRev: old['row_rev'] as int,
          currentValueChange: true,
          realityKnown: true,
        );
        expect(origins(old['id'] as String), isEmpty);
      } else {
        final source = say('current', 'Change coffee to I drink my coffee sugar-free.');
        if (method == 'correct') {
          store.correctFromMessage(
            cardId: old['id'] as String,
            expectedRowRev: old['row_rev'] as int,
            messageId: 'current',
            expectedSourceRev: 1,
            text: 'I drink my coffee sugar-free.',
          );
        } else {
          extract([
            {
              ...fixture.create(source, text: 'I drink my coffee sugar-free.', keywords: ['coffee']),
              'op': 'replace',
              'target_id': old['id'],
              'expected_row_rev': old['row_rev'],
            },
          ]);
        }
        expect(origins(old['id'] as String), ['current']);
      }
      expect(store.cards().single['cleanup_history_complete'], 1);
      forget('forget', 'Forget that I drink my coffee sugar-free, and delete the original words too');
      expect(store.cards(includeInactive: true), isEmpty);
      expect(
        store.messages().any((row) => row['id'] == 'old'),
        isTrue,
        reason: 'the new wording does not claim the previous wording as its source',
      );
    });
  }

  for (final method in ['replace', 'correct']) {
    for (final legacyHistory in [false, true]) {
      test('same-body $method preserves cleanup history when legacy uncertainty is $legacyHistory', () {
        final a = remember('a', 'I drink my coffee sugar-free.');
        final b = remember('b', 'I only choose sugar-free when drinking coffee.');
        final kept = merge(a, b);
        store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I drink my coffee sugar-free. The sunshine is nice today.');
        if (legacyHistory) {
          restoreOldMemorySchema(database, 9);
          reopen();
        }
        final target = store.cards().single;
        final current = say('current', 'Change coffee to I drink my coffee sugar-free.');
        if (method == 'correct') {
          store.correctFromMessage(
            cardId: target['id'] as String,
            expectedRowRev: target['row_rev'] as int,
            messageId: 'current',
            expectedSourceRev: 1,
            text: target['text'] as String,
          );
        } else {
          extract([
            {
              ...fixture.create(current, text: target['text'] as String, keywords: ['coffee']),
              'op': 'replace',
              'target_id': target['id'],
              'expected_row_rev': target['row_rev'],
            },
          ]);
        }
        final actual = store.cards().single;
        expect(actual['id'], kept['id']);
        expect(actual['cleanup_history_complete'], legacyHistory ? 0 : 1);
        expect(origins(actual['id'] as String), legacyHistory ? ['b', 'current'] : ['a', 'b', 'current']);
        expect(withdrawn(actual['id'] as String, 'b'), 1);
        expect(withdrawn(actual['id'] as String, 'current'), 0);
        if (!legacyHistory) {
          expect(withdrawn(actual['id'] as String, 'a'), 1);
        } else {
          expect(
            () => forget('forget', 'Forget that I drink my coffee sugar-free, and delete the original words too'),
            throwsA(
              isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown'),
            ),
          );
          expect(store.cards().single['id'], kept['id']);
          expect(store.messages().any((row) => row['id'] == 'a'), isTrue);
        }
      });
    }
  }

  test('a manual label cannot bypass an incomplete source history', () {
    remember('old', 'I drink my coffee sugar-free.');
    // An old row labelled manual but still carrying automatic proof is not a
    // known independent manual value. The migration must keep it uncertain.
    database.execute('UPDATE memory_cards SET manual=1');
    restoreOldMemorySchema(database, 9);
    reopen();
    expect(store.cards().single['cleanup_history_complete'], 0);
    expect(
      () => forget('forget', 'Forget that I drink my coffee sugar-free, and delete the original words too'),
      throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown')),
    );
    expect(store.cards(), hasLength(1));
    expect(store.messages().any((row) => row['id'] == 'old'), isTrue);
  });

  test('legacy imported manual values without phone sources have complete local cleanup history', () {
    store.importLegacy(
      CompanionMigrationSnapshot.fromJson(legacy.legacy(rows: [legacy.legacyCard(text: 'I drink my coffee sugar-free.')])),
      realityKnownIds: {legacy.oldCard},
    );
    final id = store.cards().single['id'] as String;
    expect(store.cards().single['cleanup_history_complete'], 1);
    restoreOldMemorySchema(database, 9);
    reopen();
    expect(store.cards().single['cleanup_history_complete'], 1);
    expect(origins(id), isEmpty);
    forget('forget', 'Forget that I drink my coffee sugar-free, and delete the original words too');
    expect(store.cards(includeInactive: true), isEmpty);
    expect(
      database.select('SELECT result FROM memory_migrations WHERE local_card_id=?', [id]).single['result'],
      'forgotten',
    );
  });

  for (final legacyHistory in [false, true]) {
    test('raw forget checks a copied-proof card that will lose its last group (legacy=$legacyHistory)', () {
      final pair = copiedRoot(legacyHistory: legacyHistory);
      expect(pair.derived['text'], 'I drink my coffee without sugar.');
      expect(pair.derived['cleanup_history_complete'], legacyHistory ? 0 : 1);
      expect(pair.root['cleanup_history_complete'], 1);
      expect(withdrawn(pair.derived['id'] as String, 'a'), 1);
      final command = say('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
      final parsed = parseMemoryControl(
        command['text'] as String,
        store.cards(includeInactive: true),
        topicControls: store.topicControls(),
      )!;
      expect(parsed['target_card_ids'], [pair.root['id']]);
      final beforeCards = jsonEncode(store.cards(includeInactive: true));
      final beforeSources = jsonEncode(store.messages());
      final beforeArchive = jsonEncode(store.archive);
      final beforeCleanup = [
        for (final row in database.select('SELECT * FROM memory_card_cleanup_sources ORDER BY card_id,message_id'))
          Map<String, Object?>.from(row),
      ];
      void apply() => store.applyControl(
        topicIds: (parsed['topic_ids'] as List<Object?>).cast<String>(),
        kind: 'forget',
        controlMessageId: 'forget',
        deleteChat: true,
      );
      if (legacyHistory) {
        expect(
          apply,
          throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown')),
        );
        expect(jsonEncode(store.cards(includeInactive: true)), beforeCards);
        expect(jsonEncode(store.messages()), beforeSources);
        expect(jsonEncode(store.archive), beforeArchive);
        expect([
          for (final row in database.select('SELECT * FROM memory_card_cleanup_sources ORDER BY card_id,message_id'))
            Map<String, Object?>.from(row),
        ], beforeCleanup);
        expect(store.messages().singleWhere((row) => row['id'] == 'forget')['extraction_state'], 'pending');
      } else {
        apply();
        reopen();
        expect(store.cards(includeInactive: true), isEmpty);
        expect(store.messages().any((row) => const ['a', 'm'].contains(row['id'])), isFalse);
        expect(store.messages().singleWhere((row) => row['id'] == 'forget')['extraction_state'], 'done');
      }
      expect(store.requests(), isEmpty);
    });

    test('a copied-proof card with independent G4 stays outside raw cleanup even with legacy=$legacyHistory', () {
      final pair = copiedRoot(legacyHistory: legacyHistory);
      final g4 = say('g4', 'I don’t add sugar to my coffee.');
      extract([
        fixture.create(g4, text: 'I don’t put sugar in my coffee.', keywords: ['coffee']),
      ]);
      final extra = store.cards().singleWhere(
        (row) => (row['evidence'] as List<Object?>).cast<MemoryRow>().any((proof) => proof['message_id'] == 'g4'),
      );
      final kept = merge(pair.derived, extra);
      store.saveManual(
        CompanionMemory(id: legacy.oldCard, text: 'I never add sugar to my coffee.', keywords: ['coffee']),
        expectedRowRev: null,
        currentValueChange: true,
        realityKnown: true,
      );
      forget('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
      reopen();
      expect(store.cards().map((row) => row['id']), unorderedEquals([kept['id'], legacy.oldCard]));
      final actual = store.cards().singleWhere((row) => row['id'] == kept['id']);
      expect(actual['cleanup_history_complete'], legacyHistory ? 0 : 1);
      expect((actual['evidence'] as List<Object?>).cast<MemoryRow>().map((row) => row['message_id']), ['g4']);
      expect(store.cards().singleWhere((row) => row['id'] == legacy.oldCard)['manual'], isTrue);
      expect(store.messages().any((row) => row['id'] == 'm'), isFalse);
      expect(store.messages().singleWhere((row) => row['id'] == 'a')['text'], 'I only drink sugar-free coffee. The sunshine is lovely today.');
      expect(store.messages().singleWhere((row) => row['id'] == 'g4')['text'], g4['text']);
    });
  }

  test('a newly selected raw source expands cleanup through a second nonliteral proof-dependent card', () {
    final pair = copiedRoot();
    const weather = 'The sunshine is lovely today.';
    final l = say('l', 'I only drink sugar-free coffee. The sunshine is lovely today.');
    extract([
      fixture.create(pair.edited, text: weather, quote: weather, keywords: ['sunshine']),
      fixture.create(l, text: weather, quote: weather, keywords: ['sunshine']),
    ]);
    final rows = store.cards().where((row) => row['text'] == weather).toList();
    expect(rows, hasLength(2));
    final weatherCard = merge(rows.first, rows.last);
    store.editMessage(id: 'l', expectedSourceRev: 1, text: 'I only drink sugar-free coffee. The sunshine is lovely today. I open the window.');
    final current = store.cards().singleWhere((row) => row['id'] == weatherCard['id']);
    expect((current['evidence'] as List<Object?>).cast<MemoryRow>().map((row) => row['message_id']), ['a']);
    expect(withdrawn(weatherCard['id'] as String, 'l'), 1);
    forget('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
    reopen();
    expect(store.cards(includeInactive: true), isEmpty);
    expect(store.messages().any((row) => const ['a', 'm', 'l'].contains(row['id'])), isFalse);
    expect(database.select('SELECT * FROM memory_card_cleanup_sources'), isEmpty);
    expect(store.messages().singleWhere((row) => row['id'] == 'forget')['extraction_state'], 'done');
  });

  test('raw forget rejects incomplete legacy history anywhere in the literal deletion closure', () {
    remember('a', 'I only drink sugar-free coffee. I eat dinner at six.');
    store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I only drink sugar-free coffee. I eat dinner at six. The sunshine is nice today.');
    restoreOldMemorySchema(database, 9);
    reopen();
    final root = remember('c', 'I only drink sugar-free coffee.');
    expect(root['cleanup_history_complete'], 1);
    final command = say('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
    final parsed = parseMemoryControl(command['text'] as String, store.cards(includeInactive: true))!;
    expect(parsed['target_card_ids'], [root['id']]);
    final beforeCards = jsonEncode(store.cards(includeInactive: true));
    final beforeSources = jsonEncode(store.messages());
    expect(
      () => store.applyControl(
        topicIds: (parsed['topic_ids'] as List<Object?>).cast<String>(),
        kind: 'forget',
        controlMessageId: 'forget',
        deleteChat: true,
      ),
      throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown')),
    );
    expect(jsonEncode(store.cards(includeInactive: true)), beforeCards);
    expect(jsonEncode(store.messages()), beforeSources);
  });

  test(
    'raw forget follows a new withdrawn composite identity when its current original still contains the root sentence',
    () {
      remember('a', 'I only drink sugar-free coffee. I eat dinner at six.');
      store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I only drink sugar-free coffee. I eat dinner at six. The sunshine is nice today.');
      final independent = remember('y', 'I eat dinner at six.', words: ['dinner']);
      final root = remember('c', 'I only drink sugar-free coffee.');
      expect(store.cards(includeInactive: true).every((row) => row['cleanup_history_complete'] == 1), isTrue);
      final parsed = parseMemoryControl('Forget that I only drink sugar-free coffee, and delete the original words too', store.cards(includeInactive: true))!;
      expect(parsed['target_card_ids'], [root['id']]);
      reopen();
      forget('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
      expect(store.cards(includeInactive: true).map((row) => row['id']), [independent['id']]);
      expect(store.messages().any((row) => const ['a', 'c'].contains(row['id'])), isFalse);
      expect(store.messages().any((row) => row['id'] == 'y'), isTrue);
    },
  );

  test('unproved historical AND contribution refuses raw cleanup without deleting its independent source', () {
    final a = say('a', 'I only drink sugar-free coffee.');
    final y = say('y', 'I eat dinner at six.');
    extract([
      {
        ...fixture.create(a, text: 'I only drink sugar-free coffee. I eat dinner at six.', keywords: ['coffee']),
        'evidence': [
          {'message_id': a['id'], 'quote': a['text']},
          {'message_id': y['id'], 'quote': y['text']},
        ],
      },
      fixture.create(y, keywords: ['dinner']),
    ]);
    store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I only drink sugar-free coffee. The sunshine is nice today.');
    final root = remember('c', 'I only drink sugar-free coffee.');
    final command = say('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
    final parsed = parseMemoryControl(command['text'] as String, store.cards(includeInactive: true))!;
    expect(parsed['target_card_ids'], [root['id']]);
    final beforeCards = jsonEncode(store.cards(includeInactive: true));
    final beforeSources = jsonEncode(store.messages());
    expect(
      () => store.applyControl(
        topicIds: (parsed['topic_ids'] as List<Object?>).cast<String>(),
        kind: 'forget',
        controlMessageId: 'forget',
        deleteChat: true,
      ),
      throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown')),
    );
    expect(jsonEncode(store.cards(includeInactive: true)), beforeCards);
    expect(jsonEncode(store.messages()), beforeSources);
    expect(store.messages().singleWhere((row) => row['id'] == 'y')['text'], y['text']);
  });

  test('fresh complete AND cleanup preserves the independent Y message and card', () {
    final x = say('x', 'I only drink sugar-free coffee.');
    final y = say('y', 'I eat dinner at six.');
    extract([
      {
        ...fixture.create(x, text: 'I only drink sugar-free coffee. I eat dinner at six.', keywords: ['coffee']),
        'evidence': [
          {'message_id': x['id'], 'quote': x['text']},
          {'message_id': y['id'], 'quote': y['text']},
        ],
      },
      fixture.create(y, keywords: ['dinner']),
    ]);
    final composite = store.cards().singleWhere((row) => (row['text'] as String).startsWith('I only drink sugar-free coffee'));
    final independent = store.cards().singleWhere((row) => row['text'] == y['text']);
    expect(withdrawn(composite['id'] as String, 'x'), 0);
    expect(withdrawn(composite['id'] as String, 'y'), 0);
    remember('c', 'I only drink sugar-free coffee.');
    forget('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
    expect(store.cards().single['id'], independent['id']);
    expect(store.messages().singleWhere((row) => row['id'] == 'y')['text'], y['text']);
    expect(store.messages().any((row) => const ['x', 'c'].contains(row['id'])), isFalse);
  });

  for (final punctuation in ['.', '!', '?']) {
    test('new pending sentence boundary "$punctuation" does not enlarge raw deletion through a single-source card', () {
      final independent = remember('independent', 'I only drink sugar-free coffee$punctuation I eat dinner at six.', words: ['dinner']);
      final root = remember('root', 'I only drink sugar-free coffee.');
      expect(store.cards(), hasLength(2));
      expect(origins(independent['id'] as String), ['independent']);
      reopen();
      store.applyControl(
        topicIds: [root['topic_id'] as String],
        targetCardIds: [root['id'] as String],
        kind: 'forget',
        deleteChat: true,
      );
      reopen();
      expect(store.messages().any((row) => row['id'] == 'root'), isFalse);
      if (punctuation == '.') {
        expect(store.cards(includeInactive: true), isEmpty);
        expect(store.messages().any((row) => row['id'] == 'independent'), isFalse);
      } else {
        expect(store.cards(includeInactive: true).single, allOf(
          containsPair('id', independent['id']),
          containsPair('text', independent['text']),
          containsPair('evidence', independent['evidence']),
        ));
        expect(store.messages().single, allOf(
          containsPair('id', 'independent'),
          containsPair('text', independent['text']),
          containsPair('source_rev', 1),
        ));
        expect(origins(independent['id'] as String), ['independent']);
      }
    });
  }

  for (final punctuation in ['.', '!']) {
    test('a reused historical source with $punctuation keeps its lost role through a new AND proof and merge', () {
      final a = remember('a', 'I only drink sugar-free coffee. I eat dinner at six.');
      final d = remember('d', 'I only drink sugar-free coffee. Dinner is always at six.');
      final original = merge(a, d);
      final edited = store.editMessage(id: 'a', expectedSourceRev: 1, text: 'I only drink sugar-free coffee$punctuation I eat dinner at six. The sunshine is lovely today.');
      expect(withdrawn(original['id'] as String, 'a'), 1);
      final m3 = say('m3', 'I only drink sugar-free coffee.');
      extract([
        {
          ...fixture.create(m3, text: 'I only drink sugar-free coffee. I still eat dinner at six.', keywords: ['coffee']),
          'evidence': [
            {'message_id': m3['id'], 'quote': m3['text']},
            {'message_id': edited['id'], 'quote': 'I eat dinner at six.'},
          ],
        },
      ]);
      final composite = store.cards().singleWhere((row) => row['id'] != original['id']);
      expect(withdrawn(composite['id'] as String, 'a'), 0);
      final combined = merge(original, composite);
      expect(withdrawn(combined['id'] as String, 'a'), 1, reason: 'merge cannot erase the withdrawn role');
      final reused = (combined['evidence'] as List<Object?>).cast<MemoryRow>().singleWhere(
        (proof) => proof['message_id'] == 'a',
      );
      expect(reused['quote'], 'I eat dinner at six.');
      expect(reused['source_rev'], 2);
      remember('c', 'I only drink sugar-free coffee.');
      reopen();
      if (punctuation == '.') {
        forget('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
        expect(store.cards(includeInactive: true), isEmpty);
        expect(store.messages().any((row) => const ['a', 'd', 'm3', 'c'].contains(row['id'])), isFalse);
      } else {
        final command = say('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
        final parsed = parseMemoryControl(command['text'] as String, store.cards(includeInactive: true))!;
        final beforeCards = jsonEncode(store.cards(includeInactive: true));
        final beforeSources = jsonEncode(store.messages());
        final beforeArchive = store.archive;
        expect(
          () => store.applyControl(
            topicIds: (parsed['topic_ids'] as List<Object?>).cast<String>(),
            kind: 'forget',
            controlMessageId: 'forget',
            deleteChat: true,
          ),
          throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown')),
        );
        expect(jsonEncode(store.cards(includeInactive: true)), beforeCards);
        expect(jsonEncode(store.messages()), beforeSources);
        expect(store.archive, beforeArchive);
        expect(store.messages().singleWhere((row) => row['id'] == 'forget')['extraction_state'], 'pending');
      }
    });
  }

  test('editing another AND member marks an unchanged source even when it already has a separate Y role', () {
    final p = say('p', 'I only drink sugar-free coffee! I eat dinner at six.');
    final q = say('q', 'I only drink sugar-free coffee. I eat dinner at six.');
    final d = say('d', 'I only drink sugar-free coffee. Dinner is always at six.');
    final m3 = say('m3', 'I only drink sugar-free coffee.');
    extract([
      {
        ...fixture.create(p, text: 'I only drink sugar-free coffee. I eat dinner at six.', keywords: ['coffee']),
        'evidence': [
          {'message_id': p['id'], 'quote': 'I only drink sugar-free coffee!'},
          {'message_id': q['id'], 'quote': 'I eat dinner at six.'},
        ],
      },
      fixture.create(d, keywords: ['coffee']),
      {
        ...fixture.create(m3, text: 'I only drink sugar-free coffee. I still eat dinner at six.', keywords: ['coffee']),
        'evidence': [
          {'message_id': m3['id'], 'quote': m3['text']},
          {'message_id': p['id'], 'quote': 'I eat dinner at six.'},
        ],
      },
    ]);
    final original = store.cards().singleWhere((row) => row['text'] == 'I only drink sugar-free coffee. I eat dinner at six.');
    final independent = store.cards().singleWhere((row) => row['text'] == d['text']);
    final alternative = store.cards().singleWhere((row) => row['text'] == 'I only drink sugar-free coffee. I still eat dinner at six.');
    final kept = merge(original, independent);
    store.editMessage(id: 'q', expectedSourceRev: 1, text: 'I only drink sugar-free coffee. I eat dinner at six. The sunshine is nice today.');
    expect(store.messages().singleWhere((row) => row['id'] == 'p')['source_rev'], 1);
    expect(withdrawn(kept['id'] as String, 'p'), 1);
    expect(withdrawn(kept['id'] as String, 'q'), 1);
    final combined = merge(kept, alternative);
    final reused = (combined['evidence'] as List<Object?>).cast<MemoryRow>().singleWhere(
      (proof) => proof['message_id'] == 'p',
    );
    expect(reused['source_rev'], 1);
    expect(reused['quote'], 'I eat dinner at six.');
    expect(withdrawn(combined['id'] as String, 'p'), 1);
    remember('c', 'I only drink sugar-free coffee.');
    final command = say('forget', 'Forget that I only drink sugar-free coffee, and delete the original words too');
    final parsed = parseMemoryControl(command['text'] as String, store.cards(includeInactive: true))!;
    final beforeCards = jsonEncode(store.cards(includeInactive: true));
    final beforeSources = jsonEncode(store.messages());
    final beforeArchive = store.archive;
    expect(
      () => store.applyControl(
        topicIds: (parsed['topic_ids'] as List<Object?>).cast<String>(),
        kind: 'forget',
        controlMessageId: 'forget',
        deleteChat: true,
      ),
      throwsA(isA<DshRemoteException>().having((error) => error.code, 'code', 'companion/cleanup-source-unknown')),
    );
    expect(jsonEncode(store.cards(includeInactive: true)), beforeCards);
    expect(jsonEncode(store.messages()), beforeSources);
    expect(store.archive, beforeArchive);
  });
}
