# Read-aloud, Voice Input, Voice Calls, and On-device Streaming ASR

Responsibilities: define the protocol and state contracts for DeepSeek cloud TTS/ASR (direct and Bridge proxy), sentence-by-sentence read-aloud, full-duplex voice calls, and the Android on-device Sherpa-ONNX streaming recognition backend. For the corresponding channel contract on HarmonyOS, see [harmonyos/voice-and-speech.md](harmonyos/voice-and-speech.md).

## Core entry paths

| Module | Path |
|---|---|
| Read-aloud and call controllers / audio pipeline | `app/lib/speech/` (`deepseek_speech.dart`, `read_aloud.dart`, `speech_audio.dart`), `app/lib/ui/speech/voice_call_page.dart` |
| Voice input and on-device streaming ASR | `app/lib/voice/`, `app/lib/state/{voice,streaming_asr,streaming_pcm}_state.dart`, `app/lib/ui/chat/voice/` |
| Client and Bridge proxy | `packages/dsh_client/lib/src/speech_api.dart`, `runtime/bridge/dsh-go-bridge/lib/speech.js` |
| Android native audio and capture | `app/android/app/src/main/kotlin/io/github/ccch1mneyyy/dsh_app/{speech,voice}/` |

## 1. DeepSeek speech APIs and credential priority

- **Capabilities**: TTS returns raw `24 kHz / 16-bit / mono` PCM as it synthesizes (WebSocket streaming synthesis is also supported); speech rate adjustment and resumable transfer are not supported. ASR returns the whole segment as `{text, duration_ms}` with no intermediate results.
- **Credential selection order** (`deepseek_speech.dart`; Bridge capability probing is cached per connection for 2 minutes):
  1. **DeepSeek account sign-in** (the token resides only in the engine; goes through Bridge `POST /dsh-go/v1/speech` with capability name `speech`; on upstream rejection it falls back and reports `speech/sign-in-required`);
  2. **DeepSeek API Key in App settings** (direct to `api.deepseek.com`);
  3. **Host-configured key** (resolved via Bridge `DEEPSEEK_API_KEY`);
  4. If none are available, prompt the user to sign in or enter a key.

## 2. Read-aloud and voice call invariants

- **Single active read-aloud (`read_aloud.dart`)**: only one reply is read at a time; sending a new message, switching conversations, or entering a call stops it immediately. Before sending to TTS, `speakable()` strips code blocks, tables, images, and URLs (and enables server-side `filter_markdown`). The first chunk is sent at the first sentence end with ≥8 characters (to reduce first-character latency), then roughly 120 characters per chunk (≤300 characters), with at most 2 chunks prefetched.
- **Voice calls**: reuse energy-based endpointing (`quick`/`normal`/`patient`) and playback level (`playLevel`) to support barge-in ducking; listening progress is not estimated by wall clock.

## 3. On-device streaming recognition backend (Android Sherpa-ONNX)

- **Provider contracts**:
  - `streamingAsrModelProvider`: manages `download/cancel/delete/refresh`; before deleting a model, the PCM bypass and recognizer must be stopped and the download's disk write must finish.
  - `streamingAsrManifestProvider`: supports switching download sources, but strictly verifies a fixed SHA-256.
  - `streamingAsrProvider`: runs inference in a long-lived Dart isolate; `StreamingAsrPartial` is the hypothesis for the current segment; after `StreamingAsrFinal` the stream is reset automatically (endpoint silence 1.0s, max 110s per segment).
  - `streamingPcmCaptureProvider`: only enables the PCM bypass; it does not independently seize the microphone or permissions.
- **Native channels (`dsh/voice` + `dsh/voice/events`)**:
  - `streamingPcm({source: 'call'|'dictation', pcmSession})` starts / `{pcmSession}` stops; events emit `{type: 'pcm', bytes: Uint8List(640), rate: 16000, source, pcmSession}` (on 48/44.1 kHz device fallback, continuously resampled to 16 kHz / 20 ms).
  - `voicePlatformEvents` shares a single native subscription; PCM push is off by default; queued frames are dropped outright after deactivation/mute/retirement of an old session.
  - **Model and runtime**: `sherpa-onnx-streaming-zipformer-bilingual-zh-en-2023-02-20` (Apache-2.0, installs only 3 int8 ONNX + tokens), sharing a single ORT library with the App.

## Minimal verification commands

```bash
(cd app && flutter test test/speech/ test/voice/)
node --test runtime/tests/*speech*.test.mjs
```
