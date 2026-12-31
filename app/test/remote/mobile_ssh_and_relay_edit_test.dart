// Mobile SshHostFormPage agentHost mode + joinHive toggle and RemoteScreen
// paired computer relay editing (URL validation, token save/clear, relay clear)
// plus agentHost/Hive SSH row subtitle & zero-login copy clarity.

import 'dart:convert';

import 'package:kh_app/remote/secret_store.dart';
import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/runtime/runtime_state.dart';
import 'package:kh_app/state/computers_state.dart';
import 'package:kh_app/state/connection_state.dart';
import 'package:kh_app/state/hosts_state.dart';
import 'package:kh_app/ui/remote/link_progress.dart';
import 'package:kh_app/ui/remote/remote_screen.dart';
import 'package:kh_app/ui/remote/ssh_host_form.dart';
import 'package:kh_app/ui/settings/settings_widgets.dart';
import 'package:kh_remote/kh_remote.dart' show X25519KeyPair, gatewayKeyHash;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/golden_harness.dart';
import 'support/fake_relay.dart';
import 'support/fake_ssh.dart';

Future<void> _frames(WidgetTester tester, [int n = 10]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

final _en = lookupL10n(AppLocale.en);

void main() {
  testWidgets('SshHostFormPage agents-only mode hides DSH fields, toggles joinHive, and saves without port/token', (
    tester,
  ) async {
    usePhoneSurface(tester);
    SharedPreferences.setMockInitialValues({});
    final secrets = MemorySecretStore();
    final server = FakeSshServer();

    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        overrides: [
          secretStoreProvider.overrideWithValue(secrets),
          sshTransportFactoryProvider.overrideWithValue(server.connect),
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => const SshHostFormPage(initialDshMode: SshDshMode.none),
                ),
              ),
              child: const Text('Add SSH'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Add SSH'));
    await _frames(tester);

    final container = ProviderScope.containerOf(tester.element(find.byType(SshHostFormPage)));

    // Section title & 3-segment control.
    expect(find.text(_en.remoteSshConnectionMode), findsOneWidget);
    expect(find.text(_en.remoteAgentsOnly), findsOneWidget);
    expect(find.text(_en.remoteManaged), findsOneWidget);
    expect(find.text(_en.remoteAttachOnly), findsOneWidget);
    expect(find.text(_en.remoteSshAgentHostFooter), findsOneWidget);

    // DSH-only controls & npm install command are hidden in agentHost mode.
    expect(find.text(_en.remoteStartCommand), findsNothing);
    expect(find.text(_en.remoteDshPort), findsNothing);
    expect(find.text(_en.remoteDshToken), findsNothing);
    expect(find.text(_en.remoteRestartManaged), findsNothing);
    expect(find.textContaining('npm i -g @deepseek-ai/dsh'), findsNothing);

    // joinHive starts ON for initialDshMode: agentHost.
    final joinTile = find.byKey(const ValueKey('ssh-form-join-hive'));
    expect(tester.widget<SettingsSwitchTile>(joinTile).value, isTrue);

    // Fill required SSH fields only (no remotePort/attachToken needed).
    await tester.enterText(find.byType(TextField).at(0), 'GPU 节点');
    await tester.enterText(find.byType(TextField).at(1), 'gpu.example.com');
    await tester.enterText(find.byType(TextField).at(2), 'dev');
    // Password field (obscured).
    final passwordField = find.byWidgetPredicate(
      (w) => w is TextField && w.keyboardType == TextInputType.visiblePassword,
    );
    await tester.ensureVisible(passwordField);
    await tester.enterText(passwordField, 'synthetic-pw');

    // Toggle joinHive off then back on to verify persistence.
    await tester.ensureVisible(joinTile);
    await tester.pumpAndSettle();
    await tester.tap(joinTile);
    await tester.pumpAndSettle();
    expect(tester.widget<SettingsSwitchTile>(joinTile).value, isFalse);
    await tester.tap(joinTile);
    await tester.pumpAndSettle();
    expect(tester.widget<SettingsSwitchTile>(joinTile).value, isTrue);

    // Trigger Test connection -> connects SSH cleanly without DSH scripts and pins host key.
    await tester.tap(find.widgetWithText(FilledButton, _en.remoteTestConnection));
    await _frames(tester, 6);
    if (find.text(_en.remoteHostKeyTrustConnect).evaluate().isNotEmpty) {
      await tester.tap(find.text(_en.remoteHostKeyTrustConnect));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await _frames(tester, 6);
    }
    expect(server.connects, hasLength(1));
    expect(server.last.scripts, isEmpty);
    expect(tester.widget<LinkProgressCard>(find.byType(LinkProgressCard)).status.phase, HostLinkPhase.connected);

    // Save persists SshDshMode.none + joinHive + pinned fingerprint cleanly.
    await tester.tap(find.widgetWithText(FilledButton, _en.commonSave));
    await _frames(tester);

    final saved = container.read(hostsProvider).ssh.single;
    expect(saved.name, 'GPU 节点');
    expect(saved.host, 'gpu.example.com');
    expect(saved.user, 'dev');
    expect(saved.dshMode, SshDshMode.none);
    expect(saved.joinHive, isTrue);
    expect(saved.hostKeyFingerprint, server.hostKey.fingerprint);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RemoteScreen shows agents-only/Hive SSH subtitle and edits computer relay URL + token cleanly', (
    tester,
  ) async {
    usePhoneSurface(tester);
    final key = X25519KeyPair.generate().publicKeyBase64Url;
    final computerId = gatewayKeyHash(key);
    final computer = PairedComputer(
      id: computerId,
      name: '书房电脑',
      key: key,
      addresses: const ['192.168.1.8:47120'],
    );
    const agentSsh = SshHostConfig(
      id: 'ssh-agent-1',
      name: '云端算力机',
      host: 'gpu.example.com',
      user: 'dev',
      dshMode: SshDshMode.none,
      joinHive: true,
    );

    SharedPreferences.setMockInitialValues({
      ComputersController.prefsKey: jsonEncode([computer.toJson()]),
      HostsController.prefsKey: jsonEncode([agentSsh.toJson()]),
    });

    final secrets = MemorySecretStore();
    final relay = FakeRelayBackend();

    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        overrides: [
          secretStoreProvider.overrideWithValue(secrets),
          relayBackendProvider.overrideWithValue(relay),
          networkKicksProvider.overrideWithValue(const Stream.empty()),
          hostLinkStatusProvider.overrideWith((ref, host) => Stream.value(HostLinkStatus.idle)),
          localRuntimeProvider.overrideWith(
            () => FakeRuntime(const LocalRuntimeState(loaded: true, status: runningStatus)),
          ),
        ],
        home: const RemoteScreen(),
      ),
    );
    await _frames(tester);

    final container = ProviderScope.containerOf(tester.element(find.byType(RemoteScreen)));

    // Hosted account UI is absent; direct SSH remains available.
    expect(find.text(_en.desktopRemoteAccountHint), findsNothing);
    expect(find.text(_en.desktopRemotePasswordLogin), findsNothing);
    final sshFooter = find.text(_en.remoteSshRequirements);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -320));
    await _frames(tester, 4);
    expect(sshFooter, findsOneWidget);
    expect(find.text('dev@gpu.example.com · ${_en.remoteAgentsOnly} · ${_en.hiveTitle}'), findsOneWidget);

    // Open _editComputer dialog.
    final computerTile = find.byKey(ValueKey('computer-$computerId'));
    final editBtn = find.descendant(of: computerTile, matching: find.byType(IconButton));
    await Scrollable.ensureVisible(tester.element(computerTile), alignment: 0.5);
    await _frames(tester, 4);
    await tester.tap(editBtn);
    await _frames(tester);

    expect(find.byKey(const ValueKey('computer-edit-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('computer-edit-relay-url')), findsOneWidget);
    expect(find.byKey(const ValueKey('computer-edit-relay-token')), findsOneWidget);
    expect(find.text(_en.computerRelayUrlHelp), findsOneWidget);

    // Public http:// relay URL is rejected inline without closing dialog.
    await tester.enterText(find.byKey(const ValueKey('computer-edit-relay-url')), 'http://public.example.com');
    await tester.tap(find.byKey(const ValueKey('computer-edit-save')));
    await _frames(tester, 4);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('https://'), findsWidgets);

    // Valid https:// relay URL + obscured token + rename saves and normalizes URL.
    final tokenField = tester.widget<TextField>(find.byKey(const ValueKey('computer-edit-relay-token')));
    expect(tokenField.obscureText, isTrue);

    await tester.enterText(find.byKey(const ValueKey('computer-edit-name')), '客厅工作站');
    await tester.enterText(find.byKey(const ValueKey('computer-edit-relay-url')), 'https://relay.example.com/gw/');
    await tester.enterText(find.byKey(const ValueKey('computer-edit-relay-token')), 'mobile-tok-1');
    await tester.tap(find.byKey(const ValueKey('computer-edit-save')));
    await _frames(tester);

    expect(find.byType(AlertDialog), findsNothing);
    final updated = container.read(computersProvider).byId(computerId)!;
    expect(updated.name, '客厅工作站');
    expect(updated.relay, 'https://relay.example.com/gw');
    expect(await container.read(computersProvider.notifier).hasRelayToken(computerId), isTrue);
    expect(await secrets.read(ComputersController.relayTokenKey(computerId)), 'mobile-tok-1');
    // Token never leaks to SharedPreferences.
    final prefsRaw = (await SharedPreferences.getInstance()).getString(ComputersController.prefsKey)!;
    expect(prefsRaw, isNot(contains('mobile-tok-1')));

    // Re-open dialog -> shows Clear token button; clearing token keeps relay URL.
    await Scrollable.ensureVisible(tester.element(find.byKey(ValueKey('computer-$computerId'))), alignment: 0.5);
    await _frames(tester, 4);
    await tester.tap(find.descendant(of: find.byKey(ValueKey('computer-$computerId')), matching: find.byType(IconButton)));
    await _frames(tester);
    expect(find.byKey(const ValueKey('computer-edit-relay-token-clear')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('computer-edit-relay-token-clear')));
    await _frames(tester, 4);
    await tester.tap(find.byKey(const ValueKey('computer-edit-save')));
    await _frames(tester);

    expect(container.read(computersProvider).byId(computerId)!.relay, 'https://relay.example.com/gw');
    expect(await container.read(computersProvider.notifier).hasRelayToken(computerId), isFalse);

    // Re-open and clear relay URL -> clears relay back to LAN-only.
    await Scrollable.ensureVisible(tester.element(find.byKey(ValueKey('computer-$computerId'))), alignment: 0.5);
    await _frames(tester, 4);
    await tester.tap(find.descendant(of: find.byKey(ValueKey('computer-$computerId')), matching: find.byType(IconButton)));
    await _frames(tester);
    await tester.enterText(find.byKey(const ValueKey('computer-edit-relay-url')), '');
    await tester.tap(find.byKey(const ValueKey('computer-edit-save')));
    await _frames(tester);

    expect(container.read(computersProvider).byId(computerId)!.relay, isNull);
    expect(tester.takeException(), isNull);
  });
}
