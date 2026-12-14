# tooling/ios/phone-self-runner

Single-instance Rust native component shared by CoreDevice and XCTest on iOS (co-located Remote Pairing, RSD tunneling, DDI personalized mounting, and bounded HID/screenshot), with C ABI definitions in [include/dsh_phone_self_runner.h](include/dsh_phone_self_runner.h) and the Swift/UI contract in [../phone-control/UI-CONTRACT.md](../phone-control/UI-CONTRACT.md).

## Two paths and boundaries

- **CoreDevice (default)**: PNG screenshots (direct capture or DVT over the same tunnel), app listing and launch, bounded HID touch/keyboard/paste.
- **XCTest (optional enhancement)**: Requires iOS 17+, Developer Mode, an RP pairing record, LocalDevVPN loopback (`10.7.0.1`), and a signed-installed PhoneRunner; if the system shows **Enable UI Automation**, the user must enter the password in person on the phone lock screen, and it must never be passed to the app or logs.
- This library does not choose a path itself, does not retry across paths, and does not constitute terminal permission UI (authorization is controlled by the Swift host).

## Build, licensing, and verification

The Rust toolchain is pinned in [rust-toolchain.toml](rust-toolchain.toml) (1.99.1). `prepare_upstream.py` verifies the upstream archive, the patch (`idevice-rsd-xctest.patch`), and the `.upstream` tree fingerprint; on mismatch it refuses to overwrite and provides manual backup guidance.

```sh
# Offline static library, Rust unit tests, C ABI smoke, and license manifest checks
bash tooling/ios/build-phone-self-runner.sh --check

# Mac + Xcode build device/simulator static libraries to app/ios/PhoneSelfRunnerNative/
bash tooling/ios/build-phone-self-runner.sh

# Optional: offline verification of 8 fixed DDI files (no mounting, no device connection)
(cd tooling/ios/phone-self-runner && DSH_TEST_DDI_CACHE=/abs/catalog \
  cargo test --locked real_pinned_catalog_files_pass_independent_native_validation -- --ignored)
```

- **Third-party licensed artifacts**: The build uses `cargo metadata --locked` + `notice-supplements.json` (referencing 4 supplementary files under [notice-texts/](notice-texts/), **must not be deleted**) to generate `LICENSE.idevice.txt`, `SOURCE.json`, `THIRD_PARTY_CRATES.json`, and `NOTICES.txt`, whose byte identity is verified by `embed-phone-self-runner-notices.sh` and `check-archive.sh`.

## Core C ABI and pairing memory contract

- `dsh_phone_core_build_identity()`: Returns a read-only version marker (`dsh-phone-core:1;idevice=...`) without touching I/O or pairing material.
- **Pairing input and lifetime**: Supports in-memory bytes via `dsh_phone_{core,xctest}_start_bytes` (preferred; native zero-on-disk, avoiding Swift base64 copies) and a compatible legacy path via `pairingBase64` / `pairingFile` (≤ 64 KiB decoded; accepts only `public_key`/`private_key`/`identifier`/optional `alt_irk`, and validates the Ed25519 key pair). Native-owned buffers and typed plist fields are `zeroize`d on release; a single verification is consumed once.
- **Synchronous admission and Rust unwind protection**: All `dsh_phone_{xctest,core}_{start,start_bytes,request,stop,cancel}` entry points are wrapped in `catch_unwind` to prevent panics across FFI; on startup, create the worker before publishing the global handle, enqueue requests into a no-callback placeholder before committing, and safely reclaim the permit when the receiver closes. Synchronous return code `0` only indicates acceptance (`1–8` correspond to invalid input/busy/stale handle/not ready/stopping/faulted/over limit/internal error).
- **Events and results**: Configuration ≤ 96 KiB, request ≤ 16 KiB; callbacks run on the worker thread with borrowed buffers (JSON ≤ 8 KiB, PNG ≤ 16 MiB, apps ≤ 1 MiB). Event types: `0` phase progress, `1` ready, `2` stopped and cleanup confirmed, `3` failed and cleanup confirmed, `4` cleanup unconfirmed (owner permanently poisoned until app restart), `5` DDI byte progress.

## Frame binding, resource budgets, and upstream patch invariants

- **Explicit preparation and frame clock**: After Swift confirms, first call the private `prepareInput`, then `screenshot` binds a `nativeFrameId` UUID; input actions must consume the latest frame with frame age ≤ 30 seconds (use sleep-inclusive `mach_continuous_time` / Linux `CLOCK_BOOTTIME`; `CLOCK_UPTIME_RAW` is forbidden), and verify SpringBoard orientation before and after.
- **Input restrictions**: Touch/swipe normalized coordinates `[0,1]` allow portrait only (`orientation == 1`, otherwise report `ERR_PHONE_TOUCH_ORIENTATION_UNVERIFIED`); ASCII is limited to `0x20..0x7e` (1–1024 B, LF/TAB forbidden); `paste` sends only Command+V and does not read the clipboard; `replace: true` sends Command+A first and immediately sets `mayHaveActed` (no retry after failure).
- **RemoteXPC and HTTP/2 budgets** (`idevice-rsd-xctest.patch`): A single control message body ≤ 16 MiB, channel buffer ≤ 16 MiB + 24 B header; XPC object depth ≤ 64, total object count ≤ 65,536, total string/Data bytes ≤ 16 MiB; consume both control channels concurrently to prevent deadlock.
- **Bounded TSS personalized requests**: Personalized/Cryptex DDI uniformly uses `https://gs.apple.com/TSS/controller?action=2` (`ring`/rustls + webpki certificate and hostname verification), with a total end-to-end timeout of 30 seconds and HTTP response ≤ 1 MiB (headers ≤ 16 KiB); a single send does not follow redirects.
