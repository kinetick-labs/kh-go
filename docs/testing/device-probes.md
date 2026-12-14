# Android emulator and physical device debugging probes

Collection of reusable debug acceptance entry points (test emulators/dev machines only; not enabled in production Release builds).

## 1. Desktop pet overlay action probe (`app/lib/dev/pet_actions_probe_main.dart`)

Standalone debug entry point (`main.dart` does not reference it; rejected directly in non-debug mode), using an in-process `127.0.0.1` HTTP/WS fixture in place of the Host and speech recognition model, covering the complete native overlay flow for 'ask a question / allow this time / deny / simple question / voice backfill'.

### Real flow and controlled substitutions

| Scenario | Real execution flow | Controlled substitution |
|---|---|---|
| Ask a question (original/new conversation) | `PET_PROBE ask` → native input bar → `dsh/pet_overlay` → `PetOverlayActions` → `ChatController` → `DshClient` HTTP RPC / mux | `FakeDsh` in-process loopback Host, no external network or account |
| Approval / simple question | Controller writes waterfall to the real WS → `ChatAlertsController` generates token → native overlay bubble → tap → `$events/result` | `FakeAlertSource` provides fixed tool text and conversation list |
| Voice backfill | Native press-and-hold to speak / foreground fallback `PetVoiceDialog` → real `speech/transcribe` HTTP request → backfill input box without auto-send | Local model returns fixed `probe voice words` (foreground fallback uses 1s synthesized PCM16 WAV) |

### Run commands

```bash
# 1. Local Dart smoke (without going through Android MethodChannel)
(cd app && TZ=Asia/Shanghai flutter test --no-pub tool/pet_actions_probe_smoke_test.dart)
python3 -m py_compile app/tool/pet_actions_probe.py

# 2. Read-only hardware input precheck (confirm event2 axis range, positive deviceId, rotation 0)
python3 app/tool/pet_actions_probe.py --serial emulator-5556 --check-hardware

# 3. Build and install to Android 35 x86_64 emulator (720x1280 portrait)
tooling/build-apk.sh --debug -f x64 -t lib/dev/pet_actions_probe_main.dart
adb -s emulator-5556 install -r app/build/app/outputs/flutter-apk/app-x64-debug.apk
adb -s emulator-5556 shell appops set io.github.ccch1mneyyy.dsh_app SYSTEM_ALERT_WINDOW allow
adb -s emulator-5556 shell pm grant io.github.ccch1mneyyy.dsh_app android.permission.RECORD_AUDIO
adb -s emulator-5556 shell am force-stop io.github.ccch1mneyyy.dsh_app
adb -s emulator-5556 shell monkey -p io.github.ccch1mneyyy.dsh_app -c android.intent.category.LAUNCHER 1
python3 app/tool/pet_actions_probe.py --serial emulator-5556 --output /tmp/pet-actions-probe-result.json
```

- **Accidental-touch prevention and hardware clicks**: Native approval/question buttons retain 600ms accidental-touch prevention and `PromptInputPolicy` (rejects `adb input tap` with `deviceId <= 0` and accessibility injection); the script simulates hardware touch events via `sendevent /dev/input/event2`; the production guard must not be relaxed.
- **Manual diagnostic interface** (device loopback `38080`, script forwards local `38081`): `GET /state`, `POST /approval`, `POST /question`. Before each rerun, run `am force-stop` first; after acceptance, install the normal build back to exit.

---

## 2. Desktop icon switching probe (`LauncherIconPlugin`)

### Behavioral invariants

- When switching from the default mist blue (`LauncherMist`) to another icon for the first time, the original default entry is kept temporarily and disabled only after the user returns to the home screen, avoiding Android directly killing the foreground task opened by that component (including file pickers/browser login pages opened within the app).
- Switching between non-default entries uses `DEFAULT` to restore the manifest-disabled state without recreating the Activity; when returning to mist blue, `LauncherMistAlt` is enabled.
- `LauncherIconPlugin` rechecks cleanup conditions on Stop / Destroy, after `set` completes, at process startup, and when a new task resumes; it continues waiting when the screen is locked, the display is off, the top task is an external Activity, or the top task cannot be confirmed.

### Debug broadcast probe (`FLAG_DEBUGGABLE` + `android.permission.DUMP` only)

```bash
export ANDROID_SERIAL=emulator-5556
pkg=io.github.ccch1mneyyy.dsh_app
probe() { adb shell am broadcast -a "$pkg.ICON_PROBE" -p "$pkg" "$@"; }

# Regular switching and return-to-home cleanup
probe --es cmd state --es seq before
probe --es cmd set --es id night --es seq night
adb shell input keyevent KEYCODE_HOME
probe --es cmd state --es seq home
adb logcat -d -s DshIconProbe:I '*:S'
adb shell cmd package query-activities --brief --components -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p "$pkg"
```

- **Reset to the initial default entry** (without clearing app data):

```bash
probe --es cmd set --es id mist
adb root && adb wait-for-device && adb shell am force-stop "$pkg"
for alias in LauncherMist LauncherMistAlt LauncherNight LauncherFrost LauncherInk; do
  adb shell pm default-state --user 0 "$pkg/.$alias"
done
adb shell am start -n "$pkg/.LauncherMist"
```

- **Must-test paths**: default→non-default→Home; rapid consecutive switching→Home; switch then return to mist blue to cancel delay; switch between non-defaults→`MistAlt`; swipe away Recents (can use `cmd finish` to test the Destroy fallback); open external picker (`cmd picker`) then switch→return then Home; force-stop and restart recovery after switching; unlock after screen off/lock then Home; and use `cmd hold` (≤8s) → `cmd set` → `KEYCODE_HOME` → `cmd release` to reproduce the race between Home and the serial worker.
- **Validation boundary**: The pure JVM `LauncherIconsTest` only covers policy logic and cannot replace real-device testing of Android lifecycle, component state, and OEM launcher cache refresh.
