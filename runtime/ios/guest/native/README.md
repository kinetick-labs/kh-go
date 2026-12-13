# runtime/ios/guest/native

C backend and Node-API 8 bridge for the optional iOS Linux guest (`DshGuest.framework` holds the sole iSH kernel, and `DshGuestBridge.framework` provides the N-API addon; both are embedded and signed with the App and must never be loaded from the data directory). For the external C contract, see `guest_backend.h`; for the build entry point, see [../../../../tooling/ios/ish/README.md](../../../../tooling/ios/ish/README.md).

## Loading and trust boundary

- The host loads the fixed framework via `process.dlopen(module, frameworks + '/DshGuestBridge.framework/DshGuestBridge')` (does not rely on `require()` guessing), and only loads it after the user has installed Linux.
- This layer does not perform permission approval; the caller must first obtain a tool approval ticket, and a trusted host passes in `root` (a fakefs container containing `data/` and `meta.db`, not `data/` itself), `protectedPaths` (cannot be shrunk/replaced after first initialization), and `workspace`/`temporary` (non-overlapping). The host environment is not inherited automatically; the kernel rejects guest `mount`/`umount`.

## JavaScript contract

- `start(request, callback) -> BigInt`: synchronously returns a positive task ID. `request` requires `root`, `protectedPaths`, `argv`, `env` (whitelist `KEY=value`), `cwd` (normalized `/workspace` or its subdirectory), `workspace`, `temporary`, `readOnly` (explicit boolean); rejects NUL and oversized byte counts.
- Callback events:
  - `{type: 'started', id}`: the native task is ready; only after this write stdin.
  - `{type: 'stdout' | 'stderr', id, end, data}`: at most 1 unacknowledged block per stream (≤ 64 KiB); after the consumer successfully persists/processes it, call `ack(id, stream, end)` exactly (stdout=1, stderr=2); on failure call `abandon(id)`; forging ACKs is strictly prohibited.
  - `{type: 'exit', id, exitCode, error, abandoned, resourcesSettled}`: `error` is the host errno (0 means no bridge error); `resourcesSettled: false` is treated as native cleanup failure.
- Control interfaces (all non-blocking; synchronous errors throw `ERR_IOS_GUEST_NATIVE`): `stdinWrite(id, Buffer)` (≤ 64 KiB, on EAGAIN yield and retry), `stdinClose(id)`, `cancel(id)` (TERM, KILL after 200 ms), `kill(id)`, `abandon(id)`, `status()` (`cold | ready | running | quarantined`).

## Single-kernel and Environment teardown invariants

- An App process has only one kernel and PID 1 supervisor; a single Environment has at most 1 active task (concurrent start reports `EBUSY`).
- After cancel or abandon, the native coordinator waits at most 2 seconds for teardown; if it times out, the kernel remains permanently `quarantined` until the App restarts.
- Environment cleanup does not join or wait for ACK/guest; it uses an independently reference-counted Owner and an `RTLD_NOLOAD` self-preservation reference to prevent native threads from accessing an unloaded image after the Worker unloads.