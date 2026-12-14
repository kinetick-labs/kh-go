# HarmonyOS Local Runtime Overview

The HarmonyOS version and the Android version share the same Flutter/Dart UI and protocol; the host is ArkTS (`app/ohos/`), the local engine runs as an in-process Node 24.22.1 (`--jitless`) (`runtime/ohos/`), phone control is replaced by system operations (`app/ohos/entry/src/main/ets/phone/`), and an optional Linux environment is supported (TinyEMU guest, `runtime/ohos/linux/`). For user-facing differences, see `docs/guide/harmony/`.

## Architecture Overview

```mermaid
flowchart TD
  Flutter["Flutter protocol and shared UI"] --> Ark["ArkTS host and MethodChannel"]
  Flutter --> Remote["remote host (SSH / Relay / WebRTC)"]
  Ark --> Installer["per-file verified installation of single-archive runtime.zip"]
  Installer --> Tree["app-private runtime tree"]
  Ark --> Lazy["NativeHost lazy dynamic load on first use"]
  Lazy --> Host["libdsh_host.so (Ark N-API)"]
  Host -->|"C ABI dsh_node_start / stop"| Node["libnode.so (independent engine thread)"]
  Tree --> Node
  Node --> Services["DSH / Virtual Process / Publication / Lifecycle / Capabilities"]
  Services -->|"loopback authenticated HTTP / WS"| Flutter
```

- **Build and gates**: For build and installation steps, see [`app/ohos/README.md`](../../../app/ohos/README.md); for strict ArkTS compilation, use `tooling/ohos/check-arkts.sh`; for the full gate suite, use `tooling/ohos/run-gates.sh` ([`GATES.zh.md`](../../../tooling/ohos/GATES.zh.md)).
- **Engine patch principles**: `runtime/patches/series` defines the sole ordering; `targetSets.ohos` in `pins.json` stacks `ohos-*` overlay patches after the Android common chain; Android runtime bytes and behavior must not be changed.
- **Capability boundaries**: The HarmonyOS version does not provide accessibility phone control, floating desktop pet/floating bar outside the app, direct approval from the notification bar, in-app self-update, or local pnpm plugin installation (bundled plugins can be started/stopped, or managed by connecting to a computer).

## Documentation navigation (full index for this directory)

| Document | Content |
|---|---|
| [runtime-architecture.md](runtime-architecture.md) | In-process Node host contract, N-API symbol isolation, HAP native libraries and single-archive `runtime.zip`, fixed directory layout, managed skill installation, capability manifest (`/dsh-go/v1/runtime-capabilities`), foreground/background lifecycle recovery, and plugin installation rejection |
| [platform-channels.md](platform-channels.md) | All ArkTS MethodChannel / EventChannel contracts: network, app and deep links, file/album/PDF/attachment/WebView file selection, native plugin files and media, notifications, HMS sharing, performance and diagnostics, keyboard geometry, video playback, image shortcuts, and partner desktop cards |
| [voice-and-speech.md](voice-and-speech.md) | Voice dictation and recording (`dsh/voice`), read-aloud and call PCM playback (`dsh/speech`), call capture and energy-based endpointing, system offline real-time subtitles (`dsh/streaming_asr`) |
| [speech-pcm.md](speech-pcm.md) | Low-level contract of the native PCM backend for read-aloud (input validated by `runtime/tests/ohos/pcm-stream-native.py`; keep as-is) |
| [first-device.md](first-device.md) | Hands-on guide from signing on Linux and sideloading HAP to HarmonyOS devices to animation/log collection |
| [distribution-builds.md](distribution-builds.md) | Signing materials and restricted-permission trimming for debug, designated-device release (`device`), and store build (`store`) |
| [device-validation.md](device-validation.md) | Real-device validation checklist, build gates, and release record format |
