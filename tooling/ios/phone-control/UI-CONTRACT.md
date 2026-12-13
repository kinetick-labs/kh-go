# iOS Phone Control Mainline Integration Contract

Defines the settings channel, approval security, screen verification, and backend boundaries between Flutter (`app/lib/phone/ios_phone_link.dart`, `app/lib/ui/phone/ios_phone_link_section.dart`) and the iOS native host (`app/ios/Runner/IOSPhoneLink.swift`, `IOSPhoneApproval`, `IOSPhoneScreen`, `IOSPhoneTaskConsent`). For the native Rust/C ABI, see [../phone-self-runner/README.md](../phone-self-runner/README.md); for the Windows pairing guide, see [PAIRING-WINDOWS.md](PAIRING-WINDOWS.md).

## 1. Channel and Methods (`dsh/phone_link`)

- The settings page calls `MethodChannel('dsh/phone_link')` and listens to `EventChannel('dsh/phone_link/events')` (foreground settings entry; registering as a model tool is prohibited). The first screen calls `status` (returns a map directly); the rest return `{ok, code, status}`.
- Only one settings operation is allowed at a time (duplicate submission is disabled while `operationPending`, but cancellation remains available); leaving the app cancels unanswered selection dialogs.

| Method | Parameters | Behavior and constraints |
|---|---|---|
| `status` | None | Read-only; does not return private keys, original filenames, pairing identifiers, or clipboard contents |
| `importPairing` | None | Native first asks "Remember on this phone / Use only once", then opens Files to select `RpPairingFile` (≤ 64 KiB) |
| `migrateLegacyPairing` | None | Same as above; after successfully migrating the old `Documents/pairingFile.plist`, deletes the old file |
| `clearPairing` | None | Executes in the foreground; first invalidates the current connection and turns off the switch, then clears records held by the app (does not delete the external original file) |
| `setEnabled` / `setXCTestEnabled` | `{enabled}` | Independent persistent switches, default false; enabling requires foreground native confirmation |
| `setAppBackend` | `{app, backend}` | `automatic` (deletes the rule) / `coredevice` / `xctest`, at most 512 entries; `xctest` requires enhanced mode to be enabled first |
| `checkConnection` | None | Read-only liveness check; does not automatically download or mount DDI, and does not start a screen/input session; when the device already has a usable DDI, it still reports `checks.ddiMounted = true` |
| `downloadDDI` | None | Foreground confirmation; does not connect to LocalDevVPN; downloads the fixed SHA-256 image to the cache directory according to the local system version (or the variant required by the last mount) |
| `mountDDI` | None | Foreground confirmation; if a usable DDI already exists, reuses it directly and reports `ddiMounted = true`; otherwise verifies the cache (downloads if missing) and performs a personalized mount, without preempting an existing incompatible image |
| `cancelPreparation` | None | Cancels the native owner corresponding to the current settings operation |

## 2. Status Fields and Connection Semantics

- Key status fields: `enabled`, `xctestEnabled`, `buildAvailable` (includes native and iOS 17+), `defaultBackend` (fixed to `coredevice`), `appRoutes`, `pairing.{present, storage, code}`, `legacyPairingNeedsMigration`, `connection.{phase, stage, checks, capabilities, code, variant}`, `connected`, `lastCheck`, `ddiCache.{catalogId, downloading, verifiedThisProcess, cachedVariants, readyToMount}`, `operationPending`, `progress`, `clipboard`, `consent`.
- `connection.phase` ∈ `idle | starting | ready | stopping | failed | faulted`; `stage` allowlist: `pairing | tunnel | services | verifyingAssets | personalizing | uploading | mounting | refreshingServices`.
- `pairing.present` and the legacy `dsh/phone.bridgeListening` only indicate that the existence query succeeded; **they do not mean the pairing contents are readable or the connection is ready**; read/verification failures report `.setup` and do not automatically fall back to the Mac runner.
- **Stop vs. fault distinction**: The 45-second CoreDevice stop wait only accumulates the app's active foreground time; if cleanup is not confirmed, the state enters `faulted`; the same process does not start a second backend to preempt or replay; a late cleanup confirmation only updates status and does not restore the failed call.

## 3. Pairing Storage and DDI

- Accepts only Remote Pairing (`RpPairingFile`, not Lockdown `UDID.plist`); after validating the Ed25519 public/private key correspondence in a single background reader, it normalizes it (if a new import occurs after cancellation but before the physical read returns, reports `ERR_PHONE_BUSY`).
- "Remember" stores in Keychain (`kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`, sync disabled); "Use only once" first clears the old Keychain item and keeps it only in this process's RAM.
- The DDI catalog comes from a fixed commit in a third-party image repository (the UI must truthfully indicate that it is a non-Apple site); Swift disk writes and native reads each verify byte length and SHA-256; iOS 27+ with `CryptexInstall` selects Cryptex; otherwise a Personalized manifest matching the device is required.

## 4. Approval, Privacy Protection, and Lifecycle Invariants

- **Strict admission chain**: task owner / PiP source preparation → return to foreground → (if `clipboard.pendingRestore`, first go through independent restore confirmation) → 30-minute monotonic-clock task eligibility (including sleep, bound to run/session) → **a separate click on the native allow button for each call** → after switching back to the target, wait ≥ 750 ms and verify screen freshness → dispatch.
- **Eligibility expiry and rejection reclamation**: when the 30-minute eligibility expires (~1s periodic polling of a continuous monotonic clock) or a single rejection occurs, proactively tear down the idle CoreDevice session.
- **Background/app-switch masking (`IOSPhoneApproval`)**: listens for `willResignActive`, `didEnterBackground`, `protectedDataWillBeUnavailable`, and Scene deactivation events, and synchronously clears the title, action text, and screenshot preview on the MainActor (to prevent app switcher screenshot leakage); it does not automatically cancel or approve pending requests.
- **Visible escaping of approval text**: model parameters reject C0/C1, bidirectional controls, line/paragraph separators, all `Cf`, and `U+2800`/`U+3164`/`U+FFF9–FFFB`/`U+E0000–E007F`; the confirmation dialog wraps the complete original text in ASCII quotes without truncation, escapes invisible/default-ignorable/quote-confusing characters as `\uXXXX`, and collapses consecutive whitespace; actual execution preserves the original bytes.
- **Backend switch red line**: switching is allowed only when CoreDevice connection establishment fails, or a new screen is confirmed to have no input capability with zero dispatches and cleanup is complete; after any start/touch/input/uncertain result, never retry across backends.

## 5. Screen, Input, and Clipboard Restoration

- **Off-main-thread background analysis (`IOSPhoneScreen.observe`)**: PNG decoding, RGBA, Vision OCR (≤ 200 elements / 24 KiB), pixel matching, and labeled JPEG drawing (long side ≤ 1280, ≤ 880 KiB) are all performed on a background serial queue + `autoreleasepool`, returning only owned `Data`/geometry information.
- **Screen verification tolerance**: recapture before the action and bind `session`/`generation`/`screen token`/orientation/120s validity including sleep; a narrow, limited tolerance is allowed; whole-image color changes, text/geometry changes, and keyboard transitions are all rejected.
- **Touch and text**: CoreDevice touch supports only portrait orientation (landscape is rejected); text is capped at 4096 UTF-8 bytes (ASCII 1024), and 3–8 digit all-numeric OTP/PIN is heuristically rejected; for non-ASCII on CoreDevice, the original clipboard is saved via RAM (≤ 16 entries / 4 MiB), with a temporary `localOnly` + 10-minute expiry + 12-second single-dispatch eligibility; after dispatching Command+V, it does not read the screen or automatically dispatch Enter, and returns a fixed verification receipt; after the user returns to the foreground, the clipboard is restored through an independent entry point.
- **Result limits**: runner `/result` validates text ≤ 512 KiB, image base64 ≤ 1200 KiB, and whole-package JSON ≤ 2 MiB; over-limit results are rejected without truncation.
- **Pet PiP coordination**: see [../pet-overlay-tests/README.md](../pet-overlay-tests/README.md); PiP is activated only during a task or when the user enables `alwaysShow`, and does not replace the user's per-call confirmation.
