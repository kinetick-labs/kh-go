# First Run on a Real Device

Sign a HAP from Linux and sideload it to a HarmonyOS phone or tablet (no Mac or DevEco Studio required). For the full real-device acceptance checklist, see [device-validation.md](device-validation.md); for release and app-store signing, see [distribution-builds.md](distribution-builds.md).

## Prerequisites

| Item | Requirement |
|---|---|
| Device | HarmonyOS 7.0 (API 26) or later (current hard requirement of the oh-flutter engine; check under `Settings > About phone`) |
| Account | Huawei developer account (debug certificate valid for 180 days after identity verification, 14 days without verification; neither can be renewed) |
| Tools | OpenHarmony SDK and JDK 17 (see `tooling/ohos/check-arkts.sh`, includes `hdc` and `hap-sign-tool`) |
| Package | Unsigned HAP built by `tooling/ohos/check-arkts.sh --full` (omit `--distribution` the first time) |

## Installation Steps

1. **Enable debugging**: Tap the software version 7 times under `Settings > About` → enable USB debugging in `Developer options`, connect to the computer, and tap Allow.
2. **Check device and UDID**:

   ```bash
   tooling/ohos/device.sh info
   ```

3. **Generate keys** (first time only; artifacts are outside the repository at `~/keys/dsh-ohos/`, and must never be committed or shared externally):

   ```bash
   tooling/ohos/device.sh keygen
   ```

4. **Apply for a debug certificate and Profile in AppGallery Connect (AGC)**:
   1. Create a HarmonyOS app with package name `ccchimneyyy.dsh.go`;
   2. Register the device UDID;
   3. Upload `debug.csr`, download the debug certificate, and save it as `~/keys/dsh-ohos/debug.cer`;
   4. Apply for a debug Profile (select the device), download it, and save it as `~/keys/dsh-ohos/debug.p7b`.

   > **Restricted permission notice**: HAPs that declare restricted permissions (`READ_PASTEBOARD`, `KEEP_BACKGROUND_RUNNING_SYSTEM`) or agent reminders (`PUBLISH_AGENT_REMINDER`) must use a Profile with the corresponding ACL to install. For the first on-device run, it is recommended to first use the default package without restricted permissions to verify basic startup, then apply for ACL and switch to the `--distribution debug` package to test paste, long-term background running, and reminders.

5. **Sign and install**:

   ```bash
   tooling/ohos/device.sh install entry-default-unsigned.hap
   ```

6. **Collect logs** (manually check for sensitive data redaction before sharing externally):

   ```bash
   tooling/ohos/device.sh log 120
   ```

## On-device Ordered Checklist

Confirm each item in order; do not test the next item until the previous one passes:

| # | Check item | Troubleshooting direction on failure |
|---|---|---|
| 1 | Can it install | Check the signature, package name, and UDID in the Profile (sideloading has been verified on HBN-AL00 / HarmonyOS 7.0) |
| 2 | Cold-start first screen | For crashes, first check loading of the `libnode.so` / `libc++_shared.so` native libraries |
| 3 | Remote-host chat | Does not touch the local engine; independently confirm that Flutter/network layers work |
| 4 | API Key persistence | Still present after restart; confirm HUKS and credential storage |
| 5 | First round of chat with local engine | Unpacking time, Node startup, and first send/receive |
| 6 | Foreground/background switch recovery | Switch to background during a reply and return to foreground; check pause prompt and resumption |
| 7 | Interaction feel | Transitions, keyboard, vibration, edge back gesture, Chinese IME |
| 8 | HMS capabilities | Sharing, voice, PDF, QR scanning, image shortcuts (depend on the real HMS SDK) |

On tablets, also check: WebView multi-process rendering crash recovery and wide-screen three-column layout.

## Animations and High Refresh Rate Troubleshooting

Enable "Show refresh rate" in Developer options, and open another terminal to collect animation logs (excluding conversation content):

```bash
tooling/ohos/device.sh motion 300
```

In "Settings → Performance", set the refresh rate to "Auto", start logging before launching the app, and confirm that `LTPO enabled` appears:

| Action | Expected refresh rate | Expected log |
|---|---|---|
| Fast-scrolling a list / raising a Sheet / page transition / keyboard show/hide | 120 (drops back about 0.8s after stopping) | `DshFrameRate` `start: active` → `stop: inactive` (keyboard also has `DshKeyboard`) |
| Streaming output (not touching the screen for >3s) | Stays at 120 | No `stop` appears |
| Cursor blinking while idle | Not 120 | No new `start` after the keyboard settles |
| Switching to background or locking the screen | — | Immediate `stop: background`, then no `nativeLTPODispatchHighFrameRate` (otherwise there is a timer leak) |

- If animations and blur turn off midway, first check the footer of the "Settings → Performance" page (whether thermal throttling triggered `stop: thermal`, which requires 30s of continuous cooling to recover), then inspect the `performance` section of the diagnostics bundle.
- Also check: frame cache toggle switching, actual curves and durations for keyboard `willShow`/`willHide`, ownership of right-swipe from the left edge on secondary pages, and first-frame jank in the initial ripple shader.

## Uninstall and Cleanup

```bash
hdc uninstall ccchimneyyy.dsh.go
```
