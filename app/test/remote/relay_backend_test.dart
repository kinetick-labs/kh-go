// The dsh_remote adapter's failure mapping, and RelayHostLink following the
// relay client's own reconnect states.

import 'dart:async';

import 'package:dsh_app/remote/link_status.dart';
import 'package:dsh_app/remote/relay/dsh_remote_backend.dart';
import 'package:dsh_app/remote/relay/relay_backend.dart';
import 'package:dsh_app/remote/secret_store.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_remote/dsh_remote.dart' as remote;
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_relay.dart';
import 'support/wait.dart';

/// Lets a test push relay states after the connect resolved.
class _StatefulRelay extends FakeRelayBackend {
  _StatefulRelay() : super(user: sampleRelayUser);

  RelayStateCallback? onState;
  int connects = 0;

  @override
  Future<DshClient> connectHost(RelayHost host, {RelayStateCallback? onState}) async {
    this.onState = onState;
    connects++;
    return super.connectHost(host, onState: onState);
  }
}

void main() {
  group('failure mapping', () {
    HostLinkError map(String code, {bool retryable = false}) =>
        DshRemoteRelayBackend.describe(remote.RemoteFailure(code, 'x', retryable: retryable), 'Home Mac');

    test('offline host is retryable and says what to check', () {
      final e = map('HOST_OFFLINE');
      expect(e.kind, HostLinkErrorKind.hostOffline);
      expect(e.retryable, isTrue);
      expect(e.message, 'Host is offline now');
    });

    test('changed identity fails closed', () {
      final e = map('PEER_IDENTITY_MISMATCH');
      expect(e.kind, HostLinkErrorKind.hostKeyMismatch);
      expect(e.retryable, isFalse);
    });

    test('expired sign-in asks to log in again', () {
      expect(map('ACCOUNT_AUTH_REQUIRED').kind, HostLinkErrorKind.notLoggedIn);
      expect(map('DEVICE_REVOKED').kind, HostLinkErrorKind.notLoggedIn);
    });

    test('a protocol or version mismatch stops with what to update', () {
      for (final code in ['PROTOCOL_MISMATCH', 'FRAME_TOO_LARGE']) {
        final e = map(code);
        expect(e.retryable, isFalse, reason: code);
        expect(e.message, 'Version mismatch; please update KH Go and the remote plugin on the host');
        expect(e.detail, contains(code));
      }
      // Explicit incompatibility is final even when the transport called it retryable.
      for (final code in ['PROTOCOL_MISMATCH', 'UNSUPPORTED_VERSION', 'CAPABILITY_NOT_SUPPORTED']) {
        final e = map(code, retryable: true);
        expect(e.retryable, isFalse, reason: code);
        expect(e.message, 'Version mismatch; please update KH Go and the remote plugin on the host');
      }
      final host = map('HARNESS_VERSION_INCOMPATIBLE', retryable: true);
      expect(host.retryable, isFalse);
      expect(host.message, 'KH Go on the host or the remote plugin needs updating');
    });

    test('a retryable malformed frame (a reconnect race) reads as a connection problem', () {
      final e = map('INVALID_MESSAGE', retryable: true);
      expect(e.kind, HostLinkErrorKind.unreachable);
      expect(e.retryable, isTrue);
      expect(e.message, isNot(contains('Version')));
    });

    test('a reply that was not JSON (a captive portal) is not blamed on versions', () {
      final e = map('INVALID_MESSAGE');
      expect(e.retryable, isFalse);
      expect(e.message, 'Remote connection failed');
    });

    test('a dropped connection is a network problem; sign-in and a removed host are not', () {
      final dropped = map('CONNECTION_FAILED', retryable: true);
      expect(dropped.kind, HostLinkErrorKind.unreachable);
      expect(dropped.retryable, isTrue);
      for (final code in ['ACCOUNT_AUTH_REQUIRED', 'DEVICE_REVOKED', 'DEVICE_NOT_FOUND']) {
        expect(map(code).retryable, isFalse, reason: code);
      }
    });

    test('unknown transient codes stay retryable network errors', () {
      final e = map('SECURE_CHANNEL_FAILED', retryable: true);
      expect(e.kind, HostLinkErrorKind.unreachable);
      expect(e.retryable, isTrue);
      expect(e.detail, contains('SECURE_CHANNEL_FAILED'));
    });
  });

  group('DshRemoteRelayBackend', () {
    test('server addresses normalize to an origin; bad ones explain themselves', () {
      expect(DshRemoteRelayBackend.normalizeServer('remote.example.com/'), 'https://remote.example.com');
      expect(DshRemoteRelayBackend.normalizeServer('http://192.168.1.5:8080'), 'http://192.168.1.5:8080');
      expect(() => DshRemoteRelayBackend.normalizeServer('http://example.com'), throwsA(isA<HostLinkError>()));
      expect(() => DshRemoteRelayBackend.normalizeServer('https://x.com/path'), throwsA(isA<HostLinkError>()));
    });

    test('first-use trust pins only the fingerprint the person confirmed', () {
      final backend = DshRemoteRelayBackend(secrets: MemorySecretStore());
      addTearDown(backend.close);
      expect(backend.approves('mac', '3F2A 9C41 07BE'), isFalse);
      backend.approveHost(sampleRelayHosts.first);
      expect(backend.approves('mac', '3F2A 9C41 07BE'), isTrue);
      expect(backend.approves('mac', '0000 0000 0000'), isFalse, reason: 'key swapped after the prompt');
      expect(backend.approves('mac', null), isFalse);
      expect(backend.serverLabel, 'dsh.r2049.cn');
    });
  });

  group('RelayHostLink', () {
    late _StatefulRelay relay;
    late RelayHostLink link;

    setUp(() {
      relay = _StatefulRelay();
      link = RelayHostLink(
        backend: relay,
        hostId: 'mac',
        resolveHost: () async => sampleRelayHosts.first,
        backoff: Backoff(initial: const Duration(milliseconds: 5), maxAttempts: 2),
      );
    });

    tearDown(() => link.close());

    test('connects, then mirrors the client\'s own reconnects', () async {
      final steps = <HostLinkStep>{};
      link.statuses.listen((s) {
        if (s.step != null) steps.add(s.step!);
      });
      await link.open();
      expect(link.status.isConnected, isTrue);
      expect(steps, containsAll([HostLinkStep.connect, HostLinkStep.login]));

      relay.onState!(
        RelayConnectionState.reconnecting,
        const HostLinkError(HostLinkErrorKind.unreachable, 'x', retryable: true),
      );
      expect(link.status.phase, HostLinkPhase.reconnecting);
      expect(link.status.attempt, 1);
      relay.onState!(RelayConnectionState.connected, null);
      expect(link.status.isConnected, isTrue);
      expect(relay.connects, 1, reason: 'the relay client reconnects by itself');
    });

    test('a terminal failure stops; Reconnect restarts the same client in place', () async {
      final first = await link.open();
      final published = <DshClient>[];
      link.clients.listen(published.add);
      relay.onState!(RelayConnectionState.failed, const HostLinkError(HostLinkErrorKind.other, 'replaced'));
      expect(link.status.phase, HostLinkPhase.failed);
      link.retry();
      expect(relay.reconnected, [first], reason: 'client.remoteCarrier.reconnect()');
      expect(link.status.phase, HostLinkPhase.reconnecting);
      relay.onState!(RelayConnectionState.connected, null);
      expect(link.status.isConnected, isTrue);
      expect(relay.connects, 1);
      expect(published, isEmpty);
    });

    test('kick skips a new attempt backoff after closing the previous client', () async {
      final first = await link.open();
      relay.onState!(
        RelayConnectionState.failed,
        const HostLinkError(HostLinkErrorKind.unreachable, 'Disconnect', retryable: true),
      );
      relay.connectErrors.add(const HostLinkError(HostLinkErrorKind.unreachable, 'Temporarily unavailable', retryable: true));
      final backingOff = nextStatus(link, (s) => s.phase == HostLinkPhase.reconnecting, what: 'New connection backoff');
      final opening = link.open();
      await backingOff;
      expect(relay.closedClients, contains(first));
      link.kick();
      expect(await opening, isNot(same(first)));
      expect(relay.connects, 3);
    });

    test('kick restarts after the retry budget was exhausted', () async {
      relay.connectErrors.addAll(
        List.filled(3, const HostLinkError(HostLinkErrorKind.unreachable, 'Temporarily unavailable', retryable: true)),
      );
      await expectLater(link.open(), throwsA(isA<HostLinkError>()));
      expect(link.status.phase, HostLinkPhase.failed);
      final connected = nextStatus(link, (s) => s.isConnected, what: 'Manual reconnect succeeded');
      link.kick();
      await connected;
      expect(relay.connects, 4);
    });

    test('old disconnected callbacks are ignored; current disconnect becomes idle', () async {
      await link.open();
      final stale = relay.onState!;
      stale(RelayConnectionState.failed, const HostLinkError(HostLinkErrorKind.other, 'Stop'));
      final published = link.clients.first;
      final second = await link.open();
      expect(await published, same(second));
      stale(RelayConnectionState.disconnected, null);
      expect(link.status.isConnected, isTrue);
      relay.onState!(RelayConnectionState.disconnected, null);
      expect(link.status.phase, HostLinkPhase.idle);
      expect(link.currentClient, isNull);
    });

    test('a connected kick probes the tunnel', () async {
      await link.open();
      link.kick();
      expect(relay.probes, 1);
    });

    test('a version mismatch fails at once; a network change leaves it, Retry tries again', () async {
      final mismatch = DshRemoteRelayBackend.describe(
        const remote.RemoteFailure('PROTOCOL_MISMATCH', 'Unknown Control frame type.', retryable: false),
      );
      relay.connectErrors.add(mismatch);
      await expectLater(link.open(), throwsA(isA<HostLinkError>()));
      expect(link.status.phase, HostLinkPhase.failed);
      expect(link.status.error?.message, 'Version mismatch; please update KH Go and the remote plugin on the host');
      expect(relay.connects, 1, reason: 'no backoff loop');
      link.kick();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(relay.connects, 1, reason: 'a network change does not fix a version mismatch');
      final connected = nextStatus(link, (s) => s.isConnected, what: 'Retry manually');
      link.retry();
      await connected;
      expect(relay.connects, 2);
    });

    test('a network change reconnects a dropped link; a sign-in failure waits for the person', () async {
      final network = StreamController<void>();
      final watched = RelayHostLink(
        backend: relay,
        hostId: 'mac',
        resolveHost: () async => sampleRelayHosts.first,
        kicks: network.stream,
      );
      addTearDown(network.close);
      addTearDown(watched.close);
      final client = await watched.open();
      final dropped = DshRemoteRelayBackend.describe(
        const remote.RemoteFailure('CONNECTION_FAILED', 'Control channel closed (1002).', retryable: true),
      );

      // The client is backing off on its own: the new network goes now.
      relay.onState!(RelayConnectionState.reconnecting, dropped);
      network.add(null);
      await pumpEventQueue();
      expect(relay.reconnected, [client]);

      // Stopped while the phone had no network: the next network restarts it.
      relay.onState!(RelayConnectionState.failed, dropped);
      network.add(null);
      await pumpEventQueue();
      expect(relay.reconnected, [client, client]);
      expect(watched.status.phase, HostLinkPhase.reconnecting);

      relay.onState!(
        RelayConnectionState.failed,
        DshRemoteRelayBackend.describe(
          const remote.RemoteFailure('ACCOUNT_AUTH_REQUIRED', 'Sign in again.', retryable: false),
        ),
      );
      network.add(null);
      await pumpEventQueue();
      expect(relay.reconnected, hasLength(2), reason: 'a new network does not sign the person in');
      expect(watched.status.phase, HostLinkPhase.failed);
    });

    test('a dropped connection still retries on its own', () async {
      relay.connectErrors.add(const HostLinkError(HostLinkErrorKind.unreachable, 'Temporarily unavailable', retryable: true));
      final connected = nextStatus(link, (s) => s.isConnected, what: 'Auto reconnect');
      await link.open();
      await connected;
      expect(relay.connects, 2);
    });

    test('offline host: retries, then fails with the reason', () async {
      final offline = RelayHostLink(
        backend: relay,
        hostId: 'nas',
        resolveHost: () async => sampleRelayHosts.last,
        backoff: Backoff(initial: const Duration(milliseconds: 5), maxAttempts: 2),
      );
      addTearDown(offline.close);
      await expectLater(offline.open(), throwsA(isA<HostLinkError>()));
      expect(offline.status.phase, HostLinkPhase.failed);
      expect(offline.status.error?.kind, HostLinkErrorKind.hostOffline);
      expect(relay.connected, isEmpty);
    });
  });
}
