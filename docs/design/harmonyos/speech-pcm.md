# OH Read-Aloud PCM Backend (1213)

This candidate adds `OhosPcmStream`, called by the `dsh/speech` MethodChannel adapter in 1214.
The interface comes from the Android `speech/PcmStream.kt`, `speech/SpeechPlugin.kt`, and Dart `app/lib/speech/speech_audio.dart` in fixed reference `dd130b31061e305cd9c06e103c3e5210fee1922f`.
The product patch is still based on a836880; the Android or Dart files from the new main have not been ported in.

**Full read-aloud is `BLOCKED_SOURCE_BASELINE`.** The Dart in the fixed reference first prefetches/synthesizes,
and calls `open` only after the first PCM arrives. Adding only this backend cannot guarantee playability before payment; in a later approved new baseline,
the real synthesis call must be wired after a successful precheck. The backend host passing does not mean this Dart chain is connected.

## Capability and Protocol Boundaries

| Item | Behavior of This Candidate |
| --- | --- |
| Audio | 24,000 Hz, mono, PCM16 little-endian, RAW; other rates return false before a player is allocated |
| Read-aloud | `call=false, levels=false`; voice call and level callbacks timed to actual playback progress are both not implemented, and the relevant open returns false |
| open | returns true only after actual create, format verification, event registration, independent focus mode, start, and a second verification of format and running state |
| write | fully accepts one chunk, copies its bytes, and returns the application queue length; returns -1 for an old stream, after end, or after failure |
| waiting | number of application queue bytes not yet handed to AudioRenderer; not the number of frames played, and does not include the platform-internal queue |
| Queue limit | fixed at 2 MiB; if a chunk cannot be fully accepted, it is not accepted, and termination also emits the existing play:error |
| end | input ends; an even short tail is zero-padded to fill the last platform callback; an odd tail byte reports error; an empty stream can be done |
| stop | immediately closes data admission, requests pause, flush, then stop according to state; waits for in-flight operations and actual release; on failure retains physical occupancy |
| duck | sets the stream volume to 0.25 / 1.0 in order; system-forced duck/unduck is handled by the system and does not override manual volume |

A single 2 MiB chunk in this format is about 43.7 seconds. BridgeDeepSeekSpeech may deliver an entire PCM segment at once,
so it cannot be claimed that all chunks acceptable to Android are compatible. Subsequent Dart wiring should split input into blocks of no more than
64 KiB and honor the existing 144,000-byte backpressure; that is not a Dart change already performed by this patch.

`open=true` proves that this precheck has created and started an AudioRenderer with the specified format. It does not prove that it will not later
have focus taken away by the system, does not guarantee user volume, external devices, or acoustic perception, and does not guarantee that every subsequent write/drain succeeds.
Later loss of focus, queue overflow, or platform failure must cause Dart to stop the remaining synthesis through the existing terminal event; it must not merely throw
a PlatformException that Dart `_invoke` converts to null.

## Callback, EOF, and Completion Order

Uses `writeData`, which can return VALID/INVALID starting with API 12, and does not call the deprecated `write()` from API 11.
The platform consumes the entire buffer corresponding to VALID, so when input is temporarily insufficient it returns INVALID and does not advance the queue.
Each input chunk can be partially consumed by multiple callbacks, and PCM samples can span odd-length transport chunks.
Only the last block after end may be shorter than the callback length; the remaining bytes are explicitly zeroed, and VALID is then returned.

`writeData` only handles bounded memory and state, does not call AudioRenderer APIs, does not emit MethodChannel events, does not perform I/O,
and does not retain the ArrayBuffer passed in by the platform. The start event is scheduled only on the first payload; an empty start during precheck does not report start.
After the first start has been delivered, ordinary VALID callbacks do not create additional control timers. There is no application-level PCM polling timer.

After the last VALID callback returns, native still needs to enqueue the buffer. The candidate waits for the next empty callback and then schedules an independent event-loop task;
outside the callback it cancels the write subscription and calls drain; after drain succeeds and it is still the current stream, done is emitted only after stop/release completes.
This makes done wait for the platform-reported buffer exhaustion, rather than only for the application queue to become empty; it has not yet proven that the speaker has finished playing the tail.
A drain failure reports error. Before official enablement, it still needs to pass the target-device completion acceptance described below.

The official OpenHarmony reference implementation has two relevant orders:

1. `napi_audio_renderer_write_data_callback.cpp`'s `OnWriteData` serializes callbacks with a mutex,
   and waits for the JS callback to return before `Enqueue`;
2. `renderer_in_client.cpp`'s `WriteCallbackFunc` first processes the previous `cbBufferQueue_`, then requests the next batch of data.

Reference source snapshots and SHA are stored in the deliverable `speech-native/api-source/sources.json`.
They are official public implementation references read on 2026-11-14, **not binaries verified as the user device's API 26 implementation**.
The host fixture deliberately delays submission of the last block and releases it only on the next callback, verifying that the candidate does not call drain prematurely.
The final target SDK and real device still need to verify service behavior, short-sentence tail, no-data callback, focus, and stop latency.

## Lifecycle and Errors

Each object handles only one stream lifecycle; opening again after close returns false. Concurrent opens are protected by a module-level physical lease;
when release of an old stream across Flutter engines fails, no new stream may quietly obtain a second player.
Failed resources remain in the old object; a subsequent stop or the retirement retry of a new object can retry release; a successful release executes only once.
At most one terminal is emitted for the same stream, even if release is retried, the platform delivers a late callback, or a listener throws.

Backgrounding, stream switching, and unmounting are handled by the upper layer revoking current first, then calling stop. current is used to restrict start/write admission;
terminal does not disappear in the backend because current=false, and the upper layer filters and forwards according to the engine and stream objects still associated.
PAUSE/STOP/MUTE of audioInterrupt terminate read-aloud, and RESUME does not automatically restart; if the platform sends PAUSED/STOPPED
state before the interrupt, it also finishes as stopped and does not stop an already stopped renderer again.

stop first prohibits new data, and also requests pause first when an existing drain has not yet completed; after confirming pause, flush discards the old tail, then stop,
and finally waits for drain/volume operations to settle and release. The official client's stop internally drains first on the normal output path,
so user interruption cannot call only stop. Natural done does not go through abort flush, avoiding dropping the tail that should still play.
The platform may serialize drain/pause internally; the host only proves the request and wait order, and does not claim that the device is immediately muted or that there is a fixed stop latency.
If a native call does not settle, the candidate will not falsely report released or let a second player seize the lease. stop failure but release success also reports error;
release failure must not clear the lease. It does not use a mere timeout, generation, or forcibly discarding the object to impersonate native release.

## Host Verification and Not-Run Scope

The official gate `pcm-stream-native` has been registered in `tooling/ohos/run-gates.py`, with the command:

```sh
python3 -I -B runtime/tests/ohos/pcm-stream-native.py \
  --node /absolute/path/to/node \
  --typescript-prefix /absolute/path/to/pinned-typescript-5.9.3-prefix \
  --out /absolute/path/to/fresh-output
```

Executes the real ETS method body, with AudioRenderer, focus events, and control timers as explicit boundary fixtures; both plain and jitless are executed.
In addition, the three ETS files are copied byte-for-byte as `.ts`, and checked with TypeScript 5.9.3 strict against minimal type fixtures for public methods.
This check **is not ArkTS compilation and is not official SDK type checking**. The report records each input SHA, complete command, raw log,
mode counts, and source consistency before and after this run.

Not run: the user's actual HarmonyOS SDK ArkTS compilation/HAP, real AudioRenderer service, phone acoustic playback,
Bluetooth/wired headset switching, incoming call/other app focus preemption, real Dart pre-payment precheck, end-to-end paid synthesis.
This candidate does not modify Android, Dart UI, protected Node/direct runtime, and does not enable voice calling.

The official low-power guide explicitly states that AUDIOBOOK can use a larger system buffer, and that the app finishing writing does not mean actual playback has finished.
The next callback in this candidate is only a native submission/processing-path barrier; internal Write errors cannot be ruled out by this barrier alone.
done still depends on the platform drain completion contract. The public server path converts `stream_->Drain`'s
`OPERATION_DRAINED` into a `DRAIN_STREAM` notification; among them, the PA callback sends this notification first and then saves success,
while the HPAE path continues to delegate to the downstream manager. The chain that has been read is insufficient to prove complete successful consumption by the sink/offload,
and it cannot be used to assert that the user's target device will necessarily truncate. The public source and target-device implementation have not yet been confirmed identical; completion/frame loss/wireless latency
cannot be concluded from this host fixture; device acceptance must observe both the last audio sample and the terminal event, and if necessary combine with
API19+'s getAudioTimestampInfo. getBufferSizeSync is a reasonable minimum buffer size and does not guarantee that all subsequent
callbacks are the same size; the candidate hard-limits callbacks to 64 KiB and reports an explicit error when exceeded, rather than pretending to support that output configuration.

Primary official API sources:

- [AudioRenderer API](https://developer.huawei.com/consumer/en/doc/harmonyos-references/arkts-apis-audio-audiorenderer/)
- [AudioRenderer data callback rules](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/using-audiorenderer-for-playback/)
- [AudioRendererWriteDataCallback](https://developer.huawei.com/consumer/en/doc/harmonyos-references/arkts-apis-audio-t/)
- [AudioRendererOptions/Info](https://developer.huawei.com/consumer/en/doc/harmonyos-references/arkts-apis-audio-i/)
- [Audio usage and focus](https://developer.huawei.com/consumer/en/doc/best-practices/bpta-audio-focus-management/)
- [Low-power playback and actual playback progress](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/power-saving-for-playback/)
