# HarmonyOS Real-Device Verification Checklist and Release Criteria

Linux unit tests, strict ArkTS compilation of the public SDK, `--hms-stubs` placeholder compilation, a complete unsigned HAP, and real-device execution belong to different verification layers; **a lower-layer pass must not replace a real-device conclusion**. For on-device steps, see [first-device.md](first-device.md); for full offline gates, see [`tooling/ohos/GATES.zh.md`](../../../tooling/ohos/GATES.zh.md).

## 1. Required Input Identity (fixed for each acceptance)

| Recorded item | Required content |
|---|---|
| Source and artifacts | Full commit SHA, final signed HAP SHA-256, whether it is a real `--full` build |
| Toolchain and SDK | OpenHarmony / HarmonyOS SDK, Flutter OHOS, Node and compiler versions |
| Runtime and native libraries | `runtime.zip` / `manifest.json` / `runtimeVersion`, SHA and ELF audit of `libnode`/`libdsh_host`/`libdsh_flock`/`libdsh_require_builtin`/`libsqlite3` |
| Device and environment | Device model, ABI, OH API and system version, Profile/ACL permission configuration, cold/hot cache state |

Outbound logs must be manually redacted and must not contain startup credentials, API keys, user conversations, or raw audio.

## 2. Pre-Device Build Gates

- **B01 Native libraries and ELF audit**: runner is built into `libnode.so`, symbol isolation and addon entry points are correct, no RUNPATH, no ELF in data directories.
- **B02 Strict ArkTS and real HMS SDK**: public SDK strict compilation with 0 errors; store listing/HMS acceptance must use the official HMS SDK (`--hms-stubs` only validates caller signatures).
- **B03 Complete `--full` packaging and audit**: real Dart AOT, target native libraries, and the single Stored `runtime.zip` enter the HAP and `audit-hap.py` passes.
- **B04 Runtime installation and strict round**: `runtime.zip` → installer → `Host::Start` → strict five-tool/two-approval pass.
- **B05 Android control**: the Android target chain and byte inputs in `pins.json` are not contaminated by OHOS changes.

## 3. Real-Device Verification Matrix

### 3.1 Installation, Startup, Exit, and Library Loading (R01–R08)

- **R01 Lazy-loading isolation**: `libnode.so` is not loaded when only connecting to a remote host and querying `guestRoot`/`getStatus`.
- **R02 First install and incremental upgrade**: install from a single Stored `runtime.zip` with per-file verification; during a single-file-change upgrade, unchanged files are not rewritten; bad packages/ELF smuggling/missing required entry points are explicitly rejected with no FD/inflater leaks.
- **R03 Interrupted resume and retry after failure**: after an interrupted install, the `installing` state prevents a half-finished product from starting, and resume can recover; after a single failure, an explicit retry is possible, and permanently failed Promises are not cached.
- **R04 Startup and restart**: default workspace starts normally and holds the first conversation round; one process one `consumed` is stable; `stop()` waits for terminal state; `reopenApp` only restarts the current Ability and correctly returns foreground/duplicate errors.
- **R05 In-process exit**: normal script exit, `process.exit`, and uncaught exceptions return to Ark without crashing the app (record the unrecoverable boundary of native abort).
- **R06 Native libraries and logs**: `bundleCodeDir/nativeLibraryPath` correctly loads all fixed `.so` files; long lines/Chinese trailing bytes/old engine detach are bounded and redacted.

### 3.2 Filesystem, Publish Atomicity, and Virtual Processes (F01–F06)

- **F01 Safe open**: Chinese/special names, parent-directory link swaps, leaf symlinks, and FIFOs are all blocked by `openat/O_NOFOLLOW`, with no escape from the authorized root.
- **F02 Managed skill transactions**: `installManagedSkill` validates owner/token/generation; cancellation and failure leave no half-installed skill.
- **F03 Atomic publishing and circuit breaking**: record real-device `renameat2` / mount / crash circuit-breaker status bound to the system version; do not blindly probe unknown seccomp.
- **F04 Virtual processes and Workers**: `just-bash`, pure-JS search, `isomorphic-git`, dedicated Worker `node <script>` (including concurrent private cwd, cancellation, FD ownership cleanup, and stdout/stderr backpressure).

### 3.3 Foreground/Background, Network, and Recovery (L01–L05)

- **L01 Foreground/background and dual-pause isolation**: multiple Ability alternation and late old callbacks must not overwrite the new foreground; manual `pause` and background observation must not overwrite each other; `/dsh-go/v1/lifecycle` uses a fixed loopback and monotonic `revision`.
- **L02 Freeze and side-effect recovery**: a dispatched operation with no result remains `result-unknown` and side effects are not automatically replayed; confirmed paused periods deduct from the activity budget, while credential expiry still follows wall-clock time.
- **L03 Real network**: phone DNS/TLS/system CA/IPv4/IPv6, FormData replay, and response body cancellation pass real-device testing on the target `libnode`.

### 3.4 Platform Channels and HMS-Specific Items (C01–C12 / H01–H06)

- **C01–C05 Files and media**: `dsh/files` open/save/album, `dsh/links` cold/hot external file copy, `dsh/web-files` single/multiple selection and cancellation isolation, `dsh/native-files` budgeted chunked reads and FD release, `dsh/media_video` playback and cover image.
- **C06–C10 Notifications, network, and diagnostics**: `connectivity` switching, `dsh/notify` lock-screen secure text/HMAC tap/serial cancellation, `dsh/performance` memory and eight-level thermal control, `dsh/diagnostics` redacted disk logs and keyboard geometry, `dsh/native-media` and `VoiceMicLease` audio mutual exclusion, IME paste and selection protection.
- **H01–H06 HMS-specific items** (official HMS SDK build required): ShareKit send/receive (`completed` vs `dismiss` and cache attribution), Core Speech Kit dictation/recording/live captions and `dsh/speech` read-aloud calls (level/routing/interruption), PDFKit multi-page and corrupted-file fallback, Scan Kit scanning, AppGallery image shortcuts and partner home-screen cards.

## 4. Acceptance Record Format

```text
Case: <ID> / <scenario>
Input: <commit SHA>; <HAP SHA>; <runtimeVersion>; <device model and system version>
Method: real-device testing / test-build boundary injection
Observation: <return values / file and resource state / key logs>
Result: PASS_SCOPED / BLOCKED / NOT_RUN_DEVICE
Limitation: <uncovered system behavior>
```
