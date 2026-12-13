# HarmonyOS Voice, Speech Playback, Calls, and Live Captions Contract

Summarizes the protocol contract and resource isolation rules for HarmonyOS voice input (`dsh/voice`), speech playback and call playback/capture (`dsh/speech`), and system offline live captions (`dsh/streaming_asr`). For low-level implementation details of native speech playback PCM, see [speech-pcm.md](speech-pcm.md).

## 1. Source Code Responsibility Distribution (`app/ohos/entry/src/main/ets/plugins/`)

| Module | Responsibility |
|---|---|
| `VoicePlugin.ets` / `OhosVoiceRecorder.ets` | `dsh/voice` dictation, recording, and `streamingPcm` (`pcm`/`pcmReset`) branching entry point |
| `SpeechPlugin.ets` / `OhosSpeechCall.ets` | `dsh/speech` bidirectional method channel, dispatch of 13 speech/call methods, barge-in ducking, and foreground keep-awake |
| `OhosCallCapture.ets` / `CallEnergyGate.ets` / `VoicePcmTap.ets` | Call single `AudioCapturer` (640B frames, 300ms pre-roll, 110s WAV limit), `quick`/`normal`/`patient` energy endpointing with the same constants as Android, single-subscription PCM fan-out |
| `StreamingAsrPlugin.ets` | `dsh/streaming_asr` system offline live captions (consumes `VoicePcmTap`) |

## 2. Voice Input and Recording (`dsh/voice` + `dsh/voice/events`)

Consumers: `app/lib/ui/chat/voice/voice_bridge.dart`, `voice_controller.dart`.

- **Methods**:
  - `capabilities`: returns `{recognizer, recorder, systemUnreliable, environmentId}` (reports `recognizer` only when the recognizer factory is created successfully; recording is determined by `SystemCapability.Multimedia.Audio.Core`).
  - `permission` / `requestPermission` / `openSettings`: query or request `MICROPHONE` (returns `blocked` only when denied and `dialogShownResults[0] === false`); `openSettings` goes through `requestPermissionOnSetting`.
  - `startRecognizer(sessionId)`: defaults to `zh-CN`; explicitly specifying another language returns `details.code = 12`.
  - `startRecorder(sessionId, maxSeconds)`: duration limit `1–600s` (16 kHz / mono / PCM16LE WAV).
  - `stop` / `cancel`: `stop` ends recognition (final text is delivered via events) or waits for actual release and then returns a WAV `Uint8Array` (`null` for an empty recording); `cancel` first blocks old events, then waits for physical release (if release fails, keeps it occupied so it can be retried later).
- **Event stream (`dsh/voice/events`)**: each event must carry a numeric `sessionId`; types include `level`, `partial`, `final`, `error`, `limit`, `end`.
- **Shared resource constraints**: normal dictation, call capture, and plugin media recording share the single in-process physical microphone lease `VoiceMicLease`; system dictation (`HmsVoiceRecognizer`) and live captions (`HmsStreamingAsr`) share a single ASR engine admission token (an idle pre-warmed dictation can be yielded; while active, each returns `busy` to the other).

## 3. Speech Playback and Voice Calls (`dsh/speech`)

`dsh/speech` is a bidirectional MethodChannel (native calls back via `invokeMethod('event', map)`; there is no separate EventChannel).

### 3.1 PCM Playback and Call Levels

- `open(id, rate, call, levels)`: fixed `24 kHz / mono / PCM16LE` (other sample rates return `false` before the renderer is created). `call=true` uses `STREAM_USAGE_VOICE_COMMUNICATION`; before `start`, calls `setDefaultOutputDevice` (default `SPEAKER`; internal `setSpeaker` can switch to `EARPIECE`; hardware routing takes precedence when a headset is connected).
- `write` / `waiting` / `end` / `stop` / `duck`: maintain a bounded backpressure queue and `0.25`/`1.0` volume ducking; `stop` immediately cancels the level task and waits for physical release.
- `playLevel` event: when `levels=true`, after confirming via API 19 `getAudioTimestampInfoSync().framePos` that each 40ms (960-sample) window has actually been played, report `{id, value}` (signed RMS normalized to `0..1` via `(-50, -10) dBFS`); must not use bytes submitted by `writeData` or wall-clock time to estimate played progress. If `outputDeviceChangeWithInfo` is received after PCM has been submitted or `framePos` moves backward, terminate this playback directly with `error` to avoid incorrect accumulation. Inside the `writeData` callback, only perform memory copy and accumulation; do not call timestamp/MethodChannel/AudioRenderer APIs.

### 3.2 Call Capture and Barge-In

- `callStart(bargeIn, pause)`: returns `ok` only when microphone permission, `VoiceMicLease`, and foreground window keep-awake are all ready; otherwise explicitly returns `permission`, `microphone`, or `unavailable`.
- The capturer uses a single `AudioCapturer` to output 640-byte frames, has built-in 300ms pre-roll and a 110s WAV limit, performs endpointing via `CallEnergyGate` in the three modes `quick`/`normal`/`patient`, and feeds live captions through `VoicePcmTap` for single-subscription consumption (without occupying an additional microphone).

## 4. System Offline Live Captions (`dsh/streaming_asr`)

New channel added for HarmonyOS (Android uses a Dart isolate / sherpa FFI); uses Core Speech Kit offline Mandarin recognition and consumes the call capturer's PCM tap, requiring no additional model download or NDK dependency.

| Entry / Event | Payload | Constraint |
|---|---|---|
| `start` | `{run}` (incrementing positive safe integer) | Requires a foreground Ability; a new engine is allocated only after the old engine confirms `shutdown` |
| `feed` | `{run, bytes: Uint8Array(640)}` | 16 kHz / mono / PCM16LE; copied immediately, at most 50 frames queued; on overload explicitly reports `error` and does not silently drop frames |
| `stop` | `{run, finalize}` | `finalize=false` immediately invalidates old results and clears the pending-write queue; `true` writes out the already-received queue, waits for callbacks, then `shutdown` |
| `event` | `{run, type: 'partial'\|'final', text}` or `{run, type: 'error', reason}` | `text` is the current sentence rather than cumulative for the whole session; failures go through the error stream and are not disguised as recognized text |

The physical handle is independent of the Flutter logical session; if `shutdown` fails, keep the shared ASR token and do not allocate a second engine; cleanup is retried by an explicit `stop` or the next `start`.
