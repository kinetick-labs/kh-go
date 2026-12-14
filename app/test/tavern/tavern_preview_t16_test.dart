import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_tavern/dsh_tavern.dart';
import 'package:flutter_test/flutter_test.dart';

/// The preview keeps T16's contract in memory: the whole tree with branch
/// names, one message out with its children kept, lines added without a
/// reply, and the card's own lorebook edited by entry.
void main() {
  Future<(PreviewTavern, String)> chatWithReply() async {
    final tavern = PreviewTavern(tick: Duration.zero);
    final chat = await tavern.createChat('sample-innkeeper');
    await tavern.send(chat, 'What’s happening outside?').drain<void>();
    return (tavern, chat);
  }

  test('the tree has every node, the current path marked, a branch named', () async {
    final (tavern, chat) = await chatWithReply();
    final reply = (await tavern.path(chat)).last;
    await tavern.regenerate(chat, reply.nodeId).drain<void>();
    final tree = await tavern.tree(chat);
    expect(tree, hasLength(5)); // two greetings, your line, two replies
    expect(tree.where((n) => n.isCurrentPath), hasLength(3));
    expect(tree.firstWhere((n) => n.nodeId == reply.nodeId).isCurrentPath, isFalse);
    expect(tree.last.siblingCount, 2);

    await tavern.nameBranch(chat, reply.nodeId, 'She mentioned the basement first');
    expect((await tavern.tree(chat)).firstWhere((n) => n.nodeId == reply.nodeId).branchName, 'She mentioned the basement first');
    await tavern.nameBranch(chat, reply.nodeId, '');
    expect((await tavern.tree(chat)).firstWhere((n) => n.nodeId == reply.nodeId).branchName, isNull);
  });

  test('deleting one message keeps what came after it, moved up', () async {
    final (tavern, chat) = await chatWithReply();
    final [greeting, yours, reply] = await tavern.path(chat);
    await tavern.deleteMessage(chat, yours.nodeId);
    final path = await tavern.path(chat);
    expect(path.map((m) => m.nodeId), [greeting.nodeId, reply.nodeId]);
    expect(path.last.parentId, greeting.nodeId);
  });

  test('a line goes in without a reply; narration as the narrator', () async {
    final (tavern, chat) = await chatWithReply();
    final mine = await tavern.sendOnly(chat, '(I said nothing, just sat down.)');
    final told = await tavern.narrate(chat, 'The rain stopped.');
    final path = await tavern.path(chat);
    expect(path.map((m) => m.nodeId).skip(3), [mine.nodeId, told.nodeId]);
    expect(told.role, TavernRole.narrator);
    expect(told.text, 'The rain has stopped.');
    expect(await tavern.readVariables(chat), isEmpty);
  });

  test("the card's own lorebook gains, changes and loses entries by index", () async {
    final tavern = PreviewTavern(tick: Duration.zero);
    Future<List<Map<String, Object?>>> entries() async => [
      for (final e
          in (((await tavern.characterFields('sample-innkeeper'))!['character_book']! as Map)['entries']! as List))
        e as Map<String, Object?>,
    ];
    final had = await entries();
    await tavern.addCharacterBookEntry('sample-innkeeper', {
      'keys': ['The cellar'],
      'content': 'Locked.',
    });
    await tavern.addCharacterBookEntry('sample-innkeeper', {
      'keys': ['The dock'],
      'content': 'There is a boat.',
    });
    final now = await entries();
    expect(now, hasLength(had.length + 2));
    // Each new entry an id of its own.
    expect({for (final e in now) e['id']}, hasLength(now.length));

    final first = had.length;
    await tavern.updateCharacterBookEntry('sample-innkeeper', first, {'content': 'She has the key.'});
    expect((await entries())[first]['content'], 'She has the key.');
    expect((await entries())[first]['keys'], ['The cellar']);
    expect(() => tavern.updateCharacterBookEntry('sample-innkeeper', first, {'id': 9}), throwsArgumentError);
    expect(() => tavern.updateCharacterBookEntry('sample-innkeeper', first + 5, {}), throwsRangeError);

    await tavern.deleteCharacterBookEntry('sample-innkeeper', first);
    expect((await entries()).skip(had.length).map((e) => e['content']), ['There is a boat.']);
  });
}
