# iOS Project

Flutter 3.47.7, Xcode 26 (CI uses 26.6), minimum iOS 15. Dependencies use Swift Package Manager (no CocoaPods `Podfile`). Native channel coverage is documented in [tooling/ios/CHANNEL_COVERAGE.md](../../tooling/ios/CHANNEL_COVERAGE.md); the phone-control contract is in [tooling/ios/phone-control/UI-CONTRACT.md](../../tooling/ios/phone-control/UI-CONTRACT.md).

## Building on a Mac

If you need the local engine, prepare it once first (requires Python 3.11+ and network access; output is written to the ignored `app/ios/Engine/`; you can still build if you skip it, but can only connect to a remote host):

```sh
tooling/ios/prepare-engine.sh
cd app && flutter pub get && open ios/Runner.xcworkspace
```

- **Signing and App Group**: In Xcode, select the same Team for `Runner` and `ShareExtension` (automatic signing registers the App Group automatically). If a free Personal Team (7-day validity, max 3 devices, no push) cannot register an App Group, you can temporarily remove `ShareExtension` and both `.entitlements` files.
- **Changing Bundle ID**: Three places must be updated together—the `PRODUCT_BUNDLE_IDENTIFIER` of both targets, the App Group in both `.entitlements` files, and `group` in `ShareExtension/ShareInbox.swift` (the extension ID must start with the main App ID).
- **Physical device and unsigned builds**:

```sh
flutter run --release -d <device>
flutter build ios --simulator --debug
flutter build ios --release --no-codesign
```

## Engine Framework and iSH Guest Layout

- **Node Addon Framework**: `build-engine-native.sh` outputs the two addons as `DshFlock.framework/DshFlock` and `DshRequireBuiltin.framework/DshRequireBuiltin`, and embeds them along with `DshNodeHost.framework` into `Frameworks/`. `embed-engine.sh` verifies the layout of the pre-prepared ZIP; an old layout or missing components fails immediately and requires rerunning `prepare-engine.sh`; unsigned frameworks produced with `CODE_SIGNING_ALLOWED=NO` must be fully re-signed before installation.
- **Optional iSH Linux (`DshGuest.framework`)**: Built by `tooling/ios/build-ish.sh <iphoneos|iphonesimulator> <out>` from the pinned `OpenMinis/ish-arm64` (first time requires `brew install llvm lld meson ninja` and putting LLVM/lld in `PATH`; see [tooling/ios/ish/README.md](../../tooling/ios/ish/README.md) for details). Cached in `Engine/build/<sdk>/guest`, keyed by SHA-256 of inputs and toolchain; Archive rejects bare native code outside frameworks.

### Shell Contract for Optional Linux

- When Linux is not installed, commands are handled by `just-bash` + the engine Node Worker; after installation and connecting a trusted native owner, ordinary scripts are passed in full to iSH (`/bin/sh` Alpine ash; `git`/`rg`/`jq`, etc. depend on what is actually installed in the guest), and missing packages or failures report errors directly, without silently falling back to the virtual backend.
- Only `/workspace` and a private `/tmp` are mounted as host directories; `danger-full-access` also cannot escape the iOS sandbox; statically explicit `node script.mjs` still goes through the engine Node Worker, while scripts that mix guest commands or use dynamic execution are rejected directly.

Offline regression check (without starting iSH):

```sh
npm ci --ignore-scripts --prefix runtime/ohos/process
python3 runtime/ohos/process/build-just-bash.py
node --test tooling/ios/guest-tests/route.test.mjs runtime/tests/ios-guest-policy.test.mjs
python3 tooling/ios/tests/guest-admission.test.py -v
```

## Current Platform Architecture and Limitations

- **Local engine**: Shares the `runtime/ohos/` foundation layer with HarmonyOS (same-process NodeMobile 24.22.1 `--jitless`, started on demand on first load, approx. 160 MB decompressed); unlike HarmonyOS, iOS supports in-place restart after stopping (`runtime/ios/host/node_runner.cc`), and provides local image scaling/validation via system ImageIO (`runtime/ios/image/ios-sharp.cjs` + `image_binding.cc`) (transparent images stored as PNG).
- **Heap and FD boundaries**: Heap cap `--max-old-space-size=256 --max-semi-space-size=4`; when approaching the cap, the runner stops the engine with exit code 70 to keep the App alive; because NodeMobile fd tracking hash mismatches, the main thread and Worker disable fd tracking (already-open raw fds are released when the App exits).
- **Background and notifications**: After going to the background, the system suspends the engine soon; if the foreground listener becomes invalid after returning, it automatically restarts; iOS 26+ supports `BGContinuedProcessingTask` to extend active turns. APNs is not integrated, so notifications are delivered only while the App is running.
- **Pet PiP, widgets, and Live Activities**: The out-of-app pet uses system Picture-in-Picture ([tooling/ios/pet-overlay-tests/README.md](../../tooling/ios/pet-overlay-tests/README.md)); the `CompanionWidget` extension provides Home Screen widgets and Lock Screen/Dynamic Island Live Activities (iOS 16.2+), passing read-only snapshots through a dedicated shared Keychain group (isolated from credentials/pairing).
- **Tool capabilities**:
  - `mcp__phone__*` (13 shared catalog items, [tooling/ios/phone/README.md](../../tooling/ios/phone/README.md)): default local CoreDevice (query/launch apps + OCR screen reading), XCTest as an optional enhancement ([tooling/ios/phone-self-runner/README.md](../../tooling/ios/phone-self-runner/README.md)); first-time 30-minute task authorization + per-use native foreground confirmation; sensitive input is handed back to the user.
  - `mcp__browser__*`: independent `WKWebView` and content world, first-time approval per site, refuses to fill password/payment fields.
  - `mcp__system__*`: reminders, contacts, photo picker, location, and image OCR, foreground only and confirmed each time.
  - Siri/Shortcuts (iOS 16+): invoke and focus the input field, without auto-sending.
- **Platform differences**: Does not provide `dsh/native-media` voice, `dsh/dynamic_color`, `dsh/picture_shortcut`, Android floating windows, or in-app APK updates; devices with < 3.5 GiB memory are classified as low tier (others mid tier, `high` is not used); credentials are stored in the local Keychain (not migrated with backups, cleared on reinstall); the share extension launches the main App through the responder chain (on failure, it stays in the inbox for delivery the next time the App is opened).

## Physical Device Acceptance Checklist

| Scenario | Verification points |
|---|---|
| First-run onboarding and permissions | Fresh install prompts only for notification and voice permissions; after denying notifications, the settings page can jump to system settings |
| Remote and voice | Remote host streaming conversation, local network permission prompt, Chinese/English system dictation, and recovery after incoming-call interruption |
| Quick actions and sharing | Long-press icon (including cold launch), Safari sharing text/HEIC to JPEG/truncation beyond 9 items, `.dshgo` and `dshgo://` deep links, saving to photo album and PDF/file preview |
| Reinstall and credentials | No old login state remains after uninstall/reinstall |
| Local engine | Resumable installation, write/search/bash approval turns, in-place restart, recovery after backgrounding and the "result unknown" banner after a forced kill midway, large-pixel/transparent image handling, reset retains skills and uninstall reclaims space |
| System tools and control | Siri, built-in browser site approval and password interception, per-use confirmation for reminders/contacts/location/OCR, CoreDevice continuous screen reading and XCTest enhanced tap and return to the main App |
| Appearance and adaptation | Dark launch screen with no white flash, Chinese/English switching, switching between 4 Home Screen icon variants and plugin mini-window theme following |
