# tooling/ios/phone

Directory validation and test entry point for the iOS `mcp__phone__*` tool plugin (`runtime/ios/phone/plugin.mjs` + native `IOSPhoneBridge`, bundled independently into the engine by `embed-engine.sh`). See [../phone-control/UI-CONTRACT.md](../phone-control/UI-CONTRACT.md) and [../phone-self-runner/README.md](../phone-self-runner/README.md) for details.

## Capabilities and directory differences

- By default, provides screen reading (OCR, not the accessibility tree) and app launching via CoreDevice; when HID/display capabilities are unavailable, input is rejected and uncertain actions are not automatically switched or replayed; XCTest must be enabled separately; every call requires independent native foreground approval.
- `runtime/ios/phone/catalog.json` (fixed SHA-256 verified by `check-catalog.py`) retains the 13 tool schemas shared with Android, removes 5 Android-exclusive tools (`android_shell`, `diagnostics`, `calendar_list`, `run`, `task`), and provides iOS-specific descriptions via `descriptions.mjs` (registration fails if a description is missing; `background: true` is not supported).
- System actions only cover calendar editing, dial confirmation, SMS drafts, system sharing, Apple Maps destination navigation, and the DSH Go settings page; alarms/timers, GCJ-02 coordinates, and background clipboard reading are not supported.

## Verification commands

```sh
python3 tooling/ios/phone/check-catalog.py --repo.  # Requires kotlinc and java in PATH
node --test runtime/ios/phone/bridge.test.mjs runtime/tests/ios-phone-descriptions.test.mjs
python3 tooling/ios/engine-smoke/test-engine-background.py  # macOS Foundation
bash tooling/ios/pet-overlay-tests/contract.sh
```
