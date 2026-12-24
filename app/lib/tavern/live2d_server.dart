// Serves the Tavern Live2D stage to its WebView from 127.0.0.1 over a
// per-launch random token: app assets from `assets/live2d/`, model files from
// the installed pack.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import 'live2d_pack.dart';

const _contentTypes = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.frag': 'text/plain; charset=utf-8',
  '.vert': 'text/plain; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.wav': 'audio/wav',
  '.mp3': 'audio/mpeg',
};

const _appFiles = {'index.html', 'bare.js', 'scene.js', 'stage.js', 'stage.css'};

class Live2dServer {
  Live2dServer._(this._server, this._token, this._assets, this._pack);

  static Future<Live2dServer> start(AssetBundle assets, Directory pack) async {
    final random = Random.secure();
    final token = base64Url.encode(List.generate(24, (_) => random.nextInt(256))).replaceAll('=', '');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return Live2dServer._(server, token, assets, pack).._listen();
  }

  final HttpServer _server;
  final String _token;
  final AssetBundle _assets;
  final Directory _pack;
  final _requests = <Future<void>>{};
  bool _closed = false;
  Future<void>? _closing;

  Uri pageUrl({Map<String, String> query = const {}}) => Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: _server.port,
    pathSegments: [_token, 'app', 'index.html'],
    queryParameters: query.isEmpty ? null : query,
  );

  bool ownsUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'http' &&
        uri.host == '127.0.0.1' &&
        uri.port == _server.port &&
        uri.pathSegments.firstOrNull == _token;
  }

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _closed = true;
    await _server.close(force: true);
    await Future.wait(List.of(_requests));
  }

  void _listen() {
    _server.listen((request) {
      late final Future<void> pending;
      pending = _handle(request).catchError((Object _) {}).whenComplete(() => _requests.remove(pending));
      _requests.add(pending);
    });
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    if (_closed) return response.close();
    final List<String> segments;
    try {
      segments = request.uri.pathSegments;
    } on FormatException {
      return _refuse(response);
    }
    if (request.method != 'GET' && request.method != 'HEAD') return _refuse(response);
    if (segments.length < 3 || !_same(segments[0], _token)) return _refuse(response);

    final path = segments.sublist(2).join('/');
    if (!isSafePackPath(path) || segments.sublist(2).any((s) => s.contains('/'))) return _refuse(response);
    final type = _contentTypes[_extension(path)] ?? 'application/octet-stream';

    switch (segments[1]) {
      case 'app' when _appFiles.contains(path):
        final asset = await _assets.load('assets/live2d/$path');
        if (_closed) return response.close();
        var data = Uint8List.sublistView(asset);
        if (path == 'index.html' && request.uri.queryParameters['gpuBudget'] == 'low') {
          data = Uint8List.fromList(
            utf8.encode(utf8.decode(data).replaceFirst('<html ', '<html data-gpu-budget="low" ')),
          );
        }
        _headers(response, type, data.length);
        if (request.method == 'GET') response.add(data);
        await response.close();
      case 'pack':
        final file = File('${_pack.path}/$path');
        if (await FileSystemEntity.type(file.path, followLinks: false) != FileSystemEntityType.file) {
          return _refuse(response);
        }
        if (_closed) return response.close();
        final length = await file.length();
        if (_closed) return response.close();
        _headers(response, type, length);
        if (request.method == 'GET') {
          await _consumeFileStream(file.openRead(), response.addStream);
        }
        await response.close();
      default:
        return _refuse(response);
    }
  }

  void _headers(HttpResponse response, String type, int length) {
    response.headers
      ..set(HttpHeaders.contentTypeHeader, type)
      ..set('X-Content-Type-Options', 'nosniff')
      ..set(HttpHeaders.cacheControlHeader, 'no-store');
    response.contentLength = length;
  }

  Future<void> _refuse(HttpResponse response) async {
    response.statusCode = HttpStatus.notFound;
    await response.close();
  }
}

Future<void> _consumeFileStream(
  Stream<List<int>> source,
  Future<void> Function(Stream<List<int>>) consume,
) async {
  StreamSubscription<List<int>>? reader;
  Future<void>? cancellation;
  var finished = false;
  Future<void> cancelReader() => cancellation ??= () async {
    await reader?.cancel();
  }();
  late final StreamController<List<int>> relay;
  relay = StreamController<List<int>>(
    sync: true,
    onListen: () {
      if (finished) return;
      reader = source.listen(relay.add, onError: relay.addError, onDone: () => unawaited(relay.close()));
    },
    onPause: () => reader?.pause(),
    onResume: () => reader?.resume(),
    onCancel: cancelReader,
  );
  try {
    await consume(relay.stream);
  } finally {
    finished = true;
    await cancelReader();
    unawaited(relay.close());
  }
}

String _extension(String path) {
  final dot = path.lastIndexOf('.');
  return dot < 0 ? '' : path.substring(dot).toLowerCase();
}

bool _same(String a, String b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return difference == 0;
}
