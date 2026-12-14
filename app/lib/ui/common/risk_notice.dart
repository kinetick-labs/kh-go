// Risk notices: what happens before an action that widens what AI may do on
// its own, or hands it private data.
//
//   high confirm each time every time; the main key in the danger colour, nothing
//                     to silence it
//   medium first confirmation until confirmed with "Don't ask again" ticked — ticked by
//                     default, so it shows once unless the person unticks it
//
// The third tier, Inline Explanation, is a line next to the control (a tile's subtitle,
// a page footnote, `PluginTrustNote`) and needs nothing from here. Deletions
// keep their centred confirm dialogs: an object with a name and one verb.
//
// Both tiers look the same: a locked sheet (`SheetDismissal.button`: × and
// back mean no), the question as its title, the consequence in a sentence,
// one main key that names the action, and "✦ Not sure? Ask AI"  under it where
// the guide covers the topic.
//
// ```
// ╭────────────────────────────────────────╮
// │ Always skip confirmation?                        (×) │
// │ Opening apps, tapping, sending, deleting — all done directly,     │
// │ It won't ask you again.                  │
// │ ☑ Don't show again (medium only) │
// │ ┌────────────────────────────────────┐ │
// │ │             always skip confirmation │ │  48, 20 from both sides
// │ └────────────────────────────────────┘ │
// │            ✦ Not sure? Ask AI │  centred
// ╰────────────────────────────────────────╯
// ```

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../../state/ask_ai.dart';
import '../../state/risk_notice_store.dart';
import '../theme/theme.dart';
import 'app_sheet.dart';
import 'ask_ai.dart';

enum RiskLevel {
  /// Each confirmation.
  high,

  /// First confirmation, with "Don't show again".
  medium,
}

/// One notice: what it asks, what the main key says, and where "Ask AI"  goes.
@immutable
class RiskNotice {
  const RiskNotice({
    required this.id,
    required this.level,
    required this.title,
    required this.body,
    required this.action,
    this.ask,
  });

  /// Stable: "Don't show again" is stored under it.
  final String id;
  final RiskLevel level;

  /// The question, read whole (it wraps rather than being cut).
  final String title;

  /// The consequence, in a sentence.
  final String body;

  /// The main key: the action itself ( "Allow Read/Write"), never "OK".
  final String action;

  /// The question "Not sure? Ask AI" asks; none where the guide is silent.
  final AskAiTopic? ask;
}

/// Every notice in one place, so the ids stay stable and the copy is read
/// together.
abstract final class RiskNotices {
  /// Phone control › Confirmation method › Always skip confirmation.
  static RiskNotice get phoneConfirmAlways => RiskNotice(
    id: 'phone.confirm-always',
    level: RiskLevel.high,
    title: appL10n.phoneConfirmAlwaysTitle,
    body: appL10n.phoneConfirmAlwaysBody,
    action: appL10n.riskConfirmAlwaysAction,
    ask: AskAiTopic.phoneAlways,
  );

  /// App list: don't touch → as usual ([fromDeny]) or confirm every step → as usual.
  static RiskNotice appRule(String app, {required bool fromDeny}) => RiskNotice(
    id: fromDeny ? 'phone.app-rule.allow' : 'phone.app-rule.skip-steps',
    level: RiskLevel.high,
    title: fromDeny ? appL10n.phoneAppRulesLoosenTitle(app) : appL10n.phoneAppRulesSkipStepsTitle(app),
    body: fromDeny ? appL10n.phoneAppRulesLoosenBody : appL10n.phoneAppRulesSkipStepsBody,
    action: appL10n.phoneAppRulesAcceptRisk,
    ask: AskAiTopic.appRules,
  );

  /// Settings › Auto-run commands, and the Full access preset.
  static RiskNotice get fullAccess => RiskNotice(
    id: 'permission.full-access',
    level: RiskLevel.high,
    title: appL10n.hubSettingsFullAccessTitle,
    body: appL10n.hubSettingsFullAccessBody,
    action: appL10n.riskFullAccessAction,
    ask: AskAiTopic.fullAccess,
  );

  /// The Auto Review preset: the model still checks each action.
  static RiskNotice get autoReview => RiskNotice(
    id: 'permission.auto-review',
    level: RiskLevel.medium,
    title: appL10n.featuresPermissionAutoTitle,
    body: appL10n.featuresPermissionAutoWarning,
    action: appL10n.riskAutoReviewAction,
  );

  /// Settings › Access phone files.
  static RiskNotice get phoneFiles => RiskNotice(
    id: 'settings.phone-files',
    level: RiskLevel.high,
    title: appL10n.hubSettingsStorageTitle,
    body: appL10n.hubSettingsStorageBody,
    action: appL10n.hubSettingsStorageAllow,
    ask: AskAiTopic.phoneFiles,
  );

  /// The same, picked on first run: no engine runs yet, nothing restarts.
  static RiskNotice get phoneFilesFirstRun => RiskNotice(
    id: 'settings.phone-files',
    level: RiskLevel.high,
    title: appL10n.hubSettingsStorageTitle,
    body: appL10n.accessFilesRiskBody,
    action: appL10n.hubSettingsStorageAllow,
    ask: AskAiTopic.phoneFiles,
  );

  /// The approval card's Allow for this conversation: this conversation only, until restart.
  static RiskNotice get allowForChat => RiskNotice(
    id: 'chat.allow-for-chat',
    level: RiskLevel.medium,
    title: appL10n.riskAllowForChatTitle,
    body: appL10n.riskAllowForChatBody,
    action: appL10n.riskAllowForChatAction,
    ask: AskAiTopic.allowForChat,
  );

  /// Do Not Disturb mode › Root and Auto-restore accessibility's Request root access: the root manager's
  /// own prompt comes next.
  static RiskNotice get rootChannel => RiskNotice(
    id: 'phone.root',
    level: RiskLevel.medium,
    title: appL10n.phonePrivilegedRootRiskTitle,
    body: appL10n.phonePrivilegedRootRiskBody,
    action: appL10n.phonePrivilegedRootPrepare,
  );

  /// Pet › Show outside app, before the trip to "Display over other apps".
  static RiskNotice get petOverlay => RiskNotice(
    id: 'pets.overlay-permission',
    level: RiskLevel.medium,
    title: appL10n.riskPetOverlayTitle,
    body: appL10n.riskPetOverlayBody,
    action: appL10n.riskPetOverlayAction,
  );
}

/// What the sheet was left with (null: × or back).
enum RiskChoice {
  /// The main key.
  proceed,

  /// The main key with "Don't show again" ticked.
  proceedSilenced,

  /// "Not sure? Ask AI."
  ask,
}

/// Shows [notice] (a medium one only until it was confirmed with "Don't show again")
/// and resolves true to go ahead.  "Ask AI"  resolves false and opens the
/// question in a new conversation.
Future<bool> confirmRisk(
  BuildContext context,
  RiskNotice notice, {
  ValueChanged<ModalRoute<Object?>>? onRouteChanged,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final store = container.read(riskNoticeStoreProvider);
  if (notice.level == RiskLevel.medium && await store.silenced(notice.id)) return true;
  if (!context.mounted) return false;
  final ask = container.read(askAiAvailableProvider) ? notice.ask : null;
  final choice = await showAppSheet<RiskChoice>(
    context,
    dismissal: SheetDismissal.button,
    isScrollControlled: true,
    onRouteChanged: onRouteChanged == null ? null : (route, _) => onRouteChanged(route),
    builder: (_) => RiskNoticeSheet(notice: notice, canAsk: ask != null),
  );
  switch (choice) {
    case RiskChoice.proceed:
      return true;
    case RiskChoice.proceedSilenced:
      await store.silence(notice.id);
      return true;
    case RiskChoice.ask:
      if (context.mounted) unawaited(askAi(context, ask!));
      return false;
    case null:
      return false;
  }
}

/// The notice's sheet; pops a [RiskChoice].
class RiskNoticeSheet extends StatefulWidget {
  const RiskNoticeSheet({super.key, required this.notice, this.canAsk = false});

  final RiskNotice notice;

  /// Shows "Not sure? Ask AI" (the notice has a question and Ask AI is available).
  final bool canAsk;

  /// The main key's height at 1× text (it grows with larger text).
  static const buttonHeight = 48.0;

  @override
  State<RiskNoticeSheet> createState() => _RiskNoticeSheetState();
}

class _RiskNoticeSheetState extends State<RiskNoticeSheet> {
  var _silence = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final notice = widget.notice;
    final high = notice.level == RiskLevel.high;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(notice.title, maxLines: null),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: kSheetGutter),
                    child: Text(
                      notice.body,
                      style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                  if (!high)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: SilenceToggle(value: _silence, onChanged: (v) => setState(() => _silence = v)),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(kSheetGutter, 20, kSheetGutter, 0),
            child: FilledButton(
              key: const ValueKey('risk-confirm'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(RiskNoticeSheet.buttonHeight),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                backgroundColor: high ? colors.danger : null,
                foregroundColor: high ? colors.onDanger : null,
              ),
              onPressed: () =>
                  Navigator.pop(context, !high && _silence ? RiskChoice.proceedSilenced : RiskChoice.proceed),
              child: Text(notice.action, textAlign: TextAlign.center),
            ),
          ),
          if (widget.canAsk)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Center(child: AskAiLink(onPressed: () => Navigator.pop(context, RiskChoice.ask))),
            ),
          SizedBox(height: widget.canAsk ? 6 : 16),
        ],
      ),
    );
  }
}

/// '☑ Don't show again': the box's visible square on the sheet's 20 gutter, the
/// whole line one tap target.
class SilenceToggle extends StatelessWidget {
  const SilenceToggle({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  /// The compact, shrink-wrapped checkbox is 32 square around its 18 box.
  static const boxInset = (32 - 18) / 2;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: kSheetGutter - boxInset, end: kSheetGutter),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: MergeSemantics(
          child: InkWell(
            key: const ValueKey('risk-silence'),
            borderRadius: AppShape.radiusSm,
            onTap: () {
              Feel.toggle(!value);
              onChanged(!value);
            },
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: value,
                    onChanged: feelCheck((v) => onChanged(v ?? false)),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      context.l10n.riskDontShowAgain,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
