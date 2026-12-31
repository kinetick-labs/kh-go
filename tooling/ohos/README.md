# tooling/ohos

HarmonyOS 严格 ArkTS 检查、HAP 打包审计、依赖修补与全量门禁工具集。单入口门禁操作见 [GATES.zh.md](GATES.zh.md)，工程总览见 [app/ohos/README.md](../../app/ohos/README.md)。

## 主要工具

- `check-arkts.sh` / `build-hap.sh` / `audit-hap.py` / `device.sh`：严格 ArkTS 编译、HAP 组装、ELF/运行时逐项审计与真机签名安装。
- `run-gates.sh` / `run-gates.py`：OHOS 单入口离线门禁（详见 [GATES.zh.md](GATES.zh.md)）。
- `make-launcher-icons.py`、`build-linux-assets.py`、`vendor_platform_switches.py`、`patch_framework.py`：图标、Linux 资产与 Flutter 框架平台分支准备器。

## CI 发版打包（`ci/`）

- Public HAP builds run on GitHub-hosted runners through `.github/workflows/ohos-compile.yml` and `.github/workflows/ohos-hap.yml`.
- `ohos-hap.yml` downloads the OpenHarmony API 26 SDK, runs `ci/package-hap.sh`, and publishes an unsigned sideload HAP. Signing and device install stay on the maintainer host (see [docs/design/harmonyos/first-device.md](../../docs/design/harmonyos/first-device.md)).
- The packaging job needs `OHOS_SDK`, `KH_OHOS_NATIVE_LIBS`, and `DSH_NODE_HEADERS`. **The release script requires** `libkh_image_codec.so` in `KH_OHOS_NATIVE_LIBS` (recipe: [runtime/ohos/image/BUILD.zh.md](../../runtime/ohos/image/BUILD.zh.md)); a missing library fails the build.

## 上游依赖固定修补（`fork-fixes/` 与 `embedding-fixes/`）

- **`fork-fixes/`（`prepare-forks.py`）**：由 `check-arkts.sh` 与 `build-hap.sh` 离线调用，核对固定上游树指纹后修补 `webview_flutter_ohos`（`v4.13.1-ohos-1.0.2`）：
  1. `onSslErrorEventReceive` 默认改为 `handleCancel()`（不再无条件放行证书错误）；
  2. 新 WebView 默认及未知值 `mixedMode` 改为 `None`（`2`）；
  3. 暴露 `darkMode`（`@State` 跟随，不设 `forceDarkAccess`）与 `onRenderExited` 回调供 `IslandsPlugin.ets` 使用。
- **`embedding-fixes/`（`prepare-pasteboard.py`）**：按 `pasteboard-settlement.json`（含锁定哈希的 [LICENSE.flutter_har_zip.md](embedding-fixes/LICENSE.flutter_har_zip.md)）对固定上游 Flutter 嵌入层 HAR 应用三项离线差分：输入法粘贴 helper Promise 结算、触感预置效果与平台通道剪贴板查询结算。

## 非官方 HMS 最小声明（`hms-stubs/`）

- 仅用于公开 OpenHarmony SDK 下运行 `check-arkts.sh --hms-stubs` 静态编译调用方（覆盖 Share、Speech/TTS、PDF、Scan Kit 与 AppGallery Kit `productViewManager`）。
- 准备脚本在私有工作副本展开声明，绝不改写原 SDK 且拒绝覆盖原 SDK 已有同名声明。编译 0 错误仅记为 `UNCOMPILED_HMS`，不代表官方 HMS SDK 编译或真机行为。定向测试：`python3 tooling/ohos/tests/prepare-hms-sdk.test.py`。
