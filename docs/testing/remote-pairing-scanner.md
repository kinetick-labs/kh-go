# Remote pairing scanner

## Current shape

Android camera and gallery decoding use `flutter_zxing` 4.0.0, which runs
zxing-cpp on the device. There is no ML Kit, no Play services and no network
code in the scanner path. `pairing_page.dart` mounts `BarcodeScanner` with
`ScannerController` (QR only, one detection) and uses `BarcodeReader` for a
selected image. The scanner's own `initializePairingScanner` channel and the
ML Kit initialization provider were removed with the OCR migration.

HarmonyOS has no in-app camera scanner: the box holds a **扫码** button that
calls `dsh/app.scanQrCode`. `AppLinksPlugin.ets` opens Scan Kit's default view
(`scanBarcode.startScanForResult`, QR only, single code, album on) with the
foreground UIAbility context. The system page owns the camera, so the app asks
for no camera permission and there is no 从相册识别 button. Closing the page
(1000500002) answers null; `no_ability`, `unavailable` and `failed` show the
reader-unavailable line that points to 粘贴配对链接.

Pairing protocol, fingerprints, confirmation and credentials are unchanged.

## Automated coverage

- `app/test/remote/pairing_system_scanner_test.dart`: HarmonyOS button, cancel,
  native error codes, one scan at a time, and leaving mid-scan.
- `app/test/remote/pairing_test.dart`: pairing flow, sign-in requirement,
  fingerprint confirmation, cancellation and server-switch confirmation.
- `PaddleOcrSessionTest`: CTC decoding and the empty/no-dictionary boundaries.
- `LocalOcrEngineContractTest`: the production screenshot size contract.
- `runtime/tests/test_khgo_ocr_assets.py`: model hashes and the absence of the
  ML Kit Gradle dependency and manifest provider.

Normal commands:

```sh
(cd app && flutter pub get && flutter analyze)
(cd app && flutter test --concurrency=1 test/remote/pairing_test.dart test/remote/pairing_system_scanner_test.dart)
(cd app/android && gradle :app:testArm64DebugUnitTest)
python3 -m unittest runtime.tests.test_khgo_ocr_assets
python3 app/tool/l10n_merge.py --check
python3 app/tool/guide_sync.py --check
git diff --check
```

## Real-device verification

A camera scan and a QR screenshot must reach the same fingerprint/confirmation
step. A denied camera must still allow the gallery path. Leaving during camera
startup must not call back. Exercise a fresh QR, a screenshot, and a cancelled
picker; verify the pairing code is never logged, copied or shown outside the
pairing page.

The camera itself is not exercised by widget tests. `flutter_zxing` owns the
camera and zxing-cpp binding; automated coverage stops at the HarmonyOS box and
the surrounding pairing flow. Record device runs separately from CI.
