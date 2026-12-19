// The dock above the composer (KH Go's `conversation.input.dock`): the todo
// bar, then the goal bar, stacked over the activity strip in the composer
// column (on the chat page, cards of one deck: dock_stack.dart).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/chat_state.dart';
import '../../../state/goal_dock_state.dart';
import '../../../ui_config/ui_config.dart' show UiHideItem, uiHiddenProvider;
import 'dock_pill.dart';
import 'goal_bar.dart';
import 'goal_sheet.dart';
import 'timeline_bar.dart';
import 'todo_bar.dart';

/// Dock area above the input bar: to-dos on top, goals below (official order: Todo, Goal), and further down
/// These are the thinking pill and input bar. Each bar grows / retracts on its own; when neither is present, height is zero.
///
/// Placed in the input bar's column (same column as the banner and reasoning pill), the list's bottom edge, background scrim
/// Follows the height of the whole column; no separate slot is needed. The chat page hands the two bars separately to
/// `DockStack` (dock_stack.dart, can stack into a pile); here is the non-stacking column.
class ChatDock extends StatelessWidget {
  const ChatDock({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context) {
    // Both bars blur the same backdrop and never overlap: one sample.
    return BackdropGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TimelineDockSlot(sessionId: sessionId),
          TodoDockSlot(sessionId: sessionId),
          GoalDockSlot(sessionId: sessionId),
        ],
      ),
    );
  }
}

/// The todo bar's slot: 0 high without a list.
class TodoDockSlot extends ConsumerWidget {
  const TodoDockSlot({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(uiHiddenProvider(UiHideItem.todoPill));
    final (items, running) = ref.watch(chatProvider(sessionId).select((s) => (s.todos, s.running)));
    final todos = hidden ? null : TodoDockSummary.of(items, running: running);
    return DockSlot(
      key: const ValueKey('todo'),
      child: todos == null ? null : TodoBar(key: ValueKey(sessionId), summary: todos),
    );
  }
}

/// The goal bar's slot: 0 high without a goal.
class GoalDockSlot extends ConsumerWidget {
  const GoalDockSlot({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(uiHiddenProvider(UiHideItem.goalBar));
    final goal = ref.watch(goalDockProvider(sessionId));
    return DockSlot(
      key: const ValueKey('goal'),
      child: hidden || goal == null ? null : GoalBar(goal: goal, onTap: () => runGoalActions(context, ref, sessionId)),
    );
  }
}
