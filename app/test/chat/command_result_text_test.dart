import 'package:kh_app/state/chat_state.dart';
import 'package:kh_app/ui/chat/widgets/command_result_text.dart';
import 'package:flutter_test/flutter_test.dart';

String? copy(String name, String text) => commandResultCopy(CommandNotice(id: 'c', name: name, text: text, done: true));

void main() {
  final cases = <(String, String, String)>[
    ('compact', 'Compacted 9 history items (~34000 tokens).', 'Compacted 9 history items (~34K tokens)'),
    ('compact', 'No compactable history yet.', 'Nothing to compact yet'),
    ('compact', 'Compaction cancelled.', 'Compaction cancelled'),
    (
      'compact',
      'Compaction is unavailable because this process has an active compaction, or the agent is not idle.',
      'Busy. Try compacting later.',
    ),
    ('compact', 'Compaction finished, but the session could not be saved.', 'Compacted, but couldn’t save'),
    ('compact', 'Usage: /compact (no arguments)', '/compact takes no arguments'),
    (
      'compact',
      'The history selected for compaction changed before it could be replaced. The attempt is recorded in the session log.',
      'The chat changed. Try again.',
    ),
    (
      'compact',
      'Compaction could not produce a useful summary. The attempt is recorded in the session log.',
      'Couldn’t compact. Try again.',
    ),
    (
      'compact',
      'Compaction did not finish cleanly; some session history may have changed. Inspect the current session state before retrying.',
      'Compaction incomplete. Check the chat.',
    ),
    ('plan', 'Plan mode on. Use /plan off to leave.', 'Plan mode on'),
    ('plan', 'Entering plan mode (applies from the next step). Use /plan off to leave.', 'Plan mode starts next step'),
    ('plan', 'Plan mode off.', 'Plan mode off'),
    ('plan', 'Leaving plan mode (applies from the next step).', 'Plan mode ends next step'),
    ('plan', 'Plan mode entry cancelled.', 'Plan mode entry cancelled'),
    ('plan', 'Plan mode is already inactive.', 'Plan mode is off'),
    ('plan', 'Attachments cannot accompany /plan off.', 'Can’t attach files when leaving plan mode'),
    ('permission', 'preset auto', 'Switched to Auto review'),
    ('permission', 'preset read-only', 'Switched to Read only'),
    ('permission', 'current preset workspace-write (available: read-only, workspace-write, auto)', 'Current permissions: Workspace write'),
    ('permission', 'unknown preset "bad" (available: read-only, workspace-write)', 'No such permission preset'),
    ('feedback', 'Feedback recorded for session s1\nAnonymous user: anonymous-123.', 'Feedback submitted'),
    ('feedback', 'Feedback text is required. Usage: /feedback <text>', 'Add feedback before sending'),
    ('goal', 'No goal to clear.', 'No goal yet'),
    ('goal', 'Goal cleared.', 'Goal cleared'),
    ('goal', 'No goal is currently set.\nUsage: /goal [<objective>|clear|edit <objective>|pause|resume]', 'No goal yet'),
    (
      'goal',
      'Goal editing requires a replacement objective.\nUsage: /goal [<objective>|clear|edit <objective>|pause|resume]',
      'Add a new goal before sending',
    ),
    (
      'goal',
      'Attachments only accompany a goal objective: /goal <objective> or /goal edit <objective>.',
      'Send attachments with a goal',
    ),
    (
      'goal',
      'The goal command is not valid for the current state. Run /goal to view available commands.',
      'Can’t do that now. Check the goal.',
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
          'Objective: 第一行\n第二行\nRounds: 2/10\nActivation: armed\n\n'
          'Commands: /goal edit <objective>, /goal pause, /goal clear';
      final result = copy('goal', raw)!;
      expect(result.split('\n'), hasLength(3));
      expect(result, contains('第一行 第二行'));
      final status = switch (phase) {
        'active' => 'In progress',
        'paused' => 'Paused',
        'blocked' => 'Needs attention',
        _ => 'Completed',
      };
      expect(result, endsWith('$status · Round 2/10'));
      expect(copy('goal', '$raw\nextra'), isNull);
    }
  });
  test('plugin alternatives and Chinese text are left alone', () {
    for (final name in ['compact', 'goal', 'plan', 'feedback', 'permission']) {
      expect(copy(name, '已完成'), isNull);
      expect(copy(name, 'Plugin says done.'), isNull);
    }
  });
}
