// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme/app_icons.dart';
import '../theme/semantic_colors.dart';

/// KH Go tool name → visual category / icon / default Chinese verb.
///
/// Name comes from the built-in toolkit of `@deepseek-ai/dsh` 0.2.0-rc.2:
/// dsh-tool-bash、-pwsh、-jobs、-fs、-fs-search、-str-replace-editor、-web、
/// -todo、-goal、-ask-user、-subagent、-subagent-control、-workflow、-skill、
/// -present, -ralph. MCP tools look like `mcp__server__tool`.
abstract final class ToolGlyphs {
  static ToolTone toneFor(String name) => switch (name) {
    'bash' || 'pwsh' || 'job_output' || 'job_list' || 'job_kill' => ToolTone.terminal,
    'read' || 'read_image' || 'present' => ToolTone.read,
    'write' || 'edit' || 'str_replace_editor' => ToolTone.edit,
    'grep' || 'glob' => ToolTone.search,
    'web_fetch' || 'web_search' => ToolTone.web,
    'subagent' ||
    'send_message' ||
    'interrupt_agent' ||
    'list_subagent_models' ||
    'workflow' ||
    'ralph' ||
    'skill' ||
    'peers' ||
    'peers_send' ||
    'peers_wait' ||
    'peers_read' ||
    'peers_work' => ToolTone.agent,
    'todo_write' || 'create_goal' || 'get_goal' || 'update_goal' || 'ask_user_question' => ToolTone.plan,
    _ => ToolTone.neutral,
  };

  static IconData iconFor(String name) => switch (name) {
    'bash' || 'pwsh' => AppIcons.terminal,
    'job_output' || 'job_list' || 'job_kill' => AppIcons.jobs,
    'read' => AppIcons.document,
    'read_image' => AppIcons.image,
    'present' => AppIcons.artifacts,
    'write' || 'edit' || 'str_replace_editor' => AppIcons.edit,
    'grep' => AppIcons.search,
    'glob' => AppIcons.folderOpen,
    'web_fetch' => AppIcons.web,
    'web_search' => AppIcons.webSearch,
    'subagent' ||
    'send_message' ||
    'interrupt_agent' ||
    'peers' ||
    'peers_send' ||
    'peers_wait' ||
    'peers_read' ||
    'peers_work' => AppIcons.subagents,
    'workflow' || 'ralph' => AppIcons.workflow,
    'skill' => AppIcons.skill,
    'todo_write' => AppIcons.todo,
    'create_goal' || 'get_goal' || 'update_goal' => AppIcons.goal,
    'ask_user_question' => AppIcons.question,
    _ when name.startsWith('mcp__') => AppIcons.plugin,
    _ => AppIcons.tool,
  };

  /// The default verb for the tool row title. The business layer can override it when it has a more specific summary.
  static String labelFor(String name) => switch (name) {
    'bash' || 'pwsh' => appL10n.botsGlyphRun,
    'job_output' => appL10n.botsGlyphJobOutput,
    'job_list' => appL10n.botsGlyphJobs,
    'job_kill' => appL10n.botsGlyphStopJob,
    'read' => appL10n.botsGlyphRead,
    'read_image' => appL10n.botsGlyphImage,
    'present' => appL10n.botsGlyphDeliver,
    'write' => appL10n.botsGlyphWrite,
    'edit' || 'str_replace_editor' => appL10n.commonEdit,
    'grep' => appL10n.botsGlyphSearch,
    'glob' => appL10n.botsGlyphFindFiles,
    'web_fetch' => appL10n.botsGlyphOpenWeb,
    'web_search' => appL10n.botsGlyphWebSearch,
    'subagent' => appL10n.botsGlyphSubagent,
    'send_message' => appL10n.botsGlyphMessageAgent,
    'interrupt_agent' => appL10n.botsGlyphInterruptAgent,
    'list_subagent_models' => appL10n.botsGlyphListModels,
    'workflow' => appL10n.botsGlyphWorkflow,
    'ralph' => appL10n.botsGlyphLoop,
    'skill' => appL10n.botsGlyphSkill,
    'todo_write' => appL10n.botsGlyphTodo,
    'create_goal' => appL10n.botsGlyphSetGoal,
    'get_goal' => appL10n.botsGlyphViewGoal,
    'update_goal' => appL10n.botsGlyphUpdateGoal,
    'ask_user_question' => appL10n.botsGlyphAsk,
    'peers' => appL10n.peersToolList,
    'peers_send' => appL10n.peersToolSend,
    'peers_wait' => appL10n.peersToolWait,
    'peers_read' => appL10n.peersToolRead,
    'peers_work' => appL10n.peersWorkLook,
    _ when name.startsWith('mcp__') => name.split('__').last,
    _ => name,
  };
}

/// Tool category icon block: continuous rounded squares + category color.
///
/// A square rather than a circle: circular avatars are the language of "people"; tools are "operations".
/// Default size 22, aligned with KH Go's official 24px single-line tool row; card headers can use 32.
class ToolGlyph extends StatelessWidget {
  const ToolGlyph({super.key, required this.name, this.size = 22});

  /// KH Go tool name (e.g. `bash`, `str_replace_editor`, `mcp__github__search`).
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = DshColors.of(context).tool(ToolGlyphs.toneFor(name));
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: background,
          shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.all(Radius.circular(size * 0.32))),
        ),
        child: Icon(ToolGlyphs.iconFor(name), size: size * 0.6, color: foreground),
      ),
    );
  }
}
