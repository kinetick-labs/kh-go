# Android phone control (floating island, skill learning, screen-off stop, and privileged channels)

Responsibilities: define the architecture and invariants of Android-side phone control, including the floating dynamic island, learning phone skills from execution records, screen-off/interruption stop determination, and Shizuku/Sui/root/self-paired ADB privileged channels. For the executable JSON contract parsed by the phone runtime `run` plan, see [phone-runtime.md](phone-runtime.md) (directly parsed and validated by `PhonePlanParserTest.kt`).

## Core entry paths

| Module | Path |
|---|---|
| Android accessibility, floating island, privileged services, and core | `app/android/app/src/main/kotlin/io/github/ccch1mneyyy/dsh_app/phone/` (`a11y/ControlOverlay.kt`, `EdgeBeam.kt`, `OverlayPrefs.kt`, `OverlayScreen.kt`, `PhoneCore.kt`, `PhoneSkillDrafter.kt`) |
| Dart channel, state, and pages | `app/lib/phone/phone_channel.dart`, `app/lib/state/phone_{state,skills_state,thought}.dart`, `app/lib/ui/phone/` |
| Skill drafting prompts and eval fixtures | `app/android/app/src/main/assets/phone/skill_draft.md`, `docs/phone-eval/` |

## 1. Floating control island (ball · capsule · card)

- **Three forms and geometry**:
  - **Capsule**: 48dp high, width adapts to two lines of text (`[120, min(screenWidth-24, 400)]`, rounded to 8dp), default top-center, at least 12dp from the status bar/navigation bar/keyboard/confirmation card; includes app icon, two-line progress, pause, and back buttons.
  - **Card** (expands when tapping capsule text): same maximum width as the capsule, grows downward in the upper half of the screen and upward in the lower half (header stays in place), showing confirmation-free status, thought summary, recent steps, interjection box, and stop button; content area scrolls when too tall.
  - **Ball** (48dp diameter + 10dp shadow around it): collapsed at top, centered near the top; docks to the side edge and, after 3s idle, half-hides off the screen edge, remembering the user's drag side and height.
- **Avoidance**: when the keyboard or bottom confirmation card of any app appears, the capsule translates within 240ms to 12dp above it (without crossing 12dp below the status bar), then returns when collapsed.

## 2. Phone skill learning (`phone_skills_state.dart` / `PhoneSkillDrafter.kt`)

- **Form**: a five-section natural-language document for model reading (entry / steps / pitfalls / completion criteria / hand-back timing; parameters written as `<parameter>`), named `phone-<short-name>`, **not a fragile step macro** (text draft and deterministic replay skeleton are separate).
- **Effective lifecycle**: learning is enabled by default, but **drafting and activation are separate**—when a task ends, a card pops up in the current conversation and is retained under 'Phone Skills › Pending Confirmation'; after the user manually accepts it, it enters 'Trial'; after one success it becomes 'Common'; if it repeatedly fails, it is automatically disabled with a prompt.
- **Deduplication and sanitization**: when drafting, the existing skill list is included; similar tasks generate an update diff (if the original text changes, overwriting is refused); sanitization is performed again before native persistence. When a task needs phone tools, the context permanently holds summaries of up to 40 matching skills, with full text read on demand.
- **Attribution boundary**: skill success/failure is counted only when the skill was read and actually executed in the target app; model/network/quota failures are not attributed to the skill.

## 3. Screen-off stop and state-edge determination

- **No reporting when idle**: screen-off does not trigger stop reporting when no phone task is running.
- **Native `interrupted` flag**: on stop, native explicitly records whether an active task was actually interrupted. Dart-side parsing rules when observing the stop edge:
  - `interrupted` is boolean → use directly;
  - field missing (older native) → fall back to checking `task.active` before and after state;
  - field non-boolean → treat as `false` (do not cancel by mistake).
- **Limitations**: the state channel is not an event queue; if the entire stop hold period is not sampled or has already recovered, Dart does not re-send the stop edge; after the environment recovers, it is only open to a new round.

## 4. Privileged channels (without disturbing the virtual screen)

Five explicit channel choices are supported (recommendations are only hints; state changes only after the user selects; virtual screen still requires Android 14 / API 34+):

| `privileged.mode` | Compatible with old `background.mode` | Applicable conditions and boundaries |
|---|---|---|
| `off` | `off` (`ready: false`) | Disable background channel |
| `shizuku` | `shizuku` | Shizuku shared API is alive and authorized (not just package name check) |
| `sui` | `shizuku` | Sui module of Magisk/KernelSU provides shared API; no need to install Shizuku App |
| `root` | corresponding mode | Explicitly prepare or enable 'keep root channel'; do not auto `su` by default; probe verifies `uid=0` and protocol version |
| `adb` | corresponding mode | Wireless debugging self-pairing and `adbd` connection, starting the same privileged service |

## Minimal verification command

```bash
(cd app && flutter test test/phone/)
# Android JVM benchmarks and parser unit tests (requires JDK + Android SDK):
(cd app/android && ./gradlew :app:testDebugUnitTest --tests "io.github.ccch1mneyyy.dsh_app.phone.*")
```
