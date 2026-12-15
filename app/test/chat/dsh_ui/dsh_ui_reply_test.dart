import 'package:dsh_app/ui/chat/dsh_ui/dsh_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sample_chat.dart';

void main() {
  group('reply text', () {
    test('a choice is the marker, the title and the visible labels', () {
      final reply = DshUiReply.choice(['Plan A'], title: 'Choose a plan');
      expect(reply.text, '[dsh-ui reply] Choose a plan\nSelect: Plan A');
      expect(reply.chipLabel, 'Selected: Plan A');
      expect(DshUiReply.choice(['A', 'C']).text, '[dsh-ui reply]\nSelect: A、C');
    });

    test('line breaks in labels and titles are flattened', () {
      final reply = DshUiReply.choice(['First\nSecond '], title: ' Two lines\nTitle ');
      expect(reply.text, '[dsh-ui reply] Two lines Title\nSelect: First Second');
      expect(parseDshUiReply(reply.text), reply);
    });

    test('a free-text answer rides on its own line', () {
      final both = DshUiReply.choice(['Plan A'], title: 'Choose a plan', freetext: 'Calculate the cost first');
      expect(both.text, '[dsh-ui reply] Choose a plan\nSelect: Plan A\nOther: Calculate the cost first');
      expect(parseDshUiReply(both.text), both);
      expect(both.chipLabel, 'Selected: Plan A · Wrote: Calculate the cost first');

      final only = DshUiReply.choice(const [], freetext: 'None of them, don’t do anything yet');
      expect(only.text, '[dsh-ui reply]\nOther: None of them, don’t do anything yet');
      expect(parseDshUiReply(only.text), only);
      expect(only.chipLabel, 'Wrote: None of them, don’t do anything yet');
    });

    test('confirm and cancel skip the default words', () {
      expect(DshUiReply.confirm(true, label: 'Start').text, '[dsh-ui reply]\nConfirm: Start');
      expect(DshUiReply.confirm(true, label: 'Confirm').text, '[dsh-ui reply]\nConfirm');
      expect(DshUiReply.confirm(false, label: 'Cancel').text, '[dsh-ui reply]\nCancel');
      expect(DshUiReply.confirm(false, label: 'Think again').text, '[dsh-ui reply]\nCancel: Think again');
      expect(DshUiReply.confirm(true).chipLabel, 'Confirmed');
      expect(DshUiReply.confirm(true, label: 'Start').chipLabel, 'Confirmed: Start');
      expect(DshUiReply.confirm(false).chipLabel, 'Cancelled');
    });
  });

  group('parsing a reply', () {
    test('round-trips what we send', () {
      for (final reply in [
        DshUiReply.choice(['Plan A'], title: 'Choose a plan'),
        DshUiReply.choice(['A', 'B']),
        DshUiReply.confirm(true, label: 'Start', title: 'Deploy'),
        DshUiReply.confirm(false),
      ]) {
        expect(parseDshUiReply(reply.text), reply, reason: reply.text);
      }
    });

    test('takes half-width colons, blank lines and stray spaces', () {
      final reply = parseDshUiReply('  [dsh-ui reply]   Title \n\nSelect: A ');
      expect(reply, const DshUiReply(kind: DshUiReplyKind.choice, title: 'Title', value: 'A'));
    });

    test('an unknown body is still a reply', () {
      final reply = parseDshUiReply('[dsh-ui reply] X\nValue: down payment=30%');
      expect(reply!.kind, DshUiReplyKind.other);
      expect(reply.chipLabel, 'Value: down payment=30%');
      expect(parseDshUiReply('[dsh-ui reply]')!.chipLabel, 'Replied');
    });

    test('ordinary messages are not replies', () {
      expect(parseDshUiReply('Selected: Plan A'), isNull);
      expect(parseDshUiReply('OK [dsh-ui reply]'), isNull);
      expect(dshUiReplyChip('Hello'), isNull);
      expect(dshUiReplyChip('[dsh-ui reply] Plan\nConfirm'), 'Confirmed');
    });

    test('labels that contain the separator are matched whole', () {
      final reply = DshUiReply.choice(['Red, Green', 'Blue']);
      expect(reply.selectedIn(['Red, Green', 'Blue', 'Yellow']), ['Red, Green', 'Blue']);
      expect(reply.choices, ['Red, Green', 'Blue']);
    });
  });

  group('state from the message order (§3.5)', () {
    final view = assistant(2, 'Choose after reviewing');
    const reply = '[dsh-ui reply] Choose a plan\nSelect: Plan A';

    test('the last reply of a finished turn can be answered', () {
      final state = dshUiStateFor(items: [user(1, 'Compare for me'), view], messageId: view.id, running: false);
      expect(state, DshUiState.live);
      expect(state.canAnswer, isTrue);
    });

    test('a running turn disables it', () {
      expect(dshUiStateFor(items: [user(1, 'q'), view], messageId: view.id, running: true), DshUiState.running);
      final streaming = assistant(2, 'Choose after reviewing', streaming: true);
      expect(dshUiStateFor(items: [streaming], messageId: streaming.id, running: false), DshUiState.running);
    });

    test('a reply after it answers it; anything else expires it', () {
      final answered = dshUiStateFor(
        items: [view, user(3, reply), assistant(4, 'OK')],
        messageId: view.id,
        running: true,
      );
      expect(answered.interaction, DshUiInteraction.answered);
      expect(answered.reply!.value, 'Plan A');
      expect(dshUiStateFor(items: [view, user(3, 'Try a different approach')], messageId: view.id, running: false), DshUiState.expired);
      // Only the first user message after the view counts.
      expect(
        dshUiStateFor(items: [view, user(3, 'Wait'), user(5, reply)], messageId: view.id, running: false),
        DshUiState.expired,
      );
    });

    test('the model talking on (after a tool call) expires it', () {
      expect(
        dshUiStateFor(
          items: [
            view,
            tool('t1', 'bash', {'command': 'ls'}),
            assistant(4, 'Let me take a look first'),
          ],
          messageId: view.id,
          running: false,
        ),
        DshUiState.expired,
      );
      // An empty assistant step does not.
      expect(dshUiStateFor(items: [view, assistant(4, '  ')], messageId: view.id, running: false), DshUiState.live);
    });

    test('a prompt sent but not yet echoed already counts', () {
      final state = dshUiStateFor(items: [view], messageId: view.id, running: false, pending: [reply]);
      expect(state.interaction, DshUiInteraction.answered);
      expect(dshUiStateFor(items: [view], messageId: view.id, running: false, pending: ['Something else']), DshUiState.expired);
    });

    test('an unknown message is read-only', () {
      expect(dshUiStateFor(items: [view], messageId: 'a404', running: false), DshUiState.expired);
    });
  });

  group('which view a reply answers', () {
    DshUiView parse(String json) => (parseDshUiUncached(json) as DshUiParsed).view;

    final titled = parse(
      '{"type":"stack","title":"Choose a plan","children":['
      '{"type":"options","id":"plan","options":[{"label":"Plan A"},{"label":"Plan B"}]}]}',
    );

    test('titles must agree when both have one', () {
      final ok = dshUiAnswerFor(titled, DshUiReply.choice(['Plan B'], title: 'Choose a plan'));
      expect(ok!.selected, ['Plan B']);
      expect(dshUiAnswerFor(titled, DshUiReply.choice(['Plan B'], title: 'Another card')), isNull);
      expect(dshUiAnswerFor(titled, DshUiReply.choice(['Plan B'])), isNotNull);
    });

    test('a confirm reply needs a confirm', () {
      expect(dshUiAnswerFor(titled, DshUiReply.confirm(true)), isNull);
      final confirm = parse('{"type":"confirm","confirmLabel":"Start"}');
      expect(dshUiAnswerFor(confirm, DshUiReply.confirm(true, label: 'Start'))!.confirmed, isTrue);
    });

    test('free text only counts on a card that allows it', () {
      final free = parse(
        '{"type":"stack","children":['
        '{"type":"options","id":"plan","freetext":true,"options":[{"label":"Plan A"}]}]}',
      );
      final typed = dshUiAnswerFor(free, DshUiReply.choice(const [], freetext: 'Calculate again'));
      expect(typed!.selected, isEmpty);
      expect(typed.freetext, 'Calculate again');
      // Options and 'Other' can be answered together.
      final both = dshUiAnswerFor(free, DshUiReply.choice(['Plan A'], freetext: 'Don’t do anything yet'));
      expect(both!.selected, ['Plan A']);
      expect(both.freetext, 'Don’t do anything yet');
      // A card without freetext enabled does not accept this sentence.
      expect(dshUiAnswerFor(titled, DshUiReply.choice(const [], freetext: 'Calculate again')), isNull);
    });
  });
}
