/// A host link that talks straight to a Kinetick Harness web server using the
/// browser cookie issued by its own login link or QR invitation.
library;

import 'dart:async';

import 'package:dsh_client/dsh_client.dart';

import '../../l10n/l10n.dart';
import '../link_status.dart';

typedef HarnessClientConnector = Future<DshClient> Function({required Uri baseUri, required DshCookie cookie});

Future<DshClient> _defaultConnector({required Uri baseUri, required DshCookie cookie}) =>
    DshClient.connect(baseUri: baseUri, cookie: cookie);

/// Direct Kinetick Harness link. Reconnects with the same backoff shape as
/// [ComputerLink] and [SshHostLink]; an expired cookie is a non-retryable
/// "sign in again" failure.
class HarnessHostLink implements HostLink {
  HarnessHostLink({
    required this.baseUri,
    required this.connectionKey,
    required this.loadCookie,
    this.name = '',
    HarnessClientConnector? connectClient,
    Stream<void>? kicks,
    Backoff? backoff,
    this.retryFirstOpen = true,
  }) : _connectClient = connectClient ?? _defaultConnector,
       _backoff = backoff ?? Backoff() {
    _kickSub = kicks?.listen((_) => kick());
  }

  final Uri baseUri;

  /// Changes when the saved address changes; [hostLinkProvider] keys on it.
  final String connectionKey;
  final Future<DshCookie?> Function() loadCookie;
  final HarnessClientConnector _connectClient;
  final Backoff _backoff;
  final bool retryFirstOpen;
  final String name;

  final _statuses = StreamController<HostLinkStatus>.broadcast(sync: true);
  final _clients = StreamController<DshClient>.broadcast();
  final _delay = InterruptibleDelay();
  StreamSubscription<void>? _kickSub;
  StreamSubscription<DshConnectionState>? _muxSub;
  HostLinkStatus _status = HostLinkStatus.idle;
  DshClient? _client;
  Future<DshClient>? _opening, _recovery;
  bool _closed = false;

  @override
  HostLinkStatus get status => _status;

  @override
  DshClient? get currentClient => _status.isConnected ? _client : null;

  @override
  Stream<HostLinkStatus> get statuses => _statuses.stream;

  @override
  Stream<DshClient> get clients => _clients.stream;


  void _emit(HostLinkStatus next) {
    if (_closed && next.phase != HostLinkPhase.idle) return;
    _status = next;
    _statuses.add(next);
  }

  void _checkOpen() {
    if (_closed) throw StateError('link closed');
  }

  @override
  Future<DshClient> open() {
    if (_closed) return Future.error(StateError('link closed'));
    final client = _client;
    if (client != null && _status.isConnected) return Future.value(client);
    final recovery = _recovery;
    if (recovery != null) return recovery;
    return _opening ??= _openFirst().whenComplete(() => _opening = null);
  }

  Future<DshClient> _openFirst() async {
    _backoff.reset();
    _emit(const HostLinkStatus(HostLinkPhase.connecting, step: HostLinkStep.connect));
    try {
      return await _connectOnce();
    } on HostLinkError catch (e) {
      if (!e.retryable || !retryFirstOpen) {
        _fail(e);
        rethrow;
      }
      return _recover(e);
    } catch (e) {
      final error = HostLinkError(
        HostLinkErrorKind.other,
        appL10n.remoteHarnessUnreachable,
        detail: '$e',
        retryable: true,
      );
      if (!retryFirstOpen) {
        _fail(error);
        throw error;
      }
      return _recover(error);
    }
  }

  void _fail(HostLinkError error) {
    _teardown();
    _emit(HostLinkStatus(HostLinkPhase.failed, step: _status.step, completed: _status.completed, error: error));
  }

  Future<DshClient> _connectOnce() async {
    _emit(const HostLinkStatus(HostLinkPhase.connecting, step: HostLinkStep.connect));
    final cookie = await loadCookie();
    _checkOpen();
    if (cookie == null) {
      throw HostLinkError(HostLinkErrorKind.notLoggedIn, appL10n.remoteHarnessLoginExpired);
    }
    _emit(const HostLinkStatus(HostLinkPhase.connecting, step: HostLinkStep.login));
    final DshClient client;
    try {
      client = await _connectClient(baseUri: baseUri, cookie: cookie);
    } on DshHttpException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        throw HostLinkError(
          HostLinkErrorKind.notLoggedIn,
          appL10n.remoteHarnessLoginExpired,
          detail: 'HTTP ${e.statusCode}',
        );
      }
      throw HostLinkError(
        HostLinkErrorKind.unreachable,
        appL10n.remoteHarnessUnreachable,
        detail: '$e',
        retryable: true,
      );
    } on DshException catch (e) {
      throw HostLinkError(
        HostLinkErrorKind.unreachable,
        appL10n.remoteHarnessUnreachable,
        detail: '$e',
        retryable: true,
      );
    } on TimeoutException catch (e) {
      throw HostLinkError(
        HostLinkErrorKind.unreachable,
        appL10n.remoteHarnessUnreachable,
        detail: '$e',
        retryable: true,
      );
    } catch (e) {
      throw HostLinkError(
        HostLinkErrorKind.unreachable,
        appL10n.remoteHarnessUnreachable,
        detail: '$e',
        retryable: true,
      );
    }
    if (_closed) {
      await client.close().catchError((_) {});
      throw StateError('link closed');
    }
    _publish(client);
    _watchMux(client);
    _emit(HostLinkStatus(HostLinkPhase.connected, completed: HostLinkStep.values.toSet()));
    return client;
  }

  void _publish(DshClient client) {
    // KH speaks session/preset APIs directly; it does not expose KH Go's
    // external agent backend API.
    client.externalAgentsEnabled = false;
    final old = _client;
    _client = client;
    if (old != null && !identical(old, client)) {
      _clients.add(client);
      unawaited(old.close().catchError((_) {}));
    }
  }

  void _watchMux(DshClient client) {
    unawaited(_muxSub?.cancel());
    _muxSub = client.mux.states.listen((state) {
      if (_closed || !identical(client, _client)) return;
      switch (state) {
        case DshConnectionState.unauthorized:
          _fail(HostLinkError(HostLinkErrorKind.notLoggedIn, appL10n.remoteHarnessLoginExpired));
        case DshConnectionState.reconnecting:
          if (_status.phase == HostLinkPhase.connected) {
            _emit(
              HostLinkStatus(
                HostLinkPhase.reconnecting,
                error: HostLinkError(
                  HostLinkErrorKind.unreachable,
                  appL10n.remoteHarnessUnreachable,
                  retryable: true,
                ),
              ),
            );
          }
        case DshConnectionState.connected:
          if (_status.phase == HostLinkPhase.reconnecting) {
            _emit(HostLinkStatus(HostLinkPhase.connected, completed: HostLinkStep.values.toSet()));
          }
        case DshConnectionState.closed:
          if (_status.phase == HostLinkPhase.connected || _status.phase == HostLinkPhase.reconnecting) {
            _lost(
              HostLinkError(HostLinkErrorKind.unreachable, appL10n.remoteHarnessUnreachable, retryable: true),
            );
          }
        case DshConnectionState.idle || DshConnectionState.connecting:
          break;
      }
    });
  }

  void _teardown() {
    unawaited(_muxSub?.cancel());
    _muxSub = null;
    final client = _client;
    _client = null;
    if (client != null) unawaited(client.close().catchError((_) {}));
  }

  void _lost(HostLinkError reason) {
    if (_closed || _recovery != null) return;
    if (_status.phase != HostLinkPhase.connected && _status.phase != HostLinkPhase.reconnecting) return;
    _teardown();
    unawaited(_recover(reason).then((_) {}, onError: (_) {}));
  }

  Future<DshClient> _recover(HostLinkError reason) {
    final pending = _recovery;
    if (pending != null) return pending;
    final result = Completer<DshClient>();
    _recovery = result.future;
    result.complete(_runRecovery(reason));
    return result.future;
  }

  Future<DshClient> _runRecovery(HostLinkError reason) async {
    var last = reason;
    try {
      while (!_closed) {
        if (_backoff.exhausted) {
          final error = HostLinkError(
            last.kind,
            last.message,
            detail: [if (last.detail != null) last.detail!, appL10n.remoteRetryCount(_backoff.attempt)].join('\n'),
            retryable: true,
          );
          _fail(error);
          throw error;
        }
        final delay = _backoff.next();
        _emit(
          HostLinkStatus(
            HostLinkPhase.reconnecting,
            attempt: _backoff.attempt,
            error: last,
            nextRetryAt: DateTime.now().add(delay),
          ),
        );
        await _delay.wait(delay);
        if (_closed) break;
        try {
          final client = await _connectOnce();
          _backoff.reset();
          return client;
        } on HostLinkError catch (e) {
          if (_closed) break;
          if (!e.retryable) {
            _fail(e);
            rethrow;
          }
          last = e;
        } catch (e) {
          if (_closed) break;
          last = HostLinkError(
            HostLinkErrorKind.unreachable,
            appL10n.remoteHarnessUnreachable,
            detail: '$e',
            retryable: true,
          );
        }
      }
      throw StateError('link closed');
    } finally {
      _recovery = null;
    }
  }

  @override
  void kick() {
    if (_closed) return;
    switch (_status.phase) {
      case HostLinkPhase.connected:
        final mux = _client?.mux;
        if (mux == null) return;
        if (mux.state == DshConnectionState.connected) return;
        if (mux.state == DshConnectionState.unauthorized) {
          _fail(HostLinkError(HostLinkErrorKind.notLoggedIn, appL10n.remoteHarnessLoginExpired));
          return;
        }
        _backoff.reset();
        mux.reconnect();
      case HostLinkPhase.reconnecting:
        _backoff.reset();
        _delay.skip();
      case HostLinkPhase.failed:
        if (_status.error?.retryable ?? false) retry();
      case HostLinkPhase.idle || HostLinkPhase.connecting:
        break;
    }
  }

  @override
  void retry() {
    if (_closed || _status.isBusy && _status.phase != HostLinkPhase.reconnecting) return;
    if (_status.phase == HostLinkPhase.reconnecting) {
      _backoff.reset();
      _delay.skip();
      return;
    }
    if (_status.phase == HostLinkPhase.failed || _status.phase == HostLinkPhase.idle) {
      unawaited(open().then((_) {}, onError: (_) {}));
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _emit(HostLinkStatus.idle);
    _closed = true;
    _delay.cancel();
    await _kickSub?.cancel();
    await _muxSub?.cancel();
    final client = _client;
    _client = null;
    if (client != null) await client.close().catchError((_) {});
    await _statuses.close();
    await _clients.close();
  }
}
