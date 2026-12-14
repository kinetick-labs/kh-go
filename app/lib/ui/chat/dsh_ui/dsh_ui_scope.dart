import 'package:flutter/widgets.dart';

import 'dsh_ui_reply.dart';

/// Sends a user message; returns false when it cannot be sent (the view becomes tappable again).
typedef DshUiSend = Future<bool> Function(String text);

/// The context a view in an assistant message needs. `MarkdownBody`'s `codeBuilder` must be
/// A static tear-off (gpt_markdown compares config by identity), so what interaction needs is provided by
/// This layer wrapping `AssistantMessage` provides it; `DshUiBlock` reads it from context.
///
/// Without it, the view is read-only (for example, previewing a piece of Markdown on another page).
class DshUiScope extends InheritedWidget {
  const DshUiScope({
    super.key,
    required this.sessionId,
    required this.messageId,
    required this.state,
    this.onReply,
    this.onAskResend,
    required super.child,
  });

  final String sessionId;

  /// The id of this assistant message (`AssistantChatItem.id`).
  final String messageId;

  /// Interaction state derived by `dshUiStateFor` from message order.
  final DshUiState state;

  /// The user tapped an option / confirmed: sends a `[dsh-ui reply]` message (`ChatController.send`).
  final DshUiSend? onReply;

  /// When the view format is wrong, "make it resend": send a message explaining the error.
  final DshUiSend? onAskResend;

  static DshUiScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<DshUiScope>();

  @override
  bool updateShouldNotify(DshUiScope old) =>
      old.sessionId != sessionId ||
      old.messageId != messageId ||
      old.state != state ||
      old.onReply != onReply ||
      old.onAskResend != onAskResend;
}
