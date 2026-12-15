import 'package:dsh_app/state/phone_thought.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

UserChatItem _user(String text, int seq) =>
    UserChatItem(seq: seq, time: DateTime(2026), text: text, images: const [], files: const []);

AssistantChatItem _say(String text, {String reasoning = '', String id = 'a1'}) =>
    AssistantChatItem(id: id, text: text, reasoning: reasoning);

ToolChatItem _tool(String name) =>
    ToolChatItem(callId: name, name: name, arguments: '{}', status: ToolStatus.succeeded);

void main() {
  group('phoneThoughtOf — what the island card says KH Go thinks', () {
    test('the newest reply in this turn, its last paragraph, on one line', () {
      final items = [
        _user('Send ’See you tomorrow’ to Zhang San', 1),
        _say('Okay, I will use WeChat.', id: 'a1'),
        _tool('phone_open'),
        _say('Found the chat with Zhang San.\n\nNow enter **’See you tomorrow’**,\nthen tap Send.', id: 'a2'),
        _tool('phone_tap'),
      ];
      expect(phoneThoughtOf(items), 'Now enter ’See you tomorrow’, then tap Send.');
    });

    test("an older turn's words don't count once the person spoke again", () {
      final items = [_user('First one', 1), _say('Done'), _user('Check the settings again', 2), _tool('phone_screen')];
      expect(phoneThoughtOf(items), isNull);
    });

    test('reasoning stands in while the reply is still empty', () {
      final items = [
        _user('Open settings', 1),
        _say('', reasoning: 'The user wants Settings.\n\nI should open the Settings app first.'),
      ];
      expect(phoneThoughtOf(items), 'I should open the Settings app first.');
    });

    test('Markdown marks, list markers and links go; code blocks say nothing', () {
      expect(phoneThoughtOf([_user('x', 1), _say('- Tap the [Send](https://x) button `ok`')]), 'Tap the Send button ok');
      expect(phoneThoughtOf([_user('x', 1), _say('先看一下\n\n```\nadb shell\n```')]), isNull);
    });

    test('a long paragraph keeps its end, where the newest words are', () {
      final long = 'A' * 700 + 'B';
      final thought = phoneThoughtOf([_user('x', 1), _say(long)])!;
      expect(thought.length, maxPhoneThought);
      expect(thought.endsWith('B'), isTrue);
    });
  });
}
