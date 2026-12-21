import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../runtime/local_footprint.dart';
import '../../runtime/runtime_state.dart';
import '../../state/connection_state.dart';
import '../../state/device_hub_state.dart';
import '../../state/computers_state.dart';
import '../../state/harness_hosts_state.dart';
import '../../state/hosts_state.dart';
import '../common/app_dialog.dart';
import '../common/ask_ai.dart';
import '../common/overview_card.dart';
import '../common/status_chip.dart';
import '../settings/settings_widgets.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'devices_page.dart';
import 'harness_host_form.dart';
import 'host_key_dialog.dart';
import 'host_status.dart';
import 'link_progress.dart';
import 'network_details_sheet.dart';
import 'pairing_page.dart';
import 'ssh_host_form.dart';
import 'session_backup_page.dart';

/// 远程主机 (a list page): the computers and servers this phone can drive.
///
/// From the top: the host in use; Kinetick Harness hosts reached directly
/// through their built-in web server; computers paired by KH Go code; SSH
/// hosts (self-contained: dsh-app starts `dsh web` over SSH and tunnels to
/// it); then the connection settings and the rest. Picking a host makes it the
/// active one; the chat and the session list follow. A host's DSH Web opens
/// from 网页版, as on every host (dsh_web_launcher.dart).
class RemoteScreen extends ConsumerStatefulWidget {
  const RemoteScreen({super.key});

  @override
  ConsumerState<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends ConsumerState<RemoteScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(hostsProvider.notifier).ready);
      unawaited(ref.read(harnessHostsProvider.notifier).ready);
    });
  }

  Future<void> _use(HostRef host) async {
    final navigator = Navigator.of(context);
    if (ref.read(activeHostProvider) == host) {
      // Tapping the active host after a failure: confirm trust if that was
      // the problem, then connect again.
      final failed = ref.read(hostLinkStatusProvider(host)).value?.phase == HostLinkPhase.failed;
      if (!failed) {
        navigator.maybePop();
        return;
      }
      if (await activateHost(context, ref, host)) {
        ref.read(remoteConnectionProvider(host).notifier).retry();
      }
      return;
    }
    final ok = await activateHost(context, ref, host);
    if (ok && navigator.mounted) navigator.maybePop();
  }

  /// A host added while this phone has nothing to run on (no runtime, first
  /// run) is the one to use: take it at once instead of a second tap.
  Future<void> _addSsh() async {
    final saved = await Navigator.of(context)
        .push<SshHostConfig>(MaterialPageRoute(builder: (_) => const SshHostFormPage()));
    if (saved == null || !mounted) return;
    final nothingHere = ref.read(localRuntimeProvider).status.runtimeMissing;
    if (nothingHere && ref.read(activeHostProvider).isLocal) await _use(HostRef.ssh(saved.id));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ssh = ref.watch(hostsProvider.select((s) => s.ssh));
    final readFailed = ref.watch(hostsProvider.select((s) => s.readError != null));
    final harnessHosts = ref.watch(harnessHostsProvider.select((s) => s.hosts));
    final active = ref.watch(activeHostProvider);
    void push(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    return AppPage.list(
      title: l10n.commonRemoteHost,
      subtitle: Text(l10n.remoteHostsIntro),
      actions: const [AskAiButton(AskAiTopic.remote)],
      children: [
        _ActiveCard(active: active),
        _HarnessSection(hosts: harnessHosts),
        const _ComputersSection(),
        SettingsSection(
          title: l10n.remoteSshHosts,
          footer: Text(l10n.remoteSshRequirements),
          children: [
            if (readFailed)
              SettingsTile(
                key: const ValueKey('retry-ssh-host-list'),
                icon: AppIcons.refresh,
                title: l10n.commonRetry,
                subtitle: l10n.commonFailedTryAgain,
                onTap: () => unawaited(ref.read(hostsProvider.notifier).ready),
              ),
            for (final h in ssh)
              _SshRow(
                config: h,
                active: active == HostRef.ssh(h.id),
                onTap: () => unawaited(_use(HostRef.ssh(h.id))),
                onEdit: () => push(SshHostFormPage(existing: h)),
              ),
            SettingsTile(
              icon: AppIcons.add,
              tinted: false,
              spot: Spots.addSshHost,
              subtitle: ssh.isEmpty ? l10n.remoteSshDirect : null,
              onTap: () => unawaited(_addSsh()),
            ),
          ],
        ),
        SettingsSection(
          title: l10n.remoteConnectionSettings,
          children: [
            // Only meaningful once there is a host to come back to.
            if (ssh.isNotEmpty || harnessHosts.isNotEmpty)
              SettingsSwitchTile(
                key: const ValueKey('remote-auto-connect'),
                spot: Spots.remoteAutoConnect,
                subtitle: l10n.remoteAutoConnectOnStartupHint,
                value: ref.watch(remoteAutoConnectProvider),
                onChanged: (value) => unawaited(ref.read(remoteAutoConnectProvider.notifier).set(value)),
              ),
            // Always here: settings search lands on it, signed in or not.
            SettingsSwitchTile(
              key: const ValueKey('remote-compact-history'),
              spot: Spots.remoteCompactHistory,
              subtitle: l10n.remoteCompactHistoryHint,
              value: ref.watch(remoteCompactHistoryProvider),
              onChanged: (value) => unawaited(ref.read(remoteCompactHistoryProvider.notifier).set(value)),
            ),
          ],
        ),
        SettingsSection(
          title: l10n.commonMore,
          children: [
            SettingsTile(
              icon: AppIcons.save,
              tinted: false,
              spot: Spots.remoteSessionBackup,
              onTap: () => push(const SessionBackupPage()),
            ),
            if (ref.watch(deviceHubProvider).value != null)
              SettingsTile(
                icon: AppIcons.remoteHosts,
                tinted: false,
                title: l10n.devicesTitle,
                subtitle: l10n.devicesEntryHint,
                onTap: () => push(const DevicesPage()),
              ),
          ],
        ),
      ],
    );
  }
}

/// What the chat is talking to right now (only for a remote host), with live
/// state, the way back to 本机, and the failure with its one fix.
class _ActiveCard extends ConsumerWidget {
  const _ActiveCard({required this.active});

  final HostRef active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final defaultHost = ref.watch(defaultHostProvider);
    if (active.isLocal || active == defaultHost) return const SizedBox.shrink();
    final status = ref.watch(hostLinkStatusProvider(active)).value ?? HostLinkStatus.idle;
    final view = HostStatusView.ofLink(status);
    final name = ref.watch(hostNameProvider(active)) ?? l10n.commonRemoteHost;
    final ssh = active.kind == HostKind.ssh ? ref.watch(hostsProvider).sshById(active.id) : null;
    final harness = active.kind == HostKind.computer ? ref.watch(harnessHostsProvider).byId(active.id) : null;
    final error = status.error;
    final needsLogin = harness != null && error?.kind == HostLinkErrorKind.notLoggedIn;
    final needsSettings = ssh != null && error != null && !error.retryable;
    final needsHarnessSettings = harness != null && error != null && !error.retryable && !needsLogin;
    final needsTrust =
        active.kind == HostKind.relay &&
        (error?.kind == HostLinkErrorKind.hostKeyMismatch || error?.kind == HostLinkErrorKind.hostKeyUnverified);
    void reconnect() => ref.read(remoteConnectionProvider(active).notifier).retry();
    final failed = status.phase == HostLinkPhase.failed && error != null;
    // No runtime on this phone: 本机 is nowhere to go back to.
    final canGoLocal =
        defaultHost.isThisComputer || ref.watch(localRuntimeProvider.select((s) => !s.status.runtimeMissing));
    return OverviewCard(
      leading: OverviewGlyph(hostKindIcon(active.kind), tint: hostKindTint(active.kind)),
      title: Text(l10n.remoteActiveHost(name)),
      subtitle: InkWell(
        onTap: active.kind == HostKind.relay && status.isConnected
            ? () => showRemoteNetworkDetails(context, active)
            : null,
        child: Row(
          children: [
            AnimatedStatusDot(tone: view.tone, size: 7),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                _statusLine(status, view, ssh?.address, direct: harness != null),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (active.kind == HostKind.relay && status.isConnected) ...[
              const SizedBox(width: 6),
              Tooltip(message: l10n.remoteNetworkDetails, child: const Icon(AppIcons.info, size: 16)),
            ],
          ],
        ),
      ),
      trailing: canGoLocal
          ? _EdgeTextButton(
              label: defaultHost.isThisComputer ? l10n.desktopThisComputer : l10n.remoteSwitchToPhone,
              onPressed: () => ref.read(activeHostProvider.notifier).select(defaultHost),
            )
          : null,
      footer: failed
          ? Padding(
              padding: const EdgeInsets.only(left: OverviewCard.inset, right: OverviewCard.inset - 12),
              child: LinkErrorBox(
                error: error,
                action: needsLogin || needsHarnessSettings
                    ? (
                        needsLogin ? l10n.remoteSignInAgain : l10n.remoteHostSettings,
                        () async {
                          final route = HarnessHostFormPage.route(existing: harness);
                          await Navigator.of(context).push(route);
                          if (context.mounted && ref.read(activeHostProvider) == active) reconnect();
                        },
                      )
                    : needsSettings
                    ? (
                        l10n.remoteHostSettings,
                        () =>
                            Navigator.of(context)
                                .push(MaterialPageRoute<void>(builder: (_) => SshHostFormPage(existing: ssh))),
                      )
                    : needsTrust
                    ? (
                        l10n.remoteHostKeyTrustAgain,
                        () async {
                          if (await activateHost(context, ref, active)) {
                            reconnect();
                          }
                        },
                      )
                    : (active.kind == HostKind.relay ? l10n.remoteReconnect : l10n.commonRetry, reconnect),
              ),
            )
          : null,
    );
  }

  static String _statusLine(HostLinkStatus status, HostStatusView view, String? address, {bool direct = false}) {
    if (status.phase == HostLinkPhase.reconnecting) {
      final why = status.error?.message;
      return why == null ? appL10n.remoteReconnectingEllipsis : appL10n.remoteReconnectReason(why);
    }
    if (status.phase == HostLinkPhase.connected) {
      if (direct) return appL10n.remoteConnectedDirect;
      if (address != null) return appL10n.remoteConnectedSsh(address);
      final path = status.network?.path ?? status.path;
      return path == null ? appL10n.remoteConnectedEncrypted : appL10n.remoteConnectedVia(path.label);
    }
    return view.label;
  }
}

/// Dot + word on the right of a host row.
class _HostState extends StatelessWidget {
  const _HostState(this.view);

  final HostStatusView view;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedStatusDot(tone: view.tone, size: 7),
        const SizedBox(width: 6),
        Text(view.label),
      ],
    );
  }
}

/// A trailing text button whose label ends exactly at the row's 16dp edge.
class _EdgeTextButton extends StatelessWidget {
  const _EdgeTextButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  /// Horizontal padding inside the button.
  static const _pad = 8.0;

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      // Row padding (12) + button padding (8) − nudge (4) = 16 to the label.
      offset: const Offset(SettingsMetrics.trailingPad + _pad - SettingsMetrics.inset, 0),
      child: TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: _pad),
          minimumSize: const Size(0, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    );
  }
}

/// A trailing 20dp icon button whose glyph ends at the row's 16dp edge.
class _EdgeIconButton extends StatelessWidget {
  const _EdgeIconButton({required this.icon, required this.tooltip, required this.onPressed});

  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    // Compact box 40, glyph 20: 10 of air; row padding 12 → nudge 6.
    return Transform.translate(
      offset: const Offset(SettingsMetrics.trailingPad + 10 - SettingsMetrics.inset, 0),
      child: IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        color: DshColors.of(context).textTertiary,
        icon: icon,
        onPressed: onPressed,
      ),
    );
  }
}

/// Kinetick Harness hosts reached directly through their own web server.
class _HarnessSection extends ConsumerWidget {
  const _HarnessSection({required this.hosts});

  final List<HarnessHostConfig> hosts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final active = ref.watch(activeHostProvider);
    return SettingsSection(
      title: l10n.remoteHarnessSection,
      footer: Text(l10n.remoteHarnessFooter),
      children: [
        for (final host in hosts) _HarnessRow(config: host, active: active == HostRef.computer(host.id)),
        SettingsTile(
          key: const ValueKey('add-harness-host'),
          icon: AppIcons.add,
          tinted: false,
          title: l10n.remoteHarnessAdd,
          subtitle: hosts.isEmpty ? l10n.remoteHarnessEmpty : null,
          onTap: () => Navigator.of(context).push(HarnessHostFormPage.route()),
        ),
      ],
    );
  }
}

class _HarnessRow extends ConsumerWidget {
  const _HarnessRow({required this.config, required this.active});

  final HarnessHostConfig config;
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final host = HostRef.computer(config.id);
    final view = active ? watchHostStatus(ref, host) : null;
    return Semantics(
      selected: active,
      inMutuallyExclusiveGroup: true,
      child: SettingsTile(
        key: ValueKey('harness-${config.id}'),
        icon: hostKindIcon(HostKind.computer),
        tinted: false,
        title: config.name,
        subtitle: config.url,
        value: view == null ? null : _HostState(view),
        onTap: () async {
          final navigator = Navigator.of(context);
          if (await activateHost(context, ref, host) && navigator.mounted) unawaited(navigator.maybePop());
        },
        trailing: _EdgeIconButton(
          icon: const Icon(AppIcons.configure, size: 20),
          tooltip: l10n.commonEdit,
          onPressed: () => Navigator.of(context).push(HarnessHostFormPage.route(existing: config)),
        ),
      ),
    );
  }
}

/// Computers paired by their KH Go code (no account, no SSH).
class _ComputersSection extends ConsumerWidget {
  const _ComputersSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final computers = ref.watch(computersProvider.select((s) => s.computers));
    final active = ref.watch(activeHostProvider);
    return SettingsSection(
      title: l10n.computerSectionTitle,
      footer: Text(l10n.computerSectionFooter),
      children: [
        for (final computer in computers)
          Builder(
            builder: (context) {
              final host = HostRef.computer(computer.id);
              final view = active == host ? watchHostStatus(ref, host) : null;
              return SettingsTile(
                key: ValueKey('computer-${computer.id}'),
                icon: hostKindIcon(HostKind.computer),
                tinted: false,
                title: computer.name,
                subtitle: computer.addresses.firstOrNull,
                onTap: () async {
                  final navigator = Navigator.of(context);
                  if (await activateHost(context, ref, host) && navigator.mounted) unawaited(navigator.maybePop());
                },
                value: view == null ? null : _HostState(view),
                trailing: _EdgeIconButton(
                  icon: const Icon(AppIcons.configure, size: 20),
                  tooltip: l10n.commonEdit,
                  onPressed: () => unawaited(_editComputer(context, ref, computer)),
                ),
              );
            },
          ),
        SettingsTile(
          icon: AppIcons.qrCode,
          tinted: false,
          spot: Spots.pairComputer,
          title: l10n.computerPairEntry,
          onTap: () => Navigator.of(context).push(RemotePairingPage.route(computers: true)),
        ),
      ],
    );
  }
}

/// Renames a paired computer, or removes it.
Future<void> _editComputer(BuildContext context, WidgetRef ref, PairedComputer computer) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final result = await showAppDialog<(String, String)>(
    context: context,
    builder: (_) => _EditComputerDialog(initialName: computer.name),
  );
  if (result == null || !context.mounted) return;
  final computers = ref.read(computersProvider.notifier);
  final (action, nextName) = result;
  if (action == 'save') {
    try {
      await computers.rename(computer.id, nextName);
    } on Object {
      if (context.mounted) {
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.commonSaveFailedRetry)));
      }
    }
  } else if (action == 'remove') {
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.computerRemoveTitle(computer.name)),
        content: Text(l10n.computerRemoveBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(l10n.commonCancel)),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(l10n.computerRemove)),
        ],
      ),
    );
    if (sure == true) {
      try {
        await computers.remove(computer.id);
      } on Object {
        if (context.mounted) {
          messenger
            ?..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(l10n.commonFailedTryAgain)));
        }
      }
    }
  }
}

class _EditComputerDialog extends StatefulWidget {
  const _EditComputerDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditComputerDialog> createState() => _EditComputerDialogState();
}

class _EditComputerDialogState extends State<_EditComputerDialog> {
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.initialName),
      content: TextField(
        controller: _name,
        decoration: InputDecoration(labelText: l10n.computerRename),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, ('remove', '')), child: Text(l10n.computerRemove)),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.commonCancel)),
        FilledButton(onPressed: () => Navigator.pop(context, ('save', _name.text)), child: Text(l10n.commonSave)),
      ],
    );
  }
}

class _SshRow extends ConsumerWidget {
  const _SshRow({required this.config, required this.active, required this.onTap, required this.onEdit});

  final SshHostConfig config;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = active ? watchHostStatus(ref, HostRef.ssh(config.id)) : null;
    return Semantics(
      selected: active,
      inMutuallyExclusiveGroup: true,
      child: SettingsTile(
        icon: hostKindIcon(HostKind.ssh),
        tinted: false,
        title: config.name,
        subtitle: config.address,
        onTap: onTap,
        value: view == null ? null : _HostState(view),
        trailing: _EdgeIconButton(
          icon: const Icon(AppIcons.configure, size: 20),
          tooltip: l10n.commonEdit,
          onPressed: onEdit,
        ),
      ),
    );
  }
}
