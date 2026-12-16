# iOS Native Channel Verification

Flutter's `MethodChannel` can still compile even if iOS has not registered a channel with the same name. Of the 56 `dsh/*` channels declared directly in `app/lib`, 36 are registered on iOS or explicitly provide empty event streams; the remaining 20 are categorized by source below. `tooling/ios/test-channel-contract.py` automatically verifies that voice methods match the iOS dispatcher and requires any new shared channel to be registered on iOS or explicitly documented in the table below and in the script's exception set.

The table records cases with no same-named iOS channel according to the source call paths:

| Channel | Current iOS path | Follow-up work |
| --- | --- | --- |
| `dsh/companion_maps` | The map handoff in this release is only wired for Android; when the channel is missing on iOS, it honestly shows as unavailable, existing records can still be viewed and their addresses copied, and it does not claim the map has been opened | iOS map handoff needs separate implementation |
| `dsh/companion_reminders` | Companion Cottage local reminders are only wired to Android exact alarms; on iOS, when the call fails, the reminder honestly shows 'Not set yet' | iOS local reminders need separate implementation using UNUserNotificationCenter |
| `dsh/companion_embeddings` | Companion Cottage local semantic search is only wired for Android (the small ONNX model is downloaded on demand); on iOS, when the call fails, it falls back to keyword search | iOS local vectors need separate implementation using Core ML |
| `dsh/companion/always_on` | Companion always-on (foreground service keep-alive) is only wired for Android; on iOS, when the call reports a missing channel, it is treated as not enabled | iOS has no corresponding always-on mechanism; not porting for now |
| `dsh/companion` | Companion 'she will keep an eye on your notifications' is only wired for Android (NotificationListenerService); on iOS the entry is not shown, and when the call reports a missing channel it is treated as not enabled | iOS does not allow reading notifications from other apps; not porting |
| `dsh/companion_screen/state` | Screen-state events for companion screen watching are only wired for Android (reusing phone control); on iOS always-on will not be enabled, and the observer never subscribes to this event stream | iOS does not provide an equivalent capability; not porting for now |
| `dsh/attachment-files` | OHOS-specific attachment interface | No need to port; iOS uses its own file entry point |
| `dsh/authorized-workspaces` | OHOS phone folder authorization (system directory selection and persistent authorization); the Dart side is not yet wired to the UI | No need to port; iOS working-directory authorization uses its own path |
| `dsh/dynamic_color` | Falls back to preset colors when missing | Wallpaper color extraction not implemented |
| `dsh/media_video` | Native decoding/texture is missing; the page explicitly states that playback in the app is not possible, and retains save-to-album and open-externally | **iOS video preview still needs implementation** |
| `dsh/paste` | OHOS only (`PasteReader.ohos`): system paste button; other platforms use the Flutter clipboard | No need to port |
| `dsh/phone/preview` | Android background preview stream | iOS background preview capability is not aligned |
| `dsh/phone/trace` | Export of per-step timing for phone control, only in Android developer options | iOS does not have the same native phone control; not porting for now |
| `dsh/phone/settings_observing` | Android-only polling lease: `phoneSettingsObservingProvider` returns unless the platform is Android, so iOS never invokes this channel | No need to port |
| `dsh/phone/operator` | Phone quick mode is only wired for Android; `app.dart` mounts the bridge only when `Platform.isAndroid`, and the iOS directory does not publish `task` | Not porting this round; no need to register a placeholder channel |
| `dsh/picture_shortcut` | Returns 'not supported' when missing | iOS shortcuts use a different entry point |
| `dsh/secrets` | iOS uses Keychain's FlutterSecureStorage | No need to port the OHOS secret interface |
| `dsh/streaming_asr` | OHOS only (`operatingSystemProvider == 'ohos'`): system streaming recognition for real-time subtitles; iOS uses `dsh/voice` and models | No need to port |
| `dsh/update` | Android in-app installer | The iOS update entry needs separate design and cannot reuse APK installation |
| `dsh/web-files` | Only Android WebView explicitly connects this picker | Verify the actual iOS WebKit file upload behavior |

The **methods** of same-named channels also need checking: `saveVideoFile` in `dsh/media` has been supplemented as an iOS photo library write (compilation and static contract verified; the actual photo library write has not been done yet); `streamingPcm` in `dsh/voice` still lacks native iOS real-time PCM frames (the caller falls back to the original recognition method after capture fails); `configureCompanion` and `reloadPack` in `dsh/pet_overlay` have no corresponding handling in iOS pet picture-in-picture yet, so iOS settings no longer provide the web companion floating-rendering option, and the controller will not start that route. The in-app companion page is not subject to this restriction. `dsh/notify/actions` is registered on iOS as an empty event stream and is not a missing channel.

This list only proves channel registration and static call relationships; it does not prove microphone, playback, background, or WebKit behavior on real devices. If new shared UI features call native channels, verify iOS registration, the return type of each method, and the real-device path.

## Verification Scope for Kernel Specialization and Guest

When the shared kernel is upgraded, every exact replacement by `specialize-runtime.py` for images, HOME, diagnostic copy, activity clock, and guest input must be re-matched. `guest-runtime-fixture.py` reads the version from the combined configuration and requires that the independently prefixed `target-report.json` comes from the actual patching process. `guest-tests/runtime.test.mjs` uses the current kernel's tool registry, SessionData, and SessionStore to execute the existing assertions for approval, single-use tickets, pause/resume, Node Worker, and filesystem behavior; Linux channels are replaced by recorded boundaries, so passing does not prove that iSH has executed commands.

`guest-tests/attachment-home.test.mjs` uses the real specialized attachment storage and real disk I/O, covering new and existing default HOME, retry after sync failure, and the existing boundaries for custom, mismatched, and non-canonical HOME. It does not execute ImageIO or the native publishing owner. Image encoding/decoding, iSH, container authorization, and process recovery still require the Apple build and simulator path in `ios-guest.yml`, and must be verified on a real device.
