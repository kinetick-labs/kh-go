// The quiet per-turn footnote (duration, steps, cost, tokens) that opens the
// turn's trajectory.

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../../plugins/native/native_model.dart' show NativeTurnNotes;
import '../../plugins/native/native_tone.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import '../run_info.dart';
import '../usage_sheet.dart' show formatTokens;

/// The **turn footnote** after a round ends: `47 s · 12 steps · approx. ¥0.03 · 360k tokens · 117 tokens/s ›`.
///
/// When space is tight, drop tokens, speed, step count, and cost in that order; duration always stays. Tap to open this run's trace.
class TurnFootnote extends StatelessWidget {
  const TurnFootnote({super.key, required this.trace, this.onTap, this.notes});

  final TurnTrace trace;
  final VoidCallback? onTap;

  /// What plugins say about this turn (`turn.note`): the first thing to go when it doesn't fit.
  final NativeTurnNotes? notes;

  /// Several formats from full to compact (use the first one that fits).
  static List<String> variants(TurnTrace trace, {String? note}) {
    final duration = trace.duration;
    final time = duration == null ? appL10n.commonInProgress : formatSpan(duration);
    final steps = trace.steps > 0 ? appL10n.chatTurnSteps(trace.steps) : null;
    final cost = turnCostLabel(trace);
    final tokens = trace.usage.isEmpty ? null : '${formatTokens(trace.usage.total)} tokens';
    final speed = turnSpeedLabel(trace);
    String join(List<String?> parts) => parts.whereType<String>().join(' · ');
    return [
      if (note != null) join([time, steps, cost, tokens, speed, note]),
      join([time, steps, cost, tokens, speed]),
      if (speed != null) join([time, steps, cost, speed]),
      join([time, steps, cost]),
      join([time, cost]),
      time,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final style = AppType.tabular(
      theme.textTheme.labelSmall!.copyWith(fontSize: 12, color: dsh.textTertiary, height: 1.3),
    );
    final notes = this.notes;
    final options = variants(trace, note: notes?.text);
    return Semantics(
      button: onTap != null,
      label: l10n.chatTurnFootnoteSemantics(options.first),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        customBorder: Squircle.border(AppShape.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          // Put into the Bleed(8) action row: left 8 aligns text with the body's left edge; right 4 is optical compensation,
          // The arrow glyph has about 5 of blank space on its right within a 16 grid; after padding, the stroke sits flush with the body's right edge.
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final room = constraints.maxWidth - 16;
                final text = options.firstWhere((o) => _width(context, o, style) <= room, orElse: () => options.last);
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: notes != null && text == options.first
                          ? _noted(text, notes, style, dsh)
                          : Text(text, maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: style),
                    ),
                    Icon(AppIcons.disclosure, size: 16, color: dsh.textTertiary),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// [text] ends with the notes: each in the tone its plugin asked for, the rest as it always is.
  static Widget _noted(String text, NativeTurnNotes notes, TextStyle style, DshColors dsh) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: text.substring(0, text.length - notes.text.length)),
        for (final (i, note) in notes.notes.indexed) ...[
          if (i > 0) const TextSpan(text: ' · '),
          TextSpan(
            text: note.text,
            style: TextStyle(color: nativeToneColor(dsh, note.tone)),
          ),
        ],
      ],
    ),
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.fade,
    style: style,
  );

  static double _width(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}
