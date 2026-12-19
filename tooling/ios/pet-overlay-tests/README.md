# tooling/ios/pet-overlay-tests

Contract and conformance verification for the `MethodChannel('dsh/pet_overlay')` of the iOS Picture-in-Picture (PiP) pet native implementation (`app/ios/Runner/PetOverlay/`). Aligned with `app/lib/pets/overlay_channel.dart`.

## Core behavior and invariants

- **Default off and independent authorization**: First enablement and `alwaysShow` are both independent native foreground confirmations; phone control now uses a system continuous task and no longer requires enabling PiP or selecting a pet.
- **Single source of truth for state**: Dart `PetState` is the only state source; native only renders `state`/`tier`/`packId`/`size`/`quiet`/`reduceMotion`/`bubble.text`/`target` according to `pack.json`, does not infer mood from phone requests, does not display `ask`/`detail`/body text, and does not approve any operation within PiP.
- **Visible source and task lifecycle**:
  - By default, only during an authenticated phone task, prepare a temporary 160×106 pt visible source (top right of safe area, below top bar); when the task ends, immediately close PiP and release audio configuration (no Android 5-minute delay).
  - The main path can embed the same source into the status card via `attachSource(to:)`; when there is no task and no visible host, manual start returns `false` and derives `errorCode=overlay_source_missing` (does not pollute `lastError`).
  - Distinguish `usable` (switch/assets ready) from `keepingAlive` (actual current PiP, audio ownership, and protected-data active state).
- **System controls and pause/resume**: Use only standard AVKit PiP controls (system "Restore to App" returns to foreground, do not draw a fake stop button); the system pause button only pauses admission for the current `taskId`; after returning to foreground, the native frame provides "Keep Paused / Resume / Stop Task" and verifies the dialog identity and `taskId`.
- **Audio and background boundaries**: Uses AVKit sample-buffer PiP + `UIBackgroundModes = audio` (no silent audio loop, does not occupy microphone), shares the audio coordinator with [../companion-voice/README.md](../companion-voice/README.md); phone interruption, screen lock, session preemption, or PiP failure immediately revokes `keepingAlive`.

## Contract verification

```sh
bash tooling/ios/pet-overlay-tests/contract.sh
python3 tooling/ios/pet-overlay-tests/audit-assets.py
```
