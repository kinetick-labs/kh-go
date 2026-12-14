# HarmonyOS On-Device Runtime Architecture and Contracts

Summarizes the host contracts, symbol isolation, single-archive installation, fixed directories, managed skills, capability protocol, lifecycle recovery, and plugin package management boundaries of the in-process Node engine on HarmonyOS.

## 1. In-Process Node Host and Startup Contracts

Implemented in `app/ohos/entry/src/main/cpp/` and `runtime/ohos/host/`; ArkTS only imports types via `types/libdsh_host/index.d.ts`, and `NativeHost` dynamically loads the `.so` on demand at the first `start` or secure file `openUserFile` (remote-host-only operation, querying `guestRoot`/`getStatus`, or `stop` without a prior start must not trigger loading).

### 1.1 Call Surface and One Node Per Process

| Interface | Behavior and ownership |
|---|---|
| `start(options)` | Synchronously validates the 7 fixed inputs (`runtimeRoot`/`guestRoot`/`dshHome`/`workspaceRoots[0]`/`cacheDir`/`nativeLibraryDir`/`env`), then starts a dedicated engine thread; the return only means the request was accepted — readiness is reported via state/events. |
| `stop()` | Calls the thread-safe `dsh_node_stop()` (which uses `node::Stop` underneath); returning does not mean stopped — completion is determined by the terminal `exited` state. |
| `getState()` | Returns `phase`/`consumed`/`baseUrl`/`token`/`exitCode`/`errorCode`/`errorMessage`; reclaims the engine thread on terminal states. |
| `drainEvents()` | Removes `log`/`ready`/`exit`/`error` from a bounded queue; never holds `napi_env`/`napi_value` or Ark callbacks across threads. |
| `openUserFile(root, relative)` | Opens a regular file under a trusted workspace/cache layer by layer with `openat/O_NOFOLLOW` and returns the FD (the caller must close it in `finally`); Dart may not choose its own root or authorize `DSH_HOME`. |

- **Exit and residency**: `libnode.so` only exports `dsh_node_start` / `dsh_node_stop` (it does not export `node::Start`), and uses Node's public C++ embedding API (`InitializeOncePerProcess` / `MultiIsolatePlatform` / `CommonEnvironmentSetup` / `SpinEventLoop`) so that normal exit, `process.exit`, and uncaught exceptions return an exit code without terminating the App process (native `abort`/memory corruption will still end the process). After parameter validation passes, one-per-process is locked (a second `start` returns `ERR_OHOS_HOST_ALREADY_STARTED`); restart goes through the public Ability restart `reopenApp`. The host and runner are linked with `-z nodelete` to prevent unloading a library that is still running.
- **Fixed startup parameters and a single preload**: forces `--jitless`, requires `NODE_OPTIONS` to be absent or strictly empty, and rejects caller overrides of `HOME`/`TMPDIR`/`DSH_HOME`/`DSH_AGENTS_HOME`/`NODE_*`/`UV_*`/`DSH_GO_*`/`NARB_*` and dynamic loader variables. The product's only `--import` is `runtime/ohos/preload.mjs`, which dynamically awaits, in order, `net/dsh-preload.mjs` → `publication/preload.mjs` (Workers only perform the network step and do not compete for the main engine ledger):

```text
dsh-node --jitless --import <RUNTIME>/runtime/ohos/preload.mjs \
  <RUNTIME>/node_modules/@deepseek-ai/dsh/lib/bin.js web \
  --patch <DSH_HOME>/ohos-host.patch.json --host 127.0.0.1 --port 0 --no-open
```

## 2. Native Symbol Isolation and HAP Native Library Mapping

The Ark module uses the system `napi_*`, while the Node engine and custom addons use the renamed `dsh_napi_*` / `dsh_node_api_*`; the two sides never exchange N-API/C++ objects or callbacks. The addon's own exported `napi_register_module_v1` / `node_api_module_get_api_version_v1` keep their original names. `NARB_DISABLE_NATIVE_CACHE=1` remains enabled, and ELF files never enter the writable data tree.

| HAP `entry/libs/arm64-v8a/` file | Source | Consumption |
|---|---|---|
| `libnode.so` | `runtime/ohos/node/BUILD.md` (built-in runner) | ELF dependency of `libdsh_host.so` |
| `libdsh_host.so` | `app/ohos/entry/src/main/cpp/` | ArkTS N-API host module |
| `libdsh_flock.so` | `runtime/ohos/native/build-flock.py` | OH-specific flock, explicit `process.dlopen` |
| `libdsh_require_builtin.so` | `runtime/ohos/native/loader/build-loader.py` | OH-specific require-builtin, explicit `process.dlopen` |
| `libsqlite3.so` | `runtime/ohos/native/build-sqlite.py` | OHOS native library for Dart `sqlite3` (Tavern), replacing the glibc library produced by the AOT hook via `tooling/ohos/native_assets.py` and verified byte-for-byte by `audit-hap.py` |

## 3. Fixed Directory Layout and Single-Archive `runtime.zip`

All paths originate from the same `ApplicationContext` (not mixed from `path_provider` or different `AbilityContext`s); `rootfs` only reuses the client directory name and does not imply PRoot/chroot.

| Purpose | Path |
|---|---|
| Runtime single archive (inside HAP) | `resources/rawfile/dsh-runtime/runtime.zip` (the outer layer must be Stored, not expanded) |
| Expanded runtime tree | `<filesDir>/dsh-runtime/tree` |
| Persistent redacted engine log | `<filesDir>/dsh-runtime/engine.log` and `.1` |
| `guestRoot` (return value of `dsh/runtime`) | `<filesDir>/runtime/rootfs` |
| `HOME` / `DSH_HOME` / `DSH_AGENTS_HOME` | `<guestRoot>/root` / `root/.dsh` / `root/.agents` |
| Sole workspace / user delivery directory | `<guestRoot>/root/workspace` / `root/workspace/DSH-Go` |
| Managed skills directory | `<guestRoot>/root/.dsh/skills/<name>` |
| Diagnostics Markdown | `<DSH_HOME>/dsh-app/diagnostics.md` |

- **Single-archive ZIP32 contract**: inner entries are ordered lexicographically, the first member is the Stored `manifest.json`, and the remaining `files/<path>` entries are Deflate. Directory members, encryption, comments, extra fields, data descriptors, ZIP64, and multi-volume are forbidden. The installer verifies size/SHA256/CRC and the ELF prohibition file by file (legitimate `.node.js` is not falsely rejected), and skips decompression for unchanged files; updating the runtime tree is forbidden while Node is active or has been consumed. The six required entry points (KH Go bin, `preload`, `process`, `sandbox`, `lifecycle`, `capabilities`) are forcibly verified before startup.

## 4. Managed Skill Installation (`dsh/runtime.installManagedSkill`)

Reuses the Android protocol and per-file transaction granularity, always writing to `<guestRoot>/root/.dsh/skills/<name>`; the allowed-name whitelist is `dsh-go-ui`, `dsh-go-plugin`, `dsh-go-guide`, `dsh-go-support`, `dsh-go-visual`.

- **Parameters and budgets**: validates `requestId` (≤200 UTF-16, no duplicate name while unfinished), `expectedRoot` (canonical path validation during the IO phase), `expectedToken` (in-memory comparison), `expectedGeneration` (positive safe integer; must match the current permit), and `files` (1–64 items, must include `SKILL.md`, paths ≤512 and must not be absolute paths/`.`/`..`); single file ≤512 KiB, total ≤1 MiB (UTF-16 pre-check + strict UTF-8 check).
- **Returns**: `{result, current, reason}`, where `result` is `installed` / `updated` / `unchanged` / `userOwned` / `noHome` / `null`; writes are rejected for an old owner, an old token, or an old Node generation.

## 5. Capability Manifest Protocol (`GET /dsh-go/v1/runtime-capabilities`)

Distinguishes three independent layers of state: **native host existence** (`LocalRuntimeState.available`) ≠ **engine connection state** (HTTP auth + `$events` ready) ≠ **engine capabilities** (this read-only endpoint, which must go through the existing auth and Host/Origin guards, uses `Cache-Control: no-store`, and returns 405 for non-GET requests).

- A capability request failure or 404 must not set `available` to false; the capability cache is strictly bound to the current connection and `bootId`, and the App running on HarmonyOS must not be used to infer that the remote host is restricted.
- Apart from `v`, clients must tolerate missing fields and explicitly fill unverified values with `unknown` or `null`; `supported` only means the current engine has it assembled and configuration permits it. The command execution array and tool descriptions share `runtime/ohos/process/commands.mjs` (including a private `just-bash`, pure-JS search, `isomorphic-git`, and dedicated Worker `node <script>`; Python/Wasm are explicitly unsupported).

## 6. Lifecycle, Foreground/Background Control, and Recovery Principles

- **Tool boundaries and recovery invariants**: before executing a tool with side effects, the call prefix and dispatch record must be persisted; after a return, persist to disk first, then commit in model order. A turn that has been `dispatch`ed but has no reliable result is in the `result-unknown` state (not a safely replayable failure); by default it is not replayed, and retries are allowed only when it is proven undispatched or an idempotent read-only contract exists. Cancellation must wait for the handles and cleanup to settle before being marked `terminated`.
- **Ark foreground/background control (`POST /dsh-go/v1/lifecycle`)**: `UIAbility`'s `onForeground`/`onBackground`/`onDestroy` drive a monotonically increasing `revision`, sent via the existing `BrowserAuth` (`/?token=...` must not redirect and fetches the `dsh-auth-*` cookie) to the fixed `http://127.0.0.1:<port>` (proxies/caching disabled; 1s connect / 3s read / response ≤64 KiB); the backend rejects regressions by `revision`.
- **Isolation of the two pause reasons**: manual pause (`manualPaused`, persistently restored across restarts) and host background observation (re-reported by the current Ability on each restart) are stored independently; the tool admission gate is released only when the latest host is in the foreground and there is no manual pause. The system may freeze the process at any time; the background permission query `computePermission` only reflects prior eligibility, and the policy always retains `may-freeze`.

## 7. Explicit Rejection of Plugin Package Management

The HarmonyOS device cannot run pnpm or external child processes. Only when `process.platform === "openharmony"` (`runtime/patches/zzzzzzzzzzzzz-ohos-plugin-install-refusal.diff`, OHOS-specific), reject install, update, and uninstall (bundled plugins may still be enabled/disabled) before any side effects, with the stable prefix `OHOS_PLUGIN_INSTALL_UNAVAILABLE`:

- `installBundle` / `removeBundle` return a resolved `ChangeResult` (`application: "failed", changed: false`) to stay compatible with the official client's `settleInstall`; `inspect` returns `refused("unknown", reason)`; `registries` sets `resolved` to `null`; the underlying `runProfilePnpm` / `runPluginCommand` throw `ERR_OHOS_PLUGIN_INSTALL_UNAVAILABLE`.
