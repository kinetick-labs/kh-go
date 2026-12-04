# KH Go

KH Go is the **telemetry-free fork of [DSH Go](https://github.com/ccch1mneyyy/dsh-Go)** — a mobile client for DeepSeek Harness. It keeps the local runtime, remote hosts, phone control, plugins, voice and companion features, and removes the upstream product telemetry.

> Unofficial fork. Not affiliated with DeepSeek or the DSH Go author. The upstream client is AGPL-3.0; this fork stays under the same licence.

## What is different

- **No usage statistics.** The Dart usage-stats reporting is hard-disabled (`UsageBuild.active = false`), its settings and onboarding entry points are removed, and the usage controller is never started at launch. No install id, foreground counts, feature counts, token totals or daily activity are sent to `go.dshtui.com`.
- **No chat-log upload.** The bundled runtime disables `session-log-deepseek` and `plugin-package-inventory-deepseek` by id in the launch overlay passed to `dsh web`.
- **No OpenTelemetry exporter.** `session-telemetry-otel` is disabled, and the runtime starts with `DSH_TELEMETRY_DISABLED=1` and `DSH_TELEMETRY_MODE=DISABLED`. Safe mode uses the same switches.
- **Updates point at this fork.** The update feed is `kinetick-labs/kh-go`; upstream mirrors, the beta channel and public accelerators are disabled. Automatic update checks are off by default.
- **No product-analytics SDKs.** No Firebase, Crashlytics, Sentry, PostHog, Mixpanel, Amplitude, Segment, Datadog or ad SDK is present in the Dart or Gradle dependency set.

The local runtime still connects to the model provider and hosts **you** configure. Text recognition and QR pairing run entirely on-device with PP-OCRv4 ONNX models and zxing-cpp; no Google ML Kit or Play services are linked. See [KH-GO.md](KH-GO.md) for the exact boundary.

## Install

There is no public KH Go release yet. Build the APK from source:

```sh
cd app
flutter pub get
flutter build apk --release
```

Release builds need the runtime bundle produced by `runtime/build-runtime.sh` and a signing key; see [docs/release.md](docs/release.md). A debug build is enough to try the fork.

## Develop

The upstream project layout is unchanged:

- `app/` — Flutter client (Dart package `dsh_app`, Android application id `com.kineticklabs.khgo`)
- `runtime/` — Linux runtime, profile overlays and patches
- `packages/` — Dart client and remote packages
- `docs/` — architecture, release and user guide

Read [KH-GO.md](KH-GO.md) before rebasing on upstream: it lists the files that carry the no-telemetry guarantee and the regression test that enforces them.

## Licence and credits

KH Go is distributed under **AGPL-3.0**, like DSH Go. Upstream source: <https://github.com/ccch1mneyyy/dsh-Go>. Upstream author: [ccch1mneyyy](https://github.com/ccch1mneyyy). Brand artwork and third-party notices remain subject to their upstream terms ([ASSETS.md](ASSETS.md), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).
