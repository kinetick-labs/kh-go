# Debugging, specified-device release, and store builds

Signing distribution mode (`--distribution`) and Flutter build mode (`--debug`/`--release`) are two independent dimensions: `--distribution debug` still builds Flutter release by default (only an explicit `--debug` switches to the debug engine). `device` mode does not accept Flutter debug builds.

## Build commands

```sh
# Debug Profile (may include temporary ACL authorization)
tooling/ohos/build-hap.sh --distribution debug
# AGC specified-device release (release certificate + specified-device Profile)
tooling/ohos/build-hap.sh --release --distribution device
# Store mode (automatically strips restricted permissions and taskKeeping, then signs with the store Profile)
tooling/ohos/build-hap.sh --release --distribution store
```

- When `--distribution` is not passed, an unsigned HAP is produced (using the `store` permission set). When a mode is explicitly specified, `app/build/hap/dsh-go-<distribution>-signed.hap` is output only after both `sign-app` and `verify-app` succeed.
- On Linux, packaging is done by `check-arkts.sh --full`, which supports the same `--distribution` parameter:

```sh
tooling/ohos/check-arkts.sh --sdk <SDK> --full --aot <dir> --native <dir> --runtime <zip> --node-headers <dir> --distribution device
```

> A HAP that declares restricted permissions can be installed only if it matches a Profile containing the corresponding ACL; when ACL approval has not yet been granted, use `--distribution store` (or omit it) instead. Paste and long-running background operations fall back to no-permission behavior.

## Signing materials (must never be committed or echoed)

All materials are stored outside the repository; GitHub Actions writes them from Secrets into a temporary directory on the runner and then passes the paths. Do not print them in scripts or enable `set -x`.

| Environment variable | Description |
|---|---|
| `DSH_OHOS_SIGN_KEYSTORE` | Path to the `.p12`/`.jks` keystore |
| `DSH_OHOS_SIGN_CERTIFICATE` | Path to the app signing certificate |
| `DSH_OHOS_SIGN_PROFILE` | Path to the signed `.p7b` Profile |
| `DSH_OHOS_SIGN_KEY_ALIAS` | Key alias |
| `DSH_OHOS_SIGN_KEY_PASSWORD` | Original key password (not a DevEco encrypted string) |
| `DSH_OHOS_SIGN_STORE_PASSWORD` | Original keystore password |
| `DSH_OHOS_SIGN_TOOL` | Path to `hap-sign-tool.jar` in the HarmonyOS SDK |
| `JAVA_HOME` | JDK matching the signing tool (validation baseline is JDK 17) |

The following are also used: `FLUTTER_OHOS`, `DSH_OHOS_NATIVE_LIBS`, `DSH_NODE_HEADERS`, and `DSH_OHOS_RUNTIME`. The `signingConfigs` in the project's `build-profile` remain empty. Signing is performed by a helper program in a temporary directory outside the repository with `0700` permissions, using a `0600` parameter file to invoke `sign-app -mode localSign` / `verify-app` (SHA256withECDSA, API 26). After it finishes, temporary files are automatically cleaned up, and keys/UDIDs are never echoed.

## Permission trimming comparison

The build script temporarily modifies the OHOS module permission declarations only during the current packaging run, restores the original files regardless of success or failure, and does not modify the Android project.

| Capability | `debug` / `device` (non-store) | `store` (store release) |
|---|---|---|
| Long-running background AI turns | Add `KEEP_BACKGROUND_RUNNING`, `KEEP_BACKGROUND_RUNNING_SYSTEM`, and `EntryAbility` `taskKeeping` | Remove restricted permissions and `taskKeeping`; fall back to short-term background tasks |
| Clipboard reading | Add `READ_PASTEBOARD` (`inuse` declaration) | Remove the permission; use the no-permission/secure control path |
| Sharing / voice / PDF / live window | Keep the existing implementation | Check item by item against marketplace review and HMS entitlements for unavailable fallbacks |
| System hard limits (exec/JIT/cross-app screen reading/global floating window) | Also subject to system limits | Also subject to system limits |
