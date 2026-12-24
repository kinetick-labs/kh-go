// Visual novel backlog overlay for Tavern (`TavernVisualNovelView`).

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme/app_icons.dart';
import '../theme/motion.dart';
import '../theme/semantic_colors.dart';
import '../theme/surfaces.dart';

enum TavernVnLogSpeaker { character, user }

@immutable
class TavernVnLogEntry {
  const TavernVnLogEntry.character(this.text, {this.who, this.tone}) : speaker = TavernVnLogSpeaker.character;

  const TavernVnLogEntry.user(this.text) : speaker = TavernVnLogSpeaker.user, who = null, tone = null;

  final TavernVnLogSpeaker speaker;
  final String text;
  final String? who;
  final Color? tone;
}

class TavernVnLog extends StatelessWidget {
  const TavernVnLog({
    super.key,
    required this.entries,
    required this.name,
    required this.onClose,
    this.scrim,
    this.herTone,
    this.youTone,
  });

  final List<TavernVnLogEntry> entries;
  final String name;
  final VoidCallback onClose;
  final List<Color>? scrim;
  final Color? herTone;
  final Color? youTone;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final surfaces = DshSurfaces.of(context);
    final padding = MediaQuery.paddingOf(context);
    final blur = surfaces.blurEnabled;
    final topBase = surfaces.backdropTop;
    final bottomBase = surfaces.backdropBottom;
    final herColor = herTone ?? theme.colorScheme.primary;
    final youColor = youTone ?? colors.textTertiary;

    return Listener(
      behavior: HitTestBehavior.opaque,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (blur) BackdropFilter(filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: const SizedBox.expand()),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors:
                    scrim ??
                    [
                      topBase.withValues(alpha: blur ? 0.86 : 0.96),
                      bottomBase.withValues(alpha: blur ? 0.94 : 0.99),
                    ],
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(28, padding.top + 8, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.tavernLogTitle,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(AppIcons.close),
                      tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            l10n.tavernLogEmpty,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(color: colors.textTertiary),
                          ),
                        ),
                      )
                    : ListView.builder(
                        reverse: true,
                        padding: EdgeInsets.fromLTRB(28, 20, 28, padding.bottom + 28),
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final entry = entries[entries.length - 1 - index];
                          final isYou = entry.speaker == TavernVnLogSpeaker.user;
                            final speaker = isYou ? l10n.tavernLogYou : (entry.who ?? name);
                            final tone = isYou ? youColor : (entry.tone ?? herColor);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    speaker,
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: tone,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    entry.text,
                                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class TavernVnLogTransition extends StatelessWidget {
  const TavernVnLogTransition({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: AppMotion.of(context, AppMotion.standard),
    switchInCurve: AppMotion.enter,
    switchOutCurve: AppMotion.exit,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.025), end: Offset.zero).animate(animation),
        child: child,
      ),
    ),
    child: child ?? const SizedBox.shrink(key: ValueKey('no-log')),
  );
}
