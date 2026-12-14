// SPDX-FileCopyrightText: 2026 Fei2411 and the DS Bot contributors
// SPDX-License-Identifier: Apache-2.0
// See THIRD_PARTY_NOTICES.md.
// Modified: the `validateOptions` selection rules translated to Dart; the
// answer travels as a readable user message built only from visible labels
// (`[dsh-ui reply]` + `Choose:...`), and the card's state is derived from the
// message order instead of being stored.

import 'package:dsh_client/dsh_client.dart';

import '../../../l10n/l10n.dart';
import 'dsh_ui_model.dart';

/// Marker on the first line of a reply message. When the user taps a button in the view, messages sent by the app start with it.
const dshUiReplyMarker = '[dsh-ui reply]';

enum DshUiReplyKind {
  /// `Select: Option A` (multiple selections joined with ", ").
  choice,

  /// `Confirm` / `Confirm: Start`.
  confirm,

  /// `Cancel` / `Cancel: think again`.
  cancel,

  /// `Submit: unit price=5,000; quantity=2`: the form of an interactive card.
  form,

  /// The first line has a marker; the second line is unrecognized (hand-edited or a future format).
  other,
}

/// A `[dsh-ui reply]` message.
final class DshUiReply {
  const DshUiReply({required this.kind, this.title, this.value, this.freetext});

  /// Selection: [labels] joined with ", "; [freetext] is the line typed in "Other".
  factory DshUiReply.choice(List<String> labels, {String? title, String? freetext}) {
    final chosen = labels.map(_flat).whereType<String>().join(_join);
    return DshUiReply(
      kind: DshUiReplyKind.choice,
      title: _flat(title),
      value: chosen.isEmpty ? null : chosen,
      freetext: _flat(freetext),
    );
  }

  /// Confirm / Cancel. [label] is the text on the button; don't repeat it when it's the same as the default "Confirm" / "Cancel".
  factory DshUiReply.confirm(bool confirmed, {String? label, String? title}) {
    final kind = confirmed ? DshUiReplyKind.confirm : DshUiReplyKind.cancel;
    final fallback = confirmed ? DshUiConfirm.defaultConfirm : DshUiConfirm.defaultCancel;
    final flat = _flat(label);
    return DshUiReply(kind: kind, title: _flat(title), value: flat == null || flat == fallback ? null : flat);
  }

  /// Form: [fields] are "name=value", in the order in the form, using only the text visible on the card.
  factory DshUiReply.form(List<(String, String)> fields, {String? title}) {
    final body = [
      for (final (label, value) in fields)
        if (_flat(label) case final name?) '$name=${_flat(value) ?? '—'}',
    ].join(_fieldJoin);
    return DshUiReply(kind: DshUiReplyKind.form, title: _flat(title), value: body.isEmpty ? null : body);
  }

  final DshUiReplyKind kind;

  /// The view's title (the root node's `title`), used to identify which card is being answered.
  final String? title;

  /// Selection: the selected label; Confirm / Cancel: the button text (null for default text);
  /// other: the original text of the second line.
  final String? value;

  /// Choice: the sentence the user fills in under "Other"  (null if not filled).
  final String? freetext;

  /// The full text that was sent. Made up only of characters the user can see, with no hidden values.
  String get text {
    final head = title == null ? dshUiReplyMarker : '$dshUiReplyMarker $title';
    final body = switch (kind) {
      DshUiReplyKind.choice => [
        if (value != null && value!.isNotEmpty) appL10n.viewUiReplyChoice(value!),
        if (freetext != null && freetext!.isNotEmpty) appL10n.viewUiReplyOther(freetext!),
      ].join('\n'),
      DshUiReplyKind.confirm => value == null ? appL10n.commonConfirm : appL10n.viewUiReplyConfirm(value!),
      DshUiReplyKind.cancel => value == null ? appL10n.commonCancel : appL10n.viewUiReplyCancel(value!),
      DshUiReplyKind.form => appL10n.viewUiReplyForm(value ?? ''),
      DshUiReplyKind.other => value ?? '',
    };
    return body.isEmpty ? head : '$head\n$body';
  }

  /// Small labels on user bubbles: "Selected: Plan A", "Confirmed: Start", "Cancelled".
  String get chipLabel => switch (kind) {
    DshUiReplyKind.choice => switch ((value, freetext)) {
      (final chosen?, final typed?) when chosen.isNotEmpty && typed.isNotEmpty =>
        '${appL10n.viewUiChosen(chosen)} · ${appL10n.viewUiChosenOther(typed)}',
      (_, final typed?) when typed.isNotEmpty => appL10n.viewUiChosenOther(typed),
      _ => appL10n.viewUiChosen(value ?? ''),
    },
    DshUiReplyKind.confirm => value == null ? appL10n.viewUiConfirmed : appL10n.viewUiConfirmedValue(value!),
    DshUiReplyKind.cancel => value == null ? appL10n.commonCancelled : appL10n.viewUiCancelledValue(value!),
    DshUiReplyKind.form => value == null ? appL10n.viewUiSubmitted : appL10n.viewUiSubmittedValue(value!),
    DshUiReplyKind.other => value == null || value!.isEmpty ? appL10n.viewUiReplied : value!,
  };

  /// The selected label (split on ", "). When the label itself contains ", ", [selectedIn] is more accurate.
  List<String> get choices => kind == DshUiReplyKind.choice && value != null
      ? [
          for (final part in value!.split(_join))
            if (part.trim().isNotEmpty) part.trim(),
        ]
      : const [];

  /// Those in [labels] selected by this reply (preserving the order of [labels]). Matched by whole segment,
  /// Labels containing ", "  are also recognized.
  List<String> selectedIn(List<String> labels) {
    if (kind != DshUiReplyKind.choice || value == null) return const [];
    final padded = '$_join$value$_join';
    return [
      for (final label in labels)
        if (padded.contains('$_join$label$_join')) label,
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is DshUiReply &&
      other.kind == kind &&
      other.title == title &&
      other.value == value &&
      other.freetext == freetext;

  @override
  int get hashCode => Object.hash(kind, title, value, freetext);

  @override
  String toString() => text;
}

const _join = '、'; // l10n:keep reply selection protocol delimiter
const _fieldJoin = ';'; // l10n:keep reply form protocol delimiter

/// The "Other"  row: the answer the user fills in themselves. Both Chinese and English are recognized (written according to the UI language when sent).
final _otherLine = RegExp(r'^(other|Other)\s*[::]\s*(.*)$');
final _newlines = RegExp(r'\s*[\r\n]+\s*');
final _lineBreak = RegExp(r'\r?\n');
// l10n:keep legacy reply protocol parser
final _replyColon = RegExp(r'^(Select|Confirm|Cancel|Submit|Select|Confirm|Cancel|Submit)\s*(?:[::]\s*(.*))?$');

/// Collapse line breaks into spaces: both the label and title must stay on one line for the second line to be recognized.
String? _flat(String? text) {
  final flat = text?.replaceAll(_newlines, ' ').trim();
  return flat == null || flat.isEmpty ? null : flat;
}

/// Recognizes `[dsh-ui reply]` messages; returns null otherwise.
DshUiReply? parseDshUiReply(String text) {
  final trimmed = text.trimLeft();
  if (!trimmed.startsWith(dshUiReplyMarker)) return null;
  final lines = trimmed.split(_lineBreak);
  final head = lines.first.trim();
  final title = _flat(head.substring(dshUiReplyMarker.length));
  final body = [
    for (final line in lines.skip(1))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  if (body.isEmpty) return DshUiReply(kind: DshUiReplyKind.other, title: title);
  final first = body.first;
  // Only "Other" was filled in: it is still a selection, and the answer is the self-entered text.
  if (_otherLine.firstMatch(first) case final other?) {
    return DshUiReply(kind: DshUiReplyKind.choice, title: title, freetext: _flat(other.group(2)));
  }
  final colon = _replyColon.firstMatch(first);
  if (colon == null) {
    return DshUiReply(kind: DshUiReplyKind.other, title: title, value: first);
  }
  final value = _flat(colon.group(2));
  final kind = switch (colon.group(1)) {
    // l10n:keep legacy reply protocol value
    'Select' || 'Select' => DshUiReplyKind.choice,
    // l10n:keep legacy reply protocol value
    'Confirm' || 'Confirm' => DshUiReplyKind.confirm,
    // l10n:keep reply protocol value
    'Submit' || 'Submit' => DshUiReplyKind.form,
    _ => DshUiReplyKind.cancel,
  };
  // "Other:..." follows on the same line: only meaningful for choices.
  final freetext = kind == DshUiReplyKind.choice && body.length > 1
      ? _flat(_otherLine.firstMatch(body[1])?.group(2))
      : null;
  return DshUiReply(kind: kind, title: title, value: value, freetext: freetext);
}

// ───────────────────────── Interaction state ─────────────────────────

enum DshUiInteraction {
  /// Clickable: the last assistant message in the conversation, this round has ended, and there are no user messages after it.
  live,

  /// This round is still running: disabled, so a click doesn't turn into an interjection.
  running,

  /// The first user message afterward is `[dsh-ui reply]`: highlights the selection, read-only.
  answered,

  /// What follows is an ordinary message (or the model has already gone on to say something else): read-only, do not mark as the answer.
  expired,
}

/// The interaction state of views in one assistant message. Not stored separately; inferred from message order.
final class DshUiState {
  const DshUiState(this.interaction, {this.reply});

  static const live = DshUiState(DshUiInteraction.live);
  static const running = DshUiState(DshUiInteraction.running);
  static const expired = DshUiState(DshUiInteraction.expired);

  final DshUiInteraction interaction;

  /// The reply for [DshUiInteraction.answered].
  final DshUiReply? reply;

  bool get canAnswer => interaction == DshUiInteraction.live;

  @override
  bool operator ==(Object other) => other is DshUiState && other.interaction == interaction && other.reply == reply;

  @override
  int get hashCode => Object.hash(interaction, reply);

  @override
  String toString() => 'DshUiState(${interaction.name}, $reply)';
}

/// Derives the view state in the assistant message [messageId] from the four cases of [DshUiInteraction].
///
/// [items] are the conversation's messages (`ChatState.items`); [running] is whether this turn is still running
/// (`ChatState.running`), [pending] is the message body that has been sent but has not yet appeared in the record
/// (`ChatState.pending`'s `text`, in send order): just after the button is tapped, before the server echoes it back
/// it already counts as "answered".
DshUiState dshUiStateFor({
  required List<ChatItem> items,
  required String messageId,
  required bool running,
  List<String> pending = const [],
}) {
  // Scan backwards: live drafts and recent replies sit at the tail.
  var index = -1;
  for (var i = items.length - 1; i >= 0; i--) {
    final item = items[i];
    if (item is AssistantChatItem && item.id == messageId) {
      index = i;
      break;
    }
  }
  if (index < 0) return DshUiState.expired;
  final message = items[index] as AssistantChatItem;
  var laterReply = false;
  for (var i = index + 1; i < items.length; i++) {
    final item = items[i];
    if (item is UserChatItem) return _after(item.text);
    if (item is AssistantChatItem && item.text.trim().isNotEmpty) laterReply = true;
  }
  if (pending.isNotEmpty) return _after(pending.first);
  if (laterReply) return DshUiState.expired;
  return (running || message.streaming) ? DshUiState.running : DshUiState.live;
}

/// [dshUiStateFor] for any transcript (a DS Bot's too): [later] is what came after the
/// message, in order, the person's and the assistant's.
DshUiState dshUiStateAfter(
  Iterable<({bool user, String text})> later, {
  required bool running,
  List<String> pending = const [],
}) {
  var laterReply = false;
  for (final item in later) {
    if (item.user) return _after(item.text);
    if (item.text.trim().isNotEmpty) laterReply = true;
  }
  if (pending.isNotEmpty) return _after(pending.first);
  if (laterReply) return DshUiState.expired;
  return running ? DshUiState.running : DshUiState.live;
}

DshUiState _after(String userText) {
  final reply = parseDshUiReply(userText);
  return reply == null ? DshUiState.expired : DshUiState(DshUiInteraction.answered, reply: reply);
}

/// Whether [reply] answers [view], and what it answered. Titles don't match (both have titles and they differ), or
/// The answer cannot be found in the view; return null: that card is drawn as "invalid".
DshUiAnswer? dshUiAnswerFor(DshUiView view, DshUiReply reply) {
  final title = reply.title;
  if (title != null && view.title != null && title != view.title) return null;
  switch (reply.kind) {
    case DshUiReplyKind.choice:
      for (final node in view.answerNodes) {
        if (node is! DshUiOptions) continue;
        final picked = reply.selectedIn(node.labels);
        // The line you fill in yourself only matters for tabs with freetext enabled.
        final typed = node.freetext ? reply.freetext : null;
        if (picked.isEmpty && (typed == null || typed.isEmpty)) continue;
        // Single-select accepts only one (following DS Bot's selection rules).
        return DshUiAnswer(
          nodePath: node.path,
          selected: node.multi ? picked : picked.take(1).toList(),
          freetext: typed,
        );
      }
      return null;
    case DshUiReplyKind.confirm:
    case DshUiReplyKind.cancel:
      for (final node in view.answerNodes) {
        if (node is DshUiConfirm) {
          return DshUiAnswer(nodePath: node.path, confirmed: reply.kind == DshUiReplyKind.confirm);
        }
      }
      return null;
    case DshUiReplyKind.form:
      for (final node in view.nodes) {
        if (node is DshUiControlContainer && node.kind == 'form') return DshUiAnswer(nodePath: node.path);
      }
      return null;
    case DshUiReplyKind.other:
      return null;
  }
}

/// What to highlight in the answered view.
final class DshUiAnswer {
  const DshUiAnswer({required this.nodePath, this.selected = const [], this.freetext, this.confirmed});

  /// The component being answered (`view.children[1]`).
  final String nodePath;

  /// The label selected by `options`.
  final List<String> selected;

  /// The line the user filled in under "Other" in `options` (null when empty).
  final String? freetext;

  /// `confirm`: true confirms, false cancels; null when not confirm.
  final bool? confirmed;
}
