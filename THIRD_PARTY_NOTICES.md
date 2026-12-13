# Third-Party Notices

This file centrally lists third-party code and assets that dsh-go has copied or adapted into the source code, as well as fonts, native libraries, and Linux runtime components distributed with the App. Source file headers use `SPDX-FileCopyrightText` / `SPDX-License-Identifier` to mark copyright and license, and point to this file; see each entry for the derivation relationship of each project.

- The 'Settings › Open Source Licenses' page in the App distributes the same notices with the APK (`app/lib/ui/common/third_party_licenses.dart`; fonts are in `app/lib/ui/settings/font_licenses.dart`).
- Dart / Flutter dependencies should be checked against `app/pubspec.lock` (and the lock files of local packages) for direct and transitive dependencies; Flutter collects licenses from the package root `LICENSE` and displays them on the licenses page. They are not repeated package by package here; before release, the license assets of the actual APK must still be verified, and it cannot be assumed that they are included based solely on dependency declarations.
- For the full license texts, see 'Full License Texts' at the end.
- This project's own license is in `LICENSE` (AGPL-3.0); brand marks and mascot artwork are not third-party and are not within the scope of the AGPL grant, see `ASSETS.md`.

## I. Code Copied or Adapted into the Source Code

### Phase (MIT, author-authorized)

| Item | Content |
|---|---|
| Project | Phase, https://github.com/CikeSeven/phase (based on commit `c209f6f`) |
| Copyright holder | Copyright (c) 2026 CikeSeven |
| License | MIT: the author authorizes this project to use it under the MIT License |
| Purpose | Phone control: accessibility screen reading and operation, control overlay, and the privileged virtual display for 'Do Not Disturb mode' |

The upstream path prefix is `android/app/src/main/kotlin/app/xiangyue/phase/`; this repository's path prefix is `app/android/app/src/main/kotlin/io/github/ccch1mneyyy/dsh_app/phone/`.

| This repository file | Upstream source |
|---|---|
| `a11y/Actuator.kt` | `accessibility/AccessibilityDriver.kt`, `vision/VisualDriver.kt` |
| `a11y/ControlOverlay.kt` | `accessibility/TaskOverlay.kt` |
| `a11y/MainScreenDriver.kt` | `accessibility/AccessibilityDriver.kt` |
| `a11y/PhoneA11yService.kt` | `accessibility/PhaseAccessibilityService.kt` |
| `a11y/ScreenShooter.kt` | `vision/VisualDriver.kt` |
| `background/PrivilegedDisplayCore.kt` | `shizuku/ShizukuDeviceService.kt`, `DisplayTextConnection.kt`, `DisplayTextInput.kt` |
| `background/PrivilegedDisplayEntry.kt` | `shizuku/ShizukuDeviceService.kt` |
| `background/PrivilegedProtocol.kt` | failure reason code set |
| `background/ShizukuStarter.kt` | `shizuku/ShizukuConnection.kt` |
| `app/android/app/src/main/res/xml/phone_accessibility_service.xml` | `accessibility_service.xml` |
| `a11y/ImageObservation.kt` | Phase's visual observation and screenshot path |
| `app/android/app/src/main/res/xml-v33/phone_accessibility_service.xml` | `accessibility_service.xml` (API 33 variant) |

Original declaration text:

```text
Portions of the phone control feature are derived from Phase
(https://github.com/CikeSeven/phase), Copyright (c) 2026 CikeSeven,
used under the MIT License with the author's permission.
```

### go.chimneys.ai homepage (formerly go.dshtui.com, delivered by the author for use)

| Item | Content |
|---|---|
| Work | DSH Go showcase website: HTML, CSS, JavaScript, content checks and release scripts, eight feature showcase images |
| Author | ClayGao233 / Caiyunshi Shaobing (https://github.com/ClayGao233, https://space.bilibili.com/28879571) |
| License | Delivered by the author to this project for go.dshtui.com; the delivery package has no license statement and is not covered by this repository's AGPL-3.0 license |
| Purpose | Homepage of `https://go.chimneys.ai/` |

Repository location: `site/home/`. Changes from the delivered version: product name uniformly written as 'DSH Go'; filled in author, download, repository, contributor, and share metadata (`dist/site-config.js`); added page CSP, download QR code, a second download link, and Star count (`dist/index.html`, `dist/author-ui.js`, end of `dist/refinements.css`); normalized line endings; unpublished working files (author notes, backup scripts, unused images) were not included. Feature showcase images are based on DSH Go interface screenshots and contain DSH Go brand graphics and the whale-girl character (see `ASSETS.md`). The author's 'web development' credit is retained at the bottom of the page.

### PiPilot (MIT)

| Item | Content |
|---|---|
| Project | PiPilot, https://github.com/CikeSeven/pi_pilot |
| Copyright holder | Copyright (c) 2026 CikeSeven |
| License | MIT |
| Purpose | Structure and partial implementation of the chat interface, common components, drawer shell, and theme |

All are under `app/lib/ui/`:

- `chat/`: `chat_header.dart`, `chat_list.dart`, `chat_screen.dart`, `composer.dart`, `model_sheet.dart`
- `chat/render/`: `ansi_text.dart`, `code_block.dart`, `diff_view.dart`, `markdown_body.dart`
- `chat/widgets/`: `approval_card.dart`, `assistant_message.dart`, `question_card.dart`, `thinking_pill.dart`, `tool_row.dart`, `user_bubble.dart`
- `common/`: `app_sheet.dart`, `overscroll_forwarder.dart`, `sheet_navigator.dart`, `status_dot.dart`, `streaming_cursor.dart`, `tool_glyph.dart`
- `settings/`: `diagnostics_page.dart`, `settings_widgets.dart`
- `shell/`: `drawer_drag.dart`, `home_shell.dart`, `sessions_drawer.dart`
- `theme/`: `accent.dart`, `app_theme.dart`, `backdrop.dart`, `highlight_theme.dart`, `motion.dart`, `palette.dart`, `semantic_colors.dart`, `shapes.dart`, `squircle.dart`, `typography.dart`

### dartssh2 (MIT, modified)

- Source: dartssh2 4.1.0 (https://pub.dev/packages/dartssh2/versions/4.1.0), upstream https://github.com/vicajilau/dartssh2.
- Repository location: `packages/dartssh2/`; the original `LICENSE` in the package is retained, and Flutter collects licenses as for a local dependency.
- Local changes: added `zlib@openssh.com` compression enabled after authentication, an option to disable it, compression stream switching during renegotiation, and corresponding tests; cryptographic algorithms are not modified. See the package notes for source archive verification and maintenance instructions.

### DeepSeek Harness (MIT)

| Item | Content |
|---|---|
| Project | DeepSeek Harness, https://github.com/deepseek-ai/deepseek-harness |
| Copyright holder | Copyright (c) 2026 DeepSeek |
| License | MIT |
| Purpose | Ported several algorithms and graphics from the official client; the structure and behavior of some components reference its Web client |

| File in this repository | Upstream source | Purpose |
|---|---|---|
| `app/lib/ui/chat/secret_mask.dart` | `@deepseek-ai/dsh-client-ui-secret-mask` | Credential format, linear matching and masking; eye icon |
| `app/lib/ui/chat/widgets/artifact_card.dart` | `@deepseek-ai/dsh-client-ui-deliverables` (`PresentedFileCard`, `Deliverables`) | Deliverable file card |
| `app/lib/state/session_search.dart` | `@deepseek-ai/dsh-client-ui-workspace` (`deriveSearchResults`) | Conversation search result merging |
| `app/lib/ui/features/schedule_editor/cron.dart` | `@deepseek-ai/dsh-client-ui-schedule` (`task-cron.js`) | Cron parsing and Chinese description for scheduled tasks |
| `app/lib/ui/engine_settings/namespace_copy.dart` | Chinese copy for the official settings pages (`dsh-client-ui-settings-*`, `dsh-client-ui-chat`, `dsh-client-ui-conversation`, etc.) and package READMEs | Chinese copy for engine settings items |
| `app/lib/ui/common/think_glyph.dart` | `@deepseek-ai/dsh-web-frontend` (`IconThinkOutline`) | Thinking icon outline |
| `packages/dsh_client/lib/src/binary_response.dart` | `@deepseek-ai/dsh-client-connection` (`parseBinaryResponse`) | Binary result decoding |
| `packages/dsh_client/lib/src/deliverables.dart` | `@deepseek-ai/dsh-client-ui-deliverables` (`isPresentedData`, `isPresentedFile`, `presentedForClosing`) | Deliverable validation and per-turn selection |
| `runtime/patches/route-guard.diff` | `dsh-host-webserver` | Patch applied to DSH during runtime build |
| `runtime/bridge/dsh-go-bridge/PRESET-NOTICE.txt`, `cordis.patch.yml` (shared rows) | `presets/standard.patch.yml` of `@deepseek-ai/dsh-web-app@0.2.2-rc.1` | NOTICE and copy source for the standard toolset preset |

In addition, the structure and behavior of some components in the App reference the DeepSeek Harness Web client (MIT), including message actions, mentions, input-area dock, turn process, artifacts, workspace, terminal, and scheduled tasks, etc.; they are not listed file by file.

### DS Bot (Apache-2.0, modified)

| Item | Content |
|---|---|
| Project | DS Bot, https://github.com/Fei2411/DeepSeek-Bot (based on commit `1bebe82`) |
| Copyright holder | Copyright 2026 Fei2411 and the DS Bot contributors |
| License | Apache License 2.0 |
| Purpose | Normalization, validation, limits, summaries, selection rules, and chart ticks for interactive replies (dsh-ui); color scheme and default colors of the DS Bot client |

The following files have all been modified; starting from the second line, each file has a `Modified:...` note describing the changes:

| File in this repository | Upstream source |
|---|---|
| `app/lib/ui/chat/dsh_ui/dsh_ui_model.dart` | `ds-bot/src/shared/views.js` (`normalizeView`, validation and limits, `viewSummary`) |
| `app/lib/ui/chat/dsh_ui/dsh_ui_reply.dart` | `ds-bot/src/shared/views.js` (`validateOptions`) |
| `app/lib/ui/chat/dsh_ui/dsh_ui_chart.dart` | `ds-bot/src/client/widget-chart.js` (`niceTicks`, numeric axis, tooltip) |
| `app/test/chat/dsh_ui/dsh_ui_model_test.dart` | Test cases from `ds-bot/test/views.test.js` |
| `packages/dsh_client/lib/src/dsbot_api.dart` | `src/client/inks.js` (color table), `src/client/characters.js` (`fnv1a`, `defaultColor`) |
| `app/android/.../runtime/GuestSetup.kt` | `ds-bot/src/host/tools.js`, `prompt.js` (`show_view` description and prompt rules) |
| `app/lib/ui/bots/bot_mention.dart` | `ds-bot/src/shared/mentions.js` (mention rules such as 'everyone' and address detection) |

The original DS Bot NOTICE is attached at the end.

### ds-harness-remote (MIT)

| Item | Content |
|---|---|
| Project | ds-harness-remote, https://github.com/liguobao/ds-harness-remote |
| Copyright holder | Copyright (c) 2026 DSH Remote contributors |
| License | MIT (full text also in `packages/dsh_remote/LICENSE-ds-harness-remote`) |
| Purpose | Remote connection: protocol, framing, validation, encrypted channel, direct connection (WebRTC), and connection logic |
| Corresponding upstream version | `7e387df` (Host plugin 0.6.0); workspace upload protocol references `479b94341c0d0de63846f21d0fcca26997d158d1` (Host plugin 0.6.2); Control protocol, lease, and recovery behavior align with `77604776fbbc626caa9f95850bb3d5a3fd1248ba` (2026-11-22 main); the Dart port preserves local RPC no-replay semantics |
| Routing and transport additions | `7487b22b1412ff49baa55489b19bf40c1897e850`, adapted to Dart client call and fallback semantics; upstream samples for gateway discovery, read-only re-fetch, binary chunking, and message negotiation are shown in the table below |

All paths are relative to `packages/dsh_remote/`:

| File in this repository | Upstream source |
|---|---|
| `lib/src/server/server_api.dart` | `apps/android/src/services/api.ts` (`RemoteServerApi`, including `turnCredentials`), `docs/protocol.md`, `docs/plugin-integration.md` |
| `lib/src/server/gateway.dart`, `lib/src/account/gateway_cache.dart` | `packages/protocol/src/index.ts`, `packages/app-core/src/services/api.ts`, `packages/app-core/src/state/connection-actions.ts` (routing by Host, legacy-site compatibility, and invalidation) |
| `lib/src/account/remote_account.dart` | `apps/android/src/services/server-session-manager.ts`, `device-directory.ts`, `connection.ts`, `packages/plugin/src/cli.ts`; initial routing failure falls back within the same tunnel; Control recovery for a confirmed lease references the current `adaptive-transport.ts`, `server-connection.ts` |
| `lib/src/carrier/tunnel_carrier.dart` | `packages/client-core/src/remote-gateway.ts`; the allowlist comes from `packages/plugin/src/harness-remote-bridge.ts`, `terminal-policy.ts`; workspace upload protocol and filename validation reference `docs/protocol.md`, `packages/plugin/src/workspace-upload.ts`, `rpc-router.ts` (`479b943`); Dart rewrite observes the protocol's absolute limits, and specific path/version restrictions are subject to the host response |
| `lib/src/carrier/remote_endpoints.dart`, `lib/src/carrier/workspace_download.dart` | `packages/client-core/src/remote-gateway.ts`, `workspace-download.ts`, `packages/protocol/src/binary-workspace-read.ts` (endpoint classification, re-read, and binary workspace read) |
| `lib/src/crypto/noise_ik.dart` | `packages/crypto/src/noise.ts`, `packages/crypto/src/index.ts` (session encapsulation); the Noise IK state machine is implemented by this project itself, with the upstream author's permission |
| `lib/src/channel/secure_channel.dart` | `packages/plugin/src/client-secure-transport.ts`, `packages/plugin/src/server-connection.ts` |
| `lib/src/channel/rpc_client.dart` | `packages/client-core/src/index.ts` (`RemoteClientCore`) |
| `lib/src/protocol/control.dart` | `packages/protocol/src/index.ts` (envelope, validation, limits, negotiation, Relay data frame) |
| `lib/src/protocol/close_semantics.dart` | `packages/protocol/src/close-semantics.ts` (classified by code/reason) |
| `lib/src/transport/control_lease.dart` | `packages/webrtc/src/control-lease.ts` (authorization period, ticket rotation, timely confirmation; the Dart version limits concurrent lease renewal) |
| `lib/src/protocol/messages.dart` | `packages/protocol/src/index.ts` (`RemoteMessage`, `SecureMessageCodec`, RPC payload) |
| `lib/src/transport/relay_transport.dart` | `packages/webrtc/src/index.ts` (`RelayTransport`, including attach of the Relay data socket); after attach, sending `transport.selected`, direct-connection capability negotiation, and signaling send/receive come from `packages/webrtc/src/adaptive-transport.ts` |
| `lib/src/transport/webrtc_transport.dart` | `packages/webrtc/src/adaptive-transport.ts` (`negotiate`, `tryWebRtc`, ICE server acquisition and timeout), `packages/webrtc/src/rtc-data-channel.ts` (initiator, remote candidate cache, path-selection retry) |
| `lib/src/transport/rtc_chunking.dart` | `packages/webrtc/src/rtc-chunking.ts` (`RTCH` chunking, wire format byte-for-byte identical) |
| `lib/src/transport/peer_connection.dart` | `packages/webrtc/src/rtc-data-channel.ts` (`inspectSelectedPath`, LAN determination), `packages/webrtc/src/rtc-adapter.ts` (address range, `stunOnlyIceServers`, DataChannel name) |
| `lib/src/util/bytes.dart` | `packages/protocol/src/wire-json.ts` (reject duplicate fields), `packages/protocol/src/index.ts` (canonical Base64URL) |
| `test/fixtures/noise-ik.json` | `fixtures/crypto/v1/noise-ik.json` (copied verbatim) |
| `test/fixtures/protocol-v1/` | `fixtures/protocol/v1`; gateway, message negotiation, and binary samples come from `packages/protocol/fixtures/protocol/v1/{account/gateway-discovery,negotiation/secure-message-limit,workspace/binary-read}.json` (copied verbatim) |
| `tool/e2e/patch-webrtc.mjs` | No code copied: during E2E, rewrites upstream `apps/server/src/gateway.ts` to enable WebRTC negotiation and signaling forwarding according to the behavior of the hosted Server |

### Libraries.dev (MIT)

| Item | Content |
|---|---|
| Project | Libraries.dev, https://github.com/Jakubantalik/Libraries.dev (based on commit `387b049`) |
| Copyright holder | Copyright (c) 2026 Jakub Antalik |
| License | MIT (code only; the model files `Magnet.mfxl`, `VoicePosition.mfxl` governed by `LICENSE-MODEL.md`, and Pro content are not used) |
| Purpose | UI effects: thinking orb, border glow, voice glow, voice halo, robot avatar, etc., translated from the author's TypeScript / Swift / Metal source into Dart, Flutter shaders, and Kotlin; the color band at the screen edge during phone control is taken from the part of the color left at the screen edge (rim) and `WaveRim.lumps` in the Distortion waves (`packages/distortion-waves`) shader, and the superimposed edge-hugging bright line, outer glow, and orbiting light beam are taken from the stroke, bloom, and rotate of Border beam (`packages/border-beam`) |

Repository location: `app/lib/ui/fx/` (each file states its source on the first line) and the shaders under `app/shaders/fx/`; the screen-edge color band for phone control is in `app/android/app/src/main/kotlin/io/github/ccch1mneyyy/dsh_app/phone/a11y/EdgeBeam.kt`, `EdgeBeamModel.kt`, and the light beam beside the floating bar (Dynamic Island) is in `OverlayLook.kt` in the same directory (likewise stating its source on the first line).

The metallic shader `app/shaders/fx/metal_liquid.frag` is a GLSL translation of Paper Shaders `liquidMetal` (Apache-2.0, Paper Design, Inc., `@paper-design/shaders` 0.0.80) used by metal-fx, retained according to the original text of the metal-fx NOTICE:

```text
This product includes software developed by Paper Design, Inc.

  Paper Shaders (https://github.com/paper-design/shaders)
  Copyright (c) Paper Design, Inc.
  Licensed under the Apache License, Version 2.0
  http://www.apache.org/licenses/LICENSE-2.0

The liquid-metal material in app/shaders/fx/metal_liquid.frag is the
`liquidMetal` fragment stage of @paper-design/shaders 0.0.80, as used by
Libraries.dev metal-fx, translated to Flutter GLSL.
```Changes: switched to drawing with Flutter's CustomPainter / FragmentShader, default colors taken from the app theme color, follows 'Reduce Motion', audio level now uses the app's own captured data; the desktop-only mouse effect was not ported.

### DSHA (MIT)

| Item | Content |
|---|---|
| Project | DSHA, https://github.com/DSH-APP/DSHA |
| Copyright holder | Copyright (c) 2026 qiannianhuanxiang |
| License | MIT |
| Purpose | The `app_process` entry point for the Do Not Disturb mode privileged process |
| Files | `app/android/app/src/main/kotlin/io/github/ccch1mneyyy/dsh_app/phone/background/PrivilegedDisplayEntry.kt` |

### DSH-better-sidebar (MIT)

| Item | Content |
|---|---|
| Project | DSH-better-sidebar, https://github.com/omdsh-dev/DSH-better-sidebar (based on commit `6a73474`) |
| Copyright holder | Copyright (c) 2026 dsh-external |
| License | MIT |
| Purpose | The timeline's 'Chronicle': the approach of merging reports, task evolution, and discussions into a single timeline (summary reports collapse their children, task revisions cluster in 5-minute groups and do not duplicate reports, rest gaps of 30 minutes or more, tasks advanced within a report window), rewritten into Dart from `src/client/timeline/chronicle-model.ts` and `model.ts`; card and detail page information organization references its `TimelineReports.tsx` and `TimelineDetailWindow.tsx` |
| Files | `app/lib/state/timeline_chronicle.dart`; UI in `app/lib/ui/chat/dock/timeline_chronicle_view.dart`, `timeline_detail.dart` (re-laid out for phones, style code not copied) |

### discourse_docker (MIT)

| Item | Content |
|---|---|
| Project | discourse_docker, https://github.com/discourse/discourse_docker |
| Copyright holder | Copyright (c) 2018 Civilized Discourse Construction Kit, Inc. |
| License | MIT |
| Purpose | Container configuration for the community forum, adapted from the official `samples/standalone.yml` |
| Files | `infra/forum/containers/app.yml`, `infra/forum/containers/app.reverse-proxy.yml` |

### SillyTavern (AGPL-3.0)

| Item | Content |
|---|---|
| Project | SillyTavern, https://github.com/SillyTavern/SillyTavern |
| Version | 1.19.0, commit `7e8663cd9c184a550b37238218bdd32c6efc68e9` |
| License | AGPL-3.0 (same as this project) |
| Copyright | The SillyTavern project and its contributors (the upstream LICENSE only contains the AGPL-3.0 body, with no separate copyright line; see the upstream repository's commit history for contributors) |
| Purpose | The tavern engine ports or rewrites SillyTavern's behavior: prompt assembly, world info, macros, slash commands, regex, character card and chat file reading/writing, personas |
| Source files | `public/script.js`; `PromptManager.js`, `openai.js`, `personas.js`, `world-info.js`, `macros.js`, `slash-commands.js`, `bookmarks.js` under `public/scripts/`; `src/character-card-parser.js`, `src/prompt-converters.js`, `src/endpoints/characters.js`, `src/endpoints/chats.js`, `src/endpoints/backends/chat-completions.js` |
| Files | Files under `packages/dsh_tavern/lib/src/` whose headers state the SillyTavern source and commit |

There are several other ports in the tavern engine, with licenses noted in their respective file headers or in a license file in the same directory: Fuse.js 7.1.0 (Apache-2.0, `packages/dsh_tavern/lib/src/slash/FUSE-LICENSE.txt`), json-logic-js (MIT, `packages/dsh_tavern/lib/src/state/JSONLOGIC-LICENSE.txt`), Unicode 16.0.0 data (Unicode license, `packages/dsh_tavern/lib/src/slash/UNICODE-NAME-LICENSE.txt`), seedrandom 3.0.5 (MIT, David Bau, license text in `packages/dsh_tavern/lib/src/macros/macro_engine.dart`), and limited behaviors of Handlebars 4.7.9 and Moment 2.30.1 (noted in their respective file headers).

## II. Assets

### Phosphor Icons (MIT)

| Item | Content |
|---|---|
| Project | Phosphor Icons 2.1.1, https://phosphoricons.com (`@phosphor-icons/core`) |
| Copyright holder | Copyright (c) 2023 Phosphor Icons |
| License | MIT |
| Purpose | Glyphs for the UI icon font; a few icons drawn following its grid and outlines |

- `app/tool/icons/phosphor/`: icon source files and LICENSE
- `app/assets/fonts/DshIcons.ttf`, `app/lib/ui/theme/dsh_glyphs.dart`: generated by `app/tool/make_icon_font.py`
- `app/android/.../phone/a11y/ControlOverlay.kt`: the collapse key path is taken from `arrows-in-simple`

### Material Icons (Apache-2.0)

| Item | Content |
|---|---|
| Project | Material Icons, https://github.com/google/material-design-icons |
| Copyright holder | Google |
| License | Apache License 2.0 |
| Purpose | Icons for desktop shortcuts and quick settings tiles; scaled and centered on the adaptive icon canvas |

All under `app/android/app/src/main/res/drawable/`: `ic_shortcut_chat_glyph.xml` (`chat_bubble_outline_rounded`), `ic_shortcut_new_chat_glyph.xml` (`add_comment_outlined`), `ic_shortcut_voice_glyph.xml` (`mic_none_rounded`), `ic_tile_new_chat.xml` (`add_comment_outlined`), `ic_pet_mic.xml` (`mic_none_rounded`), `ic_pet_send.xml` (`arrow_upward_rounded`). HarmonyOS's `app/ohos/entry/src/main/resources/{base,dark}/media/shortcut_{new_chat,voice}_foreground.png` are rendered from `ic_shortcut_new_chat_glyph.xml` and `ic_shortcut_voice_glyph.xml` (`tooling/ohos/make-launcher-icons.py`).

### discourse-emojis (MIT)

| Item | Content |
|---|---|
| Project | discourse-emojis, https://github.com/discourse/discourse-emojis |
| Copyright holder | Discourse (gemspec author Joffrey Jaffeux) |
| License | MIT (see its `discourse-emojis.gemspec`) |
| Purpose | Forum emoji name and alias table; data only, no images |
| Files | `app/lib/forum/emoji_data.g.dart`, generated by `infra/forum/tools/gen_emoji_table.py` from `dist/emojis.json`, `dist/aliases.json` |

### jQuery 3.7.1 (MIT)

| Item | Content |
|---|---|
| Project | jQuery 3.7.1, https://jquery.com (npm package `jquery@3.7.1`) |
| Copyright holder | Copyright OpenJS Foundation and other contributors, https://openjsf.org/ |
| License | MIT (the package's `LICENSE.txt` verbatim) |
| Purpose | `$` / `jQuery` for character scripts in the tavern full-page canvas, preloaded just like the tavern helper page; not loaded when 'Don't run character scripts' is on |

- `app/assets/tavern/jquery-3.7.1.min.js`: the package's `dist/jquery.min.js` verbatim, SHA256 `fc9a93dd241f6b045cbff0481cf4e1901becd0e12fb45166a8f17f95823f0b1a`
- `app/assets/licenses/jquery-3.7.1-LICENSE.txt`: the package's `LICENSE.txt` verbatim, SHA256 `d4db9ebe6f29f5168eac45ad713f055623ac5d0dcd5ba92da23d650ae012020d`
- Source: `jquery-3.7.1.tgz` from the npm mirror registry.npmmirror.com, matching npm's published integrity `sha512-m4avr8yL8kmFN8psrbFFFmB/If14iN5o9nw/NgnnM+kybDJpRsAynV2BsfpTYrTRysYUdADVD7CkUUizgkpLfg==` (verified 2026-11-12)

### Lodash 4.17.21 (MIT)

| Item | Content |
|---|---|
| Project | Lodash 4.17.21, https://lodash.com (npm package `lodash@4.17.21`) |
| Copyright holder | Copyright OpenJS Foundation and other contributors <https://openjsf.org/>; based on Underscore.js (Jeremy Ashkenas, DocumentCloud and Investigative Reporters & Editors) |
| License | MIT (the package's `LICENSE` verbatim, including the CC0 section for sample code) |
| Purpose | `_` for character scripts in the tavern full-page canvas, same as above |

- `app/assets/tavern/lodash-4.17.21.min.js`: the package's `lodash.min.js` verbatim, SHA256 `a9705dfc47c0763380d851ab1801be6f76019f6b67e40e9b873f8b4a0603f7a9`
- `app/assets/licenses/lodash-4.17.21-LICENSE.txt`: the package's `LICENSE` verbatim, SHA256 `f71e8ed126b46346494aad5486874cd8f0aafe95092ed67d2e3cb6110f939abc`
- Source: the npm mirror's `lodash-4.17.21.tgz`, matching npm's published integrity `sha512-v2kDEe57lecTulaDIuNTPy3Ry4gLGJ6Z1O3vE1krgXZNrsQ+LFTGHVxVjcXPs17LhbZVGedAJv8XZ1tvj5FvSg==` (verified 2026-11-12)

### Zod 4.6.7 (MIT)

| Item | Content |
|---|---|
| Project | Zod 4.6.7, https://zod.dev (npm package `zod@4.6.7`) |
| Copyright holder | Copyright (c) 2025 Colin McDonnell |
| License | MIT (the package's `LICENSE` verbatim) |
| Purpose | Global `z` for character scripts in the tavern full-page canvas and web islands, preloaded just like the tavern helper page (MVU's zod variable structures and status bars both need it); not loaded when 'Don't run character scripts' is on |

- `app/assets/tavern/zod-4.6.7.min.js`: the npm package has no single-file browser build, so the package's ESM is bundled into an IIFE. Entry `import * as z from 'zod'; globalThis.z = z;` (the whole package, both `z.object` and `z.z.object`, same as the tavern helper), command `esbuild --bundle --minify --format=iife --target=es2019 --legal-comments=inline --banner:js=...` (esbuild 0.28.2, with a first-line comment stating the source and license). SHA256 `3320c08ae7b97e5a977aac7ea438f9cb1238020e3a8b3bc7cfde2d1965a4e38a`
- `app/assets/licenses/zod-4.6.7-LICENSE.txt`: the package's `LICENSE` verbatim, SHA256 `3f1189b28e3866e0d979968d466b78f813f76827cfdca1fbb124cc0a5c8841f8`
- Source: `zod-4.6.7.tgz` from registry.npmjs.org, matching npm's published integrity `sha512-g8W2D2kU6a8untc053fX1uVBKzM7yqAxW/3zwk83+6RyF2+SKOuV+c0wBDhUwzV1PaGapmZH+rmcUzPf+3CGwg==` (verified 2026-11-20)

### YAML 2.9.1 (ISC)

| Item | Content |
|---|---|
| Project | yaml 2.9.1, https://eemeli.org/yaml/ (npm package `yaml@2.9.1`) |
| Copyright holder | Copyright Eemeli Aro <eemeli@gmail.com> |
| License | ISC (the package's `LICENSE` verbatim) |
| Purpose | Same as above, global `YAML` (`YAML.parse` / `YAML.stringify`) |

- `app/assets/tavern/yaml-2.9.1.min.js`: same approach as Zod, entry `import YAML from 'yaml'; globalThis.YAML = YAML;`. SHA256 `ccdebd91f1f455d059da218b7f794aaa794705781740e67e94cd0dba0419df29`
- `app/assets/licenses/yaml-2.9.1-LICENSE.txt`: the package's `LICENSE` verbatim, SHA256 `5bba27375d93e9119f76c1015f7672cf9ad5f70952296e0842fb2243d6376869`
- Source: `yaml-2.9.1.tgz` from registry.npmjs.org, matching npm's published integrity `sha512-3NxN8+78OdzbT7C/WjGsyfPAtJaN3FNDsWxv7Y7mcDsT/oOmgW8BpyQQFFBnvZE3j9Y2Sdz1ULFLezL7Eb2yFw==` (verified 2026-11-20)

### JetBrains Mono (SIL OFL 1.1)

| Item | Content |
|---|---|
| Project | JetBrains Mono, https://github.com/JetBrains/JetBrainsMono |
| Copyright holder | Copyright 2020 The JetBrains Mono Project Authors |
| License | SIL Open Font License 1.1, full text in `app/assets/fonts/OFL.txt` |
| Purpose | Code font, distributed with the app and also injected into the web version |
| Files | `app/assets/fonts/JetBrainsMono-*.ttf` |

### Noto Serif SC (SIL OFL 1.1)

| Item | Content |
|---|---|
| Project | Noto Serif SC, https://github.com/notofonts/noto-cjk (same origin as Source Han Serif) |
| Copyright holder | © 2017-2023 Adobe (http://www.adobe.com/) |
| License | SIL Open Font License 1.1, full text in `app/assets/fonts/OFL.txt` (the same text is embedded in the app's 'Open Source Licenses' page) |
| Purpose | Room names, short phrases, and signatures on Whale Island cards and in the 360° box garden (`app/lib/ui/whale_island/`) |
| Files | `app/assets/fonts/WhaleIslandSerif-{Regular,SemiBold}.ttf` |

- Local changes: `app/tool/make_whale_island_fonts.py` instantiates two static weights, wght 400 / 600, from the variable font `NotoSerifSC-VF.ttf` (Version 2.02), keeping only the glyphs used by card copy, room names, and printable ASCII; the font's internal names are unchanged.

### Cormorant Garamond (SIL OFL 1.1)

| Item | Content |
|---|---|
| Project | Cormorant Garamond, https://github.com/CatharsisFonts/Cormorant |
| Copyright holder | Copyright 2015 The Cormorant Project Authors (github.com/CatharsisFonts/Cormorant) |
| License | SIL Open Font License 1.1, full text in `app/assets/fonts/OFL.txt` (the same text is embedded in the app's 'Open Source Licenses' page) |
| Purpose | English room names and English short phrases on Whale Island cards (italic) |
| Files | `app/assets/fonts/WhaleIslandItalic.ttf` |

- Local changes: the same script takes the latin 500 italic from `@fontsource/cormorant-garamond` (Version 4.001), keeping only printable ASCII and a few punctuation marks.

### KayKit: Furniture Bits (1.0) (CC0 1.0 Public Domain)

| Item | Content |
|---|---|
| Project | KayKit: Furniture Bits (1.0), https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (commit `96d5930a8dbdb363409bbc2d3341718b00e17c9c`) |
| Author | Kay Lousberg (https://www.kaylousberg.com) |
| License | CC0 1.0 Universal (Public Domain Dedication, https://creativecommons.org/publicdomain/zero/1.0/); the upstream `LICENSE.txt` text is stored in `app/assets/licenses/kaykit-furniture-bits.txt` |
| Purpose | Indoor furniture `.gltf` model assets for the Whale Island 3D miniature box garden (`app/assets/whale_island/index.html`) |

- Source and packaging: `tooling/whale-island/pack_kaykit.mjs` selects curated indoor furniture `.gltf` models and textures from the upstream repository and packages them offline into the static single file `app/assets/whale_island/index.html`; the original model repository is not committed directly into this repository.
- Local changes: at runtime, material palettes and PBR textures are procedurally re-tinted and roughness/normal tweaks applied according to Whale Island DNA's `theme` and `accentPalette`, preserving the upstream geometry.
- License compatibility: CC0 1.0 Public Domain allows free use and modification in personal, educational, and commercial projects, and redistribution with this project (AGPL-3.0) and the app assets, without mandatory attribution; this file and `app/assets/licenses/kaykit-furniture-bits.txt` still retain the author credit and the full upstream license file.

### Three.js (MIT)

| Item | Content |
|---|---|
| Project | Three.js, https://threejs.org (https://github.com/mrdoob/three.js, npm package `three`, pinned version see `tooling/whale-island/package.json`) |
| Copyright holder | Copyright © 2010-2026 three.js authors |
| License | MIT (full text at the end under 'MIT License') |
| Purpose | WebGL2 rendering core and `three/addons` components (`OrbitControls`, `GLTFLoader`, `EffectComposer`, `RenderPass`, `UnrealBloomPass`, `OutputPass`, `RoomEnvironment`, etc.) for the Whale Island 3D miniature box garden (`app/assets/whale_island/index.html`) |

- Packaging: `tooling/whale-island/build.mjs` bundles the `three` npm package pinned in `tooling/whale-island/package.json` offline into the single file `app/assets/whale_island/index.html` (zero external CDN requests); Three.js source is unmodified, only tree-shaken as needed.
- License compatibility: MIT is compatible with this project's AGPL-3.0; before release, verify that the pinned `three` version in the build output matches this notice, and register it in the app's 'Open Source Licenses' page per the conventions in `app/lib/ui/common/third_party_licenses.dart`.

## III. Native Libraries Distributed with the App

The following libraries are packaged into the APK as Gradle dependencies and are not copied into the source.

| Library | Version | License | Copyright holder | Purpose |
|---|---|---|---|---|
| Shizuku-API (`dev.rikka.shizuku:api`, `provider`) | 13.1.5 | MIT | Copyright (c) 2021 RikkaW | Do Not Disturb mode obtains shell privileges via Shizuku |
| libadb-android | 3.1.1 | Apache-2.0 (dual-licensed GPL-3.0-or-later and Apache-2.0, used under Apache-2.0) | Copyright 2021 Muntashir Al-Islam | Wireless debugging pairing, ADB protocol, and mDNS |
| spake2-android (dependency of libadb-android) | 2.2.1 | LGPL-3.0 | Copyright 2021 Muntashir Al-Islam | SPAKE2 for wireless debugging pairing |
| Conscrypt (`org.conscrypt:conscrypt-android`) | 2.8.0 | Apache-2.0 | Copyright 2016 The Android Open Source Project | TLS for libadb; NOTICE text at the end |
| Bouncy Castle (`bcprov`, `bcpkix-jdk15to18`) | 1.81 | Bouncy Castle Licence (MIT terms) | Copyright (c) 2000-2023 The Legion of the Bouncy Castle Inc. | Self-signed ADB client certificates |
| XZ for Java (`org.tukaani:xz`) | 1.10 | 0BSD | Copyright (C) The XZ for Java authors and contributors | Decompresses `.tar.xz` runtime packages |
| AndroidX WebKit | 1.15.0 | Apache-2.0 | The Android Open Source Project | Dark mode for web plugins |
| AndroidX Media3 (`androidx.media3:media3-exoplayer`) | 1.8.0 | Apache-2.0 | The Android Open Source Project | Playback of custom startup videos and video wallpapers (seamless wallpaper looping) |
| flutter_webrtc (pub package, including Android plugin code) | 1.6.3 | MIT; its NOTICE also contains react-native-webrtc (MIT, Copyright (c) 2015 Howard Yang) and `SimulcastVideoEncoderFactoryWrapper.kt` (Apache-2.0, Copyright 2017, Lyo Kato; Copyright 2017-2021, Shiguredo Inc.), text at the end | Copyright (c) 2018 Hubei Jiezhiyun Technology Co., Ltd. | DataChannel for DSH Remote direct connections (P2P / TURN); only the data channel is used, with no microphone, camera, or audio session |
| WebRTC Android SDK (`io.github.webrtc-sdk:android`, libwebrtc m150) | 150.7871.04 | BSD-3-Clause, plus Google's patent grant (PATENTS) | Copyright (c) 2011, The WebRTC project authors | flutter_webrtc's native WebRTC (`libjingle_peerconnection_so.so`, one per ABI) |
| AudioSwitch (`com.github.davidliu:audioswitch`, a fork of twilio/audioswitch) | `039a35aefab7747c557242fa216c9ea11743b604` | Apache-2.0 | Copyright 2020 Twilio, inc. | flutter_webrtc's audio routing dependency; DSH Go does not create audio tracks and will not enable it |
| flutter_zxing (pub package, including zxing-cpp bindings) | 4.0.0 | MIT | Copyright (c) 2022 Khoren Markosyan | Camera scanning and gallery image recognition for Remote's 'scan to pair with computer'; does not depend on ML Kit or Play services |
| zxing-cpp (native engine inside `flutter_zxing`) | Bundled with flutter_zxing 4.0.0 | Apache-2.0 | Copyright (c) 2014-2026 zxing-cpp authors | QR code decoding; all runs on-device, no network code |
| CameraX (`androidx.camera:*`, dependency of the camera plugin) | Bundled with camera 0.12.2 | Apache-2.0 | The Android Open Source Project | Camera preview during scanning |
| PP-OCRv4 Chinese detection and recognition models (`assets/ocr/*.onnx`, converted from PaddleOCR by RapidOCR) | Bundled with the APK | Apache-2.0 | Copyright in the upstream weights held by Baidu and/or the PaddleOCR rights holders | On-device text recognition for phone control; executed on-device by ONNX Runtime |
| ONNX Runtime (`com.microsoft.onnxruntime:onnxruntime-android`) | 1.27.0 | MIT | Copyright (c) Microsoft Corporation | Runs the endpointing model on-device for voice calls |
| Silero VAD v6.2 (model file `assets/speech/silero_vad.onnx`) | `be95df9` | MIT | Copyright (c) 2020-present Silero Team | Voice calls detect whether someone is speaking |
| smart-turn v3.2 (model file `assets/speech/smart-turn-v3.2-cpu.onnx`) | `f766f81` | BSD-2-Clause | Copyright (c) 2024–2025, Daily | Voice calls determine whether a sentence has finished |
| sherpa-onnx (pub packages `sherpa_onnx`, `sherpa_onnx_android_*`) | 1.13.4 | Apache-2.0 | Xiaomi Corporation and k2-fsa contributors | On-device streaming speech recognition; its bundled `libonnxruntime.so` is also ONNX Runtime 1.27.0, so only one copy is packaged |
| Streaming Zipformer bilingual zh-en model (not bundled with the APK, downloaded on demand, csukuangfj/sherpa-onnx-streaming-zipformer-bilingual-zh-en-2023-02-20) | `98590b7` | Apache-2.0 | csukuangfj; upstream pfluo/k2fsa-zipformer-chinese-english-mixed | Live captions; full license text shipped with the APK at `assets/licenses/streaming-asr-model-APACHE-2.0.txt` |

### tawcroot (tawc, MIT)

`libtawcroot.so`, used by 'tawcroot accelerated launch', is compiled by `runtime/tawcroot/build.py` from `tawcroot/src` and `tawcroot/include` of [tawc](https://github.com/wmww/tawc) at fixed commit `a49a4075228f4801dadc1eee584aed33fe8ea4ce` (source archive SHA-256 `74487243bde86c303e786e79cd4a13e98c3279cae4ab7725dcf5fa51c0b530c1`); before compiling, local patches are applied: `runtime/tawcroot/bind-aware-oracle.diff` (fixes false EACCES when accessing subpaths via phone storage shortcuts) and `runtime/tawcroot/shm-bind-precedence.diff` (explicit `/dev/shm` binding takes precedence, preserving cross-process sharing semantics); the rest is upstream as-is. tawc's README states that all code outside `deps/` is MIT ([LICENSE.MIT](https://github.com/wmww/tawc/blob/a49a4075228f4801dadc1eee584aed33fe8ea4ce/LICENSE.MIT)); the whole project is released under GPLv3 because of GPLv3 code in `deps/`, which we neither compile nor distribute.

- Copyright: Copyright (c) 2026 Sophie Winter
- License: MIT (full text at the end under 'MIT License'); the `tawcroot (tawc)` entry in the app's 'Open Source Licenses' page includes the full text

### WebRTC 150.7871.04 Verification Record (2026-10-30)

Two AARs in the actual Gradle cache and their `classes.jar` files were verified: neither contains LICENSE, NOTICE, or PATENTS files. The AAR digests are as follows, to distinguish the Maven/JitPack artifacts actually consumed from other downloads with the same name:

```text
1872dda4e3bf7d6ea6f7c6e11861332081c57081a1e62fc82fab72415c69c84c  android-150.7871.04.aar  (49,068,339 B)
c8240221daa9a96d4ea01a4dc6f6f6b10b4903d2a71f9b57f838bdfeb6c3fcbc  audioswitch-039a35aefab7747c557242fa216c9ea11743b604.aar  (95,318 B)
```

| Source | Confirmed content | What cannot be inferred from it |
|---|---|---|
| `flutter_webrtc 1.6.3` pub package's `LICENSE`, `NOTICE`, `android/build.gradle` | MIT copyright and original NOTICE text; Android dependencies are pinned to the two versions in the table above. The full NOTICE text and MIT copyright line are appended at the end | Flutter's automatic collection of the package-root LICENSE does not guarantee that additional NOTICE or native static dependency notices are automatically included |
| [LICENSE.txt at the pinned AudioSwitch commit](https://github.com/davidliu/audioswitch/blob/039a35aefab7747c557242fa216c9ea11743b604/LICENSE.txt) | Apache-2.0 and `Copyright 2020 Twilio, inc.`; consistent with the copyright and license already registered by the App | The AAR itself does not include the text, which still needs to be provided by the distribution |
| [License compilation for Android SDK v150.7871.04](https://github.com/webrtc-sdk/android/blob/1d6a68a74162d3f218f9681d49c6b5eef8f02800/Licenses/WEBRTC.md) | The release tag points to `1d6a68a74162d3f218f9681d49c6b5eef8f02800`; the blob for this file is `f371735b3a706ff1401bce870f096efc9bbb5f51`, containing 30 license sections, including WebRTC, Abseil, BoringSSL, etc. | This file does not include the build commit, GN args, or per-ABI target dependency list for the actual AAR; it cannot be directly concluded that the 30 sections exactly cover all components actually linked into this AAR |
| [m150 source LICENSE](https://github.com/webrtc-sdk/webrtc/blob/a802fa9849e0dae7f54c7d3deb05820a674b2f46/LICENSE) and [PATENTS](https://github.com/webrtc-sdk/webrtc/blob/a802fa9849e0dae7f54c7d3deb05820a674b2f46/PATENTS) | During verification, `m150_release` was pinned to `a802fa9849e0dae7f54c7d3deb05820a674b2f46`; the top-level BSD and Google patent texts can be checked, with full texts at the end | This source snapshot is not a build commit already proven to correspond to the above AAR; nor do the top-level BSD and patent texts replace the licenses of statically linked third parties |

The upstream [v150.7871.04 release workflow](https://github.com/webrtc-sdk/android/blob/1d6a68a74162d3f218f9681d49c6b5eef8f02800/.github/workflows/fetch-webrtc-artifacts.yml) extracts the AAR from the build archive; the [release assets](https://github.com/webrtc-sdk/android/releases/expanded_assets/v150.7871.04) are three AARs and two repository source archives, with no separate license list for that build. The Maven release also modifies the Java class version according to [downloadAar.sh](https://github.com/webrtc-sdk/android/blob/1d6a68a74162d3f218f9681d49c6b5eef8f02800/downloadAar.sh); the digest of the GitHub AAR and the digest of the Maven AAR must not be mixed up.

### Inclusion of the Complete Upstream Notice with the Package (2026-10-31)

The App now saves the **complete `Licenses/WEBRTC.md` from the same release tag** verbatim as `app/assets/licenses/webrtc-150.7871.04.md`, packaged via `pubspec.yaml`; the open source licenses page in Settings displays all 30 sections under the `WebRTC` entry, and continues to display the top-level BSD and PATENTS texts. No section was removed based on feature usage. This change completes the inclusion of the upstream release notice with the package; it does not mean that all statically linked components have been audited one by one.

The source is pinned to `webrtc-sdk/android@1d6a68a74162d3f218f9681d49c6b5eef8f02800` (`v150.7871.04`): the tag's `gradle.properties` explicitly states `VERSION_NAME=150.7871.04`; the aforementioned `downloadAar.sh` downloads `libwebrtc.aar` from the release assets of the same tag and then modifies the Java class version. On 2026-10-31, this asset was actually downloaded and compared with the aforementioned Maven AAR cached by Gradle: the ZIP entry lists are identical, and all entries except `classes.jar` have identical contents; the JAR entry lists are also identical, with the only content difference being that the major version of 433 classes changed from 65 to 61, with all other bytes identical. This maps the binary actually consumed to the official release tag where the notice resides, without passing off the moving `m150_release` branch as the exact build source.

```text
f15e6bf94c1cbb9d6defaa95f04d1ae16b84e897f584032781091022d8366e30 official v150.7871.04/libwebrtc.aar (49,068,339 B)
d1f9382c6878ac024155fd6d44a5977329108bb8b0a01cea40e4a2f1d7de252e webrtc-150.7871.04.md (788,358 B)
f371735b3a706ff1401bce870f096efc9bbb5f51 Git blob SHA-1 of the same notice
```

The official and Maven AAR native libraries both have the following SHA-256:

| ABI | `libjingle_peerconnection_so.so` SHA-256 |
|---|---|
| arm64-v8a | `2b561520298d9fec3e216baf58a53fbddf4a46dfd247880cbc3821875ed20200` |
| x86_64 | `b87bbb6d6c81c50f04538cd809575de633a789cc3555af2c5eb6ec414b148908` |
| armeabi-v7a | `5415e7a02ce83e983329575e7c2e46b8ced6c75baea3c41aa52b5699ccb54eda` |
| x86 | `9a532ef72dcda8b4b9874d4f578dbd3a5eb18bce01f9f91bee883bc0962dce3c` |

**Verification boundary:** This time we chose to fully retain the license compilation provided by the publisher; we did not rebuild Chromium ourselves, obtain the GN dependency graph for that build, or prove that the 30 sections correspond one-to-one with the actual components in the binary. The earlier limitation in the table regarding the lack of a per-component build manifest still applies; it is a separate matter from "the complete upstream notices were not bundled with the package." Future WebRTC upgrades must re-verify the release tag, binaries, and notices, and must not reuse this version's compilation and digest.

Targeted tests verify that `LicenseRegistry` can load the complete asset and check the original digest, the 30 sections, existing BSD/PATENTS, and other license entries. After the release build, the following verification must also be performed for each final APK (replace the path with the actual file to be distributed); on success, it prints the license digest and the WebRTC ABIs contained in that APK:

```bash
python3 - path/to/final.apk <<'PY_APK'
import hashlib, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as apk:
    name = 'assets/flutter_assets/assets/licenses/webrtc-150.7871.04.md'
    data = apk.read(name)
    digest = hashlib.sha256(data).hexdigest()
    assert len(data) == 788358
    assert digest == 'd1f9382c6878ac024155fd6d44a5977329108bb8b0a01cea40e4a2f1d7de252e'
    libraries = [n for n in apk.namelist() if n.endswith('/libjingle_peerconnection_so.so')]
    assert libraries, 'No packaged WebRTC native library found'
    print(sys.argv[1], digest, libraries)
PY_APK
```

The open source licenses page of the final App should also be able to open the `WebRTC` entry and view the `zlib` section at the end of the compilation. The above commands and targeted tests do not mean that the final release APK has been run; build and UI check results should be recorded separately in the actual release verification record. Disabling P2P by default does not remove these packaged dependencies or exempt them from notice inclusion.


## IV. Linux Runtime Components

The Linux runtime built into the APK is built by `runtime/build-runtime.sh`; the following components come from upstream binaries or packages and each retains its license; the build trims files and, for the APK naming rules, modifies proot's DT_NEEDED and libtalloc's DT_SONAME, with the specific modifications recorded in the build report: the license texts for the native parts are under the APK's `assets/runtime/licenses/`, and the copyright files for Ubuntu packages are retained in the runtime's `/usr/share/doc/`.

| Component | Version | Source | License |
|---|---|---|---|
| proot | 5.1.107.105 | Termux (source https://github.com/termux/proot) | GPL-2.0 (`licenses/proot-COPYING.txt`) |
| libtalloc | 2.5.0 | Termux | LGPL-3.0-or-later (`licenses/libtalloc-notice.txt`) |
| libandroid-shmem | 0.7 | Termux | BSD-3-Clause (`licenses/libandroid-shmem-copyright.txt`) |
| Ubuntu Base and packages (tzdata, ca-certificates, git and dependencies) | 24.04.5 | Canonical / Ubuntu | Included with each package, see `/usr/share/doc/` |
| Node.js | 24.22.3 | https://nodejs.org | MIT and licenses of bundled components |
| CPython | 3.12.15 | astral-sh/python-build-standalone | PSF-2.0 and licenses of bundled components |
| pnpm | 11.28.5 | npm | MIT |
| DeepSeek Harness main package (`@deepseek-ai/dsh`) | 0.3.0-rc.1 | npm | MIT; the build patch set is determined by `runtime/patches/pins.json` |

Corresponding source for GPL / LGPL components: the binaries for proot, libtalloc, and libandroid-shmem are taken from the official Termux apt repository (https://packages.termux.dev/apt/termux-main), and `runtime/build-runtime.sh` pins the SHA-256 of each.deb. The source code is at https://github.com/termux/proot (tag `v5.1.107.105`, downloaded and hash-verified during the build), https://www.samba.org/ftp/talloc/ (2.5.0), and https://github.com/termux/libandroid-shmem (0.7) respectively; Termux's build recipes are at https://github.com/termux/termux-packages. The only modifications this project makes to these three binaries are the aforementioned DT_NEEDED / DT_SONAME renames.

### npm Transitive Dependencies and Release Verification

The main package's MIT license does not cover all transitive dependencies. The current default dependencies are pinned by [`runtime/locks/dsh-0.3.0-rc.1/package-lock.json`](runtime/locks/dsh-0.3.0-rc.1/package-lock.json). The following versions and licenses correspond to this lock; whether optional platform packages are distributed is determined by the actual rootfs file list for the target ABI.

| Component | Pinned version | License declaration and bundled terms | Release boundary |
|---|---|---|---|
| DeepSeek Harness feature packages (`@deepseek-ai/dsh-*`, including conversation import, device management, SessionData, SQLite storage, and tool registry) | 0.3.0-rc.1 | MIT | Retain each package's LICENSE; this scope does not include the separately listed LibreOffice and native system packages |
| `@deepseek-ai/libreoffice-kit` | 0.2.5 | MPL-2.0, with additional component notices | Retain LICENSE, NOTICE, and `frame-forwarding/LICENSE`; separate notices for font data and Windows delay-load are also retained with the corresponding files |
| `@deepseek-ai/libreoffice-kit-linux-arm64-glibc`, `@deepseek-ai/libreoffice-kit-linux-x64-glibc` | 0.2.4 | MPL-2.0; bundled libraries have their own licenses | Retain the platform package's LICENSE, `licenses/`, and `sources/` per ABI; corresponding source and third-party notices are determined by the specific engine distribution |
| `@deepseek-ai/node-addon-system` and Linux native platform packages | 0.1.2 | Package declares BSD-3-Clause; entry package also includes DeepSeek MIT notice | Retain the native platform package's three-clause BSD and node-addon-landlock-run contributors copyright notice, while retaining the entry package notice |
| `@earendil-works/pi-ai` | 1.9.1 | MIT | Copyright © 2026 Earendil Inc.; source is [upstream v1.9.1 license](https://github.com/earendil-works/pi/blob/v1.9.1/LICENSE), copyright line and full MIT text below |
| `@modelcontextprotocol/core`, `@modelcontextprotocol/client`, `@modelcontextprotocol/server` | 2.2.0 | Package declares MIT; actual LICENSE contains both Apache-2.0 and MIT text | Retain the complete migration explanation and full license text, distribute under the terms applicable to each contribution, see below |
| `@img/sharp-libvips-linux-arm64`, `@img/sharp-libvips-linux-x64` | 1.3.4 | LGPL-3.0-or-later | Verify the licenses of libvips and its bundled components and corresponding source against the actual installation result for the target ABI |
| `@isaacs/fs-minipass` | 4.0.1 | ISC | Retain the copyright and ISC license of Isaac Z. Schlueter and Contributors |
| `chownr` | 3.0.0 | BlueOak-1.0.0 | Retain the complete LICENSE.md, including its explanation of the licenses for each source component |
| `minipass` | 7.1.3 | BlueOak-1.0.0 | Retain LICENSE.md or the [Blue Oak 1.0.0 license link](https://blueoakcouncil.org/license/1.0.0) |
| `tar` | 7.5.24 | BlueOak-1.0.0 | Retain LICENSE.md or the above license link |
| `yallist` | 5.0.0 | BlueOak-1.0.0 | Retain the complete LICENSE.md, including its explanation of the licenses for each source component |
| `lru-cache` | 11.6.0 | BlueOak-1.0.0 | Retain LICENSE.md or the above license link |
| `smol-toml` | 1.9.1 | BSD-3-Clause | Retain the copyright of Squirrel Chat et al. and the three-clause BSD |
| `fuzzysort` | 4.0.2 | MIT | Retain the copyright and license in the package |
| `minizlib` | 3.1.0 | MIT | Retain the copyright and license of Isaac Z. Schlueter and Contributors and Node.js contributors |
| `pend` | 1.2.0 | MIT | Retain the copyright and license in the package |
| `ssh-config` | 5.3.0 | MIT | Retain the copyright and license in the package |
| `yauzl` | 3.4.0 | MIT | Retain the copyright and license in the package |
| `@mixmark-io/domino` | 2.3.0 | BSD-2-Clause AND MIT | Retain both the copyrights of Mozilla Foundation and Google LLC and both licenses |
| Other direct and transitive npm dependencies | See the pinned lock for DSH and pnpm | Each package's own license | The lock includes optional platform packages; not all entries should be treated as packaged in every APK; use the actual rootfs file list |

MCP 2.2.0's bundled LICENSE is identical to the [same-version upstream text](https://github.com/modelcontextprotocol/typescript-sdk/blob/v2.2.0/LICENSE): contributions that have obtained re-licensing plus new code and specification contributions are under Apache-2.0, original MIT contributions that have not yet obtained consent continue under MIT; documentation contributions (excluding specifications) are under CC-BY-4.0. At release, retain this explanation and the accompanying full Apache-2.0 and MIT texts; do not cut the remaining terms based solely on the MIT field in package.json.

`runtime/lib/rtbuild.py` retains the Node distribution's `LICENSE` as `/opt/node/LICENSE`, retains Ubuntu `/usr/share/doc/*/copyright`, and npm license files are not part of the regular development metadata trimming items. The final archive must still be checked for license files and whether symlink targets are available, especially where npm packages do not include the license text. Retaining license texts and providing the corresponding source applicable to GPL/LGPL and other components are different checks; the version, build recipe, modifications, and obtainable corresponding source should be recorded for the specific distribution, and cannot be replaced by only the project homepage or a single declaration.

### Unicode Character Database 15.0.0 (Unicode Data License)

Pet ZIP filename deduplication uses NFC and full casefold data tables generated from CPython 3.12 / Unicode 15.0.0; the generation script is `app/tool/generate_pet_validation_data.py`, and the tables are `app/lib/pets/pet_unicode_data.g.dart`. No CPython implementation code was copied.

Copyright © 1991-2026 Unicode, Inc.

Data version source: https://www.unicode.org/Public/15.0.0/ucd/ReadMe.txt (original data notice © 2022 Unicode®, Inc.). The complete current Unicode license text was obtained from https://www.unicode.org/license.txt, retrieved on 2026-11-07; this is the current V3 notice, and it is not misrepresented as the license version at the time of the 2022 release. The full license text is stored verbatim in `app/tool/unicode-15.0-LICENSE.txt`, packaged byte-for-byte as `app/assets/licenses/unicode-15.0.txt`, and displayed by the existing LicenseRegistry page.

The `image` 4.12.0 newly added in C710 is an MIT-licensed pub dependency; its original license is provided with the package by Flutter's dependency license collection process. Codex Pet conversion is independently implemented based on the public format, and the source code license is not treated as authorization to redistribute third-party atlases.

## V. Format Compatibility and Acknowledgments (No Code Copied)

- **Clawd on Desk** (https://github.com/rullerzhou-afk/clawd-on-desk, AGPL-3.0): The desktop pet's theme package format, state names, priority, and duration defaults are compatible with it, and pet packages can be used on both sides. This project has not copied its code.
- **Streamdown** (https://github.com/vercel/streamdown): The way `app/lib/ui/chat/render/stream_repair.dart` repairs the end of streaming Markdown references its `remend`.
- **DS Bot**: The names of dsh-ui components are consistent with DS Bot.
- **Open-Meteo** (https://open-meteo.com, data CC BY 4.0): The example plugin `examples/plugins/dsh-go-example-weather` uses its weather data, and the source is noted on the card.

## VI. OpenHarmony Virtual Process and Build Tools

The virtual shell / search / Git adaptation for OpenHarmony uses separate pinned dependencies. For the per-package list, 111 licenses, attribution and original metadata excerpts, source files, and SHA-256, see [OpenHarmony Third-Party Notices](runtime/ohos/licenses/README.md) and the [machine-readable manifest](runtime/ohos/licenses/manifest.json). The scope is calculated from three fixed roots along non-optional dependencies and non-optional peer edges, totaling 91 npm package paths; optional platform components are not misrepresented as the actual content of each distribution.

| Component | Version | Source | License and verification scope |
|---|---|---|---|
| just-bash | 3.6.0 | npm / vercel-labs/just-bash | Package declares Apache-2.0; the non-optional closure and bundled embedded content are registered separately, and all files cannot be summarized as Apache-2.0 |
| isomorphic-git | 1.44.9 | npm / isomorphic-git/isomorphic-git | Package declares MIT; the actual Node entry point also contains an LGPL-3.0-or-later fragment from @zenfs/core/path, with the original notice and GNU terms listed separately |
| re2js | 1.3.3 | npm / le0pard/re2js | MIT; direct dependency declaration has been added; OHOS private Unicode adaptation notes and attribution are in `runtime/ohos/process/README.md` and `runtime/ohos/process/regex-src/NOTICE.md`, retaining the original MIT notice |
| Angular style_parser compiled copy | commit `92e41e9cb417223d9888a4c23b4c0e73188f87d0` | `@mixmark-io/domino` 2.2.0 and the actual bundled files of just-bash 3.6.0 | MIT; Copyright (c) 2010-2022 Google LLC.; the exact upstream full text and the two original license headers are collected separately, while retaining domino's BSD-2-Clause |
| Other non-optional dependencies | See process/package-lock.json and the per-package index | Pinned npm packages | Including TypeScript 5.9.3, sql.js 1.15.2, undici 7.29.0, run 2.1.3, etc.; the complete ThirdPartyNoticeText, AUTHORS, embedded QuickJS/devalue notices, dual licenses, and original license comments are all collected verbatim |
| esbuild / actual host @esbuild/linux-x64 | 0.27.3 / 0.27.3 | npm / evanw/esbuild | MIT, Copyright (c) 2020 Evan Wallace; a host build tool, and this does not claim it has been packed into the HAP |

clean-git-ref 2.0.1's Apache-2.0 declaration has been verified against the exact package.json; this directory adds the official Apache standard full text and retains its author/license fields verbatim. The actual distribution does not include a NOTICE; the condition in Apache §4(d) cannot be rewritten as requiring a separate NOTICE to be created, nor was a copyright holder or year added from the author field.

**Not yet closed:** The MIT declaration and author metadata for minimisted 2.0.1 are known and retained verbatim, but the complete copyright/license notice corresponding to the exact version has not yet been obtained. The three CPython/Emscripten files bundled with just-bash have been bound to the Git/LFS digests of the exact release tag, but the actual source revision, toolchain, and embedded component notices for `3.13.2-dirty` are still missing. Both items are marked BLOCKED individually, with the missing evidence stated; this does not claim that the license name is unknown, nor can it currently be announced that the HAP license check is complete.

The corresponding source for isomorphic-git's LGPL fragment has been located at `src/utils/join.js` in release commit `86df2db391962c8690a7550c6887ca0e87798542`. Registering the original notice and complete terms does not replace requirements such as the corresponding source applicable at the time of actual distribution. The final HAP has not yet been built and verified; O2 needs to check the actual distributed files and notice paths. An independent shadow trimming experiment supports listing TypeScript/sql.js/CPython as candidates under the current configuration where the feature is not enabled, but it did not modify shared dependencies or packaging rules, nor did it prove that the final HAP has excluded them. The existing Android license assets and UI are outside the scope of this change.

## Full License Texts

### MIT License

Applies to the following copyright notices:

```text
Copyright (c) 2026 CikeSeven                                   (PiPilot)
Copyright (c) 2026 CikeSeven                                   (Phase)
Copyright (c) 2026 DeepSeek                                    (DeepSeek Harness)
Copyright (c) 2026 Earendil Inc.                                (pi-ai)
Copyright (c) 2026 DSH Remote contributors                     (ds-harness-remote)
Copyright (c) 2026 qiannianhuanxiang                           (DSHA)
Copyright (c) Microsoft Corporation                            (ONNX Runtime)
Copyright (c) 2020-present Silero Team                         (Silero VAD)
Copyright (c) 2026 Jakub Antalik                               (Libraries.dev)
Copyright (c) 2018 Civilized Discourse Construction Kit, Inc.  (discourse_docker)
Copyright (c) 2023 Phosphor Icons                              (Phosphor Icons)
Copyright (c) 2021 RikkaW                                      (Shizuku-API)
Copyright (c) 2018 Hubei Jiezhiyun Technology Co., Ltd.                        (flutter_webrtc)
Copyright (c) 2015 Howard Yang                                 (react-native-webrtc)
Copyright © 2010-2026 three.js authors                         (Three.js)
```

The upstream discourse-emojis did not include a LICENSE file or copyright line; it is used under the MIT terms declared in its gemspec.

```text
MIT License

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### Apache License 2.0

Applies to DS Bot, Material Icons, libadb-android, Conscrypt, AndroidX WebKit, and AndroidX Media3.

```text
                                 Apache License
                           Version 2.0, January 2004
                        http://www.apache.org/licenses/

   TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION

   1. Definitions.

      "License" shall mean the terms and conditions for use, reproduction,
      and distribution as defined by Sections 1 through 9 of this document.

      "Licensor" shall mean the copyright owner or entity authorized by
      the copyright owner that is granting the License.

      "Legal Entity" shall mean the union of the acting entity and all
      other entities that control, are controlled by, or are under common
      control with that entity. For the purposes of this definition,
      "control" means (i) the power, direct or indirect, to cause the
      direction or management of such entity, whether by contract or
      otherwise, or (ii) ownership of fifty percent (50%) or more of the
      outstanding shares, or (iii) beneficial ownership of such entity.

      "You" (or "Your") shall mean an individual or Legal Entity
      exercising permissions granted by this License.

      "Source" form shall mean the preferred form for making modifications,
      including but not limited to software source code, documentation
      source, and configuration files.

      "Object" form shall mean any form resulting from mechanical
      transformation or translation of a Source form, including but
      not limited to compiled object code, generated documentation,
      and conversions to other media types.

      "Work" shall mean the work of authorship, whether in Source or
      Object form, made available under the License, as indicated by a
      copyright notice that is included in or attached to the work
      (an example is provided in the Appendix below).

      "Derivative Works" shall mean any work, whether in Source or Object
      form, that is based on (or derived from) the Work and for which the
      editorial revisions, annotations, elaborations, or other modifications
      represent, as a whole, an original work of authorship. For the purposes
      of this License, Derivative Works shall not include works that remain
      separable from, or merely link (or bind by name) to the interfaces of,
      the Work and Derivative Works thereof.

      "Contribution" shall mean any work of authorship, including
      the original version of the Work and any modifications or additions
      to that Work or Derivative Works thereof, that is intentionally
      submitted to Licensor for inclusion in the Work by the copyright owner
      or by an individual or Legal Entity authorized to submit on behalf of
      the copyright owner. For the purposes of this definition, "submitted"
      means any form of electronic, verbal, or written communication sent
      to the Licensor or its representatives, including but not limited to
      communication on electronic mailing lists, source code control systems,
      and issue tracking systems that are managed by, or on behalf of, the
      Licensor for the purpose of discussing and improving the Work, but
      excluding communication that is conspicuously marked or otherwise
      designated in writing by the copyright owner as "Not a Contribution."

      "Contributor" shall mean Licensor and any individual or Legal Entity
      on behalf of whom a Contribution has been received by Licensor and
      subsequently incorporated within the Work.

   2. Grant of Copyright License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      copyright license to reproduce, prepare Derivative Works of,
      publicly display, publicly perform, sublicense, and distribute the
      Work and such Derivative Works in Source or Object form.

   3. Grant of Patent License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      (except as stated in this section) patent license to make, have made,
      use, offer to sell, sell, import, and otherwise transfer the Work,
      where such license applies only to those patent claims licensable
      by such Contributor that are necessarily infringed by their
      Contribution(s) alone or by combination of their Contribution(s)
      with the Work to which such Contribution(s) was submitted. If You
      institute patent litigation against any entity (including a
      cross-claim or counterclaim in a lawsuit) alleging that the Work
      or a Contribution incorporated within the Work constitutes direct
      or contributory patent infringement, then any patent licenses
      granted to You under this License for that Work shall terminate
      as of the date such litigation is filed.

   4. Redistribution. You may reproduce and distribute copies of the
      Work or Derivative Works thereof in any medium, with or without
      modifications, and in Source or Object form, provided that You
      meet the following conditions:

      (a) You must give any other recipients of the Work or
          Derivative Works a copy of this License; and

      (b) You must cause any modified files to carry prominent notices
          stating that You changed the files; and

      (c) You must retain, in the Source form of any Derivative Works
          that You distribute, all copyright, patent, trademark, and
          attribution notices from the Source form of the Work,
          excluding those notices that do not pertain to any part of
          the Derivative Works; and

      (d) If the Work includes a "NOTICE" text file as part of its
          distribution, then any Derivative Works that You distribute must
          include a readable copy of the attribution notices contained
          within such NOTICE file, excluding those notices that do not
          pertain to any part of the Derivative Works, in at least one
          of the following places: within a NOTICE text file distributed
          as part of the Derivative Works; within the Source form or
          documentation, if provided along with the Derivative Works; or,
          within a display generated by the Derivative Works, if and
          wherever such third-party notices normally appear. The contents
          of the NOTICE file are for informational purposes only and
          do not modify the License. You may add Your own attribution
          notices within Derivative Works that You distribute, alongside
          or as an addendum to the NOTICE text from the Work, provided
          that such additional attribution notices cannot be construed
          as modifying the License.

      You may add Your own copyright statement to Your modifications and
      may provide additional or different license terms and conditions
      for use, reproduction, or distribution of Your modifications, or
      for any such Derivative Works as a whole, provided Your use,
      reproduction, and distribution of the Work otherwise complies with
      the conditions stated in this License.

   5. Submission of Contributions. Unless You explicitly state otherwise,
      any Contribution intentionally submitted for inclusion in the Work
      by You to the Licensor shall be under the terms and conditions of
      this License, without any additional terms or conditions.
      Notwithstanding the above, nothing herein shall supersede or modify
      the terms of any separate license agreement you may have executed
      with Licensor regarding such Contributions.

   6. Trademarks. This License does not grant permission to use the trade
      names, trademarks, service marks, or product names of the Licensor,
      except as required for reasonable and customary use in describing the
      origin of the Work and reproducing the content of the NOTICE file.

   7. Disclaimer of Warranty. Unless required by applicable law or
      agreed to in writing, Licensor provides the Work (and each
      Contributor provides its Contributions) on an "AS IS" BASIS,
      WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or
      implied, including, without limitation, any warranties or conditions
      of TITLE, NON-INFRINGEMENT, MERCHANTABILITY, or FITNESS FOR A
      PARTICULAR PURPOSE. You are solely responsible for determining the
      appropriateness of using or redistributing the Work and assume any
      risks associated with Your exercise of permissions under this License.

   8. Limitation of Liability. In no event and under no legal theory,
      whether in tort (including negligence), contract, or otherwise,
      unless required by applicable law (such as deliberate and grossly
      negligent acts) or agreed to in writing, shall any Contributor be
      liable to You for damages, including any direct, indirect, special,
      incidental, or consequential damages of any character arising as a
      result of this License or out of the use or inability to use the
      Work (including but not limited to damages for loss of goodwill,
      work stoppage, computer failure or malfunction, or any and all
      other commercial damages or losses), even if such Contributor
      has been advised of the possibility of such damages.

   9. Accepting Warranty or Additional Liability. While redistributing
      the Work or Derivative Works thereof, You may choose to offer,
      and charge a fee for, acceptance of support, warranty, indemnity,
      or other liability obligations and/or rights consistent with this
      License. However, in accepting such obligations, You may act only
      on Your own behalf and on Your sole responsibility, not on behalf
      of any other Contributor, and only if You agree to indemnify,
      defend, and hold each Contributor harmless for any liability
      incurred by, or claims asserted against, such Contributor by reason
      of your accepting any such warranty or additional liability.

   END OF TERMS AND CONDITIONS
```

### NOTICE: DS Bot (commit `1bebe82`, reproduced verbatim)

```text
DS Bot
Copyright 2026 Fei2411 and the DS Bot contributors

This product is licensed under the Apache License, Version 2.0 (see LICENSE).

==============================================================================
Third-party code in this repository
==============================================================================

DeepSeek Harness (https://github.com/deepseek-ai/deepseek-harness)
MIT License, Copyright (c) 2026 DeepSeek

  - ds-bot/dev/desktop-linux/launch.mts follows the steps of
    apps/desktop/scripts/dev.ts in DeepSeek Harness and reuses a few of its
    lines (the release record and the Electron launch arguments). It is a
    developer script for screenshots on Linux and is not in the npm package.
  - app/src/host.mjs and app/src/profile.mjs follow
    apps/desktop-host/src/index.ts: the profile boot and the ready, fatal and
    shutdown messages.
  - app/src/host-process.mjs follows apps/desktop/src/host-process.ts: the
    Host in Electron's Node mode and the shutdown escalation.
  - app/src/main.mjs follows apps/desktop/src/main.ts for the Windows window
    options (the caption-button overlay, its colors and the native theme). app/src/preload.cjs adapts
    apps/desktop/src/preload-windows.ts, apps/desktop/src/preload-platform.ts
    and apps/desktop/src/preload-theme.ts: the caption-band marks, the
    fullscreen mark, the caption-color measure and the theme sync.
  - app/src/bot-browser.mjs adapts apps/desktop/src/browser-guests.ts, and
    the browser part of app/src/preload.cjs follows
    apps/desktop/src/preload-browser.ts: the webview leases, the attachment
    checks and fixed guest preferences, the session policy and the new-window
    requests.
  - app/engine/cordis.patch.yml follows the bundle patch of
    @deepseek-ai/dsh-web-app (packages/bundle/web-app/cordis.patch.yml): the
    transport and host-service rows and the agent-plane rows it turns off.
    app/engine/preset-standard.patch.yml copies its standard preset
    (presets/standard.patch.yml), including the plan-mode prompt text,
    without the goal rows.
  - .agents/skills/record-browser-gif/ comes from the skill of the same name
    in DeepSeek Harness (.agents/skills/record-browser-gif/): SKILL.md is
    adapted and translated for this repository; scripts/encode_gif.py and
    scripts/test_encode_gif.py are copied unchanged.

  Full license text:

  Permission is hereby granted, free of charge, to any person obtaining a copy
  of this software and associated documentation files (the "Software"), to deal
  in the Software without restriction, including without limitation the rights
  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
  copies of the Software, and to permit persons to whom the Software is
  furnished to do so, subject to the following conditions:

  The above copyright notice and this permission notice shall be included in all
  copies or substantial portions of the Software.

  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
  SOFTWARE.

No other third-party code is copied into this repository. At run time the
plugin uses the @deepseek-ai/* packages of the DeepSeek Harness install it
runs in; they are not bundled. esbuild is a build tool only. The desktop app
in app/ installs the pinned @deepseek-ai/* packages, Electron and pnpm from
npm; they keep their own licenses. The build of its window (app/ui) bundles,
from npm, React and React DOM (MIT, Copyright (c) Meta Platforms, Inc. and
affiliates), and react-markdown and remark-gfm with the packages they use
(MIT, most of them Copyright (c) Titus Wormer; @ungap/structured-clone is ISC,
Copyright (c) Andrea Giammarchi). Vite is a build tool only.

==============================================================================
Projects that gave us ideas (no code copied)
==============================================================================

We thank these projects for the designs they published. DS Bot learned from
their ideas; it does not contain their code.

  - AgentMemoryRepo (https://github.com/AgentMemoryRepo/agentmemoryrepo), MIT:
    the Markdown format of Bot memory (one entry per line with [key: value]
    metadata, a MEMORY.md index that links topic files).
  - OpenAI Codex (https://github.com/openai/codex), Apache-2.0:
    keeping the user's messages next to the summary in a checkpoint, and
    message anchors for searching earlier chat.
  - OpenMausBot (https://github.com/milind-soni/OpenMausBot), Apache-2.0:
    group chat rounds and @mention relays between Bots.
  - Hermes Agent (https://github.com/NousResearch/hermes-agent) and
    Hermes Bot Mode (https://github.com/NousResearch/Hermes-Bot-Mode), MIT:
    one Session per member per group chat, and the list of earlier user
    messages that the plugin, not the model, writes into the handoff.
  - OpenCode (https://github.com/sst/opencode), MIT;
    goose (https://github.com/block/goose), Apache-2.0;
    pi (https://github.com/badlogic/pi-mono), MIT;
    Gemini CLI (https://github.com/google-gemini/gemini-cli), Apache-2.0:
    when to condense a long conversation, and what a handoff note holds.
  - obelisk (https://github.com/tommy0103/obelisk), AGPL-3.0:
    searching a Bot's own chat with a SQLite FTS5 index ranked by BM25.
  - DeepSeek Harness Voice Input plugin
    (packages/experimental/client-ui-voice-input), MIT: the voice chat
    records with the same steps (record, resample to 16 kHz mono, PCM16 WAV)
    before it calls the plugin's speech service.
```

### NOTICE: Conscrypt 2.8.0 (reproduced verbatim)

```text
Copyright 2016 The Android Open Source Project

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

     http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.

-----------------------------------------------------------------------
This product contains a modified portion of `Netty`, a configurable network
stack in Java, which can be obtained at:

  * LICENSE:
    * licenses/LICENSE.netty.txt (Apache License 2.0)
  * HOMEPAGE:
    * http://netty.io/

This product contains a modified portion of `Apache Harmony`, modular Java runtime,
which can be obtained at:

  * LICENSE:
    * licenses/LICENSE.harmony.txt (Apache License 2.0)
  * HOMEPAGE:
    * https://harmony.apache.org/
```

### Bouncy Castle Licence

```text
Copyright (c) 2000-2023 The Legion of the Bouncy Castle Inc. (https://www.bouncycastle.org)

Permission is hereby granted, free of charge, to any person obtaining a copy of this software
and associated documentation files (the "Software"), to deal in the Software without restriction,
including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial
portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR
PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
DEALINGS IN THE SOFTWARE.
```

### BSD Zero Clause License (XZ for Java)

```text
Copyright (C) The XZ for Java authors and contributors

Permission to use, copy, modify, and/or distribute this
software for any purpose with or without fee is hereby granted.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL
WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL
THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR
CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM
LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT,
NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN
CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
```

### NOTICE: flutter_webrtc 1.6.3 (reproduced verbatim from the pub package)

```text
###################################################################################

The following modifications follow Apache License 2.0 from shiguredo.

SimulcastVideoEncoderFactoryWrapper.kt

Apache License 2.0

Copyright 2017, Lyo Kato <lyo.kato at gmail.com> (Original Author)
Copyright 2017-2021, Shiguredo Inc.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.

#####################################################################################

react-native-webrtc
https://github.com/react-native-webrtc/react-native-webrtc

The MIT License (MIT)

Copyright (c) 2015 Howard Yang

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

#####################################################################################
```

### WebRTC BSD and Google Patent Grant

For sources and version boundaries, see the WebRTC verification record above; the text below corresponds to the top-level license registered by the App.

```text
Copyright (c) 2011, The WebRTC project authors. All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

  * Redistributions of source code must retain the above copyright
    notice, this list of conditions and the following disclaimer.

  * Redistributions in binary form must reproduce the above copyright
    notice, this list of conditions and the following disclaimer in
    the documentation and/or other materials provided with the
    distribution.

  * Neither the name of Google nor the names of its contributors may
    be used to endorse or promote products derived from this software
    without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

Additional IP Rights Grant (Patents)

"This implementation" means the copyrightable works distributed by
Google as part of the WebRTC code package.

Google hereby grants to you a perpetual, worldwide, non-exclusive,
no-charge, irrevocable (except as stated in this section) patent
license to make, have made, use, offer to sell, sell, import,
transfer, and otherwise run, modify and propagate the contents of this
implementation of the WebRTC code package, where such license applies
only to those patent claims, both currently owned by Google and
acquired in the future, licensable by Google that are necessarily
infringed by this implementation of the WebRTC code package. This
grant does not include claims that would be infringed only as a
consequence of further modification of this implementation. If you or
your agent or exclusive licensee institute or order or agree to the
institution of patent litigation against any entity (including a
cross-claim or counterclaim in a lawsuit) alleging that this
implementation of the WebRTC code package or any code incorporated
within this implementation of the WebRTC code package constitutes
direct or contributory patent infringement, or inducement of patent
infringement, then any patent rights granted to you under this License
for this implementation of the WebRTC code package shall terminate as
of the date such litigation is filed.
```

### Other Licenses

- SIL Open Font License 1.1: `app/assets/fonts/OFL.txt`
- CC0 1.0 Universal (KayKit: Furniture Bits (1.0)): https://creativecommons.org/publicdomain/zero/1.0/; the full text of the upstream original notice is stored with the App assets at `app/assets/licenses/kaykit-furniture-bits.txt`
- GNU LGPL-3.0 (spake2-android, libtalloc): https://www.gnu.org/licenses/lgpl-3.0.txt; it is based on GNU GPL-3.0, and both full texts are included together in the spake2-android entry on the in-app licenses page: https://www.gnu.org/licenses/gpl-3.0.txt
- GNU GPL-2.0 (proot): bundled with the APK at `assets/runtime/licenses/proot-COPYING.txt`

## PP-OCRv4 (PaddleOCR)

PP-OCRv4 detection and recognition models, converted to ONNX by RapidOCR from PaddleOCR PP-OCRv4 mobile models.
Copyright in the upstream model weights is held by Baidu and/or the respective
PaddleOCR rights holders; the models are distributed under the Apache License,
Version 2.0.

Sources:
https://www.modelscope.cn/models/RapidAI/RapidOCR

The models are bundled in `app/android/app/src/main/assets/ocr` and run locally
with ONNX Runtime. No Google ML Kit SDK is linked by KH Go.
