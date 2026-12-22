import 'dart:async';
import 'dart:convert';

import 'package:dsh_app/companion/companion_memory_worker.dart' show CompanionLightMemoryTransport;
import 'package:dsh_app/companion/companion_mind.dart';
import 'package:dsh_app/companion/social/social_models.dart';
import 'package:dsh_app/state/companion_agent_state.dart' show companionSocialRouteProvider;
import 'package:dsh_app/state/settings_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _guest = SocialCard(fishId: 'a', fishName: 'Ash', ownerAlias: 'Rowan');
const _host = SocialCard(fishId: 'b', fishName: 'Bee', ownerAlias: 'Kay');
const _dialogue = {
  'guestGift': 'mint tea',
  'hostGift': 'wooden spoon',
  'rounds': [
    {'guest': 'The tea is still warm.', 'host': 'Come sit by the window.'},
  ],
};
const _reports = {
  'reportForGuestOwner': ['We watched the rain.'],
  'reportForHostOwner': ['Thank you for the warm seat.'],
};

// MockClient normally ignores close. Reject a new send after close, while
// allowing an already-started fixture response to settle and report its usage.
class _Client extends MockClient {
  _Client(super.handler);

  bool closed = false;
  int sendAttempts = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    sendAttempts++;
    if (closed) throw http.ClientException('Fixture client already closed');
    return super.send(request);
  }

  @override
  void close() {
    closed = true;
    super.close();
  }
}

http.Response _response(Object reply) => http.Response.bytes(
  utf8.encode(
    [
      {
        'type': 'message_start',
        'message': {
          'usage': {'input_tokens': 11, 'output_tokens': 0},
        },
      },
      {
        'type': 'content_block_delta',
        'delta': {'type': 'text_delta', 'text': jsonEncode(reply)},
      },
      {
        'type': 'message_delta',
        'delta': {'stop_reason': 'end_turn'},
        'usage': {'output_tokens': 7},
      },
      {'type': 'message_stop'},
    ].map((event) => 'data: ${jsonEncode(event)}\n\n').join(),
  ),
  200,
  headers: {'content-type': 'text/event-stream'},
);

ProviderContainer _phone({
  required Completer<void> routeStarted,
  required Future<void> routeReady,
  required List<_Client> clients,
  required MockClientHandler reply,
}) {
  final transport = CompanionLightMemoryTransport(
    mind: const CompanionMind.deepseek(apiKey: 'fixture-key'),
    client: () {
      final client = _Client(reply);
      clients.add(client);
      return client;
    },
  );
  final phone = ProviderContainer(
    overrides: [
      companionSocialRouteProvider.overrideWithValue(() async {
        if (!routeStarted.isCompleted) routeStarted.complete();
        await routeReady;
        return transport;
      }),
      settingsProvider.overrideWithBuild((_, _) => const AppSettings(companionLightModel: 'fixture-model')),
    ],
  );
  addTearDown(phone.dispose);
  return phone;
}

void main() {
  test('cancelling while her route resolves creates no model client or receipt', () async {
    final routeStarted = Completer<void>();
    final routeReady = Completer<void>();
    final clients = <_Client>[];
    final phone = _phone(
      routeStarted: routeStarted,
      routeReady: routeReady.future,
      clients: clients,
      reply: (_) async => fail('Cancelled route reached a response fixture'),
    );
    final cancel = Completer<void>();
    var settled = false;
    final outcome = expectLater(
      phone.read(visitRunnerProvider).run(guest: _guest, host: _host, gift: VisitGift.tea, cancel: cancel),
      throwsA(isA<VisitCancelled>()),
    ).whenComplete(() => settled = true);
    await routeStarted.future;
    cancel.complete();
    await cancel.future;
    expect(settled, isFalse);
    routeReady.complete();
    await outcome;

    expect(
      (clients.length, clients.fold<int>(0, (count, client) => count + client.sendAttempts)),
      (0, 0),
      reason: '(model clients created, client.send attempts)',
    );
  });

  test('a delayed route still runs both visit stages when not cancelled', () async {
    final routeStarted = Completer<void>();
    final routeReady = Completer<void>();
    final clients = <_Client>[];
    var responses = 0;
    final phone = _phone(
      routeStarted: routeStarted,
      routeReady: routeReady.future,
      clients: clients,
      reply: (_) async => _response(responses++ == 0 ? _dialogue : _reports),
    );
    final visit = phone.read(visitRunnerProvider).run(guest: _guest, host: _host, gift: VisitGift.tea);
    await routeStarted.future;
    expect(clients, isEmpty);
    routeReady.complete();
    final result = await visit;

    expect(result.transcript.map((line) => line.text), ['The tea is still warm.', 'Come sit by the window.']);
    expect(result.reportForGuestOwner, 'We watched the rain.');
    expect(clients.map((client) => client.sendAttempts), [1, 1]);
    expect(clients.map((client) => client.closed), [true, true]);
  });

  test('cancelling an in-flight model still drains without writing a report', () async {
    final started = Completer<void>();
    final drain = Completer<void>();
    final clients = <_Client>[];
    final phone = _phone(
      routeStarted: Completer<void>(),
      routeReady: Future<void>.value(),
      clients: clients,
      reply: (_) async {
        started.complete();
        await drain.future;
        return _response(_dialogue);
      },
    );
    final cancel = Completer<void>();
    var settled = false;
    final outcome = expectLater(
      phone.read(visitRunnerProvider).run(guest: _guest, host: _host, gift: VisitGift.tea, cancel: cancel),
      throwsA(isA<VisitCancelled>()),
    ).whenComplete(() => settled = true);
    await started.future;
    cancel.complete();
    await cancel.future;
    expect(clients.single.closed, isTrue);
    expect(settled, isFalse);
    drain.complete();
    await outcome;

    expect(clients.single.sendAttempts, 1);
  });
}
