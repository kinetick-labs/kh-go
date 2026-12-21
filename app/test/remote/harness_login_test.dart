import 'dart:convert';
import 'dart:io';

import 'package:dsh_app/remote/harness/harness_login.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late int port;
  String? lastQrBody;

  setUp(() async {
    lastQrBody = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = server.port;
    server.listen((request) async {
      final path = request.uri.path;
      if (request.method == 'GET' && path == '/' && request.uri.queryParameters['token'] == 'launch-token') {
        request.response
          ..statusCode = HttpStatus.seeOther
          ..headers.set('set-cookie', 'kh-auth-test=v1.payload.sig; Path=/; HttpOnly; Max-Age=3600')
          ..headers.set('location', '/');
        await request.response.close();
        return;
      }
      if (request.method == 'POST' && path == '/' && request.uri.queryParameters['login'] == 'qr') {
        lastQrBody = await utf8.decoder.bind(request).join();
        if (lastQrBody == 'A' * 43) {
          request.response
            ..statusCode = HttpStatus.noContent
            ..headers.set('set-cookie', 'kh-remote-test=v1.qr.sig; Path=/; HttpOnly; Max-Age=3600');
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.gone;
        await request.response.close();
        return;
      }
      request.response.statusCode = HttpStatus.unauthorized;
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('normalizeHarnessAddress accepts private HTTP and public HTTPS only', () {
    expect(normalizeHarnessAddress('192.168.1.20:3080').toString(), 'http://192.168.1.20:3080');
    expect(normalizeHarnessAddress('http://localhost:3080/').toString(), 'http://localhost:3080');
    expect(normalizeHarnessAddress('http://100.101.50.16:3080').toString(), 'http://100.101.50.16:3080');
    expect(normalizeHarnessAddress('https://kh.example.com/base/').toString(), 'https://kh.example.com/base');
    expect(() => normalizeHarnessAddress('http://kh.example.com'), throwsFormatException);
    expect(() => normalizeHarnessAddress('ftp://kh.example.com'), throwsFormatException);
    expect(() => normalizeHarnessAddress('https://user:pw@kh.example.com'), throwsFormatException);
  });

  test('a launch-token login link exchanges for a kh-auth cookie', () async {
    final result = await exchangeHarnessLogin(link: 'http://127.0.0.1:$port/?token=launch-token');
    expect(result.baseUri.toString(), 'http://127.0.0.1:$port');
    expect(result.cookie.name, 'kh-auth-test');
    expect(result.cookie.value, 'v1.payload.sig');
    expect(result.cookie.authority, '127.0.0.1:$port');
    expect(result.cookie.expiresAt!.isAfter(DateTime.now()), isTrue);
  });

  test('a bare token uses the entered address', () async {
    final result = await exchangeHarnessLogin(link: 'launch-token', address: 'http://127.0.0.1:$port');
    expect(result.cookie.name, 'kh-auth-test');
  });

  test('a QR login link posts its fragment and exchanges for a kh-remote cookie', () async {
    final token = 'A' * 43;
    final result = await exchangeHarnessLogin(link: 'http://127.0.0.1:$port/?login=qr#$token');
    expect(lastQrBody, token);
    expect(result.cookie.name, 'kh-remote-test');
    expect(result.cookie.value, 'v1.qr.sig');
  });

  test('a malformed QR fragment is rejected before any request', () async {
    await expectLater(
      exchangeHarnessLogin(link: 'http://127.0.0.1:$port/?login=qr#short'),
      throwsFormatException,
    );
    expect(lastQrBody, isNull);
  });

  test('a wrong launch token is reported as rejected', () async {
    await expectLater(
      exchangeHarnessLogin(link: 'http://127.0.0.1:$port/?token=wrong'),
      throwsA(
        isA<HarnessLoginException>().having((e) => e.statusCode, 'statusCode', 401),
      ),
    );
  });
}
