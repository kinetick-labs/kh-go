// Persistent Ed25519 identity used to derive `fishId` when claiming a Whale
// Island plaque (`POST /api/island/claim`).

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:cryptography/cryptography.dart' show Ed25519, SimpleKeyPair;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../remote/secret_store.dart';
import '../secrets/secure_storage.dart';

const whaleIslandIdentityKey = 'companion.social.identity.v1';

class _WhaleIslandSecretStore implements SecretStore {
  const _WhaleIslandSecretStore();
  static const _storage = AppSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

final whaleIslandIdentityStoreProvider = Provider<SecretStore>((ref) => const _WhaleIslandSecretStore());
final whaleIslandIdentityProvider = FutureProvider<WhaleIslandIdentity>(
  (ref) => WhaleIslandIdentity.load(ref.watch(whaleIslandIdentityStoreProvider)),
  retry: (_, _) => null,
);

String _encodeBase64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

Uint8List _decodeBase64(String value, int length) {
  if (value.length != (length * 8 + 5) ~/ 6) throw const FormatException('Invalid base64url length');
  final bytes = base64Url.decode(base64Url.normalize(value));
  if (bytes.length != length || _encodeBase64(bytes) != value) {
    throw const FormatException('Invalid base64url encoding');
  }
  return bytes;
}

String fishIdForKey(List<int> signingPublicKey) =>
    sha256.convert([...utf8.encode('dsh.fish.id.v1\n'), ...signingPublicKey]).toString().substring(0, 20);

class WhaleIslandIdentity {
  WhaleIslandIdentity._(List<int> signingPublicKey) : fishId = fishIdForKey(signingPublicKey);

  final String fishId;

  static final _loading = Expando<Future<WhaleIslandIdentity>>();
  static final _recovering = Expando<Future<void>>();

  static Future<WhaleIslandIdentity> load(SecretStore store) {
    final recovering = _recovering[store];
    if (recovering != null) return recovering.then((_) => load(store));
    return _loading[store] ??= _load(store).whenComplete(() => _loading[store] = null);
  }

  static Future<void> recoverStorage(
    SecretStore store,
    Future<void> Function() clear,
    void Function() release,
  ) async {
    final gate = Completer<void>();
    _recovering[store] = gate.future;
    release();
    try {
      try {
        await _loading[store];
      } catch (_) {}
      await clear();
    } finally {
      release();
      _recovering[store] = null;
      gate.complete();
    }
  }

  static Future<WhaleIslandIdentity> _load(SecretStore store) async {
    final saved = await store.read(whaleIslandIdentityKey);
    final SimpleKeyPair signing;
    if (saved == null) {
      signing = await Ed25519().newKeyPair();
      await store.write(
        whaleIslandIdentityKey,
        jsonEncode({'ed25519': _encodeBase64(await signing.extractPrivateKeyBytes())}),
      );
    } else {
      final keys = jsonDecode(saved);
      if (keys is! Map || keys['ed25519'] is! String) {
        throw const FormatException('Invalid saved identity');
      }
      signing = await Ed25519().newKeyPairFromSeed(_decodeBase64(keys['ed25519'] as String, 32));
    }
    return WhaleIslandIdentity._((await signing.extractPublicKey()).bytes);
  }
}
