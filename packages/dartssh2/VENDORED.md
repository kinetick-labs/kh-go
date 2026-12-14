# dartssh2 local patch

- Upstream: <https://github.com/vicajilau/dartssh2>, pub.dev `dartssh2 4.1.0`.
- Original archive: <https://pub.dev/api/archives/dartssh2-4.1.0.tar.gz>.
- Archive SHA-256: `39359aceafcf5940b868249e3c9c6d86e4e0f989eec7417d033c943157c84c51`.
- Retains the upstream MIT license and copyright attribution, see [LICENSE](LICENSE). Only source, tests and necessary package configuration are imported; demo media, examples and upstream Docker/benchmark scripts are not retained. Fixed private keys in the test directory are all upstream public test fixtures, not user credentials.
- Original files remain byte-identical except for the following patches; the global pub cache is not modified, and no cryptographic/key-exchange implementations are added.

## Scope of changes

- `lib/src/ssh_client.dart`: adds a named parameter `SSHClient(..., compression: false)` and passes it to transport.
- `lib/src/key_pair/openssh_key_pair.dart`: when importing OpenSSH AES-128/256-GCM private keys, preserves the authentication tag in addition to the ciphertext length field and uses PointyCastle to verify and decrypt; when writing the decoded container back to PEM, writes the tag back as well. `test/src/ssh_key_pair_encrypt_test.dart` uses ssh-keygen to re-encrypt an existing Ed25519 test fixture, covering correct and incorrect passphrases, tampering, tag truncation and PEM round trips.
- `lib/src/ssh_transport.dart`: independently negotiates `zlib@openssh.com` / `none` for both directions; `USERAUTH_SUCCESS` itself is not compressed, and compression is enabled afterwards before the application callback; after sending/receiving each direction's `NEWKEYS`, the stream for that direction is reset separately, including rekey after authentication. Compression occurs before packet encryption, and decompression occurs after full signature verification and decryption.
- Encoded socket writes and `flush()` on the same transport are serialized in call order, avoiding a bound-sink exception triggered by internal asynchronous writes when native `IOSink.flush()` has not yet completed; normally writes remain synchronous. `test/src/ssh_transport_flush_order_test.dart` covers ordering and error closing; the OpenSSH interoperability regression includes flush during data writes. This patch does not fix the existing issue where transport flush is called before the channel/session/forward asynchronous input pipeline has been drained.
- `lib/src/compression/ssh_zlib*.dart`: conditionally exports dart:io's persistent `RawZLibFilter` stream, performs `Z_SYNC_FLUSH` per packet and preserves the dictionary, without finishing per packet; decompression has a cumulative limit of 35000 bytes (compatible with 32768 bytes of channel data plus message header); exceeding the limit or malformed data terminates the connection with `SSHPacketError`. RawZLibFilter has no abort/dispose; on close or rekey, the reference is dropped and handed to the native finalizer; untrusted input is not drained further.
- `lib/src/{hostkey/hostkey_ed25519.dart,http/http_client.dart,message/msg_request.dart,sftp/sftp_file.dart,ssh_client.dart,ssh_kex_utils.dart,ssh_message.dart,utils/bcrypt.dart}`: cleans up commented-out implementations and debug output left over from upstream; only comments are removed, execution code, protocol or cryptographic implementations are not changed.
- `pubspec.yaml`: disallows publishing the local patch package.
- Adds `test/src/ssh_compression_test.dart`, `test/src/ssh_compression_web_test.dart` and `test/src/integration/openssh_compression_test.dart`.

## Usage contract

The library disables compression by default, preserving upstream default behavior. Apps can explicitly pass `compression: true`. When enabled on dart:io, delayed compression is advertised first, then falls back to `none`; when disabled or on the Web platform, only `none` is advertised. Immediate `zlib` is not supported. No automatic retry is provided.

## Remote verification entry point

No tests, compilation or analyzer were run on the local phone. Remote CI runs in the package directory:

```sh
dart pub get
dart analyze
dart test --exclude-tags integration
```

Browser regression runs separately (requires Chrome):

```sh
dart test --platform chrome test/src/ssh_compression_web_test.dart
```

OpenSSH interoperability test is explicit opt-in (Linux, requires openssh-server / ssh-keygen installed, and `/run/sshd` created in advance):

```sh
SSH_COMPRESSION_TEST=1 dart test test/src/integration/openssh_compression_test.dart
```

The test only creates temporary host/client keys and configuration, uses the local account running the test and a random loopback port; it starts one-off sshd instances with `Compression yes/no` respectively. It covers enabled, disabled, none fallback, GCM/ChaCha/CTR with EtM/plain MAC, multiple packets in both directions, a small server-side `RekeyLimit` and client-initiated rekey, then finally shuts down sshd and cleans up the temporary directory. It does not connect to existing services or use personal authentication credentials.
