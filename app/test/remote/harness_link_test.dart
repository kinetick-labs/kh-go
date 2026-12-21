import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_app/remote/harness/harness_link.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

class _KhCarrier extends DshCarrier {
  final calls = <String>[];

  @override
  String get kind => 'kh-test';

  @override
  DshTracer? get tracer => null;

  @override
  Future<RpcResult> call(String endpoint, Map<String, Object?> args, {Duration? timeout}) async {
    calls.add(endpoint);
    return switch (endpoint) {
      'agentPresets/list' => RpcOk({
          'presets': [
            {'id': 'remote', 'name': 'Remote agent', 'isDefault': true},
          ],
        }),
      'session/create' => RpcOk({'sessionId': 's1', 'agentPreset': 'remote'}),
      _ => RpcError(const DshRemoteException('METHOD_NOT_ALLOWED', 'unsupported')),
    };
  }

  @override
  Future<DshMuxLink> openLink(MuxOptions options) => Completer<DshMuxLink>().future;

  @override
  Future<void> close() async {}
}

void main() {
  test('direct KH keeps sessions and presets but not KH Go external agents', () async {
    final carrier = _KhCarrier();
    final client = DshClient.withCarrier(carrier);
    final link = HarnessHostLink(
      baseUri: Uri.parse('http://127.0.0.1:3080'),
      connectionKey: 'kh-test',
      loadCookie: () async => const DshCookie(
        name: 'kh-auth-test',
        value: 'v1.test.signature',
        authority: '127.0.0.1:3080',
      ),
      connectClient: ({required baseUri, required cookie}) async => client,
      retryFirstOpen: false,
    );
    addTearDown(link.close);

    final connected = await link.open();

    expect(identical(connected, client), isTrue);
    expect(connected.canReachAgentBackends, isFalse);
    await expectLater(
      connected.agentBackends(),
      throwsA(isA<DshRemoteException>().having((e) => e.code, 'code', 'agent-backends/unsupported')),
    );
    expect(carrier.calls, isNot(contains(agentBackendsCallEndpoint)));

    final presets = await connected.listAgentPresets();
    expect(presets.single.id, 'remote');
    final created = await connected.createSession(agentPreset: 'remote');
    expect((created.sessionId, created.agentPreset), ('s1', 'remote'));
    expect(carrier.calls, containsAll(['agentPresets/list', 'session/create']));
  });

  test('direct KH HTTP never calls the KH Go agent backends route', () async {
    final requests = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      requests.add('${request.method} ${request.uri.path}');
      final body = await utf8.decoder.bind(request).join();
      final envelope = jsonDecode(body) as Map<String, Object?>;
      final endpoint = envelope['method'] as String;
      final result = switch (endpoint) {
        'agentPresets/list' => {'presets': [
            {'id': 'remote', 'name': 'Remote agent', 'isDefault': true},
          ]},
        'session/create' => {'sessionId': 's1', 'agentPreset': 'remote'},
        _ => null,
      };
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'type': 'server-response',
          'rpcId': envelope['rpcId'],
          'result': {'ok': true, 'value': result},
        }))
        ..close();
    });

    final client = DshClient(
      DshConnection(
        Uri.parse('http://127.0.0.1:${server.port}'),
        cookie: DshCookie(
          name: 'kh-auth-test',
          value: 'v1.test.signature',
          authority: '127.0.0.1:${server.port}',
        ),
      ),
    );
    final link = HarnessHostLink(
      baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
      connectionKey: 'kh-http-test',
      loadCookie: () async => client.connection.cookie,
      connectClient: ({required baseUri, required cookie}) async => client,
      retryFirstOpen: false,
    );
    addTearDown(link.close);

    final connected = await link.open();
    expect(connected.canReachAgentBackends, isFalse);
    await expectLater(
      connected.agentBackends(),
      throwsA(isA<DshRemoteException>().having((e) => e.code, 'code', 'agent-backends/unsupported')),
    );
    await expectLater(
      connected.agentBackendSessions('codex'),
      throwsA(isA<DshRemoteException>().having((e) => e.code, 'code', 'agent-backends/unsupported')),
    );
    await expectLater(
      connected.agentImage('codex/s1', 'image'),
      throwsA(isA<DshRemoteException>().having((e) => e.code, 'code', 'agent-backends/unsupported')),
    );
    expect(requests, isEmpty);

    expect((await connected.listAgentPresets()).single.id, 'remote');
    expect((await connected.createSession(agentPreset: 'remote')).sessionId, 's1');
    expect(requests, [
      'POST /api/agentPresets/list',
      'POST /api/session/create',
    ]);
  });
}
