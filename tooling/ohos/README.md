# tooling/ohos

HarmonyOS strict ArkTS checks, HAP packaging audits, dependency patching, and full gate toolset. For single-entry gate operations, see [GATES.zh.md](GATES.zh.md); for the project overview, see [app/ohos/README.md](../../app/ohos/README.md).

## Main tools

- `check-arkts.sh` / `build-hap.sh` / `audit-hap.py` / `device.sh`: strict ArkTS compilation, HAP assembly, item-by-item ELF/runtime audit, and signed installation on real devices.
- `run-gates.sh` / `run-gates.py`: OHOS single-entry offline gates (see [GATES.zh.md](GATES.zh.md) for details).
- `make-launcher-icons.py`, `bundle-companion-pack.py`, `build-linux-assets.py`, `vendor_platform_switches.py`, `patch_framework.py`: preparers for icons, companion packs, Linux assets, and Flutter framework platform branches.

## CI release packaging (`ci/`)

- After a public repo Release, `.github/workflows/ohos-release-dispatch.yml` dispatches the full commit SHA already merged into `main` to the private build repo `ccch1mneyyy/dsh-go-ohos-build` (configure `harmony-hap.yml` and the fine-grained secret `OHOS_BUILD_DISPATCH_TOKEN`).
- The private repo compiles Dart AOT on macOS, then runs `ci/package-hap.sh` on a Linux self-hosted runner tagged `harmony,dsh-go-ohos-build` (invoking `check-arkts.sh --full --hms-stubs` and `audit-hap.py`) to produce the unsigned sideload HAP `dsh-go-ohos-<sha>-unsigned-hap`; signing and real-device installation are still completed on the maintainer's host (see [docs/design/harmonyos/first-device.md](../../docs/design/harmonyos/first-device.md)).
- The Linux runner needs JDK, CMake, Ninja, and OpenHarmony API 26 SDK installed, with `OHOS_SDK`, `DSH_OHOS_NATIVE_LIBS`, and `DSH_NODE_HEADERS` configured. **The official release script strictly requires** `libdsh_image_codec.so` to be present in `DSH_OHOS_NATIVE_LIBS` (recipe at [runtime/ohos/image/BUILD.zh.md](../../runtime/ohos/image/BUILD.zh.md)); if missing, it fails immediately.

## Fixed upstream dependency patches (`fork-fixes/` and `embedding-fixes/`)

- **`fork-fixes/` (`prepare-forks.py`)**: invoked offline by `check-arkts.sh` and `build-hap.sh`; after verifying the fingerprint of the pinned upstream tree, patches `webview_flutter_ohos` (`v4.13.1-ohos-1.0.2`):
  1. `onSslErrorEventReceive` now defaults to `handleCancel()` (no longer unconditionally allows certificate errors);
  2. New WebView default and unknown `mixedMode` values now use `None` (`2`);
  3. Exposes `darkMode` (`@State`-tracked; does not set `forceDarkAccess`) and the `onRenderExited` callback for use by `IslandsPlugin.ets`.
- **`embedding-fixes/` (`prepare-pasteboard.py`)**: applies three offline diffs to the pinned upstream Flutter embedding HAR according to `pasteboard-settlement.json` (including the locked-hash [LICENSE.flutter_har_zip.md](embedding-fixes/LICENSE.flutter_har_zip.md)): input-method paste helper Promise settlement, haptic preset effects, and platform-channel clipboard query settlement.

## Minimal unofficial HMS declarations (`hms-stubs/`)

- Only used to statically compile callers with `check-arkts.sh --hms-stubs` under the public OpenHarmony SDK (covering Share, Speech/TTS, PDF, Scan Kit, and AppGallery Kit `productViewManager`).
- The preparation script expands the declarations in a private working copy; it never rewrites the original SDK and refuses to overwrite existing declarations with the same names in the original SDK. 0 compile errors is recorded only as `UNCOMPILED_HMS` and does not mean compilation with the official HMS SDK or behavior on real devices. Targeted test: `python3 tooling/ohos/tests/prepare-hms-sdk.test.py`.
