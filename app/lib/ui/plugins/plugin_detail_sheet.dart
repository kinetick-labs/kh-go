import 'dart:async';

import 'package:kh_client/kh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../../plugins/native/native_state.dart';
import '../../plugins/seams/seams.dart' show PluginSeat, SeatPlacement, Slots, seatPlanProvider;
import '../../share_code/plugin_share.dart' show sharedPluginFromBundle;
import '../../state/plugin_config/plugin_config_state.dart';
import '../../state/plugins_state.dart';
import '../common/app_sheet.dart';
import '../common/list_page_row.dart';
import '../engine_settings/engine_settings_page.dart';
import '../share_code/plugin_share_sheet.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'config/plugin_config_entries.dart';
import 'connector_accounts.dart';
import 'official_connectors.dart' show isOfficialConnectorPackage;
import 'plugin_reload_action.dart';
import 'native/native_plugin_section.dart';
import 'plugin_actions.dart';
import 'plugin_load_status.dart';
import 'plugin_widgets.dart';
import 'seats/plugin_seam_controls.dart';
import 'seats/plugin_web_places.dart';

/// Installed bundle detail: switch, components, problems, remove.
Future<void> showBundleSheet(BuildContext context, PluginBundle bundle) {
  final ownerRoute = ModalRoute.of(context);
  return showAppSheet<void>(
    context,
    heightFactor: 0.75,
    builder: (_) => BundleSheet(name: bundle.name, initial: bundle, ownerRoute: ownerRoute),
  );
}

/// The share key in a plugin sheet's header.
class _ShareKey extends StatelessWidget {
  const _ShareKey({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      SheetIconButton(icon: AppIcons.share, tooltip: context.l10n.hubPluginShare, onPressed: onPressed);
}

class BundleSheet extends ConsumerWidget {
  const BundleSheet({super.key, required this.name, required this.initial, this.title, this.ownerRoute});

  final Route<dynamic>? ownerRoute;

  final String name;
  final PluginBundle initial;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final host = ref.watch(pluginHostProvider);
    final bundles = ref.watch(installedPluginsProvider).value;
    final bundle = bundles?.where((b) => b.name == name).firstOrNull ?? initial;
    final gone = bundles != null && !bundles.any((b) => b.name == name && bundleGroup(b) != BundleGroup.hidden);
    final job = ref.watch(pluginInstallsProvider.select((jobs) => jobs[name]));
    final summary = bundle.summary(ref.watch(nativeLocaleProvider));
    final error = bundleErrorText(bundle);
    final canSwitch = bundle.readOnlyReason == null && (bundle.installed || bundle.optional) && !gone;
    final configSource = ref.watch(pluginConfigProvider);
    final config = configSource.value;
    final configurable = bundleSettingsRows(bundle, config);
    // Native forms cover their own rows, not a sibling's custom config page.
    final configuredRows = {for (final row in configurable) row.rowId};
    final configSeat = PluginSeat(slot: Slots.bundleConfig, placement: SeatPlacement.row, package: bundle.name);
    final configSeats = <PluginSeat>[];
    if (!bundle.official && !gone && bundle.enabled) {
      if (configurable.isEmpty && !ref.watch(seatPlanProvider(configSeat.request)).isEmpty) {
        configSeats.add(configSeat);
      } else {
        for (final row in bundle.rows) {
          if (configuredRows.contains(row.rowId)) continue;
          final seat = PluginSeat(
            slot: Slots.rowConfig,
            placement: SeatPlacement.row,
            package: bundle.name,
            cell: '${bundle.name}#${row.rowId}',
          );
          if (ref.watch(seatPlanProvider(seat.request)).visible.any((item) => !item.occupant.inferred)) {
            configSeats.add(seat);
          }
        }
      }
    }

    final shareable = !gone && sharedPluginFromBundle(bundle, locale: l10n.localeName) != null;
    // The plugin's name for people (its native title, else the bundle's);
    // the package name stays as the quiet line under it.
    final display = ref.watch(nativePluginTitleProvider(bundle.name));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title ?? l10n.hubPluginDetails,
          actions: [
            if (shareable) _ShareKey(onPressed: () => unawaited(shareInstalledPlugin(context, bundle))),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            children: [
              PluginHero(
                avatar: PluginAvatar(name: bundle.name, title: display, icon: bundle.meta?.icon, size: 64),
                title: display,
                subtitle: display == bundle.name ? '' : bundle.name,
                monoSubtitle: true,
                badges: [
                  if (bundle.official) PluginBadge(l10n.hubPluginOfficial, tone: PluginBadgeTone.official),
                ],
              ),
              if (summary != null) ...[
                const SizedBox(height: 16),
                SelectableText(summary, style: theme.textTheme.bodyMedium?.copyWith(height: 1.7)),
              ],
              if (error.isNotEmpty) ...[
                const SizedBox(height: 16),
                PluginFailureBox(
                  failure: PluginFailure(
                    PluginFailureKind.unknown,
                    l10n.hubPluginNotLoaded,
                    error,
                    detail: bundle.error?.diagnostic,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              if (canSwitch) ...[
                ListPageCard(
                  margin: EdgeInsets.zero,
                  children: [
                    MergeSemantics(
                      child: ListPageRow(
                        icon: AppIcons.power,
                        title: l10n.commonEnable,
                        onTap: () => unawaited(togglePluginBundle(context, bundle, !bundle.enabled)),
                        trailing: Switch.adaptive(
                          value: bundle.enabled,
                          onChanged: feelToggle((v) => unawaited(togglePluginBundle(context, bundle, v))),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              // An official connector signs in here (飞书, Notion ...); other
              // plugins' accounts stay on the connectors page.
              if (!gone && bundle.enabled && isOfficialConnectorPackage(bundle.name))
                ConnectorAccountSection(
                  where: (account) => account.packageName == bundle.name,
                  hint: true,
                  margin: EdgeInsets.zero,
                  gap: 16,
                ),
              ListPageCard(
                margin: EdgeInsets.zero,
                children: [
                  if (bundle.version case final version?) ListPageRow(title: l10n.commonVersion, value: version),
                  if (bundle.source case final source?) ListPageRow(title: l10n.hubPluginSource, value: source),
                  if (bundle.rows.isNotEmpty)
                    ListPageRow(
                      title: l10n.hubPluginComponents,
                      value: l10n.hubPluginComponentCount(bundle.rows.length),
                    ),
                ],
              ),
              if (bundle.rows.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Text(
                    [
                      for (final row in bundle.rows)
                        row.meta?.title?.resolve(l10n.localeName) ?? row.moduleName,
                    ]
                        .join(l10n.hubPluginComponentSeparator),
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary, height: 1.6),
                  ),
                ),
              if (!gone) PluginReloadAction(bundle: bundle),
              if (configSeats.isNotEmpty) ...[
                // A third-party plugin's own config page in DSH Web: its
                // schema form, its island page, or the way to DSH Web.
                const SizedBox(height: 16),
                ListPageCard(
                  margin: EdgeInsets.zero,
                  children: [
                    // Unknown fields are not absent fields: wait for the first
                    // catalog before offering an alternate settings route.
                    if (configSource.isLoading && !configSource.hasValue)
                      ListPageRow(icon: AppIcons.configure, title: l10n.commonSettings, meta: l10n.pluginsLoading)
                    else
                      ...configSeats,
                  ],
                ),
              ],
              if (configurable.isNotEmpty) ...[
                const SizedBox(height: 16),
                ListPageCard(
                  margin: EdgeInsets.zero,
                  children: [
                    for (final row in configurable)
                      // Non-curated plugin forms with Host ownership metadata
                      // use bundle-based naming; curated pages and older Hosts
                      // fall through to the legacy rows below.
                      if (!curatedNamespaces.contains(row.rowId) && pluginConfigNamedByBundle(config, row.rowId))
                        ListPageRow(
                          icon: AppIcons.configure,
                          title: configurable.length == 1
                              ? l10n.commonSettings
                              : pluginConfigEntryName(row.rowId, bundles, state: config, l10n: l10n),
                          subtitle: pluginConfigReadOnlyNote(config, row.rowId, l10n: l10n),
                          chevron: true,
                          onTap: () => unawaited(
                            openSettingsPage(
                              context,
                              row.rowId,
                              title: pluginConfigTitle(row.rowId, bundles, state: config, l10n: l10n),
                            ),
                          ),
                        )
                      else
                        ListPageRow(
                          icon: AppIcons.configure,
                          title: configurable.length == 1
                              ? l10n.commonSettings
                              : row.meta?.title?.resolve(l10n.localeName) ?? row.rowId,
                          chevron: true,
                          onTap: () => unawaited(
                            openSettingsPage(
                              context,
                              row.rowId,
                              title: configurable.length == 1
                                  ? bundle.title(l10n.localeName)
                                  : row.meta?.title?.resolve(l10n.localeName),
                            ),
                          ),
                        ),
                  ],
                ),
              ],
              // Loader evidence, then native UI switches and diagnostics.
              if (!gone) PluginLoadStatus(bundle: bundle),
              if (!gone)
                for (final package in nativePackagesOf(bundle)) ...[
                  NativePluginSection(package: package, named: package != bundle.name),
                  NativePluginPanels(package: package),
                ],
              if (!gone) PluginSeamControls(package: bundle.name),
              if (!gone) PluginWebPlacesSection(package: bundle.name, pluginNames: [...?bundle.meta?.title?.all]),
              if (job != null && job.isActive) ...[
                const SizedBox(height: 16),
                PluginInstallProgress(
                  job: job,
                  onCancel: () => unawaited(ref.read(pluginInstallsProvider.notifier).cancel(name)),
                ),
              ],
              if (bundle.isOnDemand) ...[const SizedBox(height: 16), PluginTrustNote(local: host?.isLocal ?? true)],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: _action(context, host, bundle, job, gone),
          ),
        ),
      ],
    );
  }

  Widget _action(BuildContext context, PluginHost? host, PluginBundle bundle, PluginInstallJob? job, bool gone) {
    final l10n = context.l10n;
    final colors = DshColors.of(context);
    const size = Size.fromHeight(48);
    if (host == null || gone) return const SizedBox.shrink();
    if (bundle.isOnDemand) {
      final spec = bundle.installTargetSpec!;
      if (host.safeMode) {
        return FilledButton(
          style: FilledButton.styleFrom(minimumSize: size),
          onPressed: null,
          child: Text(l10n.hubPluginSafeModeInstall),
        );
      }
      if (host.installRefused) {
        return FilledButton(
          style: FilledButton.styleFrom(minimumSize: size),
          onPressed: null,
          child: Text(l10n.marketInstallRefused, maxLines: 1, overflow: TextOverflow.ellipsis),
        );
      }
      if (!host.canInstall) {
        return FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: size),
          icon: const Icon(AppIcons.command, size: 18),
          label: Text(l10n.hubPluginInstallCommand),
          onPressed: () => unawaited(
            showPluginCommandSheet(
              context,
              title: l10n.hubPluginInstallComputer,
              command: pluginInstallCommand(spec),
              hostLabel: host.label,
            ),
          ),
        );
      }
      return FilledButton(
        style: FilledButton.styleFrom(minimumSize: size),
        onPressed: job?.isActive ?? false
            ? null
            : () => unawaited(
                runPluginInstall(
                  context,
                  PluginInstallRequest(name: bundle.name, spec: spec, title: bundle.title(l10n.localeName)),
                ),
              ),
        child: Text(job?.isActive ?? false ? l10n.hubPluginInstalling : l10n.commonInstall),
      );
    }
    if (!bundle.removable) return const SizedBox.shrink();
    if (host.safeMode) {
      return FilledButton(
        style: FilledButton.styleFrom(minimumSize: size),
        onPressed: null,
        child: Text(l10n.hubPluginSafeModeRemove),
      );
    }
    if (host.installRefused) {
      return FilledButton(
        style: FilledButton.styleFrom(minimumSize: size),
        onPressed: null,
        child: Text(l10n.harmonyPluginRemoveRefused, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
    }
    if (!host.canInstall) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: size),
        icon: const Icon(AppIcons.command, size: 18),
        label: Text(l10n.hubPluginRemoveCommand),
        onPressed: () => unawaited(
          showPluginCommandSheet(
            context,
            title: l10n.hubPluginRemoveComputer,
            command: 'kh plugin --profile $pluginProfile remove ${bundle.name}',
            hostLabel: host.label,
          ),
        ),
      );
    }
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: size,
        foregroundColor: colors.danger,
        side: BorderSide(color: colors.danger.withValues(alpha: 0.5)),
      ),
      icon: const Icon(AppIcons.delete, size: 18),
      label: Text(l10n.hubPluginUninstall),
      onPressed: () => unawaited(removePluginBundle(context, bundle, ownerRoute: ownerRoute)),
    );
  }
}

/// Rows of [bundle] with a settings page (a row id is its settings
/// namespace), in bundle order. Empty while the bundle is off or the
/// configuration is unknown.
List<PluginBundleRow> bundleSettingsRows(PluginBundle bundle, PluginConfigState? config) =>
    bundleConfigRows(bundle, config);

/// The detail sheet's head: the big icon, the name (two lines at most), one
/// quiet line, then the tags.
class PluginHero extends StatelessWidget {
  const PluginHero({
    super.key,
    required this.avatar,
    required this.title,
    this.subtitle = '',
    this.subtitleMaxLines = 1,
    this.monoSubtitle = false,
    this.badges = const [],
  });

  final Widget avatar;
  final String title;
  final String subtitle;
  final int subtitleMaxLines;
  final bool monoSubtitle;
  final List<Widget> badges;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    return Row(
      children: [
        avatar,
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(height: 1.3),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: subtitleMaxLines,
                  overflow: TextOverflow.ellipsis,
                  style: monoSubtitle
                      ? AppType.monoLabel(color: colors.textTertiary)
                      : theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                ),
              ],
              if (badges.isNotEmpty) ...[const SizedBox(height: 8), Wrap(spacing: 6, runSpacing: 6, children: badges)],
            ],
          ),
        ),
      ],
    );
  }
}

/// Three equal cells of numbers, app-store style: value on top, a small
/// label under it, hairlines between.
class PluginStats extends StatelessWidget {
  const PluginStats(this.cells, {super.key});

  final List<(String value, String label)> cells;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final line = theme.colorScheme.outlineVariant.withValues(alpha: 0.7);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (value, label)) in cells.indexed) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: VerticalDivider(width: 1, thickness: 0.5, color: line),
              ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.tabular(theme.textTheme.titleMedium!.copyWith(height: 1.3)),
                  ),
                  const SizedBox(height: 2),
                  Text(label, style: theme.textTheme.labelSmall?.copyWith(color: colors.textTertiary)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
