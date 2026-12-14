# HarmonyOS on-device credentials: data channel, explicit recovery, and ciphertext vault

The five default stores (remote, forum, settings, provider keys, hosted links) select the platform through
`AppSecureStorage`. When `Platform.operatingSystem == 'ohos'` and no
`FlutterSecureStorage` is explicitly injected, `dsh/secrets` is used; other platforms and existing test injections continue to call the original
`FlutterSecureStorage`. This dependency's global platform instance is not replaced, and
`containsKey`, `deleteAll`, listeners, or platform-option interfaces that this app does not use are not implemented.

## Channel

`SecretsPlugin` only needs `FlutterPluginBinding.getApplicationContext()` and does not use UIAbility.
App registration code should add a `new SecretsPlugin()`. It handles the following requests:

| Method | Input | Success return |
| --- | --- | --- |
| `read` | `{key: String}` | `String` or `null` |
| `write` | `{key: String, value: String}` | `null` |
| `delete` | `{key: String}` | `null`, also succeeds when absent |
| `readAll` | none | `Map<String, String>` |
| `recover` | `{confirmed: true}`, must be boolean true | `null` |

Dart's `write(value: null)` uses `delete` and does not send null to native. An invalid reply or native error is
a failure and is not converted by the adapter into an empty string or empty Map. Error messages do not contain key names, credentials, ciphertext, or system paths.
The plugin supports `secrets_invalid`, `secrets_unavailable`, `secrets_key_missing`, `secrets_key_unusable`, `secrets_unreadable`, `secrets_io`, `secrets_recovery_failed`,
and `cancelled`.

## Why HUKS

The official Asset ArkTS contract limits a single `SECRET` to 1–1024 bytes. This app stores SSH private keys, forum key
JSON, and the entire hosted-links list; existing calls do not have this limit, so the Asset interface cannot be used as a direct replacement.
The implementation uses public HUKS AES-256-GCM and a ciphertext file in the app-private directory; it does not use the OH fork's
preferences/RSA implementation, and does not save keys or plaintext to preferences, filenames, or logs.

The current repository's compatible/target SDK are both 26.0.0. The key alias is fixed as
`DSH.Go.Secrets.AES256.GCM.v1`, using the CE storage level. Generation sets
`HUKS_TAG_KEY_OVERRIDE = false`; for queries, only the explicit missing code `12000011` is treated as non-existent.
Other errors such as IPC or unavailable do not trigger a replacement key. The key generation API does not return key material; this implementation does not call
export or plaintext key import interfaces.

## Format and commit order

The file is `<filesDir>/dsh-secrets/vault-v1.bin`. Its contents are:

| Field | Bytes | Meaning |
| --- | ---: | --- |
| header | 8 | `44 53 48 53 01 00 00 00`, includes format version |
| nonce | 12 | regenerated on every write from the system CryptoFramework random source |
| ciphertext | variable | AES-256-GCM ciphertext of a UTF-8 JSON record array |
| tag | 16 | trailing authentication tag of `outData` in official explicit nonce mode |

AAD is fixed as UTF-8 `DSH-Go private secrets vault v1`, not empty. Decryption takes the trailing 16 bytes as
`HUKS_TAG_AE_TAG` and the remaining ciphertext as input. Each HUKS update/finish input is at most 64 KiB; output
is held in memory first, and JSON must not be parsed or handed to the caller until finish authentication succeeds. Using a fresh random nonce
is not a mathematical promise of never colliding. The current vault is processed entirely in memory, and memory grows with the total amount of saved data;
the Asset 1024-byte limit has not been smuggled into the app.

A read must verify the entire vault; `readAll` does not return partial results. Only when the vault file truly does not exist is it treated as
the initial empty vault. If an existing file is missing a key, has an unknown format, fails authentication, or has corrupted content, read, write, and delete
all report errors and preserve that file. This also prevents the UI from first catching a read failure and then saving an empty list over the original ciphertext.

All plugin/engine instances in the same process share a serial queue. Every modification rereads and authenticates the old file, then
encrypts the new contents; it uses `mkdtemp` to create a private temporary directory, loops to handle actual short writes, fsyncs the temporary ciphertext, closes,
renames to the final path, and then fsyncs the vault directory. The queue is not a cross-process lock; no guarantee is derived for concurrent writes
from other processes.

The commit boundary is rename. A write failure before that, or an observed engine retirement, does not publish new ciphertext; a directory open, fsync, or close failure after rename
completes does not make an already committed save report an error, and only on the first occurrence in this process is
the fixed diagnostic `Credential change committed; directory durability unavailable` output, without key,
credentials, ciphertext, path, or original error. The directory handle is always attempted to close; a close failure cannot be taken as proof that it was released.
Failures in ordinary ciphertext file write, fsync, close, and rename still return errors, and the old vault is not replaced.
A late engine retirement can still cancel the channel reply even if the file has already been updated; it must not be interpreted as a rollback.
Creating the directory for the first time does not thereby claim that the entire parent directory chain has power-loss-validated durability. Temporary files contain only ciphertext;
cleanup is best-effort and does not promise that no old ciphertext remnants remain on disk after an arbitrary crash.

## Explicit recovery entry point

`secrets_unreadable` means saved ciphertext cannot be verified/parsed; `secrets_key_missing` means ciphertext exists
but HUKS explicitly reports that the alias does not exist. `secrets_unavailable` still means the system key is temporarily unavailable; errors such as
IPC are not mistaken for key loss. All errors pass through Dart as-is; read or write failures never auto-recover.

`secrets_key_unusable` means the ciphertext is already gone, but the alias still exists and encryption with it fails, for example when during recovery the ciphertext
was deleted but the alias was not. Both read and write probe first, so read also reports this error; it does not read as an empty vault and fail only on write. At this point
the vault is already empty, so clearing loses no data. HUKS query or random-number failures remain `secrets_unavailable`.

These three error classes (`credentialsUnreadable`) surface only in these places, HarmonyOS only:

| Location | What is shown |
| --- | --- |
| Settings › Privacy & sharing | A 'Clear saved keys' row, shown only when a probe read reports one of these three error classes |
| API key page, clear API key, SSH host form | Confirmation dialog appears directly, no longer says 'Try again'; form contents are retained |
| KH Go Remote login, forum login | Error text states that reading is impossible and points to the privacy page; KH Go Remote no longer reconnects as if it were a network error |

The confirmation dialog buttons are 'Cancel' and 'Clear keys', in the danger color. Only after the user confirms is
`CredentialRecovery.recover` (`app/lib/state/credential_recovery.dart`) called; it calls
`recover(confirmed: true)` once. Dart rejects false, and native independently rejects a missing argument, false, a string, or a number;
Android and explicitly injected storage do not provide this OH recovery entry point and do not call the original plugin's deleteAll. The confirmation argument is
part of the call protocol and does not replace actual user confirmation in the UI.

Before and after recovery, in-memory holders are made to release their references to prevent old values from being written back: `hostedLinksProvider` (any change rewrites the entire
list), `relayBackendProvider` (token rotation writes back), `forumAuthProvider` (session and keypair).
`settingsProvider` only rereads the API key and provider id, because invalidating it would send the entire app back to the launch page.
The five stores themselves have no cache. Old edit submissions are not automatically retried, nor are in-memory credentials saved back.

The engine's own `$DSH_HOME/.credentials.yaml` is not in this vault, and recovery does not touch it: when memory has a
DeepSeek key, making `apiKey` empty clears the engine's copy via `clearProviderKey`; if it cannot be read at startup, this step
does not happen. The engine copy of a custom provider is likewise retained.

Recovery only clears the fixed `dsh-secrets/vault-v1.bin` and this service's fixed CE alias
`DSH.Go.Secrets.AES256.GCM.v1`; it does not read/decrypt the old vault, does not query whether the key is usable, does not recursively delete directories,
and does not touch other aliases, host configuration, or workspaces. When the directory or vault file no longer exists, alias deletion is still performed,
so 'alias exists but key unusable' can also be recovered. The public `huks.deleteKeyItem` receives only the fixed alias and
`HUKS_TAG_AUTH_STORAGE_LEVEL_CE`; only `12000011` (explicitly not found) is considered already complete; permission,
IPC, hardware, and other errors must not be swallowed. A new AES256 key is generated only on the next explicit write.

Deleting ciphertext and deleting the HUKS key cannot be combined into an atomic transaction. Unlink the ciphertext first, and delete the key only after success, to avoid
destroying the key that can still decrypt the old vault first when unlink fails. A real unlink error remains `secrets_io`, and alias deletion is not started;
if the ciphertext has been cleared but HUKS deletion fails, `secrets_recovery_failed` is returned, indicating that recovery is incomplete and
needs retry, without claiming that the original data is fully preserved or fully recovered. Retry continues cleaning the alias even if the vault file is already gone.
Directory sync still only downgrades durability and diagnoses; it does not block subsequent key cleanup.

Recovery shares the same static serial queue with the complete load→modify→save, and the HUKS deletion Promise is also in the queue.
Recovery happens only after an earlier queued old RMW completes; later queued new writes wait for alias deletion to finish before generating a new key.
Each not-yet-dispatched deletion checks the engine generation before deletion: if a retirement is already queued, recovery is not executed; retirement after unlink has been dispatched may
have cleared only the ciphertext; retirement after HUKS deletion has been dispatched cannot revoke that Promise, the reply reports cancelled, and a new instance
can retry. Neither kind of partial completion can be treated as a rollback. Temporary old ciphertext is no longer loaded, and this entry point does not promise media sanitization.

### In-memory holders to check during recovery

`AppSecureStorage` itself has no value cache; `SecureSecretStore`, `SecureProviderKeyVault`,
`SecureHostedLinkStore`, and `SecureForumStore` are all direct read/write wrappers, and recreating these wrappers is not enough to
clear secrets already held by upper layers. The native queue only serializes operations that have already entered the channel; it cannot revoke `_save`, login callbacks, or remote requests constructed later by old Dart
state. The following table was written before `CredentialRecovery` (based on
718c06a); when changing the recovery flow, check item by item; current status is after the table:

| Holder/entry point | What needs to be invalidated or reread |
| --- | --- |
| `settingsProvider` / `SettingsController` (`state/settings_state.dart`) | `state.apiKey`, `customProviderIds`; the new lifecycle reads back from an empty vault via `_load()`. The existing `_load` is private, and there is no public recovery reload method; the old state must not be saved again by calling `setApiKey`. |
| `hostedLinksProvider` / `HostedLinksController` (`share_hosted/hosted_links_state.dart`) | `links` contains the share decryption key and delete token; cancel timers on the original instance, and settle existing `_load`, `_save`, and `_commit`; the new instance loads from an empty vault. Only changing the loaded flag or rebuilding the store is not enough; old delete callbacks must not save the old list back. |
| `forumAuthProvider` / `ForumAuthController` (`forum/forum_auth.dart`) | `state.credentials` and the private `_keys` RSA pair; current `build()` does not clear `_keys`, so one invalidate cannot be assumed to clear them. Fields must be explicitly cleared or a new controller instance guaranteed, while also invalidating old `_restore`/authorization callbacks. Do not use a `signOut` that revokes remotely as a stand-in for pure local cleanup. |
| `relayBackendProvider` / `relayAccountProvider` (`state/hosts_state.dart`, `packages/dsh_remote/.../remote_account.dart`) | The backend has `_identity`, `_credentials`, `_pins`, and `_credentialWrites`; close the connection and recreate the instance, and settle old asynchronous credential writes. The existing `close()` only closes the connection/API and does not prove that the above write queue has stopped or that all caches have been erased. |
| `hostLinkProvider(host)`, `remoteConnectionProvider(host)` (`state/connection_state.dart`) | Established SSH/relay connections and connections being authenticated hold old credentials; they must be closed/invalidated, then read from SecureSecretStore. SSH configuration is still loaded by `HostsController`'s SharedPreferences; host address, username, and configuration must not be deleted. |
| `readListCredentialEpochProvider.notifier.advance()` (`state/read_list_epoch.dart`) | The existing credential-change invalidation entry point; after recovery completes, this generation must be advanced to invalidate related read identities, but this step does not clear those independent caches above. |

Pay special attention to `LocalConnectionController`'s listener on `settingsProvider.apiKey`: changing from non-empty to empty
calls `client.clearProviderKey()`, synchronously deleting the engine's own key. If the recovery contract only clears the app credential vault,
the mainline should first close/isolate this synchronous chain, then update caches; a local cache refresh must not accidentally become engine credential deletion.
`healProviderKeys()` may likewise have captured an old copy and be asynchronously pushing it back; these in-flight tasks must be settled.

The recommended entry point first prevents new credential-related operations, closes old connections, and waits for/makes old asynchronous tasks' generation invalid, then performs
explicit recovery; after success, ensure the above holders are new instances or have verified field-clearing/reload paths, then allow operations.
`secrets_recovery_failed` or a late `cancelled` may also have already cleared the ciphertext, so old writes must still be kept isolated and old submissions must not be automatically replayed.
The instance reuse/in-flight callback behavior of a simple `ref.invalidate` must be verified case by case;
if the mainline chooses to restart the app or replace the entire ProviderContainer, the old instances' asynchronous writes must likewise be settled first.
These are acceptance conditions for the recovery flow; Dart has no global cache-clearing API.

Current status after the table: `CredentialRecovery` advances the generation and invalidates hosted links, relay, and forum both before and after recovery;
`ForumAuthController.build()` has cleared `_keys`; `settingsProvider` rereads using the public
`reloadCredentials`; SSH and local connections are not closed during recovery. Making `apiKey` empty clears the engine copy;
this is the current choice stated in the previous section, and the dialog also says what will be cleared.

Public documentation review (2026-11-03): [Official fs API entry](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-file-fs)
via the permitted web entry returned only a navigation shell; fetching the OpenHarmony official raw docs was rejected. Existing material is insufficient to
confirm directory fsync or power-loss guarantees for target API26, so per addendum 17 the post-commit degraded semantics are adopted.
This only lowers the power-loss durability guarantee, not the normal file full-write and close requirements; not verified on a real device.

## Upgrade, deletion, and device scope

Ordinary overwrite upgrades reuse the same alias, algorithm parameters, and v1 file; the key is not automatically changed, and an unknown version is not rebuilt as
an empty vault. Deleting one record rewrites the ciphertext of the remaining records and does not delete the HUKS key still used by other records.
Data is not automatically migrated from old fork preferences, nor is it claimed that all historical installations have no leftover data.

Huawei officially states that app uninstall destroys the app HUKS key, and after reinstall the new key cannot decrypt old ciphertext. This
interface contract does not mean this project has verified device uninstall cleanup, physical media erasure, system backup restore, or power-loss timing.
On-device confirmation should separately do: read back via the four methods after overwrite upgrade with the same bundle/signature; old ciphertext cannot
be decrypted after uninstall/reinstall; CE behavior on lock screen/first unlock; when system HUKS is unavailable, errors can be read and existing files are not replaced.

## Repeatable checks

Node component entry (`OHOS_TYPESCRIPT_PREFIX` points to an existing TypeScript 5.9.3 prefix):
```sh
node --test --test-isolation=none --test-reporter=tap --test-timeout=15000 runtime/tests/ohos/secrets.test.mjs
node --jitless --test --test-isolation=none --test-reporter=tap --test-timeout=15000 runtime/tests/ohos/secrets.test.mjs
```

The component runs real ETS, real Linux files, and explicit HUKS/Flutter fakes; Node AES-GCM only verifies the protocol and
authentication-failure control flow and is not proof of implementation on device HUKS. The Dart consumer entry point is
`app/test/secrets/secure_storage_test.dart`, covering the OH channel, error propagation, and the Android behavior of the five defaults.
The final combined result of the regular `check-arkts.sh --hms-stubs` is attached separately with actual records; limitations of the unofficial HMS stubs
are not eliminated by compiling against this public HUKS API.

The Dart consumer is a non-UI test, and `flutter_test_config.dart` in the subdirectory does not load fonts;
visual test configuration in other app directories remains as-is. After dependency preparation, run in `app`:
```sh
flutter test --no-pub --no-test-assets test/secrets/secure_storage_test.dart
```

The OH branch in Linux tests uses the adapter's explicit platform test entry point; the original key and
Android storage choice for the five default objects are verified using real Dart calls. It does not change Linux's `Platform.operatingSystem`
to a device value, nor is it an end-to-end test of the device channel or HUKS.

## Official sources

- [Asset add data](https://developer.huawei.com/consumer/cn/doc/doccenter-capabilities/asset-js-add.md): SECRET capacity and persistence options.
- [HUKS ArkTS API](https://developer.huawei.com/consumer/cn/doc/doccenter-references/api/js-apis-huks.md): key generation, query, sessions, and KEY_OVERRIDE.
- [HUKS encryption/decryption](https://developer.huawei.com/consumer/cn/doc/doccenter-capabilities/huks-encryption-decryption-arkts.md): GCM data with explicit nonce and AE_TAG splitting.
- [Random numbers](https://developer.huawei.com/consumer/cn/doc/doccenter-capabilities/crypto-generate-random-number.md): CryptoFramework random source.
- [Uninstall and upgrade FAQ](https://developer.huawei.com/consumer/cn/doc/doccenter-dev-faq/faqs-universal-keystore-16.md): app key lifecycle and upgrade parameter boundaries.
