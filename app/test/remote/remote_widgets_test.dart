// Interaction: switching hosts from the sheet (with the first-use host-key
// check), relay trust, saving an SSH host, and going back to This device.

import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:dsh_app/state/android_features.dart';
import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/remote/secret_store.dart';
import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/ui/remote/host_switcher.dart';
import 'package:dsh_app/ui/remote/remote_screen.dart';
import 'package:dsh_app/ui/remote/ssh_host_form.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/golden_harness.dart';
import 'support/fake_relay.dart';
import 'support/fake_ssh.dart';

const _unpinned = SshHostConfig(id: 'ssh-lab', name: 'Lab server', host: 'lab.example.com', user: 'root');

void main() {
  late MemorySecretStore secrets;
  late FakeSshServer server;
  late FakeRelayBackend relay;
  HostLinkStatus linkStatus = HostLinkStatus.idle;

  setUp(() {
    linkStatus = HostLinkStatus.idle;
    secrets = MemorySecretStore();
    server = FakeSshServer();
    relay = FakeRelayBackend(
      user: sampleRelayUser,
      hosts: const [
        RelayHost(
          id: 'mac',
          name: 'Home Mac',
          online: true,
          platform: 'darwin',
          fingerprint: '3F2A 9C41 07BE',
          trust: RelayTrust.unpinned,
        ),
      ],
    );
    SharedPreferences.setMockInitialValues({
      HostsController.prefsKey: jsonEncode([sampleSsh.toJson(), _unpinned.toJson()]),
    });
  });

  List<Override> overrides() => [
    secretStoreProvider.overrideWithValue(secrets),
    networkKicksProvider.overrideWithValue(const Stream.empty()),
    relayBackendProvider.overrideWithValue(relay),
    sshTransportFactoryProvider.overrideWithValue(server.connect),
    // Keep links idle: these tests are about the UI, not connecting.
    hostLinkStatusProvider.overrideWith((ref, host) => Stream.value(linkStatus)),
    urlOpenerProvider.overrideWithValue((_) async => true),
    localRuntimeProvider.overrideWith(() => FakeRuntime(const LocalRuntimeState(loaded: true, status: runningStatus))),
  ];

  Future<ProviderContainer> pump(WidgetTester tester, Widget home) async {
    usePhoneSurface(tester);
    await tester.pumpWidget(goldenApp(home: home, brightness: Brightness.light, overrides: overrides()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> frames(WidgetTester tester, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  testWidgets('expired relay login offers Log in again even after account sign-out', (tester) async {
    relay.user = null;
    linkStatus = const HostLinkStatus(
      HostLinkPhase.failed,
      error: HostLinkError(HostLinkErrorKind.notLoggedIn, 'Login expired'),
    );
    SharedPreferences.setMockInitialValues({ActiveHostController.prefsKey: const HostRef.relay('mac').encode()});
    await pump(tester, const RemoteScreen());
    await frames(tester, 3);
    expect(find.text('Log in again'), findsOneWidget);
    expect(find.text('Log in to KH Go Remote'), findsOneWidget);
  });

  testWidgets('signed-out card offers one button per sign-in provider, GitHub first', (tester) async {
    relay.user = null;
    await pump(tester, const RemoteScreen());
    await frames(tester, 3);
    for (final provider in ['GitHub', 'Zhihu', 'Google']) {
      expect(find.widgetWithText(FilledButton, 'Sign in with $provider'), findsOneWidget);
    }
    expect(tester.getTopLeft(find.text('Sign in with GitHub')).dy, lessThan(tester.getTopLeft(find.text('Log in with Zhihu')).dy));
    await tester.tap(find.text('Sign in with GitHub'));
    await tester.pump();
    expect(relay.loginProviderIds, ['github']);
    // Let the flow finish so nothing keeps the controller alive after teardown.
    relay.pendingLogin!.complete(sampleRelayUser);
    await frames(tester, 4);
    expect(relay.user?.provider, 'github');
  });

  testWidgets('host-list failure shows retry rather than the empty account copy', (tester) async {
    relay.listError = StateError('raw server error');
    await pump(tester, const RemoteScreen());
    await frames(tester, 3);
    expect(find.text('Could not get host list · tap to retry'), findsOneWidget);
    expect(find.text('No hosts yet'), findsNothing);
    expect(find.textContaining('raw server'), findsNothing);
  });

  testWidgets('remote rows announce selection and align their status right edges', (tester) async {
    final semantics = tester.ensureSemantics();
    relay.hosts = [sampleRelayHosts.first, const RelayHost(id: 'second', name: 'Another host', online: true)];
    SharedPreferences.setMockInitialValues({ActiveHostController.prefsKey: const HostRef.relay('mac').encode()});
    await pump(tester, const RemoteScreen());
    await frames(tester, 3);
    expect(
      tester.getSemantics(find.byKey(const ValueKey('remote-row-mac'))).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      tester.getSemantics(find.byKey(const ValueKey('remote-row-second'))).flagsCollection.isSelected,
      isNot(Tristate.isTrue),
    );
    final first = tester.getRect(find.byKey(const ValueKey('remote-status-mac')));
    final second = tester.getRect(find.byKey(const ValueKey('remote-status-second')));
    expect(first.right, closeTo(second.right, 0.1));
    semantics.dispose();
  });

  testWidgets('the signed-in account sits on top, on its own, above its hosts', (tester) async {
    await pump(tester, const RemoteScreen());
    await frames(tester, 3);
    final account = find.byKey(const ValueKey('remote-account'));
    expect(account, findsOneWidget);
    expect(find.descendant(of: account, matching: find.text('Exit')), findsOneWidget);
    expect(find.descendant(of: account, matching: find.text('Home Mac')), findsNothing);
    expect(tester.getRect(account).bottom, lessThan(tester.getTopLeft(find.text('Home Mac')).dy));
    expect(find.byTooltip('Refresh host list'), findsOneWidget, reason: 'refresh lives in the bar now');
  });

  testWidgets('an offline host is checked again when tapped, then used once it is online', (tester) async {
    relay.hosts = [
      const RelayHost(
        id: 'nas',
        name: 'Study NAS',
        online: false,
        fingerprint: 'A1B2 C3D4 E5F6',
        trust: RelayTrust.unpinned,
      ),
    ];
    await pump(tester, const RemoteScreen());
    await frames(tester, 3);
    await tester.tap(find.text('Study NAS'));
    await frames(tester);
    expect(find.text(appL10n.remoteHostOfflineHint('Study NAS')), findsOneWidget);
    relay.hosts = [
      const RelayHost(
        id: 'nas',
        name: 'Study NAS',
        online: true,
        fingerprint: 'A1B2 C3D4 E5F6',
        trust: RelayTrust.unpinned,
      ),
    ];
    await tester.tap(find.text('Study NAS'));
    await frames(tester);
    expect(find.text('Trust this host?'), findsOneWidget);
  });

  testWidgets('host switcher exposes the active row as selected', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const _Launcher());
    await openSheet(tester);
    expect(
      tester.getSemantics(find.byKey(const ValueKey('host-row-local-local'))).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    semantics.dispose();
  });

  testWidgets('picking a host with a pinned key switches right away', (tester) async {
    final c = await pump(tester, const _Launcher());
    await openSheet(tester);
    await tester.tap(find.text('Computer'));
    await frames(tester);
    expect(c.read(activeHostProvider), HostRef.ssh(sampleSsh.id));
    expect(find.text('Switch host'), findsNothing, reason: 'sheet closed');
  });

  testWidgets('first use of an SSH host asks to trust its key, then pins it', (tester) async {
    final c = await pump(tester, const _Launcher());
    await openSheet(tester);
    await tester.tap(find.text('Lab server'));
    await frames(tester);
    expect(find.text('Trust this host?'), findsOneWidget);
    expect(find.text(server.hostKey.fingerprint), findsOneWidget);
    await tester.tap(find.text('Trust and connect'));
    await frames(tester);
    expect(c.read(hostsProvider).sshById('ssh-lab')!.hostKeyFingerprint, server.hostKey.fingerprint);
    expect(c.read(activeHostProvider), const HostRef.ssh('ssh-lab'));
  });

  testWidgets('declining the key keeps the current host', (tester) async {
    final c = await pump(tester, const _Launcher());
    await openSheet(tester);
    await tester.tap(find.text('Lab server'));
    await frames(tester);
    await tester.tap(find.text('Cancel'));
    await frames(tester);
    expect(c.read(activeHostProvider), HostRef.local);
    expect(c.read(hostsProvider).sshById('ssh-lab')!.hostKeyFingerprint, isNull);
  });

  testWidgets('a relay host seen for the first time is confirmed by fingerprint', (tester) async {
    final c = await pump(tester, const _Launcher());
    await c.read(relayAccountProvider.future);
    await openSheet(tester);
    await tester.tap(find.text('Home Mac'));
    await frames(tester);
    expect(find.text('Trust this host?'), findsOneWidget);
    expect(find.text('3F2A 9C41 07BE'), findsOneWidget);
    await tester.tap(find.text('Trust and connect'));
    await frames(tester);
    expect(relay.approved, {'mac'});
    expect(c.read(activeHostProvider), const HostRef.relay('mac'));
  });

  testWidgets('self-hosted server: email + password sign-in switches the server', (tester) async {
    relay.user = null;
    final c = await pump(tester, const RemoteScreen());
    await frames(tester, 3);
    await tester.tap(find.text('Self-hosted server · email login'));
    await frames(tester);
    await tester.enterText(find.byType(TextField).at(0), 'remote.example.com');
    await tester.enterText(find.byType(TextField).at(1), 'me@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'pw');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await frames(tester);
    expect(relay.passwordLogins, [('me@example.com', 'pw')]);
    expect(c.read(relayServerProvider), 'https://remote.example.com');
    expect(find.text('Self-hosted server'), findsNothing, reason: 'sheet closed');
  });

  testWidgets('self-hosted server: a bad address is explained, nothing is sent', (tester) async {
    relay.user = null;
    await pump(tester, const RemoteScreen());
    await frames(tester, 3);
    await tester.tap(find.text('Self-hosted server · email login'));
    await frames(tester);
    await tester.enterText(find.byType(TextField).at(0), 'http://public.example.com');
    await tester.enterText(find.byType(TextField).at(1), 'me@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'pw');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await frames(tester);
    expect(find.textContaining('Invalid server address'), findsOneWidget);
    expect(relay.passwordLogins, isEmpty);
  });

  group('where the password is kept', () {
    final zh = lookupL10n(AppLocale.en);
    Future<void> form(WidgetTester tester, String os) async {
      usePhoneSurface(tester);
      tester.view.physicalSize = const Size(390 * 2, 2400 * 2);
      await tester.pumpWidget(
        goldenApp(
          home: const SshHostFormPage(),
          brightness: Brightness.light,
          overrides: [...overrides(), operatingSystemProvider.overrideWithValue(os)],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('on HarmonyOS names no Android', (tester) async {
      await form(tester, 'ohos');
      expect(find.text(zh.harmonyPasswordStorageHelp), findsOneWidget);
      expect(find.textContaining('Android'), findsNothing);
    });

    testWidgets('on Android as ever', (tester) async {
      await form(tester, 'android');
      expect(find.text(zh.remotePasswordStorageHelp), findsOneWidget);
    });
  });

  testWidgets('saving a new SSH host keeps the password out of preferences', (tester) async {
    final c = await pump(tester, const SshHostFormPage());
    await tester.enterText(find.byType(TextField).at(0), 'Study computer');
    await tester.enterText(find.byType(TextField).at(1), '10.0.0.8');
    await tester.enterText(find.byType(TextField).at(2), 'me');
    await tester.enterText(find.byType(TextField).at(4), 's3cret');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await frames(tester);
    await tester.tap(find.text('Save'));
    await frames(tester);
    final saved = c.read(hostsProvider).ssh.firstWhere((h) => h.name == 'Study computer');
    expect(saved.host, '10.0.0.8');
    expect(saved.user, 'me');
    expect(saved.launchCommand, 'dsh web');
    expect(secrets.values[SshSecrets.passwordKey(saved.id)], 's3cret');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(HostsController.prefsKey), isNot(contains('s3cret')));
  });

  testWidgets('moving a host to another address drops its pinned key', (tester) async {
    secrets.values[SshSecrets.passwordKey(sampleSsh.id)] = 'pw';
    final c = await pump(tester, const SshHostFormPage(existing: sampleSsh));
    await frames(tester, 3);
    await tester.enterText(find.byType(TextField).at(1), '10.0.0.99');
    await tester.pump();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await frames(tester);
    expect(find.text(sampleSsh.hostKeyFingerprint!), findsNothing);
    expect(find.textContaining('Not confirmed yet'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await frames(tester);
    final saved = c.read(hostsProvider).sshById(sampleSsh.id)!;
    expect(saved.host, '10.0.0.99');
    expect(saved.hostKeyFingerprint, isNull);
    expect(secrets.values[SshSecrets.passwordKey(sampleSsh.id)], 'pw', reason: 'stored secret loaded and kept');
  });

  testWidgets('the form keys sit on a solid bar: nothing scrolls through', (tester) async {
    usePhoneSurface(tester);
    await tester.pumpWidget(
      goldenApp(home: const SshHostFormPage(), brightness: Brightness.dark, overrides: overrides()),
    );
    await frames(tester);
    for (final label in ['Test connection', 'Save']) {
      final key = tester.getRect(
        find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)),
      );
      final solid = find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is ColoredBox && w.color.a == 1),
      );
      expect(
        solid
            .evaluate()
            .map((e) => tester.getRect(find.byWidget(e.widget)))
            .where((r) => r.contains(key.topLeft) && r.contains(key.bottomRight)),
        isNotEmpty,
        reason: label,
      );
    }
  });

  testWidgets('the form explains what is missing', (tester) async {
    await pump(tester, const SshHostFormPage());
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await frames(tester);
    await tester.tap(find.text('Save'));
    await frames(tester);
    expect(find.text('Enter the host address (IP or domain name)'), findsOneWidget, reason: 'shown under the field it is about');
  });

  testWidgets('Switch back to local from the remote page', (tester) async {
    SharedPreferences.setMockInitialValues({
      HostsController.prefsKey: jsonEncode([sampleSsh.toJson()]),
      ActiveHostController.prefsKey: HostRef.ssh(sampleSsh.id).encode(),
    });
    final c = await pump(tester, const RemoteScreen());
    await frames(tester, 3);
    expect(c.read(activeHostProvider), HostRef.ssh(sampleSsh.id));
    await tester.tap(find.text('Switch back to this device'));
    await tester.pump();
    expect(c.read(activeHostProvider), HostRef.local);
  });
}

class _Launcher extends StatelessWidget {
  const _Launcher();

  @override
  Widget build(BuildContext context) {
    return AppBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => showHostSheet(context, onManage: () {}),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }
}
