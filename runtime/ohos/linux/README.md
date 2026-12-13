# runtime/ohos/linux

Optional HarmonyOS in-App Linux guest runtime: based on TinyEMU (RISC-V 64) embedded in `libdsh_linux.so` and Alpine minirootfs, providing isolated job execution, workspace 9P export, proxy control, and persistent recovery. For native C/N-API binding and patch details, see [native/README.md](native/README.md).

## Component responsibilities

| Module | Responsibility |
|---|---|
| `downloadLinuxBase` | Validates the fixed HTTPS archive (rejects redirects and URLs with credentials, verifies length and SHA-256), and writes to the content-addressed cache `base.bin` using the OH `node:http(s)` dispatcher |
| `owner.mjs` | `loadLinuxInstallationManifest` / `createLinuxInstallationOwner`: manages first-time four-disk installation (`bootstrap`/`archive`/`target.ext4`/`tools.block`), `flock` root lock, v2 `instance.json` persistent identity, `resume.cfg` recovery, and user-confirmed `discardLinuxInstallation` |
| `backend` | `createLinuxRuntimeBackend`: communicates with the guest controller through trusted `libdsh_linux.so` and submits jobs serially; on explicit `close`, the guest must first execute `syncfs` on `/` and return `closed` (including `rootfsSync: true`) |
| `LinuxControl` | HTTP exact route `/dsh-go/v1/linux` (`GET`/`POST` only, query forbidden, reusing existing authentication) |
| `process/linux-backend.mjs` | `CommandRouter` routing adapter: forwards `gh`, `python`/`python3`, `pip`/`pip3`, `linux <cmd>`, and plugin processes from the virtual shell to the guest's single job channel |

## Control contract (`/dsh-go/v1/linux`, v1)

- **Trusted paths**: captured by the sole `preload.mjs` before plugin loading: `DSH_GO_OHOS_LINUX_DIRECTORY` (`filesDir + '/linux-tools'`), `DSH_GO_OHOS_NATIVE_LIBRARY_DIR`, and `lockExclusive`; later `env`/body overrides are ignored. `GET` is purely read-only and does not probe the disk, access the network, or load native libraries.
- **Identity validation**: every `POST` (UTF-8 ≤ 64 KiB) must carry `v: 1`, `instanceId`, and `attemptId` (must match the current `GET`, otherwise `409 ERR_OHOS_LINUX_STALE`).
- **Supported actions**:
  - `setEnabled` (`true`/`false`, returns `202`): on first enable, loads the six-asset manifest to perform installation or directly resume; on disable, immediately stops admission, cancels and drains the current job, then performs `guest close` + a real `native join`; upon completion `restartRequired: true` (cannot be reopened in the same process; the App must be restarted).
  - `runPrivateGuest` (returns `202`): single active job (`409` when busy); `requestId` must exactly equal `nextRequestId` (same ID with same parameters is deduplicated idempotently; same ID with different parameters returns `409 ERR_OHOS_LINUX_REQUEST_REUSED`); `cwd` is fixed to `/workspace`; batched `stdin`/`stdout`/`stderr` each retain the last 16 KiB; `graceMs` is fixed at 10s; the environment does not implicitly inherit host variables.
  - `setProxy` (returns `202`): valid only for the current Node session; supports `inherit` / `direct` / `manual` (`httpProxy`/`httpsProxy`/`noProxy`); with `manual`/`direct`, job `env` must not carry proxy aliases again (otherwise `400 ERR_OHOS_LINUX_PROXY_ENV_CONFLICT`). HTTP `localhost`/`127.0.0.1` maps to the TinyEMU host `10.0.2.2` (other `127/8`, `::1`, and HTTPS loopback are rejected); `NO_PROXY` automatically merges `localhost,127.0.0.1,::1,[::1],gitee.com,.gitee.com,huaweicloud.com,.huaweicloud.com` (a whole value of `*` is preserved).
  - `discardRetained` (returns `200` after completion): the only recovery path when a retained instance is corrupted or generation-mismatched; it must be done while shut down and not holding an active VM, by first renaming via `.lock` to `.discard-*` synchronously and then recursively deleting; if this process has ever created a VM, returns `409 ERR_OHOS_LINUX_RESTART_REQUIRED`.
  - `shutdown` (returns `202`): irreversible final barrier; before calling `nativeStop`, the App must poll `GET` until `shutdownComplete: true && retirement.resourcesRetired: true`.
- **Key state semantics**:
  - `state`: `disabled | installing | enabled | disabling | stopping | stopped | unavailable | failed | unknown`.
  - `retirement.cleanCheckpoint`: is `true` only when `guestClose` (`rootfsSync: true`), `native.joined === true && retirementError === false`, and writing `instance.json` to disk all succeed.
  - `nativeMemoryRelease`: after a native VM has ever been held, it is always `'process-exit'` (`retirement.native.ramRetirement` only records observational page-discard advice after join, and does not equal whole-process memory release).
  - `job.diagnostic`: non-zero exits (1–255, not cancellation/signal) are classified based on the complete UTF-8 `stderr` (≤ 16 KiB) as `dns | connection | tls-interrupted | tls-certificate | unknown`.

## Command routing and virtio-9p workspace export

- Forwarded commands (`gh`/`python3`/`python`/`pip`/`pip3`/`linux`) are buffered per statement; the stdout+stderr limit is 64 MiB (exceeding it gives `ERR_OHOS_LINUX_OUTPUT_LIMIT`); cancellation triggers `SIGKILL` in the guest PID namespace. When `pip` is not preinstalled, it is bootstrapped via the `ensurepip` bundled wheel, and by default `PIP_BREAK_SYSTEM_PACKAGES=1` installs into `/workspace/.local`.
- When not enabled, returns 127 (`ERR_OHOS_LINUX_DISABLED`); during recovery waits up to 120s; when the job channel is busy waits up to 10s (126 `ERR_OHOS_LINUX_BUSY`, sharing the single channel with `runPrivateGuest`).
- On the host side, `native/fs_export.c` (up to 4 9P exports `dsh0..dsh3`) uses `openat(O_NOFOLLOW)` / `fchmodat(AT_SYMLINK_NOFOLLOW)` to confine operations within the export root; on the guest side, in a separate mount namespace, export subdirectories are bind-mounted to absolute paths matching the host (`remount,bind,ro` when `read-only`), and jobs run with UID 60081 and `no_new_privs`.
- `LinuxCommandBackend.dispose()` closes admission, detaches external Writable connections, and drains output, preventing plugin backpressure from blocking guest EOF/ACK finalization.

## Six immutable asset build and runtime packaging

The build machine generates 6 regular files via `tooling/ohos/build-linux-assets.py` (subdirectories/links strictly forbidden), which are validated by `compose-runtime.py --linux-assets <dir>` and included in `runtime/ohos/linux/assets/` (compressed/uncompressed single file limit 512 MiB each, manifest ≤ 64 KiB):

| File | Role |
|---|---|
| `install-manifest.json` | Asset manifest (contains Alpine 3.24.4 riscv64 Huawei source URL/length/SHA-256; the archive itself is not packaged) |
| `bbl64.bin` / `kernel-riscv64.bin` | RISC-V BIOS and kernel |
| `tools.block` | 512-byte-aligned tools archive disk |
| `bootstrap.ext4.gz` / `empty.ext4.gz` | First-install bootstrap disk and empty target disk template |

```sh
# 1. Generate the six assets
python3 -I -B tooling/ohos/build-linux-assets.py \
  --diskimage /inputs/diskimage-linux-riscv-2018-09-23.tar.gz \
  --alpine /inputs/alpine-minirootfs-3.24.4-riscv64.tar.gz \
  --tools-root /inputs/approved-tools-root \
  --agent runtime/ohos/linux/guest-agent.py \
  --output /outputs/linux-images

# 2. Assemble the runtime with Linux assets (HAP build and audit-hap.py require the six assets and libdsh_linux.so to be present in pairs)
python3 -I -B runtime/ohos/package/compose-runtime.py \
  --target ohos --dsh-prefix /outputs/prepared/dsh --process-prefix /outputs/prepared/process \
  --target-report /outputs/prepared/target-report.json --prepared-inputs /outputs/prepared/prepared-inputs.json \
  --regex-artifact /inputs/re2js-unicode.mjs --esbuild-prefix /inputs/esbuild-prefix \
  --linux-assets /outputs/linux-images/assets --imports-report /outputs/linux-imports.json \
  --node /tools/node --runtime-core app/ohos/entry/src/main/ets/runtime/RuntimeCore.ets \
  --out /outputs/runtime-with-linux
```

## Verification entry points

- Assets and assembly: `python3 -I -B runtime/tests/ohos/linux-assets-package.test.py`
- Routing and cleanup: `node --test runtime/tests/ohos/linux-command-routing.test.mjs runtime/tests/ohos/linux-routed-disposal.test.mjs runtime/tests/ohos/linux-base-download.test.mjs`
- 9P and mounts: `python3 tooling/ohos/tests/guest-mounts.test.py`, `python3 tooling/ohos/tests/linux-fs-export.test.py`
- Full guest gates: registered in `tooling/ohos/run-gates.py` (`linux-runtime-backend`, `linux-private-proxy`, `linux-clean-resume`, `linux-installation-owner`, `linux-command-routing-guest`, `linux-app-control-guest`).
