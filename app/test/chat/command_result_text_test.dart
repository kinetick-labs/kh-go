import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/ui/chat/widgets/command_result_text.dart';
import 'package:flutter_test/flutter_test.dart';

String? copy(String name, String text) => commandResultCopy(CommandNotice(id: 'c', name: name, text: text, done: true));

void main() {
  final cases = <(String, String, String)>[
    ('compact', 'Compacted 9 history items (~34000 tokens).', 'Compressed 9 history entries (about 34K tokens)'),
    ('compact', 'No compactable history yet.', 'Nothing to compress yet'),
    ('compact', 'Compaction cancelled.', 'Compression canceled'),
    (
      'compact',
      'Compaction is unavailable because this process has an active compaction, or the agent is not idle.',
      'Busy, compress later',
    ),
    ('compact', 'Compaction finished, but the session could not be saved.', 'Compressed, but could not save'),
    ('compact', 'Usage: /compact (no arguments)', '/compact without arguments'),
    (
      'compact',
      'The history selected for compaction changed before it could be replaced. The attempt is recorded in the session log.',
      'The conversation changed, please try again',
    ),
    (
      'compact',
      'Compaction could not produce a useful summary. The attempt is recorded in the session log.',
      'Could not complete compression; please try again',
    ),
    (
      'compact',
      'Compaction did not finish cleanly; some session history may have changed. Inspect the current session state before retrying.',
      'Compression not finished, please check the conversation',
    ),
    ('plan', 'Plan mode on. Use /plan off to leave.', 'Entered plan mode'),
    ('plan', 'Entering plan mode (applies from the next step). Use /plan off to leave.', 'Enter plan mode starting next step'),
    ('plan', 'Plan mode off.', 'Exited plan mode'),
    ('plan', 'Leaving plan mode (applies from the next step).', 'Exit plan mode starting next step'),
    ('plan', 'Plan mode entry cancelled.', 'Cancelled entering plan mode'),
    ('plan', 'Plan mode is already inactive.', 'Plan mode is not currently enabled'),
    ('plan', 'Attachments cannot accompany /plan off.', 'Files cannot be attached when exiting plan mode'),
    ('permission', 'preset auto', 'Switched to automatic review'),
    ('permission', 'preset read-only', 'Switched to view-only'),
    ('permission', 'current preset workspace-write (available: read-only, workspace-write, auto)', 'Current permission: modify within workspace'),
    ('permission', 'unknown preset "bad" (available: read-only, workspace-write)', 'No such permission preset'),
    ('feedback', 'Feedback recorded for session s1\nAnonymous user: anonymous-123.', 'Feedback submitted'),
    ('feedback', 'Feedback text is required. Usage: /feedback <text>', 'Write feedback before sending'),
    ('goal', 'No goal to clear.', 'No goal yet'),
    ('goal', 'Goal cleared.', 'Goal cleared'),
    ('goal', 'No goal is currently set.\nUsage: /goal [<objective>|clear|edit <objective>|pause|resume]', 'No goal yet'),
    (
      'goal',
      'Goal editing requires a replacement objective.\nUsage: /goal [<objective>|clear|edit <objective>|pause|resume]',
      'Write a new goal before sending',
    ),
    (
      'goal',
      'Attachments only accompany a goal objective: /goal <objective> or /goal edit <objective>.',
      'Attachments must be sent together with the target',
    ),
    (
      'goal',
      'The goal command is not valid for the current state. Run /goal to view available commands.',
      'Cannot execute right now; please check the target',
    ),
  ];
  for (final (name, text, expected) in cases) {
    test('$name: $text', () {
      expect(copy(name, text), expected);
      expect(copy(name, '$text extra'), isNull);
      expect(copy('plugin-command', text), isNull);
    });
  }
  test('goal state has at most three lines and preserves the objective', () {
    for (final phase in ['active', 'paused', 'blocked', 'complete']) {
      final raw =
          'Goal updated\nStatus: $phase\n${phase == 'blocked' ? 'Blocker: TOOL: waiting\n' : ''}'
          'Objective: First line\nSecond line\nRounds: 2/10\nActivation: armed\n\n'
          'Commands: /goal edit <objective>, /goal pause, /goal clear';
      final result = copy('goal', raw)!;
      expect(result.split('\n'), hasLength(3));
      expect(result, contains('First line Second line'));
      expect(result, endsWith('Round 2/10'));
      expect(copy('goal', '$raw\nextra'), isNull);
    }
  });
  test('plugin alternatives and Chinese text are left alone', () {
    for (final name in ['compact', 'goal', 'plan', 'feedback', 'permission']) {
      expect(copy(name, 'Completed'), isNull);
      expect(copy(name, 'Plugin says done.'), isNull);
    }
  });
}
