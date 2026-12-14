/// Interactive replies (dsh-ui): the model writes a ```` ```dsh-ui ```` fence in its reply, inside which is a
/// JSON blueprint; the app draws it with native components.
///
/// Access point:
/// - `MarkdownBody._codeBuilder`: returns [DshUiBlock] when the language is `dsh-ui`;
/// - `MarkdownBody.repairBareViews`: when the model forgets to write fences, bare JSON is also rendered as a view
///   ([fenceBareDshUiViews] adds fences);
/// - Wrap `AssistantMessage` in [DshUiScope] (state pushed with [dshUiStateFor]);
/// - User bubble: [parseDshUiReply] recognizes the reply and draws [DshUiReply.chipLabel];
/// - Copy / share / export: [dshUiPlainText] turns the block into a one-line summary.
library;

export 'dsh_ui_block.dart' show DshUiBlock, DshUiFallback, dshUiReplyChip;
export 'dsh_ui_model.dart';
export 'dsh_ui_reply.dart';
export 'dsh_ui_reply_chip.dart';
export 'dsh_ui_scope.dart';
export 'dsh_ui_skeleton.dart' show DshUiSkeleton, guessDshUiShape;
export 'dsh_ui_widgets.dart' show DshUiCard;
