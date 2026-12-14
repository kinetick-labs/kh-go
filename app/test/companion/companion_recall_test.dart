// Phone selection -> actual request serializer, shared by both room modes.
import 'dart:convert';

import 'package:dsh_app/companion/companion_context.dart';
import 'package:dsh_app/companion/companion_light.dart';
import 'package:dsh_app/companion/companion_state.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  final now = DateTime.utc(2026, 11, 21, 1);
  late CompanionMemoryStore store;
  const id = '11111111-1111-4111-8111-111111111111';

  setUp(() {
    store = CompanionMemoryStore(sqlite3.openInMemory(), nowMilliseconds: () => now.millisecondsSinceEpoch);
    store.saveManual(
      const CompanionMemory(id: id, text: 'My coffee sweetness is sugar-free'),
      expectedRowRev: null,
      currentValueChange: true,
      realityKnown: true,
    );
  });
  tearDown(() => store.close());

  MemorySelection select(String input) => selectMemoryContext(
    store.cards(),
    input: input,
    nowMs: now.millisecondsSinceEpoch,
    controlRevision: store.archive['control_revision']! as int,
  );

  Future<Map<String, Object?>> request(String input, MemorySelection selected) async {
    Map<String, Object?>? body;
    final client = MockClient((sent) async {
      body = jsonDecode(sent.body) as Map<String, Object?>;
      return http.Response('data: {"type":"message_stop"}\n\n', 200);
    });
    await streamCompanionReply(
      client: client,
      apiKey: 'test',
      system: companionLightSystem(persona: 'Fixed persona'),
      lines: [CompanionLine.user(input)],
      memory: selected,
    ).drain<void>();
    client.close();
    return body!;
  }

  test('both modes use the one phone block and stable system contains no selected card', () async {
    final selected = select('Coffee sweetness');
    expect(selected.ids, [id]);
    final body = await request('Coffee sweetness', selected);
    final system = jsonEncode(body['system']);
    expect(system, contains('Fixed persona'));
    expect(system, contains('companion_memory'));
    expect(system, isNot(contains('My coffee sweetness is sugar-free')));
    final messages = body['messages']! as List;
    final blocks = (messages.single as Map)['content']! as List;
    expect(blocks, [
      {'type': 'text', 'text': 'Coffee sweetness'},
      {'type': 'text', 'text': selected.block},
    ]);
    final full = companionFullContextPlan(
      text: 'Coffee sweetness',
      sessionId: 'session',
      requestId: 'request',
      profile: const CompanionContextProfile(),
      supported: true,
      now: now,
      instanceId: 'instance',
      profileRevision: 0,
      memoryMode: 'phone',
      recall: false,
      phoneMemory: {
        'archiveId': store.archive['id'],
        'controlRevision': selected.controlRevision,
        'historyAfterSeq': store.archive['history_after_seq'],
        'block': selected.block,
      },
    );
    expect((full.update!['phoneMemory']! as Map<String, Object?>)['block'], selected.block);
    expect(full.update!.containsKey('query'), isFalse);
  });

  test('empty phone selection clears the host request while light sends only raw user text', () async {
    final selected = select('Coffee sweetness?');
    expect(selected.ids, isEmpty);
    final body = await request('Coffee sweetness?', selected);
    expect((body['messages']! as List).single, {'role': 'user', 'content': 'Coffee sweetness?'});
    final full = companionFullContextPlan(
      text: 'Coffee sweetness?',
      sessionId: 'session',
      requestId: 'empty',
      profile: const CompanionContextProfile(),
      supported: true,
      now: now,
      instanceId: 'instance',
      profileRevision: 0,
      memoryMode: 'phone',
      recall: false,
      phoneMemory: {
        'archiveId': store.archive['id'],
        'controlRevision': selected.controlRevision,
        'historyAfterSeq': store.archive['history_after_seq'],
        'block': selected.block,
      },
    );
    expect((full.update!['phoneMemory']! as Map<String, Object?>)['block'], selected.block);
    expect(jsonDecode(selected.block)['items'], isEmpty);
  });

  test('request construction never writes the selected block into reusable raw history', () {
    final history = [(role: 'user', text: 'Original words'), (role: 'assistant', text: 'Old answer'), (role: 'user', text: 'Coffee sweetness')];
    final first = companionRequestMessages(history, memory: select('Coffee sweetness'));
    expect((first.last['content']! as List), hasLength(2));
    expect(history.last.text, 'Coffee sweetness');
    final second = companionRequestMessages([
      ...history,
      (role: 'assistant', text: 'This answer'),
      (role: 'user', text: 'Something else'),
    ], memory: select('Something else'));
    expect(jsonEncode(second), isNot(contains('My coffee sweetness is sugar-free')));
    expect(second.last['content'], 'Something else');
  });
}
