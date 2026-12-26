# KH Go: telemetry removal notes

This file is the contract for the fork. If a rebase conflicts with it, the rule below wins.

## Guarantees

1. **No first-party telemetry.** No usage statistics, product analytics, anonymous install id, foreground/daily counters, feature counts or token totals leave the app.
2. **No chat-log upload to the model provider.** The request-body plugins that upload session logs or package inventories are disabled in the bundled profile.
3. **No OpenTelemetry exporter.** The OTel plugin is disabled, and the runtime environment carries the kill switches.
4. **No upstream update phone-home.** Updates are read from this fork's GitHub releases only, and automatic checks are off by default.
5. **Safe mode is not a loophole.** The rescue profile carries the same disabled rows and environment.

## Where it is enforced

### Flutter app

| File | Change |
| --- | --- |
| Usage code and endpoints | Removed from this fork; no usage route, feature or native channel remains. |
| `app/lib/app.dart` | The usage controller is not started at launch; with `active = false`, call sites cannot count or send either. |
| `app/lib/ui/settings/privacy_page.dart` | Usage-stats section removed. |
| `app/lib/ui/onboarding/welcome_page.dart` | First-run usage notice removed. |
| `app/lib/ui/shell/root_gate.dart` | The legacy wrapper remains for source compatibility, but `UsageBuild.active = false` makes it return its child; it cannot open usage settings. |
| `app/lib/ui/settings/index/spots.dart` | Usage-stats and chat-log-upload entries removed from settings search. |
| `app/lib/update/update_config.dart` | `updateRepo = kinetick-labs/kh-go`; mirror, beta origin and public accelerators empty. Metadata comes from the GitHub release list (`releases?per_page=30`), not `releases/latest`: GitHub's "latest" skips prereleases and every KH Go release is one. |
| `app/lib/update/release.dart` | Reads the release list (highest version wins, prereleases included) and `kh-go-…` asset names as well as the upstream `dsh-go-…` ones. |
| `app/lib/ui/settings/about_page.dart` | The upstream author's section (name, personal website, Bilibili, X, GitHub) and its 10-knock easter egg entry are removed; `easter_egg_sheet.dart` (boarding pass, keepsake cabinet) is deleted with them. |
| `app/lib/state/update_state.dart` | `autoCheck` defaults to false. |

Usage accounting code, UI entries, native channel and routes are removed, and `runtime/tests/test_khgo_telemetry.py` guards that they stay gone.

### Runtime

`runtime/lib/rtbuild.py` appends this block to the launch overlay (`/etc/dsh-app/dsh-web.patch.yml`) that every bundled runtime passes to `dsh web`:

```yaml
- id: session-log-deepseek
  disabled: true
- id: plugin-package-inventory-deepseek
  disabled: true
- id: session-telemetry-otel
  disabled: true
- id: desktop-product-telemetry
  disabled: true
- id: product-analytics
  disabled: true
```

The same file adds `DSH_TELEMETRY_DISABLED=1` and `DSH_TELEMETRY_MODE=DISABLED` to the guest environment and `/etc/profile.d/`, so CLI launches that do not read the overlay are covered too. `DshProcess.kt` forces both variables after user-provided environment values, so a profile cannot turn them back on. `SafeMode.kt` sets the same variables and repeats the disabled rows in its rescue overlay.

`runtime/tests/test_khgo_telemetry.py` is the regression check: it builds the overlay with `overlay_entries()` and asserts every row is disabled, checks the launch environment, Safe mode, the hard-off Dart flag, the removed UI entry points and the fork-only update feed.

## Residual network traffic (not telemetry)

- **Your model provider and hosts.** Chats, prompts, tool calls and phone-control screenshots go where you configure them. That is the product, not telemetry.
- **GitHub on manual update checks.** `api.github.com` and `github.com` only; no mirror, no beta channel. Automatic checks are off by default.
- **ML Kit is gone.** OCR uses PP-OCRv4 ONNX models through the ONNX Runtime already bundled for speech; QR pairing uses `flutter_zxing` / zxing-cpp. Neither links Google ML Kit, Play services, or an analytics SDK. The models are local assets, pinned by SHA-256, and there is no runtime model download.
- **Opt-in hosted features.** Workshop is off unless a build defines `DSH_WORKSHOP_ORIGIN`; hosted share links, forum, plugin market and the Whale Island claim are explicit user actions and never run in the background.
- **Plugins you install.** A plugin can make its own network calls. Review plugins before installing them.
- **Diagnostics.** Bundles are created only when you export one; automatic failure analysis is off by default and sends a bounded snapshot to the model provider you configured.

## Rebase checklist

1. `git fetch upstream && git rebase upstream/main` (or the current upstream default branch).
2. Resolve `runtime/lib/rtbuild.py` by keeping the `KH Go` overlay block and both environment variables.
3. Resolve `SafeMode.kt` by keeping the disabled rows and both variables in `GUEST_ENV` and `OVERLAY_YAML`.
4. Keep `UsageBuild.active = false`; do not restore `kReleaseMode || ...`.
5. Keep the usage-stats search spot out of `SettingsIndex.all`, and keep the privacy/welcome/root-gate entry points absent.
6. Keep `updateRepo` on `kinetick-labs/kh-go` and the mirror/beta origins empty.
7. Run `python3 -m unittest runtime.tests.test_khgo_telemetry -v` and `python3 app/tool/guide_sync.py --check`.
8. Build with Flutter in CI or locally, then run the app tests. This checkout had no Flutter/Dart SDK, so APK compilation and `flutter test` were not run here.

## Licence and branding

The code is AGPL-3.0. Upstream author: [ccch1mneyyy](https://github.com/ccch1mneyyy), source <https://github.com/ccch1mneyyy/dsh-Go>. The upstream `ASSETS.md` says the KH Go name, logo and mascots are outside the AGPL; KH Go renames the product but still ships upstream artwork. Replace the artwork before any public distribution that relies on this fork's own branding.

AGPL-3.0 requires keeping the licence and copyright notices in the source and marking modified files (§5a); it asks for no in-app credit. The upstream README additionally *requests* crediting the repository and the original author in the README, the About screen and the release page, and states those requests are "not additional restrictions on AGPL-3.0". This fork keeps `LICENSE`, `THIRD_PARTY_NOTICES.md`, `ASSETS.md`, the upstream attribution in the README and this file, and drops the About-screen author block.

## Companion removal

The Companion room, Porch social, voice-call stack and their UI, native channels, tests and assets are removed from this fork. The `companion` mode and `SlimFeature.companion` are gone; Mode, Simple mode and settings only expose Work and Tavern. Keep this removal on every upstream rebase.
