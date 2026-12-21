/// Direct sign-in to a Kinetick Harness web server.
///
/// Kinetick Harness already owns the remote-access endpoint: its web server
/// issues a signed browser cookie for a launch-token login link or for a QR
/// invitation created in Settings -> Remote connection. The app redeems that
/// credential once, stores the cookie in secure storage, and talks to the
/// Harness API directly. No relay or external account is involved.
library;

import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';

/// A parsed Harness address: scheme + authority + optional mount path, no
/// query or fragment. Plain HTTP is accepted only for loopback and private
/// networks because a login cookie would otherwise cross the network in clear.
Uri normalizeHarnessAddress(String raw) {
  var text = raw.trim();
  if (text.isEmpty) throw const FormatException('Enter the Kinetick Harness address');
  if (!text.contains('://')) text = 'http://$text';
  final parsed = Uri.tryParse(text);
  if (parsed == null || parsed.host.isEmpty || (parsed.scheme != 'http' && parsed.scheme != 'https')) {
    throw const FormatException('Enter a valid http:// or https:// address');
  }
  if (parsed.userInfo.isNotEmpty) {
    throw const FormatException('The address must not contain a username or password');
  }
  if (parsed.scheme == 'http' && !isPrivateHarnessHost(parsed.host)) {
    throw const FormatException('Use HTTPS for a public Kinetick Harness address');
  }
  final path = parsed.path == '/' ? '' : parsed.path.replaceFirst(RegExp(r'/+$'), '');
  return Uri(scheme: parsed.scheme, host: parsed.host, port: parsed.hasPort ? parsed.port : null, path: path);
}

/// Loopback, link-local, private IPv4/IPv6, and mDNS names are reachable
/// without sending credentials over the public internet.
bool isPrivateHarnessHost(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) return true;
  if (h == '::1' || h == '0:0:0:0:0:0:0:1') return true;
  final v6 = h.startsWith('[') ? h.substring(1, h.length - 1) : h;
  if (v6.contains(':')) {
    final first = int.tryParse(v6.split(':').first, radix: 16);
    if (first != null && (first & 0xfe00) == 0xfc00) return true; // fc00::/7 ULA
    if (first != null && (first & 0xffc0) == 0xfe80) return true; // fe80::/10 link-local
    return false;
  }
  final parts = h.split('.');
  if (parts.length != 4) return false;
  final octets = [for (final p in parts) int.tryParse(p)];
  if (octets.any((o) => o == null || o < 0 || o > 255)) return false;
  final a = octets[0]!, b = octets[1]!;
  return a == 127 || a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168) || (a == 169 && b == 254) || (a == 100 && b >= 64 && b <= 127);
}

class HarnessLoginException implements Exception {
  const HarnessLoginException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class HarnessLoginResult {
  const HarnessLoginResult({required this.baseUri, required this.cookie});

  final Uri baseUri;
  final DshCookie cookie;
}

class _LoginInput {
  const _LoginInput(this.baseUri, {this.token, this.qrToken});

  final Uri baseUri;
  final String? token;
  final String? qrToken;
}

_LoginInput _parseLoginInput(String raw, String? address) {
  final text = raw.trim();
  if (text.isEmpty) throw const FormatException('Enter the Kinetick Harness login link or token');
  Uri? parsed;
  if (text.contains('://')) {
    parsed = Uri.tryParse(text);
    if (parsed == null || parsed.host.isEmpty) throw const FormatException('Invalid login link');
    if (parsed.scheme != 'http' && parsed.scheme != 'https') {
      throw const FormatException('The login link must use http:// or https://');
    }
  }
  if (parsed == null) {
    if (address == null || address.trim().isEmpty) {
      throw const FormatException('Enter the Kinetick Harness address');
    }
    return _LoginInput(normalizeHarnessAddress(address), token: text);
  }
  final base = normalizeHarnessAddress(parsed.replace(query: '', fragment: '').toString());
  final tokens = parsed.queryParametersAll['token'] ?? const <String>[];
  final logins = parsed.queryParametersAll['login'] ?? const <String>[];
  if (tokens.length > 1 || logins.length > 1) throw const FormatException('The login link has ambiguous credentials');
  if (tokens.isNotEmpty && logins.isNotEmpty) {
    throw const FormatException('The login link must carry either a token or a QR login, not both');
  }
  if (tokens.isNotEmpty) {
    if (tokens.single.isEmpty) throw const FormatException('The login link has an empty token');
    return _LoginInput(base, token: tokens.single);
  }
  if (logins.isNotEmpty && logins.single == 'qr') {
    final qr = parsed.fragment;
    if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(qr)) {
      throw const FormatException('The QR login link is incomplete or damaged');
    }
    return _LoginInput(base, qrToken: qr);
  }
  if (logins.isNotEmpty) throw const FormatException('Unsupported login mode in the link');
  throw const FormatException('Paste a login link from Kinetick Harness Settings -> Remote connection');
}

String _authorityOf(Uri uri) {
  final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
  final defaultPort = uri.scheme == 'https' ? 443 : 80;
  return uri.port == defaultPort ? host : '$host:${uri.port}';
}

Uri _rootOf(Uri base) {
  final path = base.path.isEmpty ? '/' : (base.path.endsWith('/') ? base.path : '${base.path}/');
  return base.replace(path: path);
}

/// Redeems a Kinetick Harness login link or token for a signed browser cookie.
Future<HarnessLoginResult> exchangeHarnessLogin({required String link, String? address}) async {
  final input = _parseLoginInput(link, address);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final root = _rootOf(input.baseUri);
    final HttpClientRequest request;
    final HttpClientResponse response;
    if (input.qrToken != null) {
      request = await client.postUrl(root.replace(query: 'login=qr'));
      request.followRedirects = false;
      request.headers.contentType = ContentType('text', 'plain', charset: 'utf-8');
      request.add(utf8.encode(input.qrToken!));
      response = await request.close();
    } else {
      request = await client.getUrl(root.replace(queryParameters: {'token': input.token!}));
      request.followRedirects = false;
      response = await request.close();
    }
    final body = await response.transform(utf8.decoder).join();
    if (input.qrToken != null) {
      if (response.statusCode != 204) {
        throw HarnessLoginException(
          response.statusCode == 410 || response.statusCode == 403
              ? 'This QR login is expired, used, or no longer valid'
              : 'Kinetick Harness refused the QR login',
          statusCode: response.statusCode,
        );
      }
    } else if (response.statusCode != 303 && response.statusCode != 302 && response.statusCode != 200) {
      throw HarnessLoginException(
        response.statusCode == 401 || response.statusCode == 403
            ? 'Kinetick Harness rejected the login token'
            : 'Kinetick Harness refused the login',
        statusCode: response.statusCode,
      );
    }
    final prefix = input.qrToken != null ? 'kh-remote-' : 'kh-auth-';
    final cookies = <String>[];
    response.headers.forEach((name, values) {
      if (name.toLowerCase() == 'set-cookie') cookies.addAll(values);
    });
    DshCookie? cookie;
    for (final raw in cookies) {
      final parsed = _parseSetCookie(raw, _authorityOf(input.baseUri), prefix);
      if (parsed != null) {
        cookie = parsed;
        break;
      }
    }
    if (cookie == null) {
      final detail = body.trim().isEmpty ? '' : ' (${body.trim().replaceAll(RegExp(r'\s+'), ' ')})';
      throw HarnessLoginException('Kinetick Harness did not issue a session cookie$detail');
    }
    return HarnessLoginResult(baseUri: input.baseUri, cookie: cookie);
  } on HarnessLoginException {
    rethrow;
  } on SocketException catch (e) {
    throw HarnessLoginException('Cannot reach Kinetick Harness: ${e.message}');
  } on HttpException catch (e) {
    throw HarnessLoginException('Cannot reach Kinetick Harness: ${e.message}');
  } on FormatException catch (e) {
    throw HarnessLoginException(e.message);
  } finally {
    client.close(force: true);
  }
}

DshCookie? _parseSetCookie(String raw, String authority, String prefix) {
  final parts = raw.split(';');
  final first = parts.first;
  final eq = first.indexOf('=');
  if (eq <= 0) return null;
  final name = first.substring(0, eq).trim();
  if (!name.startsWith(prefix)) return null;
  final value = first.substring(eq + 1).trim();
  if (value.isEmpty) return null;
  DateTime? expiresAt;
  for (final attribute in parts.skip(1)) {
    final at = attribute.indexOf('=');
    final key = (at < 0 ? attribute : attribute.substring(0, at)).trim().toLowerCase();
    final attrValue = at < 0 ? '' : attribute.substring(at + 1).trim();
    if (key == 'max-age') {
      final seconds = int.tryParse(attrValue);
      if (seconds != null) expiresAt = DateTime.now().add(Duration(seconds: seconds));
    } else if (key == 'expires' && expiresAt == null) {
      try {
        expiresAt = HttpDate.parse(attrValue);
      } on Object {
        // Keep the cookie without an expiry rather than rejecting a valid login.
      }
    }
  }
  return DshCookie(name: name, value: value, authority: authority, expiresAt: expiresAt);
}
