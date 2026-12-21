/// Saved Kinetick Harness hosts reached directly through their built-in web
/// server (Settings -> Remote connection). No relay account or external
/// server is involved; the signed browser cookie is kept in secure storage.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../remote/harness/harness_login.dart';
import '../remote/secret_store.dart';
import 'hosts_state.dart' show secretStoreProvider;

class HarnessHostConfig {
  const HarnessHostConfig({required this.id, required this.name, required this.url});

  /// Stable id (`kh-<hex>`), also the secret-store namespace.
  final String id;

  /// What the person calls it.
  final String name;

  /// Normalized base address, e.g. `http://192.168.1.20:3080` or
  /// `https://kh.example.com`.
  final String url;

  Uri get baseUri => Uri.parse(url);

  String get connectionKey => url;

  HarnessHostConfig copyWith({String? name, String? url}) =>
      HarnessHostConfig(id: id, name: name ?? this.name, url: url ?? this.url);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'url': url};

  static HarnessHostConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final url = raw['url'];
    if (id is! String || url is! String || id.isEmpty || url.isEmpty) return null;
    try {
      final normalized = normalizeHarnessAddress(url).toString();
      final name = raw['name'];
      return HarnessHostConfig(
        id: id,
        name: name is String && name.trim().isNotEmpty ? name.trim() : Uri.parse(normalized).host,
        url: normalized,
      );
    } on FormatException {
      return null;
    }
  }
}

/// Stable id for a new host, derived from its address so adding the same
/// address twice updates the existing entry instead of duplicating it.
String harnessHostIdFor(Uri baseUri) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(baseUri.toString())) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return 'kh-${hash.toRadixString(16).padLeft(8, '0')}';
}

class HarnessHostsState {
  const HarnessHostsState({this.hosts = const [], this.loaded = false});

  final List<HarnessHostConfig> hosts;
  final bool loaded;

  HarnessHostConfig? byId(String id) {
    for (final host in hosts) {
      if (host.id == id) return host;
    }
    return null;
  }
}

/// Saved Kinetick Harness hosts: config in SharedPreferences, session cookies
/// in [SecretStore].
class HarnessHostsController extends Notifier<HarnessHostsState> {
  static const prefsKey = 'harness_hosts';
  static const _cookiePrefix = 'harness_cookie_';

  Future<void>? _loadAttempt;
  Future<void> _writeQueue = Future.value();

  SecretStore get _secrets => ref.read(secretStoreProvider);

  @override
  HarnessHostsState build() {
    _loadAttempt = _load();
    return const HarnessHostsState();
  }

  Future<void> get ready => _loadAttempt ??= _load();

  Future<void> _load() async {
    final owner = ref;
    var hosts = const <HarnessHostConfig>[];
    try {
      final raw = (await SharedPreferences.getInstance()).getString(prefsKey);
      final list = raw == null ? null : jsonDecode(raw);
      if (list is List) hosts = list.map(HarnessHostConfig.fromJson).whereType<HarnessHostConfig>().toList();
    } catch (_) {
      // Unreadable storage: as if none were saved.
    }
    if (owner.mounted) state = HarnessHostsState(hosts: hosts, loaded: true);
  }

  Future<void> _persist(List<HarnessHostConfig> hosts) async {
    final saved = await (await SharedPreferences.getInstance()).setString(
      prefsKey,
      jsonEncode([for (final host in hosts) host.toJson()]),
    );
    if (!saved) throw StateError('could not save Kinetick Harness hosts');
    if (ref.mounted) state = HarnessHostsState(hosts: List.unmodifiable(hosts), loaded: true);
  }

  Future<void> _mutate(List<HarnessHostConfig>? Function(List<HarnessHostConfig> current) transform) {
    final op = _writeQueue.then((_) async {
      await ready;
      if (!ref.mounted) return;
      final next = transform(state.hosts);
      if (next == null) return;
      await _persist(next);
    });
    _writeQueue = op.catchError((Object _) {});
    return op;
  }

  /// Saves [config] and, when given, its freshly exchanged session cookie.
  Future<void> save(HarnessHostConfig config, {DshCookie? cookie}) async {
    if (cookie != null) {
      await _secrets.write('$_cookiePrefix${config.id}', jsonEncode(cookie.toJson()));
    }
    await _mutate(
      (hosts) => [
        for (final host in hosts)
          if (host.id != config.id) host,
        config,
      ],
    );
  }

  Future<void> remove(String id) async {
    await _secrets.delete('$_cookiePrefix$id');
    await _mutate((hosts) => hosts.where((host) => host.id != id).toList());
  }

  /// The stored session cookie for [id], or null when absent or expired.
  Future<DshCookie?> cookieFor(String id) async {
    try {
      final raw = await _secrets.read('$_cookiePrefix$id');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final cookie = DshCookie.fromJson(Map<String, Object?>.from(decoded));
      if (cookie.name.isEmpty || cookie.value.isEmpty || cookie.authority.isEmpty) return null;
      if (cookie.isExpiredAt(DateTime.now())) return null;
      return cookie;
    } catch (_) {
      return null;
    }
  }
}

final harnessHostsProvider = NotifierProvider<HarnessHostsController, HarnessHostsState>(
  HarnessHostsController.new,
);
