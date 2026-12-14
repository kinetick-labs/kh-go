# Companion Cabin (Live2D companionship, memory, adaptation, notices, and floating state)

Responsibilities: define the core architecture and invariants of the companion cabin's full-screen Live2D companionship mode, AI model parameter adaptation, daily nurturing and proactive rhythm, persistent local memory on the phone, Android notification awareness, and the same-window floating companion. See [companion-social.md](companion-social.md) for the neighborhood social and visiting protocol; see [whale-island.md](whale-island.md) for the 3D Whale Island miniature box garden; see [../maintenance/runtime-invariants.md](../maintenance/runtime-invariants.md) for the boundary governing when screen-watching lines enter the main session.

## Core entry paths

| Module | Path |
|---|---|
| Domain state, pack management, memory, adaptation | `app/lib/companion/` (`companion_state.dart`, `companion_pack.dart`, `companion_adapt.dart`, `companion_memory.dart`, `companion_memory_worker.dart`, `companion_light.dart`) |
| Pages and Live2D stage | `app/lib/ui/companion/` (`companion_page.dart`, `companion_stage.dart`, `companion_notices_page.dart`), `app/assets/companion/stage.js` |
| Local memory SQLite rules and storage | `packages/dsh_client/lib/src/companion_memory_{rules,store}.dart`, `packages/dsh_client/lib/src/companion_api.dart` |
| Bridge and packaging tools | `runtime/bridge/dsh-go-bridge/lib/companion/`, `tooling/companion/build-pack.mjs`, `tooling/companion_pack.py`, `app/assets/companion/notice_triage.md` |
| Floating window and Android native services | `app/android/.../companion/`, `app/lib/ui/pets/overlay_settings_tile.dart` |

## 1. Stage, pack security, and dual conversation modes

- **Data and code isolation**: The proprietary Live2D Cubism Core runtime is not committed to the repository or APK; it is loaded with the asset pack after verification against a fixed digest. Character directories accept only data files (`character.json` / `.moc3` / textures / expressions / motions); executing third-party scripts in the WebView is prohibited.
- **Rule layer first**: Blinking, gaze spring, breathing, idle drift, day/night lighting, and touch reactions (head pat/rapid taps/shake/two-finger zoom) are all driven frame by frame by the `stage.js` rule layer, consuming no tokens.
- **Dual conversation modes**:
  - **Lightweight**: The phone connects directly to the model using a DeepSeek API Key; the engine is not started and no host connection is made; records are stored only on the local device.
  - **Full**: Reuses the current host's normal session + the `dsh-go-companion-full` preset, with host tools and phone control capabilities (still goes through the original on-screen approval).
- **Nurturing and daily life do not punish absence**: At most 7 tide objects linger; any excess automatically go into the collection album. After you leave, life stories are generated based on offline duration for her to tell when you return. Proactive speaking is constrained by the 'how proactive she is' quota and the nighttime quiet window.

## 2. AI model parameter adaptation (`companion_adapt.dart`)

- **Two-layer separation**: A deterministic checkup (`probe`: load capability, moc3 version, primitive/mask/texture cost, parameter/part/expression/motion list) answers 'can it be used'; the user AI only outputs a data mapping table (`ruleAliases` / `adapter` written into `character.json`), and **generating scripts is strictly forbidden**.
- **Closed-loop acceptance**: The app applies the adaptation table and automatically validates it via checkup; on failure, the check results are sent back to the AI for retry (up to 3 rounds). Adaptation tables are cached and reused by `.moc3` SHA-256 fingerprint.

## 3. Persistent local memory on the phone (`companion_memory_*`)

- **The only library is on the phone**: Lightweight and full modes share the same local SQLite memory database; it can still be viewed, edited, and forgotten when switching hosts or offline. The page only shows natural short sentences and 'change it / forget it'.
- **Memory is not authorization**: Remembering preferences/addresses never translates into automatic tool approval; all external operations still follow the current delegation and real approval.
- **Idempotency and time anchors**: Persisted by logical ID, first sequence number, UTC time, and the timezone offset at that time (to avoid duplicate resends or cross-day offset); migrating an old database does not resurrect forgotten entries; usage attribution for a single physical request is not double-counted.

## 4. Proactive notice awareness (Android only)

- `NotificationListenerService` is disabled by default; the settings page is shown only when `operatingSystemProvider == 'android'`, with three levels per app: **Don't look (default) / Take a look (forget after judging) / Will remember (recorded into memory as a 7-day fading recent status)**.
- Filter out ongoing/player/incoming call/alarm/navigation/foreground service notifications; raw text resides only in an in-memory inbox (≤200 entries), batched at ≤8 entries per app / 20s and wrapped in an untrusted marker before being sent to the model for judgment (`app/assets/companion/notice_triage.md`), and discarded after use.
- **Never bypass confirmation to auto-reply**: Do not use Android notification quick reply; replying on someone's behalf must first show the user the full draft and be confirmed via phone control.

## 5. Floating companion (the second rendering of the pet window)

- Reuses the same Android desktop pet floating window and local service, switching to display the Live2D character; reuses the pet state mapping table (`idle→calm`, `thinking→confused/tilt`, `working/juggling/sweeping→calm/nodSmall`, `attention→happy/nod`, `notification→worried/lookUp`, `error→sad/shake`, `sleeping→sleepy/yawn`, `waking→calm/stretch`).
- Stage commands: `dim` when fading out (drop to 12 frames per second, do not pause); `edge {side, peek}` when tucked to the edge, where she rests her head and shoulders against that edge and turns to look toward the screen when peeking. See the interaction table in [pets.md](pets.md) §2.7 for rules.

## Minimal verification commands
```bash
(cd app && flutter test test/companion/)
(cd packages/dsh_client && dart test test/companion_memory_*_test.dart)
```
