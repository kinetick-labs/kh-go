# Changelog · Changelog

Each version is in Chinese first, then English. When releasing, use the body of the corresponding version (excluding the version heading) as the Release body; see `docs/release.md`.

## 1.10.0-beta.1 · 2026-12-19

### Chinese

KH Go 的首个公开测试版：基于上游 1.9.2 的无遥测、英文版本。

#### 主要变化

- **移除第一方遥测。** 不再收集或发送使用统计、安装 ID、前后台/每日计数、功能计数和 token 统计，上游的分析接口也不会被访问。
- **不上传聊天记录。** 内置运行时禁用会话日志与插件清单上传插件，并关闭 OpenTelemetry 导出器；安全模式同样生效。
- **不向上游回传更新信息。** 更新检查只读取本 fork 的 GitHub Releases；镜像、上游 beta 通道和公共加速均已禁用，自动检查默认关闭。
- **移除 Google ML Kit。** 扫码配对改用本地 zxing-cpp，OCR 使用内置 ONNX Runtime 运行 PP-OCRv4；模型为本地文件，固定校验，不在运行时下载。
- **英文界面。** Flutter 界面、使用指南与诊断信息已翻译为英文。
- **Android arm64 测试包。** 首个测试版提供 Android arm64 安装包；iOS 与 HarmonyOS 暂时只有源码。

#### 说明

- 这是预发布版本。请从下方 Assets 下载 `dsh-go-1.10.0-beta.1-arm64.apk`，并用 `SHA256SUMS` 校验。
- 如果之前安装过使用其他签名密钥的测试包，请先卸载（会清除应用数据）。
- 应用内自动更新检查默认关闭；可在设置中的“关于”页面手动开启。

上游 DSH Go 由 ccch1mneyyy 开发；KH Go 是非官方 fork，与上游作者和 DeepSeek 无关。

### English

The first public beta of KH Go, the telemetry-free English fork of DSH Go based on upstream 1.9.2.

#### Highlights

- **No first-party telemetry.** Usage statistics, install ids, foreground and daily counters, feature counts and token totals are no longer collected or sent; the upstream analytics endpoints are never contacted.
- **No chat-log upload.** The bundled runtime disables the session-log and plugin-inventory upload plugins and turns off the OpenTelemetry exporter, in Safe mode too.
- **No update phone-home.** Update checks read only this fork's GitHub releases; upstream mirrors, the beta channel and public accelerators are disabled, and automatic checks are off by default.
- **No Google ML Kit.** QR pairing uses local zxing-cpp and OCR runs PP-OCRv4 through the bundled ONNX Runtime; the models are local, pinned by SHA-256, and never downloaded at runtime.
- **English interface.** The Flutter UI, user guide and diagnostics are in English.
- **Android arm64 beta.** This first beta is an Android arm64 package; iOS and HarmonyOS remain source-only for now.

#### Notes

- This is a prerelease. Download `dsh-go-1.10.0-beta.1-arm64.apk` from the Assets below and verify it with `SHA256SUMS`.
- If you installed an earlier test build signed with a different key, uninstall it first; that clears app data.
- In-app automatic update checks stay off by default; turn them on in Settings › About if you want them.

Upstream DSH Go is by ccch1mneyyy. KH Go is an unofficial fork, not affiliated with the upstream author or DeepSeek.

## 1.9.2 · 2026-12-14

### Chinese

This is a fix release following `1.9.1`: remote connections can recover on their own after switching networks; the remaining cases where the engine couldn't start after an upgrade due to stale locks are now handled automatically; and all MCP server and connector account settings have moved into the app. If KH Go helps you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go)!

#### New Features

- **MCP and connectors are all configured in the app.** MCP servers from host settings can now also be added and edited directly in Plugins → Connectors & MCP, including **tool loading method, individual timeouts, reconnection after disconnection**, and options for existing OAuth servers; **accounts** for official connectors such as Feishu and DingTalk, and for custom OAuth servers, can be connected, cancelled, or signed out directly on their respective pages, with no more redirects to the web version.

#### Fixes

- **Remote connections recover automatically after a network switch.** Switching from Wi-Fi to mobile data during a remote session no longer leaves it stuck after disconnecting; it backs off and reconnects on its own and resumes conversation syncing.
- **Remaining cases where the engine gets stuck on stale locks after an upgrade.** Locks whose process ID is reused by another program after a phone restart, as well as old-format locks left by KH Go `0.2.2`, are now recognized and taken over, so the local engine no longer waits until timeout; "Restore last working configuration" in safe mode can also understand the new lock record.

### English

A fix release following `1.9.1`: remote connections now recover on their own after a network switch, the remaining stale-lock cases that kept the engine from starting after an upgrade are handled automatically, and MCP server and connector account settings now live entirely in the app. If KH Go helps you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go)!

#### New Features

- **MCP and connectors, fully in the app.** MCP servers from the host settings can now be added and edited in **Plugins → Connectors & MCP**, including **tool loading, timeouts, reconnection**, and options for existing OAuth servers. **Accounts** for official connectors such as Feishu and DingTalk, and for custom OAuth servers, can be connected, cancelled, or signed out right on their own pages, with no trip to the web UI.

#### Fixes

- **Remote connections recover after a network switch.** Switching from Wi-Fi to mobile data during a remote session no longer leaves the connection stuck; it backs off, reconnects, and resumes syncing.
- **Remaining stale-lock cases after upgrading.** Locks whose process ID was reused after a phone restart, and old-format locks left by KH Go `0.2.2`, are now recognized and taken over, so the local engine no longer waits until it times out; **Restore last working configuration** in safe mode also understands the new lock record.

## 1.9.1 · 2026-12-14

### Chinese

This is a quick enhancement and stability release after `1.9.0`: it completes custom MCP server management and support for 7 official connectors in the app's native interface, and comprehensively hardens configuration migration, safe recovery, and phone control experience after upgrading to KH Go `0.3.0-rc.1`. If KH Go helps you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go)!

#### New Features

- **Native management of custom MCP servers and 7 official connectors.** The Plugins → Connectors & MCP page now supports **adding, editing, toggling, and deleting custom MCP servers** directly in the app, as well as one-click config import from **Codex / Claude Code** (connector plugin bundles are automatically enabled on first use); it also natively integrates install, toggle, and plugin detail pages for 7 official connectors: **Feishu, WeCom, DingTalk, Tencent Meeting, Notion, Tencent Docs, and Linear**; remote mode now also permits connector and plugin bundle installation endpoints.
- **Completed KH Go 0.3 engine and interface settings.** Engine and interface settings now include KH Go 0.3 options such as **persona prefix/suffix, personalized recommendation cards, collapsible replies, and concurrent upload count**; web version links can now go directly to the Connectors tab on the Plugins page.
- **One-tap "Disable third-party plugins and restart" recovery added on all three platforms.** The safe mode and engine startup error cards on Android, iOS, and HarmonyOS now offer one-tap recovery that disables third-party plugins and restarts (automatically protecting core built-in plugins), making troubleshooting easier.

#### Stability and Upgrade Experience Improvements

- **Smoother upgrade config migration and startup.** When upgrading to KH Go `0.3.0-rc.1`, deprecated historical config keys are automatically migrated, and expired stale write locks are automatically taken over at runtime, making engine restarts smoother after cross-version upgrades or abnormal exits.
- **Improved self-healing for phone control and background displays.** When an unexpected process exit leaves unfinished phone tasks, they no longer block subsequent control operations; instead, a clear notice at the top of **Settings → Phone control** shows the time, tool, and action of the last interruption and supports one-tap confirmation to clear it; when background display cleanup encounters an error, it automatically retries on the next call to reclaim the old display and recovers smoothly without replaying old actions.

### English

A fast feature and stability update following `1.9.0`, bringing full native management for custom MCP servers and 7 official connectors alongside smoother KH Go `0.3.0-rc.1` upgrade migration, one-tap safe recovery, and phone control resilience. If KH Go helps you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go)!

#### New Features

- **Native custom MCP servers & 7 official connectors.** Manage **custom MCP servers** directly in **Plugins → Connectors & MCP** (add, edit, toggle, delete, or import from **Codex / Claude Code**, with automatic connector bundle activation on first use), plus native install, toggle, and plugin detail views for **Feishu, WeCom, DingTalk, Tencent Meeting, Notion, Tencent Docs, and Linear**; KH Go Remote now also routes connector and bundle install endpoints.
- **More KH Go 0.3 settings.** Added KH Go 0.3 options including **persona prefix/suffix, personalized recommendation cards, collapsible replies, and concurrent upload count**; web deep links can now land directly on the Connectors tab.
- **One-tap "Disable third-party plugins and restart" across all platforms.** Android, iOS, and HarmonyOS safe-mode and startup recovery cards now offer one-tap recovery that disables third-party plugins while preserving core bundles.

#### Stability & Upgrade Improvements

- **Smoother upgrades to KH Go `0.3.0-rc.1`.** Automatically migrates deprecated pre-0.3 config keys on startup and safely takes over expired stale writer locks, keeping upgrades and post-crash restarts reliable.
- **Self-healing phone control & background displays.** Interrupted phone tasks from an earlier process no longer block new runs—they show as a clear dismissible notice (with timestamp, tool, and action) at the top of **Settings → Phone control**; failed background-display cleanups now retry and recover automatically on the next request without replaying prior actions.

## 1.9.0 · 2026-12-13

### Chinese

This major release upgrades KH Go across all platforms to **KH Go `0.3.0-rc.1`**, bringing Timeline & Activity Stream controls, Connectors & MCP management, remote execution hosts, streaming interactive cards and in-chat HTML mini-apps, full-screen composer editing, push-to-talk dictation, custom chat font sizing, and a past-year conversation heatmap. If KH Go helps you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go) so more people can discover it!

#### New Features

- **Bundled engine upgraded to KH Go `0.3.0-rc.1`.** Android, iOS, and HarmonyOS all move to **KH Go `0.3.0-rc.1`** (with Android updating to Node.js `24.22.3` and Termux proot `5.1.107.105`), adopting the 0.3 protocol and 150-entry official slot catalog while staying compatible with `0.2.x` remote hosts. Media generation updates to `@ccch1mneyyy/dsh-media@0.3.3`, and HarmonyOS built-in shell commands (`sort`, `head`/`tail`, `rg`, `git`, `wc`, and more) gain broader compatibility.
- **Timeline & Activity Stream controls.** Multi-step runs on KH Go 0.3.0 hosts display a live **Timeline** bar above the composer. Switch between **Tasks** and the chronological **Activity Stream** (clustering periodic reports, task revisions, and notes with type filters and drill-down task/report detail pages), **Pause** or **Resume** individual tasks or the whole plan at safe checkpoints, change **Priority**, or send **Notes** on tasks and reports for KH Go to answer.
- **Connectors & MCP, per-chat Agent Teams, and execution hosts.**
  - **Connectors & MCP**: a dedicated hub under Plugins lists signed-in official connectors (Feishu, DingTalk, Notion, etc.) and host MCP servers with tool counts, auth status, **Test connection**, and **Restart**.
  - **Per-chat Team mode**: toggle Agent Teams on or off per conversation while preserving earlier teammates and tasks.
  - **Runs on (execution hosts)**: choose whether a conversation runs tools and file I/O on this device or on a saved SSH computer and folder.
  - **Import DeepSeek chats, After the restart, and Signed-in devices**: import historical DeepSeek chats into any workspace directly from the host's signed-in DeepSeek account or an exported ZIP; resume interrupted runs in one tap after a host restart; inspect and remotely sign out unrecognized **Signed-in devices**; and view important account or host notices right at the top.
- **Visual replies, interactive cards & HTML mini-apps.** Streaming interactive cards now include live-recalculating **calculators**, **function plots**, **quizzes**, **forms**, **timers** with background Android notifications, **checklists**, and in-chat **HTML mini-apps**, alongside new chart types, full-screen zoom for charts and tables, long-press save/share/copy, and inline previews for complete ```` ```html ```` code blocks with one-tap error fixing.
- **Full-screen editing, push-to-talk, custom chat font size, and yearly heatmap.** Long-press the plus button and release to open full-screen editing while keeping the composer's simple layout; **push-to-talk** and voice dictation for draft selections are new; appearance settings support custom chat font sizes from **8–32**; the drawer's 'Days We Shared' now includes a **'Past Year of Conversations' heatmap** for a one-glance review of the year.

#### Performance and Experience Improvements

- **Remote connection multi-gateway alignment and long-session improvements.** Fully align with KH Go Remote multi-gateway routing, session control, context compression, remote voice settings, and media transport; when Tavern generates long replies, compensate for the reversed list height and keep the current reading position steady instead of automatically snapping back to the bottom; failed turns can now be continued/retried with a direct tap, and file search clearly reports 'incomplete results' when encountering unreadable directories.
- **Companion Cabin, Porch, and visual details polished throughout.** Companion Cabin preserves the full conversation without losing context as memories advance; the floating companion follows the pixel pet appearance; Porch further improves compatibility with reasoning models drafting cards and visiting, and enhances resilience to system time jumps, mailbox waiting, and multi-device stability; fixed the gray block in Android's collapsed capsule and the hard edge of the right-side button shadow, and improved question-card drafts, workspace search, and Whale Island haptics; updated the built-in instructions in Chinese, English, and HarmonyOS.

### English

This major release upgrades KH Go across all platforms to **KH Go `0.3.0-rc.1`**, bringing Timeline & Activity Stream controls, Connectors & MCP management, remote execution hosts, streaming interactive cards and in-chat HTML mini-apps, full-screen composer editing, push-to-talk dictation, custom chat font sizing, and a past-year conversation heatmap. If KH Go helps you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go) so more people can discover it!

#### New Features

- **Bundled engine upgraded to KH Go `0.3.0-rc.1`.** Android, iOS, and HarmonyOS all move to **KH Go `0.3.0-rc.1`** (with Android updating to Node.js `24.22.3` and Termux proot `5.1.107.105`), adopting the 0.3 protocol and 150-entry official slot catalog while staying compatible with `0.2.x` remote hosts. Media generation updates to `@ccch1mneyyy/dsh-media@0.3.3`, and HarmonyOS built-in shell commands (`sort`, `head`/`tail`, `rg`, `git`, `wc`, and more) gain broader compatibility.
- **Timeline & Activity Stream controls.** Multi-step runs on KH Go 0.3.0 hosts display a live **Timeline** bar above the composer. Switch between **Tasks** and the chronological **Activity Stream** (clustering periodic reports, task revisions, and notes with type filters and drill-down task/report detail pages), **Pause** or **Resume** individual tasks or the whole plan at safe checkpoints, change **Priority**, or send **Notes** on tasks and reports for KH Go to answer.
- **Connectors & MCP, per-chat Agent Teams, and execution hosts.**
  - **Connectors & MCP**: a dedicated hub under Plugins lists signed-in official connectors (Feishu, DingTalk, Notion, etc.) and host MCP servers with tool counts, auth status, **Test connection**, and **Restart**.
  - **Per-chat Team mode**: toggle Agent Teams on or off per conversation while preserving earlier teammates and tasks.
  - **Runs on (execution hosts)**: choose whether a conversation runs tools and file I/O on this device or on a saved SSH computer and folder.
  - **Import DeepSeek chats, After the restart, and Signed-in devices**: import historical DeepSeek chats into any workspace directly from the host's signed-in DeepSeek account or an exported ZIP; resume interrupted runs in one tap after a host restart; inspect and remotely sign out unrecognized **Signed-in devices**; and view important account or host notices right at the top.
- **Visual replies, interactive cards & HTML mini-apps.** Streaming interactive cards now include live-recalculating **calculators**, **function plots**, **quizzes**, **forms**, **timers** with background Android notifications, **checklists**, and in-chat **HTML mini-apps**, alongside new chart types, full-screen zoom for charts and tables, long-press save/share/copy, and inline previews for complete ```` ```html ```` code blocks with one-tap error fixing.- **Full-screen editor, push-to-talk, custom font sizes & yearly heatmap.** Hold and release the `+` button for full-screen editing without cluttering the composer; dictate with push-to-talk or straight into a draft selection; customize chat font size from **8 to 32**; and browse the new **past-year conversation heatmap** inside **Days you came by**.

#### Improvements & Fixes

- **Remote alignment & smoother long conversations.** Aligned KH Go Remote multi-gateway routing, session controls, compaction, remote speech settings, and media transfers; Tavern now keeps your reading position steady during long streaming replies instead of pulling to the bottom; failed turns offer one-tap continue/retry, and file searches note when unreadable folders leave results incomplete.
- **Companion Cabin, Porch & visual polish.** Companion Cabin keeps her full session intact as memory advances; floating companion respects pixel-pet styling; Porch improves reasoning-model compatibility for card drafts and visits alongside wall-clock jump resilience and mailbox reliability; fixed Android collapsed-capsule and button-shadow artifacts, refined question-card drafts, workspace search, and Whale Island haptics; and updated all bundled guides (EN/ZH/HarmonyOS).

## 1.8.2 · 2026-12-11

### Chinese

This release brings a major upgrade: companion visits now support real cross-phone conversations and write them into each companion's memory, along with Slim Mode, paper-style Whale Island share cards, a dual-source Plugin Market and a redesigned two-column Creative Workshop, jumping straight to turns from Session Trajectory, tap-to-view message timestamps, and an official-channel safety notice. If KH Go has helped you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go) to support it and help more people discover it!

#### New Features

- **Real Porch conversations & visit memories.** When you send her out to visit, the two companions now chat for a full four lines on their own phones using their own models (greeting → neighbor's reply → one more exchange → neighbor's farewell). Messages are delivered asynchronously through an encrypted blind mailbox, so both phones don't need to be online at the same time; if the other party is on an older version, has turned off hosting in person, has Deep Dive mode enabled, or doesn't reply for more than a day, your phone still wraps up gracefully and delivers a postcard compatible with older versions. The Porch's "Visiting" view shows the conversation line by line in real time along with the current turn status (waiting for the other party to reply / thinking of the next line); after the visit ends, both companions record the visit in their memories in their own voices (the neighbor's words are distinguished as quotes, and manually deleted memories do not come back). Porch settings also add **"She hosts guests herself"** (on by default) and **"She can talk about your time together during visits"** (off by default; when enabled, she picks one recent small moment and talks about it after redacting privacy).
- **Slim Mode: tuck away features you don't need.** After choosing a local or remote host on first run, a new "Want to slim things down?" guide appears: you can keep the full experience unchanged, or check features to tuck away for now (Companion Cabin, Tavern, desktop pet, Whale Island cards, Community). You can enable or restore them individually at any time in **Settings → Interface → Slim Mode** (existing users keep their current interface unchanged after upgrading by default). Once tucked away, the corresponding entries are hidden from the sidebar, mode panel, settings home, All Features, and new-chat tips; tucking away Companion Cabin also stops proactive reminders and foreground Porch sync, while chats and memories are preserved intact and resume seamlessly when restored.
- **Paper-style Whale Island cards & a more refined 3D Box Garden interface.** The Whale Island share card has been completely redrawn as a 3:4 paper poster: double-line border with four-corner stars, serif cabin name and lit horizon, a transparent-background 3D box garden silhouette, a dedicated short line for each themed cabin, a perforated stamp with a repository QR code, and a bottom signature `@handle | date | days together`; six themed paper colors are built in and can be switched freely in the share panel. The 3D Box Garden interface has also been refined with unified serif titles, single-row bottom controls (camera presets and three hand-drawn light icons), a light-colored Star button, and softer loading transitions; after taking a card screenshot, it automatically restores the live view's bloom resolution.
- **Dual-source Plugin Market & two-column Creative Workshop redesign.** The Plugin Market has been upgraded to two non-blocking views, the **KH Go Market** and the **Community Directory**, covering 10 major categories, 18 multi-select tags, and 113 plugins; it adds install counts, likes, multi-dimensional sorting (Default / Popular / Most Installed / Most Liked / Newest), and anonymous "What everyone thinks" reputation snippets that require no login, while detail pages clearly show native compatibility and risk labels. The Creative Workshop has been refreshed into a two-column visual grid, with category sorting, creator milestone badges, **real-time preview of theme packs across the whole app without writing to disk** (restores automatically on exit, one-tap install when satisfied), and **desktop-setup share codes** that can be exported offline.
- **Jump straight to chat turns from Session Trajectory & tap messages to see timestamps.** The "Trajectory" in session details has been upgraded into a turn directory: each turn card shows its start time, completed turns are collapsed by default, and only the in-progress turn is expanded; tapping a card jumps directly back to that turn in the chat (with automatic loading of earlier history and a highlight at the landing point), and tapping the arrow area on the right independently expands or collapses the steps. In chat, tap any message to expand its send time below (AI replies also show the model name), and tap again to collapse it, without affecting double-click word selection, long-press character selection, or link/button taps.
- **Official download channels & anti-tampering notice page.** On first launch and after upgrading, a new "Use only official download channels" safety notice page clearly lists the only official GitHub repository (`github.com/ccch1mneyyy/dsh-go`), official website (`go.chimneys.ai`), and the author's personal homepage, reminding users to beware of pirated sites and tampered installers.

#### Experience Improvements & Stability Hardening

- **Porch experience upgrades & comprehensive hardening.** A single bond code can now host multiple friends in succession within its 30-minute validity period, and the people bonded through that code are listed in real time; when there are 6 or more neighbors, a search bar appears automatically, and you can pin frequently used neighbors with one tap from a detail card or by long-pressing a list item. After either party reinstalls the app, saved neighbors only need to rescan the new bond code to seamlessly repair the bond; identity and journal recovery after secure storage loss is more reliable. Parsing of wrapped and thinking-prefixed JSON replies from third-party models and retries on abnormal characters are also enhanced; clear prompts appear when the other party is busy or rate-limited; in-flight requests are aborted immediately when switching companions or canceling a visit; and detail issues are fixed, such as first-card generation being blocked for purely numeric GitHub usernames and card drafts getting stuck when saving fails, further reducing unnecessary scans.
- **Market cache, Workshop submissions, and documentation improvements.** The Plugin Market automatically repairs abnormal 304 caches and serializes writes to disk, and refreshing only affects the current view; incomplete Workshop submissions can be withdrawn, and feedback is clearer when refreshing a download link fails; user documentation (including the HarmonyOS version and the built-in guide skill) has been updated and now has separate chapters for Companion Cabin, Porch, and Whale Island.

### English

This release introduces real cross-phone companion conversations with shared visit memories, alongside Slim Mode, redesigned paper-style Whale Island share cards, a dual-source Plugin Market and 2-column Creative Workshop, turn-jumping from Session Trajectory, tap-to-view message timestamps, and an official-channels safety notice. If KH Go helps you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go) so more people can discover it!

#### New Features

- **Real cross-phone Porch conversations & visit memories.** When she visits a neighbor, each phone now writes its own companion's lines using its own model across a four-line exchange (greeting → reply → follow-up → farewell) over encrypted async mail, so both phones don't need to be online at once; if the neighbor is on an older version, has hosting off, is hidden, or doesn't reply within a day, her own phone completes the visit and still delivers a compatible postcard. The Porch shows live progress as each line arrives ("Waiting for... to reply", "... is thinking what to say"), and when a visit ends each companion remembers it in her own voice with the neighbor's words kept as quotes (deleted memories stay deleted). Two new Porch toggles sit beside outing pace: **"She hosts visitors herself"** (on by default) and **"She may talk about your days together"** (off by default; shares one recent redacted moment when enabled).
- **Slim Mode: hide features you don't need.** After choosing a local or remote host on first launch, a new "Want a slimmer setup?" step lets you keep everything or tuck away optional modules (Companion Cabin, Tavern, Desktop Pet, Whale Island card, Community). Toggle each module anytime under **Settings → Appearance → Slim Mode** (existing installs stay unchanged after updating). Hidden modules disappear cleanly from the drawer, mode switcher, settings hub, All Features, and new-chat tips; hiding Companion Cabin pauses proactive nudges and foreground Porch sync while preserving all chats and memories so bringing it back picks up seamlessly.
- **Paper-style Whale Island cards & refined 3D stage.** Share cards are redrawn as 3:4 paper posters with double frames and corner stars, a serif room title over a lighting horizon, a transparent-background 3D diorama cut-out, a per-room verse, a perforated QR-code stamp, and `@handle | date | days together` along the bottom, with 6 room-themed paper colourways selectable in the share sheet. The 3D stage adopts matching serif typography, a single-row dock (camera presets and three drawn lighting glyphs), a lighter Star button, and a calmer loading state, while restoring live bloom buffer sizing right after card capture.
- **Dual-source Plugin Market & 2-column Creative Workshop.** The Plugin Market now separates **KH Go Market** and **Community Catalog** into independent, non-blocking views across 10 categories, 18 multi-select tags, and 113 plugins, adding install counts, likes, sorting (Default / Popular / Most installed / Most liked / Newest), anonymous community tags (no login needed), and clear native capability badges and risk indicators. Creative Workshop gets a 2-column visual grid with category/sort filters, creator milestone badges, **zero-persistence full-app live theme preview** (auto-reverts on exit, or install directly), and offline-ready **setup share codes**.
- **Jump from Trajectory to any chat turn & tap messages for timestamps.** Session Detail's Trajectory now acts as a turn directory: each card shows its start time, completed turns start collapsed while the active turn stays expanded, tapping a card jumps straight to that turn in chat (loading older history when needed with a brief arrival highlight), and the right-hand chevron expands or collapses steps independently. Tap any chat message to reveal or hide its timestamp (and model name for replies) without interfering with double-tap word selection, long-press selection, links, or code actions.
- **Official download channels notice.** First launch and post-upgrade flows now display an official-channels safety page listing the sole official GitHub repository (`github.com/ccch1mneyyy/dsh-go`), official website (`go.chimneys.ai`), and author profiles to guard against fake sites and tampered builds.

#### Improvements & Fixes

- **Companion Porch upgrades & hardening.** A single pairing code now welcomes multiple friends during its 30-minute window and lists everyone who arrived under it; lists with 6 or more neighbors gain a search bar, and neighbors can be pinned from their sheet or by long-pressing a row. Reinstalling the app on either side can now repair an existing pairing by rescanning a fresh code, with stronger identity and journal recovery when secure storage is cleared. Outings also better parse wrapped or reasoning-prefixed JSON replies across third-party models, retry unrenderable text, report busy or rate-limited hosts accurately, stop in-flight visits on companion switches or cancels, unblock all-digit GitHub handles on first cards, recover from failed draft saves, and cut down redundant mailbox and contact rescans.
- **Market caching, Workshop management & guides.** The Plugin Market auto-heals corrupt 304 caches with serialized writes and view-scoped refreshes; unfinished Workshop submissions can be withdrawn; download refresh errors surface clearly; and user guides (including HarmonyOS and bundled guide skills) are refreshed with a dedicated Companion Cabin, Porch & Whale Island chapter.

## 1.8.1 · 2026-12-10

### Chinese

A bug-fix release for 1.8.0: Porch and Tavern now work even if you've only configured third-party models, and the display of live wallpapers and the Companion Cabin has also been smoothed out. If KH Go has helped you, feel free to [give the repo a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go).

#### Fixes

- **Porch visits no longer rely solely on the official DeepSeek Key.** Drafting her outing card, sending her on visits, and return visits now all follow "her model": in full mode, use the model bound to her session; third-party providers configured in the local engine also work; only when there is no session does it use the DeepSeek Key on the phone. When the local engine cannot be reached, it shows offline instead of incorrectly reporting "configure a model in Settings first".
- **Tavern directly uses third-party models configured in the App.** When Tavern is still on the official DeepSeek channel and no Key has been filled in, it will add the OpenAI-compatible provider already configured in the local engine (along with the Key and request headers stored on the phone) as a Tavern channel and switch to it, so you don't have to configure it again; providers on a remote host are not automatically connected. When no provider is available, the prompt changes to "No model configured yet", where you can optionally fill in a DeepSeek Key or add any channel.
- **No more seam in the bottom bar under live wallpapers.** With video wallpapers, the one-pixel dark line above the chat bottom bar is removed, so the bottom bar and wallpaper transition naturally.
- **"Her model" in Companion Cabin is no longer vertical.** When the model name is very long, it no longer squeezes the title into one character per line; the name is shown on a single line and ellipsized if it doesn't fit; duplicate vendor prefixes in the "vendor/model" format are removed (`deepseek/deepseek-v4.1-flash` displays as `V4.1 Flash`).
- **Porch details hardened.** Canceled card drafts no longer continue requesting the model; before going out and when manually visiting, it re-checks whether the card has been withdrawn and the daily limit for a single neighbor; `www.` links are only recognized at the start of a word; after mailbox confirmation, unnecessary rescans are reduced.

### English

A fix release for 1.8.0: the Porch and the Tavern now work with only a third-party model set up, and the video wallpaper and companion room read cleanly. If KH Go helps you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go).

#### Fixes

- **Porch visits no longer need a DeepSeek key.** Drafting her card, sending her visiting and return visits now follow "Her model": in Full mode, the model bound to her conversation, third-party providers on the on-device engine included; only without a conversation does it use the phone's DeepSeek key. An engine that can't be reached now reads as offline instead of "set up a model first".
- **The Tavern uses third-party models already set up in the app.** On the built-in DeepSeek channel with no key, the Tavern adds an OpenAI-compatible provider set up on the on-device engine (with the key the phone keeps, and its headers) as a channel and switches to it, so nothing is set up twice; a remote host's providers are not taken automatically. With none available, the banner says no model is set up yet and offers a DeepSeek key or any channel.
- **No seam above the bar on video wallpapers.** The one-pixel dark line above the chat bar is gone; the bar blends into the wallpaper.
- **"Her model" no longer stacks vertically.** A long model name keeps to one line and is shortened when it doesn't fit, instead of squeezing the title one character per line; a `vendor/model` name drops the vendor when the model's own name repeats it (`deepseek/deepseek-v4.1-flash` shows as `V4.1 Flash`).
- **Porch hardening.** A cancelled card draft no longer goes on to ask the model; outings and manual visits recheck a withdrawn card and per-neighbor daily caps; `www.` is recognized as a link only at the start of a word; mailbox acknowledgements skip needless rescans.

## 1.8.0 · 2026-12-10

### Chinese

This is a substantial major release, bringing the companion "Porch," 3D Whale Island collectibles, the companion room full-log glass ball, Ubuntu directory sharing, and a deep round of optimizations covering ultra-long conversations, the Tavern, high-refresh battery life, and UI polish. If KH Go has helped you, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go) to support it and help more people discover it!

#### New features

- **Companion "Porch": neighbors, visits, and postcards.** The companion room adds a fifth tab, "Porch," where you can draft an "outing card" for her based on her name and settings (read-only persona; chats and memories are untouched). Every item supports tap-to-edit, and Star holders automatically get a numbered Whale Island mark. With a one-time "bond code" (QR code, passphrase, or `dshgo://` link), you can become neighbors with a friend; choose a small gift and a message to send her out visiting. While she's out, her nameplate shows her destination in real time, and when she returns both sides receive a postcard. You can browse the conversation between the two, file it in the journal, send her for a return visit, or take a read-only tour of their Whale Island. You can adjust the frequency of autonomous outings, the daily cap per neighbor, and one-tap "Deep Dive Mode" invisibility. Cross-device letters use local X25519 + Ed25519 signatures and Noise IK blinded mailbox sealing end to end, and outgoing text automatically masks phone numbers, emails, links, and local paths.
- **Whale Island 3D box garden collectibles and visual overhaul.** Added offline procedurally generated 3D Whale Island box garden collectibles and globally sequential numbering, so every collector can own a unique numbered island, and can export a share poster with one tap (fixed front overview camera, unaffected by system font-size enlargement or distortion). Also reworked the companion room's twilight background color, image-reading gradients, and loading state; fixed volumetric light from the window passing through walls and the loading state covering the status bar; and added a 3D pixel stargazer nameplate to the About page.
- **Companion room view memory and adjustable full-log glass ball.** Re-entering the companion room automatically restores the last selected view (stage / half-screen log / full-screen log), so you don't have to switch back and forth every time. At the top of the full-screen log, a centered "glass ball" floating window frames her upper body and status: double-tap the glass ball to return to the stage, pull down to switch back to the half-screen log; **long-press the glass ball** to drag with one finger and pinch to zoom for a custom composition (positions are remembered separately per model, with one-tap reset at any time). When the log is expanded, sources, notes, maps, and work conversation links can all be opened directly, and the frame rate automatically drops when idle to save power.
- **Android Ubuntu directory sharing (SAF) and root directory maintenance mode.** In **Settings → Engine → Ubuntu directory sharing**, you can expose `/root/workspace` to external file managers such as MT Manager and Material Files through the Android Storage Access Framework (SAF), with concurrent reads and writes while the engine is running; turning the switch off immediately revokes access. "Ubuntu root directory (maintenance mode)" is also provided: enabling it automatically shuts down the engine and locks the startup entry, making it easy to use an external file manager to directly inspect or replace configuration and system libraries in the rootfs; turn it off when done to restore startup with one tap.
- **Drawer "Days Visited" calendar and high-frequency efficiency features.** The top of the sidebar adds "Visited N days" and a monthly bubble calendar "Days Visited" (with elastic number rolling and the project's GitHub Star count), recording every encounter; the "Web UI" entry is integrated into the "Mode" switch menu, making the sidebar cleaner. In chat, selecting any text passage lets you reply directly with "Quote"; Android phone control supports importing skill scripts from Markdown for a trial run; and existing companion sessions support one-tap rebinding with smooth takeover of old bindings.

#### Performance and experience optimizations

- **Ultra-long conversations, cold starts, and 120 Hz high-refresh battery life are all faster.** Reworked the list row cache, message version index, and Markdown partial cache for ultra-long conversations (200+ turns / 600+ tool calls), greatly reducing stutter and recomputation during streaming output and scrolling back through history; introduced a smart high-refresh fallback mechanism that automatically filters idle cursors and desktop pet frames when there is no interaction, making high-refresh screens smooth and power-efficient, and automatically pauses hidden WebViews, reuses the liquid glass filter path, and reduces the idle readback frequency of floating Live2D, significantly lowering heat and power consumption while maintaining the original image quality; parallel initialization of configuration and keystore, optimized Android launch wait and sound-effect caching, on-demand lazy loading of engine modules with cached DNS resolution, making cold starts and daily response lighter and faster.
- **Deep optimization of the Tavern and remote connections (35+ improvements).** World book scanning adds bigram pre-filtering and per-turn caching; unread floors are clipped by viewport and variable copying is deferred; repeated serialization and regex scanning of unchanged canvases are skipped, making long story card scrolling and switching more responsive; remote session control is consolidated into a shared subscription center, making disconnect/reconnect more stable; and fixes are concentrated on canvas and visual novel reading position retention, asynchronous saving of presets and global regexes, MVU startup and continuation order, quick replies and audio panel controls, and script event attribution.
- **Progressive chat blurring, custom wallpaper material blending, and new animation details.** The chat top/bottom bars (including the new conversation empty state) now use Impeller continuous shaders and feathered alignment, completely eliminating the hard blur boundary at message edges while scrolling; fixed the liquid slider failing when switching the companion room bottom bar; when a custom wallpaper is enabled, cards, inline code, table headers, question input boxes, and tool/approval well surfaces are automatically softened, naturally letting the wallpaper tone show through while maintaining clear contrast; added freely toggleable restrained animations in **Settings → Performance → Animation details**, including text sweep lighting, spring-expanding glass toolbar on long-pressing the send button, optional text scramble decode (off by default), and unread number rolling when returning to the bottom plus hand-drawn checkmark feedback; upgraded the breathing progress halo on the runtime installation page and hid the first-run guide step bar during upgrade or reset.
- **Companion memory, usage statistics, and multi-platform stability hardening.** Supports line-by-line recovery of corrupted memory logs, fully preserving memory and usage records when storage is tight, the system clock is adjusted, screen wording is edited, or streaming generation is stopped midway (Gemini / OpenAI / Anthropic); optimized `tawcroot` startup fallback and cache cleanup, ChatGPT token refresh recovery, phone control background cleanup, and HarmonyOS-side local attachment persistence and desktop widget state synchronization.

If you like the new features and optimizations in 1.8.0, don't forget to [give it a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go) or recommend it to friends around you. Every bit of your support is what drives us to keep polishing KH Go!

### English

This is a major release packing nearly 200 updates — introducing the Companion Porch, 3D Whale Island collectibles, the adjustable full-log glass ball, Android Ubuntu SAF directory sharing, and a deep round of full-stack performance and visual polish. If KH Go helps you out, please consider [giving the repository a Star on GitHub](https://github.com/ccch1mneyyy/dsh-go) — it really helps more people discover the project!

#### New

- **Companion Porch: neighbors, visits, and postcards.** Adds the Porch tab to the companion room. Draft an outfit card from her name and persona (never touching your chats or memories) and edit any field in place, with numbered Whale Island stamps for Star holders. Pair with friends using one-time codes, QR codes, or `dshgo://` links, then send her visiting with a small gift and note. Both homes receive a postcard containing the visit transcript, journal keeping, a return-visit button, and read-only access to the neighbor's Whale Island. Includes configurable autonomous visit pacing, per-neighbor daily caps, and one-tap hidden mode. Cross-device mail uses local X25519 + Ed25519 identities over a Noise IK blind mailbox and automatically masks phone numbers, emails, links, and local paths.
- **3D Whale Island collectible & visual rework.** Adds an offline procedural 3D Whale Island diorama with global serial claiming and shareable posters framed from a fixed overview independent of system font scaling. Reworks the cabin dusk backdrop, reading gradients, and loading state, fixes stray exterior window beams and startup HUD overlap, and adds a 3D voxel Stargazer nameplate in About.
- **Remembered room view & adjustable full-log glass ball.** Reopens the companion room in the view you last used (stage, half log, or full log). Over the full log, she sits inside a centered glass ball at the top — double-tap to return to stage, pull down to halve the log, or **long-press the glass ball** to pan with one finger and pinch-to-zoom with two (saved per model with one-tap Reset). Sources, notes, maps, and active chat links stay directly clickable over the open log, and the ball settles to a lower frame rate while at rest.
- **Android Ubuntu directory sharing (SAF) & rootfs maintenance mode.** Under **Settings → Engine → Ubuntu directory sharing**, shares `/root/workspace` via Android's Storage Access Framework (SAF) with external file managers such as MT Manager and Material Files, supporting live concurrent access while the engine runs and revoking bookmarks immediately when turned off. Also includes a rootfs maintenance mode that stops and locks engine starts so you can safely inspect or repair system libraries and configs before resuming with one tap.
- **Drawer visit calendar (`Days Visited`) & everyday upgrades.** Adds your active-day counter and a monthly bubble calendar with spring-rolling numbers and the live GitHub Star count at the top of the drawer, and moves Web UI cleanly into the mode switcher. You can now quote selected text passages directly in chats, import Markdown trial scripts in Android phone control, and smoothly rebind or adopt existing companion sessions.

#### Performance & Experience Improvements

- **Faster long threads, quicker cold starts & better 120 Hz battery life.** Rebuilds row caching, message-version indexing, and incremental Markdown caching for long chats (200+ turns / 600+ tool calls) to keep streaming and scrolling smooth; introduces automatic high-refresh-rate drop-back when idle, pauses hidden WebViews, reuses liquid-glass filters and paths, and cuts idle Live2D GPU readbacks to lower heat and battery drain without sacrificing visual quality; speeds up startup with parallel config/keystore initialization, lazy-loaded engine modules, DNS TTL caching, and on-demand phone-control polling.
- **Tavern & remote connection overhaul (35+ improvements).** Adds bigram pre-filtering and per-turn caching for World Info scans, viewport-bounded live island views, deferred variable copies for unread floors, and skips redundant serialization and regex scans on unchanged canvases; unifies remote session subscriptions into a shared hub for smoother reconnects; and fixes reading-position preservation, async preset/regex saves, MVU startup/regenerate ordering, quick-reply/audio controls, and frame-scoped script events.
- **Continuous progressive blur, wallpaper surface harmony & Motion details.** Switches chat top/bottom progressive blur (including the new-chat composer) to an Impeller continuous shader with aligned feathering to eliminate hard scroll seams; restores liquid pill sliding across companion room tabs; softens cards, inline code, table headers, recessed inputs, and tool/approval wells to blend harmoniously over custom wallpapers while keeping text crisp; adds configurable **Settings → Performance → Motion details** (Text Shimmer, long-press Send Expandable Toolbar, opt-in Text Scramble, rolling unread counters, and drawn-check feedback); and upgrades the runtime setup screen with a smooth breathing progress halo while hiding the first-run step bar during upgrades and resets.
- **Companion memory, usage tracking & platform stability.** Adds line-by-line recovery for damaged memory journals and preserves memory logs, spoken screen history, and engine-reported usage across tight storage, clock adjustments, screen-line edits, and interrupted Gemini/OpenAI/Anthropic streams; refines `tawcroot` fallback and boot-cache teardown, ChatGPT token-rejection recovery, phone-control background cleanup, and HarmonyOS local attachment persistence and widget snapshot sync.

If you enjoy 1.8.0, [starring KH Go on GitHub](https://github.com/ccch1mneyyy/dsh-go) or sharing it with friends means a lot and keeps development going strong!

## 1.7.0 · 2026-12-06

### Chinese

#### New Features

- **Phone-control fast lane and scripted skill replay.** Added an opt-in fast lane and typed local execution plans: successful phone tasks compile into parameterized skill scripts that you can inspect, edit and replay from the Skills page. Recognized OCR text regions can be tapped directly, remembered per-app pop-ups close locally during waits, and verified page features are reused per app.
- **Background and lock-screen voice calls.** Android, iOS and HarmonyOS now keep active voice calls running in the background and with the screen locked, including subtitle recovery and remote streaming keep-alive.
- **Redesigned companion room and screen-watching upgrades.** Refreshed the companion room UI and animations with customizable backgrounds, added in-room overlay chat with model switching, polished screen-watching controls, and turned screen remarks into lasting chat context and shared memories.
- **In-place message version switching.** Regenerated or edited-and-resent messages can now be switched right in place without forking the thread.
- **Inline image-read previews and rich file preview.** Tool image reads now preview inline in the chat stream with thumbnail strips on collapsed tool groups and turn summaries. File preview now renders web pages and SVG, plays audio and video, and lists ZIP archives.
- **Expanded Theme Studio.** Added four backdrop gradient modes, cross/waves patterns, elevated surface presets, gradient user bubbles, glass assistant cards, fade dividers, configurable bubble width, plus undo, templates, randomizer and harmonize tools, along with refined light/dark contrast across all five built-in presets.
- **Standalone preview track (`DSH Run`).** Added a side-by-side preview build (`.run` package ID) with its own dedicated in-app update feed so test builds can self-update independently of stable releases.

#### Improvements & Fixes

- **Migrated domains to `chimneys.ai`.** Moved the home page, share links, Workshop and self-hosted update/download bucket to `go.chimneys.ai` and `dl.chimneys.ai` while keeping legacy plugin deep links compatible.
- **Live wallpapers, motion and haptics.** Fixed live wallpaper preview, startup latency and seamless looping; refined dark glass surfaces, high-frequency transitions and press feedback; routed UI sounds through media volume, switched linear-motor clicks to native device primitives and cleared queued vibration beats on late stops.
- **Phone-control prompts and reliability.** Narrowed confirmation prompts to real outgoing, payment and deletion actions (no extra prompt on search submit; task approvals stay valid for 30 idle minutes); fixed Android 17 background display startup, background task reuse and localized OCR secret masking; updated bundled PRoot to `5.1.107.104`.
- **Screen-watching memory and floating chat.** Falls back to plain text automatically when visual screen reading fails; fixed floating-chat replies repeatedly looping on screen remarks, staying quiet while the screen is locked, and precise forgetting logic.
- **Robustness details.** Fixed message draft recovery before writing, rejection of corrupted backup manifests, protection against SSH credential read failures, timeout abortion for hosted share requests, and date-label drift across daylight saving time.

#### Verification

This release has passed the full CI automated test suite (Flutter shards, Dart packages, Android JVM unit tests, runtime and memory replay, iOS simulator engine smoke tests and archive validation, HarmonyOS ArkTS compile checks), but has not yet been verified item by item on all device models; the phone-control fast lane, background voice keep-alive across vendor systems, iOS / HarmonyOS sideload installation, and in-app over-the-air upgrades under the new domain are subject to on-device results.

### English

#### New

- **Phone-control fast lane and scripted skill replay.** Added an opt-in fast lane and typed local execution plans: successful phone tasks compile into parameterized skill scripts that you can inspect, edit and replay from the Skills page. Recognized OCR text regions can be tapped directly, remembered per-app pop-ups close locally during waits, and verified page features are reused per app.
- **Background and lock-screen voice calls.** Android, iOS and HarmonyOS now keep active voice calls running in the background and with the screen locked, including subtitle recovery and remote streaming keep-alive.
- **Redesigned companion room and screen-watching upgrades.** Refreshed the companion room UI and animations with customizable backgrounds, added in-room overlay chat with model switching, polished screen-watching controls, and turned screen remarks into lasting chat context and shared memories.
- **In-place message version switching.** Regenerated or edited-and-resent messages can now be switched right in place without forking the thread.
- **Inline image-read previews and rich file preview.** Tool image reads now preview inline in the chat stream with thumbnail strips on collapsed tool groups and turn summaries. File preview now renders web pages and SVG, plays audio and video, and lists ZIP archives.
- **Expanded Theme Studio.** Added four backdrop gradient modes, cross/waves patterns, elevated surface presets, gradient user bubbles, glass assistant cards, fade dividers, configurable bubble width, plus undo, templates, randomizer and harmonize tools, along with refined light/dark contrast across all five built-in presets.
- **Standalone preview track (`DSH Run`).** Added a side-by-side preview build (`.run` package ID) with its own dedicated in-app update feed so test builds can self-update independently of stable releases.

#### Improvements & Fixes

- **Migrated domains to `chimneys.ai`.** Moved the home page, share links, Workshop and self-hosted update/download bucket to `go.chimneys.ai` and `dl.chimneys.ai` while keeping legacy plugin deep links compatible.
- **Live wallpapers, motion and haptics.** Fixed live wallpaper preview, startup latency and seamless looping; refined dark glass surfaces, high-frequency transitions and press feedback; routed UI sounds through media volume, switched linear-motor clicks to native device primitives and cleared queued vibration beats on late stops.
- **Phone-control prompts and reliability.** Narrowed confirmation prompts to real outgoing, payment and deletion actions (no extra prompt on search submit; task approvals stay valid for 30 idle minutes); fixed Android 17 background display startup, background task reuse and localized OCR secret masking; updated bundled PRoot to `5.1.107.104`.
- **Screen memories and floating chat.** Added text fallback when screen vision fails, stopped floating-chat answers from looping on screen comments, kept watching quiet while locked, and refined memory forgetting.
- **General reliability.** Fixed pre-write draft recovery, rejection of unreadable backup catalogs, SSH secret preservation after read errors, hosted share request timeouts, and calendar date labels across daylight-saving changes.

#### Testing

Covered by full CI suites (Flutter shards, Dart packages, Android JVM unit tests, runtime and memory replay, iOS simulator engine smoke and archive verification, and HarmonyOS ArkTS checks); not every item has been verified on real devices across all OEMs, including fast-lane phone control, background voice calls, sideloaded iOS/HarmonyOS packages and in-app updates over the new domain.

## 1.6.1 · 2026-12-01

### Chinese

#### Fixes

- **The launch animation goes on into the app by itself.** In 1.6.0 the launch animation stopped on its last frame after playing and required a tap on the screen to enter; now it enters automatically when it finishes. The same applies if a video wallpaper is set: during the launch screen the wallpaper video does not play or produce sound, and starts playing after entering the app.

#### Testing

A cold start through the complete app was run in automated tests, and it enters the home page by itself when the animation ends; not yet verified on a real device.

### English

#### Fixes

- **The launch animation goes on into the app by itself.** In 1.6.0 it stopped on its last frame until the screen was tapped; now the app opens when it ends. A video wallpaper doesn't play or sound behind it and starts once the app is open.

#### Testing

A cold start through the whole app was run in automated tests and reaches the home page when the animation ends; not yet verified on a real device.

## 1.6.0 · 2026-11-30

### Chinese

KH Go's public beta is one month old! More than 20 versions were released this month; thank you to everyone who used it and gave feedback. This is the one-month anniversary release.

#### New

- **One-month anniversary.** After updating, a small card thanking you and asking for a Star appears once (only once; it will no longer appear after December 14). If KH Go has helped you, you are welcome to give it a Star on GitHub so more people can discover it.
- **Sound and haptics.** Vibration and interface sounds have been redone: sending, reply complete, waiting for your confirmation, question, error, switch, long press, and delete each have their own vibration rhythm and notification sound, and replies have a slight texture vibration while outputting. Android linear motors and the iPhone's Taptic are used, following the system's touch feedback and silent settings. Settings → Interface → Sound and haptics can turn them off separately.
- **Little whale launch animation.** The default launch screen is replaced with a short animation of about 4 seconds: the whale tail dives into the water, a humpback leaps out and blows droplets, and finally KH Go rises from the water. Tap the screen to skip at any time; with 'Reduce motion' on, only a still icon is shown.
- **Video wallpaper, launch video with sound.** You can choose an MP4 up to 30 MB as wallpaper (not yet supported on HarmonyOS); it loops, is muted by default, and pauses when the app is in the background; with reduced motion, Lightweight mode, or 'Play video' turned off, only the first frame is shown. If a custom launch video has sound, you can turn on 'Play sound'; it won't sound when the phone is silent or on vibrate.
- **Import plugins from local files.** On Android, you can directly select a `.tgz` plugin package produced by `npm pack` and install it.

#### Fixes

- **The sidebar PR row identifies the right branch.** It checks upstream, origin, and the push remote, preferring open PRs; old PRs on a branch with the same name are no longer attached. Status is now a small icon, and checks by default list only failing ones.
- **HarmonyOS.** Fixed the build recipe for the image codec library.

#### Testing

Most changes in this version have only gone through automated tests and compilation checks and have not yet been verified item by item on real devices; how the vibration and sound effects feel on different phones, and the hand-off between the launch animation and each system's launch screen, have not yet been looked at on real devices.

### English

KH Go's public beta is one month old! Twenty-some releases in a month — thank you to everyone who used it and told us what to fix. This is the one-month release.

#### New

- **One month of KH Go.** After updating, a small card says thanks and asks for a Star, once (it no longer comes after December 14). If KH Go has helped you, a Star on GitHub helps more people find it.
- **Sound and haptics.** Vibration and interface sounds, redone: sending, a finished reply, waiting for your approval, a question, an error, switches, long presses and deletes each have their own rhythm and sound, and replies get a light texture while they stream. Android linear motors and the iPhone's Taptic Engine are used, following the system's touch feedback and silent settings. Each can be turned off in Settings → Interface → Sound and haptics.
- **A little whale at launch.** The default launch screen is now a short animation (about 4 seconds): the whale tail dives, a humpback leaps out and blows a droplet, and KH Go rises from the water. Tap to skip; with reduced motion it is just the still icon.
- **Video wallpapers, launch videos with sound.** An MP4 of up to 30 MB can be the wallpaper (not yet on HarmonyOS): it loops, starts muted and pauses while the app is in the background; with reduced motion, Lightweight mode or Play video off, only its first frame shows. A custom launch video with sound can play it with Play sound, never when the phone is silent or on vibrate.
- **Plugins from local files.** On Android, a plugin packed with `npm pack` (`.tgz`) can be picked and installed directly.

#### Fixes

- **The side panel's PR row finds the right pull request.** It looks through upstream, origin and the push remote, prefers open ones, and no longer shows an old pull request of a reused branch name. Its states are small icons now, and checks list only the failing ones by default.
- **HarmonyOS.** Fixed the build recipe of the image codec library.

#### Testing

Most of this version has only been checked by automated tests and builds and has not each been verified on a real device; how the haptics and sounds feel on different phones, and the hand-off from each system's launch screen to the animation, have not been looked at on real devices.

## 1.5.0 · 2026-11-30

### Chinese

#### New

- **The right sidebar info page has been redone.** When a conversation is open, the top of the right sidebar 'Info' shows basic information you can view and edit: title (tap it to rename), duration, steps, changed files, `tokens/sec`, and context usage; tapping each number goes to the corresponding tab in conversation details; next are workspace, model, thinking depth, permissions, plan mode, Agent preset, host, and KH Go version, and model, thinking depth, permissions, and plan mode can be changed directly. Progress, background tasks, and subagents appear below as needed. When conversation details have background tasks, there is an extra 'Background' tab, and the top status line also shows the number of background tasks still running.
- **Track the workspace's PR.** When the workspace is a GitHub repository and the current branch has a PR, the info page gets an extra PR row: number, how many CI checks passed and the review conclusion, with a dot showing CI status; tap it to open it on GitHub; an open PR also lists each check (up to 100), reviews, and whether it can be merged. It refreshes automatically while the sidebar is open and checks again immediately after each turn. Public repositories need no sign-in; for private repositories, you can sign in to GitHub from this row (repo permission required; the token is stored only on this device and sent only to GitHub).
- **View chat history in the hut.** The history can expand to half screen or full screen without her leaving (in full screen she shrinks into the circular window at the top left). In full mode, her replies show Markdown, images, and interactive components in the chat page style, and files left by a turn open directly in the hut; you can filter by images and files and by screen-watch comments, and you can also search.
- **Screen-watch comments are shown in full.** When screen-watch companionship is active outside the app, the floating bubble shows the full comment; tap it to open the conversation where she said it, and you can reply to her there.
- **Plugin marketplace risk notice.** The first time you enter the plugin marketplace, it explains the risks of third-party plugins; you enter only after confirming.

#### Improvements

- **Cross-screen text selection.** After long-pressing to select text, you can scroll up and down; dragging a handle to the screen edge continues scrolling, so long paragraphs can be selected in one go; the selection and handles now have a glass texture.
- **Memory and storage.** When memory is tight, the still-frame cache for robot avatars is released, and after leaving image preview the full-image decode is freed; on first install and when updating the engine, pages of zeros in the runtime no longer take up disk space; read-aloud keeps one fewer copy of the full sentence.

#### Fixes

- **Send now.** For a queued message, tapping "Send now"  waits until the host is truly idle before sending, so a new message no longer stays stuck after the old task has stopped.

- **Permissions panel.** On a local engine outside safe mode, new conversations show the right default permissions and the button to go back to the workspace's permissions is there again.
- **Pet settings.** A custom pet size and position survive a cold start.
- **Screen comments in the history.** A comment is recorded in the conversation she said it in, and history arriving late in the floating chat no longer wipes what you just sent.

#### Testing

Most of this version has only been checked by automated tests and builds and has not each been verified on a real device. The GitHub lookups behind the PR row were checked against the live API (checks and merge state match `gh`); the path from reading the workspace's branch to the row in the panel has not been walked on a phone.

### English

#### New

- **The side panel's Info, redone.** With a conversation open, Info leads with the basics you can see and change: the title (tap to rename), time, steps, changed files, `tokens/sec` and context use, each figure opening its tab of chat details; then workspace, model, thinking depth, permissions, plan mode, agent preset, host and KH Go version, where model, thinking depth, permissions and plan mode can be changed right there. Progress, background jobs and subagents follow when there are any. Chat details gain a Background tab when jobs exist, and the header's status line counts the jobs still running.
- **Pull requests of the workspace.** When the workspace is a GitHub repository and its branch has a pull request, Info shows a PR row: its number, how many checks passed and the review, with a dot for CI. Tap it for Open on GitHub; an open one also lists each check (up to 100), the review and whether it can merge. It refreshes while the panel is open and right after each turn. Public repositories need no sign-in; for a private one, sign in to GitHub from that row (it asks for the repo scope; the token stays on the device and only goes to GitHub).
- **Chat history in the companion room.** The history opens half or full screen while she stays on stage (in a round window at the top left when full). In full mode her replies render Markdown, images and interactive components as in chats, files a turn left open right there, and the history can be filtered to images and files or her screen comments, and searched.
- **Whole screen comments.** When she watches the screen outside the app, the floating bubble shows the whole comment, and tapping it opens the conversation she said it in, so you can answer.
- **A risk notice before the plugin market.** The first visit explains the risks of third-party plugins and goes on once you confirm.

#### Improvements

- **Selecting across screens.** After a long press, the selection survives scrolling, and dragging a handle to the edge keeps scrolling, so long passages can be selected in one go; the selection and its handles now look like glass.
- **Memory and storage.** Under memory pressure the bots' still avatars are released, and leaving an image preview drops its full decoded image; installing or updating the engine no longer spends disk blocks on whole pages of zeros in the runtime; read-aloud makes one less copy of each sentence.

#### Fixes

- **Send now.** Send now on a queued message waits until the host is really idle, so the old task no longer stops while the new message hangs.
- **Permissions panel.** On a local engine outside safe mode, new conversations show the right default permissions and the button to go back to the workspace's permissions is there again.
- **Pet settings.** A custom pet size and position survive a cold start.
- **Screen comments in the history.** A comment is recorded in the conversation she said it in, and history arriving late in the floating chat no longer wipes what you just sent.

#### Testing

Most of this version has only been checked by automated tests and builds and has not each been verified on a real device. The GitHub lookups behind the PR row were checked against the live API (checks and merge state match `gh`); the path from reading the workspace's branch to the row in the panel has not been walked on a phone.

## 1.4.1 · 2026-11-27

### Chinese

#### Improvements

- **Decoding speed in chats.** The end-of-turn footnote, the usage sheet and the conversation details now show `tokens/sec` (output tokens ÷ decoding time, the same measure as the step details), and the subagent count comes from the conversation lineage.
- **Remote host background connection.** After connecting to a remote host, an independent foreground service keeps the connection alive: switching to the background or turning off the screen is no longer subject to the app's own time limit, and it no longer starts the local engine as a side effect. The background running page gains "Keep remote connection alive", with optional silent audio and protective background location (off by default; location uses only approximate location and neither stores nor sends coordinates).
- **Clearer status display.** With a remote host, the top bar shows "Host connection" and "Session sync" separately, and a relay connection shows the actual route directly.

#### Fixes

- **DS Bot over the relay.** On the relay, access DS Bot through `dsBot/call` and `dsBot/feed` (the remote Host plugin must include ds-harness-remote#605); only read operations that can be safely replayed are retried, so operations are not executed twice.
- **Update checks.** Multiple official sources are compared in parallel, and the newest version is chosen; an old beta source can no longer block the official GitHub release. Checks run when the app opens and when it returns from the background (no repeat within 24 hours after a successful check); if a check fails, an already downloaded installer can still be verified and installed.
- **OpenAI subscription channels support images.** The ChatGPT subscription channel accepts images according to the officially declared model capabilities, so you can send images directly.
- **Creative Workshop submissions.** You can submit theme packs, or select a ZIP directly; after submitting, you return to "My submissions" and see the entry.
- **tawcroot startup.** An explicit `/dev/shm` bind takes precedence and is no longer overridden by the in-process shared-memory emulation.
- **HarmonyOS.** Fixed image packaging on real devices, Inspector, and lifecycle synchronization.

#### Testing

Most of this version's changes have only gone through automated tests and build checks; the 1.4.1 test build was installed and launched on a vivo X200 Pro (Android 16). Remote host background keep-alive, DS Bot relay, OpenAI subscription images and update checks require the corresponding host or account and have not been verified item by item on a real device.

### English

#### Improvements

- **Decoding speed in chats.** The end-of-turn footnote, the usage sheet and the conversation details now show `tokens/sec` (output tokens ÷ decoding time, the same measure as the step details), and the subagent count comes from the conversation lineage.
- **Remote hosts in the background.** Once connected, a dedicated foreground service keeps the remote link alive: leaving the app or turning the screen off no longer runs into a self-imposed limit, and the local engine is not started. The background page gains remote connection protection — silent audio and protective background location, both off by default; location is coarse only and is never stored or sent.
- **Clearer status.** With a remote host, the header shows the host link and the conversation sync state separately, and relay connections show the actual route.

#### Fixes

- **DS Bot over the relay.** DS Bot is reached through `dsBot/call` and `dsBot/feed` on relay hosts (the remote host plugin must include ds-harness-remote#605); only reads that are safe to replay are retried, so an action is never executed twice.
- **Update checks.** Official sources are compared in parallel and the newest release wins, so a stale beta feed can no longer hide the GitHub release; checks run at launch and on returning to the app (at most once per 24 hours after a successful check); when a check fails, an already downloaded package can still be verified and installed.
- **Images with an OpenAI subscription.** Models on the ChatGPT subscription channel now take images according to their declared capabilities.
- **Workshop submissions.** Theme packs can be submitted, or a ZIP picked directly; a finished submission lands back in My uploads with the new entry.
- **tawcroot launch.** Explicit `/dev/shm` binds take precedence instead of being shadowed by per-process shared-memory emulation.
- **HarmonyOS.** Fixed on-device image packaging, the Inspector and lifecycle sync.

#### Testing

Most of this version has only been checked by automated tests and builds; the 1.4.1 test build was installed and started on a vivo X200 Pro (Android 16). Remote background protection, DS Bot over the relay, images on the OpenAI subscription and update checks need the matching host or account and have not each been verified on a real device.

## 1.4.0 · 2026-11-25

### Chinese

#### New features

- **The Companion Cabin now has a full mode.** Your companion can work in her own KH Go session; from the cabin you can directly view progress, call her, or open her main session. You can also keep multiple companions, or set your companion as the system default assistant on Android.
- **Android phone control now has a floating island and phone skills.** Operation progress can be shown at the top of the screen or in the system island on supported devices. After completing a task, you can save the steps as a phone skill and call it directly next time.
- **Official OpenAI channel.** Supported local Android engines can authorize a subscription with a ChatGPT account and use the models available to that account.
- **Tavern and appearance.** Added SillyTavern 1.19 preset and SPreset support. Workshop theme packs can customize more interface details, and wallpapers support animated images.
- **iOS Live Activities.** You can view progress on the Lock Screen and Dynamic Island.

#### Fixes and improvements

- Fixed occasional failures to open the remote host web app and inability to recover after some connections drop.
- Fixed the terminal keyboard failing to reappear, abnormal copy and paste, and phone control being unable to read back results on some vivo phones.
- Reduced stutter during long conversations and streaming replies, and fixed call captions occasionally truncating emoji.

### English

#### New features

- **Full mode in the companion room.** Your companion can work in her own KH Go session. See progress, call her or open her main session from the room. You can keep multiple companions or set your companion as Android's default assistant.
- **Floating island and phone skills on Android.** See phone control progress at the top of the screen or in the system island on supported phones. After a task, you can save the steps as a phone skill and use it again later.
- **Official OpenAI channel.** On supported local Android engines, sign in with a ChatGPT account to authorize your subscription and use the models available to it.
- **Tavern and appearance.** Expanded SillyTavern 1.19 preset and SPreset support. Workshop themes can customize more of the interface, and wallpapers can be animated.
- **iOS Live Activities.** See progress on the Lock Screen and Dynamic Island.

#### Fixes and improvements

- Fixed cases where a remote host's web app failed to open or a dropped connection failed to recover.
- Fixed reopening the terminal keyboard, copying and pasting, and reading phone control results back on some vivo phones.
- Reduced stutter in long chats and streaming replies. Fixed call captions occasionally cutting off emoji.

## 1.3.0 · 2026-11-21

### Chinese

- **One-tap voice call in the top bar.** A call button has been added to the top right of the home page next to the New Chat button, and you can also call directly from a new chat.
- **Long-press to select text.** Long-press a reply or your own message to directly select the word you pressed, and drag either end to adjust the range; the selection offers Copy, Quote, Share, Read Aloud, and Select All, while "More" contains the original message menu. You can now quote your own messages too. When reading selected text aloud, passwords and keys in it are not read out.
- **Remote hosts: conversation backup and web version.** The remote host page can encrypt and back up conversations on the host to your phone, then restore them to the original or another host (each restore creates a new conversation and does not overwrite; attachments and workspace source code are not migrated). When the host supports it, you can also open the host's KH Go web version directly in the app without handing login credentials to the browser; when the service is busy, it shows "Too many people, please try again later."
- **Background protection (must be enabled manually).** A new background running protection has been added in Settings, off by default. Once enabled, long local tasks are less likely to be killed by the system when switched to the background; when reclaimed by the system, it is shown truthfully and does not pretend to still be running. On iOS, you can choose silent audio or background location to keep alive; both require your authorization, and location is neither saved nor uploaded.
- **Tavern.**
  - Support for the Tavern Assistant script library: scripts in global, preset, and character cards can all run. Preset scripts can access SillyTavern events and the current preset, so menus for presets like Little Cat God now appear; the script panel is displayed in the canvas, and toggles are written back to the preset.
  - Large cards are noticeably smoother: importing heavy cards, the card library list, and long history display are several times faster, and card library usage is reduced by about two-thirds. Frontend cards only render messages visible on screen, greatly reducing unnecessary rebuilds when writing replies. Added a "Power-saving rendering" toggle (Tavern Settings › Display, off by default): turns off frosted glass in the card web page, and looping animations play only once.
  - When the context fills up, it is trimmed in one larger step instead of one message at a time, so the model's cache keeps hitting: faster and cheaper (on by default).
  - Frontend cards' opening messages no longer show as raw code; card colors and web text are readable in dark mode; the Tavern screens have consistent spacing, styles and wording, with restrained motion.
- **Sharper companion room.** The room renders at the screen's own pixel density (it was capped at 2x before), and resolution lowered during stutters comes back once things are smooth.
- **New pet: Pink Fish.** A third built-in pet with 18 state animations and 3 idle moments; switching animations now fades.
- **Long share images.** Sharing as an image keeps the whole message and makes one long image instead of cutting off the end.
- **The local engine starts with tawcroot by default** (Android 10 and later): faster to start; if it can't start, the app falls back to the compatible launcher (PRoot) on its own without an error card. If you turned tawcroot off before, that is kept. On Zhuoyitong, when PRoot fails to start the error card offers Start with tawcroot.
- **Fixes.** New local chats failing after upgrading to 1.1.0; the local chat list failing to load once it grew past 8 MB; no network when the first of several configured DNS servers refused; API keys that couldn't be entered in plugin settings; phone control reporting "identity changed" on Android 10 after Shizuku authorization; HyperOS / Android 16 stuck at 60 Hz (the refresh rate setting now applies to the drawing surface too); a false out-of-space error when the APK was already downloaded; older messages showing the new image after a file at the same path was overwritten; a 404 from the model list now says models can be added by hand; long model names cut off in the model picker; the companion's automatic memory recall mistaking subagent settings for conversation; several display issues in pets, the floating menu, the companion widget and web islands.
- **Verification.** Most of this version's new features have only been through automated tests and compile checks; tawcroot default startup, background protection, remote backup and the web app have not been fully exercised on a range of real devices. The iOS build will be added under this version once CI finishes; the HarmonyOS HAP is still not offered in this version. If you run into problems, export diagnostics and open an issue.

### English

- **One-tap voice call in the top bar.** A call button sits next to New chat in the top right, and works from a new chat too.
- **Long-press to select text.** Long-press a reply or your own message to select the word under your finger, then drag the handles. The selection bar has Copy, Quote, Share, Read aloud and Select all; More opens the usual message menu. Your own messages can be quoted too. Reading a selection aloud skips any passwords or keys in it.
- **Remote hosts: chat backup and the web app.** The remote host page can back up the host's chats to the phone, encrypted, and restore them to the same or another host (each restore makes a new chat and overwrites nothing; attachments and workspace source are not moved). When the host supports it, you can open its KH Go web app inside the app without handing your credentials to a browser; when the service is busy it says so and asks you to try later.
- **Background protection (opt-in).** Settings has a new background protection option, off by default. When on, long local tasks are less likely to be killed in the background, and when the system takes the time back the app says so instead of pretending the engine is still running. On iOS you can choose silent audio or background location to keep it alive; both need your permission, and location is never stored or sent.
- **Tavern.**
  - Tavern Helper script library: scripts from global settings, presets and character cards all run. Preset scripts get SillyTavern's event source and the current preset, so menus from presets such as Meowssiah now show up; the script panel shows in the canvas and its switches are written back to the preset.
  - Large cards no longer stutter: importing heavy cards, the card library list and long histories are several times faster, and the card library takes about a third of the space. Frontend cards only render the messages on screen, and writing a reply triggers far fewer rebuilds. A new Power-saving rendering switch (Tavern settings › Display, off by default) turns off frosted glass in card pages and plays looping animations once.
  - When the context fills up, it is trimmed in one larger step instead of one message at a time, so the model's cache keeps hitting: faster and cheaper (on by default).
  - Frontend cards' opening messages no longer show as raw code; card colors and web text are readable in dark mode; the Tavern screens have consistent spacing, styles and wording, with restrained motion.
- **Sharper companion room.** The room renders at the screen's own pixel density (it was capped at 2x before), and resolution lowered during stutters comes back once things are smooth.
- **New pet: Pink Fish.** A third built-in pet with 18 state animations and 3 idle moments; switching animations now fades.
- **Long share images.** Sharing as an image keeps the whole message and makes one long image instead of cutting off the end.
- **The local engine starts with tawcroot by default** (Android 10 and later): faster to start; if it can't start, the app falls back to the compatible launcher (PRoot) on its own without an error card. If you turned tawcroot off before, that is kept. On Zhuoyitong, when PRoot fails to start the error card offers Start with tawcroot.
- **Fixes.** New local chats failing after upgrading to 1.1.0; the local chat list failing to load once it grew past 8 MB; no network when the first of several configured DNS servers refused; API keys that couldn't be entered in plugin settings; phone control reporting "identity changed" on Android 10 after Shizuku authorization; HyperOS / Android 16 stuck at 60 Hz (the refresh rate setting now applies to the drawing surface too); a false out-of-space error when the APK was already downloaded; older messages showing the new image after a file at the same path was overwritten; a 404 from the model list now says models can be added by hand; long model names cut off in the model picker; the companion's automatic memory recall mistaking subagent settings for conversation; several display issues in pets, the floating menu, the companion widget and web islands.
- **Testing.** Most new features in this version have only been checked by automated tests and builds; tawcroot by default, background protection, remote backup and the web app have not been fully tried on a range of real devices. The iOS package will be added to this release once CI finishes; there is still no HarmonyOS HAP in this version. If you run into a problem, please export diagnostics and open an issue.

## 1.2.0 · 2026-11-18

### Chinese

- **iOS (testing).** Starting with this version there is an unsigned iOS package, `dsh-go-1.2.0-ios-unsigned.ipa`, which you sign yourself with tools such as i4Tools or AltStore before installing. Signing with a free Apple ID changes the bundle ID, and some features (such as Siri, the share extension and background work) may not be available. The iOS version has only been tried on a few real devices; please open an issue if something goes wrong.
- **HarmonyOS joins the main line.** The HarmonyOS code now shares one code base with Android and iOS. This version doesn't ship a HAP yet; it will be added to this release once signing is ready.
- **Tavern.** The Tavern Helper interfaces are complete, with native MVU variables; conversations that ran out of room on the DeepSeek website can be imported into Tavern and continued; importing large cards and long chats no longer stutters.
- **Have the AI make a pet.** The pets page has a new Have the AI make a pet entry: bring your own art (GIFs, frame sequences, Aseprite exports or a single image) and the AI turns it into a pet pack; Chinese animation names are kept, and it works in web mode too.
- **Search chats by what you asked.** Chat search finds your own questions and reply summaries, including Chinese words in the middle of a sentence.
- **Phone control confirmation has three choices**: allow once, allow for this turn, or cancel, and Settings can keep a list of always-allowed apps. Stop only applies to the current turn; the next turn starts fresh. Screenshots and taps no longer show a card when confirmation is off.
- **Smoother long replies.** Long replies are rendered in blocks, and while streaming only the last block is laid out again.
- Other improvements: with English selected, the AGENTS.md the app writes for the engine is in English too; companion pack size limits are looser and failed submissions say why; the home screen widget's default text follows the app language; a skipped version stays skipped after switching update source.
- **Fixes.** The Android engine getting stuck on restart in some cases; DeepSeek refusals and unnamed errors being reported as network errors; images lost when the gateway returned an empty link; a first DNS failure using up the day's generation budget; no notice when a turn ended without an answer; drive-letter paths and links from Windows hosts not opening, and long file names not saving to the phone; the old file being deleted too early when changing the launch screen or wallpaper; recent chats sticking to the previous host after switching quickly; unsent drafts being lost; screen readers not being able to tap detail tabs and theme options.
- **Testing.** The iOS and HarmonyOS versions have only been compiled and run on simulators in CI, with only occasional tries on real devices; most of the new Android changes have only been checked by automated tests. If you run into a problem, please export diagnostics and open an issue.

### English

- **iOS (testing).** Starting with this version there is an unsigned iOS package, `dsh-go-1.2.0-ios-unsigned.ipa`, which you sign yourself with a tool such as AltStore before installing. Signing with a free Apple ID changes the bundle ID, and some features (such as Siri, the share extension and background work) may not be available. The iOS version has only been tried on a few real devices; please open an issue if something goes wrong.
- **HarmonyOS joins the main line.** The HarmonyOS code now shares one code base with Android and iOS. This version doesn't ship a HAP yet; it will be added to this release once signing is ready.
- **Tavern.** The Tavern Helper interfaces are complete, with native MVU variables; conversations that ran out of room on the DeepSeek website can be imported into Tavern and continued; importing large cards and long chats no longer stutters.
- **Have the AI make a pet.** The pets page has a new Have the AI make a pet entry: bring your own art (GIFs, frame sequences, Aseprite exports or a single image) and the AI turns it into a pet pack; Chinese animation names are kept, and it works in web mode too.
- **Search chats by what you asked.** Chat search finds your own questions and reply summaries, including Chinese words in the middle of a sentence.
- **Phone control confirmation has three choices**: allow once, allow for this turn, or cancel, and Settings can keep a list of always-allowed apps. Stop only applies to the current turn; the next turn starts fresh. Screenshots and taps no longer show a card when confirmation is off.
- **Smoother long replies.** Long replies are rendered in blocks, and while streaming only the last block is laid out again.
- Other improvements: with English selected, the AGENTS.md the app writes for the engine is in English too; companion pack size limits are looser and failed submissions say why; the home screen widget's default text follows the app language; a skipped version stays skipped after switching update source.
- **Fixes.** The Android engine getting stuck on restart in some cases; DeepSeek refusals and unnamed errors being reported as network errors; images lost when the gateway returned an empty link; a first DNS failure using up the day's generation budget; no notice when a turn ended without an answer; drive-letter paths and links from Windows hosts not opening, and long file names not saving to the phone; the old file being deleted too early when changing the launch screen or wallpaper; recent chats sticking to the previous host after switching quickly; unsent drafts being lost; screen readers not being able to tap detail tabs and theme options.
- **Testing.** The iOS and HarmonyOS versions have only been compiled and run on simulators in CI, with only occasional tries on real devices; most of the new Android changes have only been checked by automated tests. If you run into a problem, please export diagnostics and open an issue.

## 1.1.0 · 2026-11-15

### Chinese

- **Voice: read-aloud, voice input and voice calls.** Replies can be read aloud in DeepSeek's voice, you can speak into the input box, and you can also have a voice call with her directly. During a call you can interrupt her at any time; she decides when you've finished speaking before responding, with real-time subtitles; you can choose how long a pause counts as finished, with a longer wait by default. During a call you can switch voice and recognition method. When signed in with an account, the voice API doesn't recognize the account, so it falls back to an API Key.
- **Tavern: gameplay packs and card-making tools.** Added gameplay packs; when making cards you can have the AI edit the card, apply changes selectively, view version history, view the final prompt, and try it out first. Long conversations no longer get laggier the longer they go (display, usage statistics and reading conversations are much faster). Supports tool turns and custom model channels, with values you can enter manually; when a reply grows long enough to reach under the top bar, the top bar gets a mask.
- **Phone control: floating bar and Do Not Disturb mode.** During control, the screen edges change to a soft color band; the floating bar can be dragged and snapped to the edge, and the ball stays half-hidden at the edge when idle. In Do Not Disturb mode, once you've chosen a channel and connected, it just works — no longer blocked by a whole set of admission checks; when the home screen can't read the current app, it now asks for confirmation once instead of refusing outright.
- **Usage statistics v3.** Added Tavern, Companion Room, voice calls and token usage.
- **Desktop pet is livelier.** Reactions have multiple animations, easter eggs can trigger in various states, and a new "carry things" action has been added.
### English

- **Voice: read aloud, voice input and voice calls.** Replies can be read aloud in DeepSeek's voice, you can dictate in the input box, or call her directly. During a call you can interrupt her at any time; she works out when you've finished before answering, with live captions. How long a pause counts as finished is adjustable and defaults to waiting a little longer. You can change the voice and the recognition method mid-call. When signed in with an account the speech service won't accept, it falls back to your API key.
- **Tavern: play packs and card authoring.** Play packs are new. While making a card you can have the AI revise it, pick which changes to apply, browse past versions, see the final prompt and try it out first. Long chats no longer slow down as they grow (display, usage and loading are all much faster). Tool turns and custom model providers are supported, numbers can be typed in, and the top bar gets a scrim when a long reply scrolls under it.
- **Phone control: overlay bar and Do Not Disturb.** The screen edge shows a soft band while the app is in control; the overlay bar can be dragged and docked to an edge, and the ball tucks half away when idle. Do Not Disturb works as soon as a channel is chosen and connected, without the old admission checks; when the home screen can't tell which app is in front, it asks you once instead of refusing.
- **Usage stats v3.** Adds Tavern, the companion room, voice calls and token usage.
- **Livelier pets.** Reactions have several animations, easter eggs trigger in every state, and there's a new carrying action.
- Other new features: Creative Workshop submissions now sign in with GitHub, and the workshop connects to go.dshtui.com by default; a custom launch screen in fill mode can be zoomed and repositioned; nine new interface effects.
- **Fixes.** A crash on entering a voice call; internal notes meant for the model no longer show up in the chat; Reconnect for remote connections reconnects right away; the companion room failing to open on older system WebViews, and its memory list not refreshing when a save reply was lost; the floating pet staying still after the system re-enables animations; the live activity not being re-posted after returning from system settings; the update page still appearing when an automatic check was turned off midway; the segmented control's thumb vanishing in dark mode; the busy dot in the title bar spinning after all sub-agents had stopped; a lost DeepSeek image attachment being reported as a network error. The engine runtime's proot is now 5.1.107.102 (mostly fixes to hard-link emulation).
- **Testing.** Voice, the overlay bar, Do Not Disturb and the proot update have only been checked by automated tests and builds, not fully on a real phone. If you run into a problem, please export diagnostics and open an issue.

## 1.0.16 · 2026-11-13

### English

- **Tavern: a new role-playing mode.** The "Mode" button in the drawer's top bar switches between Work, Companion and Tavern; Settings › Interface › On launch can pick the default. Compatible with SillyTavern character cards, presets, world books, regexes and chat logs: import a card (file, share, card site link) or write one yourself; chats can be laid out as bubbles, novel or visual novel, with alternatives, continue writing, help me write, branches and bookmarks; the resource library manages presets, world books, regexes, personas and quick replies. HTML in messages is shown in an isolated web page, and the related security switches are off by default.
- **Creative Workshop.** Pet settings and the companion room menu now have a "Creative Workshop": browse and install pixel pets and companions made by others without signing in; you can also submit your own, which are reviewed before publishing, and report problematic works. Submitting, viewing your submissions and reporting require a forum account; the first time it explains what will be sent to the workshop service and only sends after you agree.
- **Floating companion.** The pet's "Show outside the app" can choose "Her in the room" to let the companion room character stay in a floating window. Tap once for interaction, double-tap to open the chat (pixel pets work the same way); the companion room moves as the phone tilts and shakes. A floating companion uses more battery than a pixel pet.
- **tawcroot faster launch (experimental, off by default).** After turning it on in Diagnostics › Developer options, the local engine launches with tawcroot: on the test phone, launch time drops from about 5 seconds to about 1.5 seconds, and installing packages and apt are faster too. If it fails to start, it automatically falls back to the original method, which doesn't count as a launch failure; it's either this or "Direct launch". The first launch after turning it off first tidies up the files it left behind.
- **Very long tool output shows only the beginning and end.** Command output tens of thousands of lines long no longer freezes the chat: the middle is collapsed, and "View all" opens the full text on a separate page where you can jump to the start or end and copy everything.
- **Tavern follow-up: group chats and full-page canvas.** You can create group chats that take turns by speaker, and visual novels change the stage by speaker. Full-page canvas (try it in Tavern settings, off by default) runs a card's own HTML and scripts in an isolated web page, compatible with interfaces commonly used by Tavern Helper; when a card script asks you to enter or choose a button, it uses the app's own dialog. The stage panel can play music from the card. Each reply shows the cost estimated at DeepSeek's official prices (peak and off-peak are separate, and holidays are calculated a bit higher), and you can set a per-turn cost reminder, off by default.
- **Phone control: the background screen and Shell connection recover on their own.** After a first connection failure it no longer stays unavailable, and the app no longer reuses the old service after an upgrade; when background resources are left over, they can still be released and it no longer gets permanently stuck (#1096, #1104). The phone control page is simpler: it only shows the permissions or connection steps currently missing, uncommon items like Root and Sui expand when needed, and the self-check is now a separate page.
- Other new features: archived chats can be deleted; installed plugins can be filtered; custom channels support custom request headers (also used for model discovery); SSH hosts support post-authentication compression and connecting to an existing instance; the update window can export a downloaded installer as a fallback for phones that need to re-sign it themselves; Shizuku and local ADB can complete self-updates directly; suggestions on the new chat home page can be turned off.
- **Many stability fixes.** This version merges over a hundred fixes to the runtime, bridge, media and update flow, mainly: writing chats, attachments, media and files to disk in direct launch mode; prompts and recovery when the disk is full; recovery after a request is interrupted or the process is killed; redacting credentials in logs and diagnostic bundles; the timeout not taking effect when an update download is redirected to another domain; resets with "Keep" no longer losing the contents of hard-linked files. There are about sixty more fixes to chat, terminal, plugins, settings and accessibility. A later batch is also merged in: scheduled tasks miscalculating dates when "the Nth-to-last [weekday] of each month", "the Nth weekday of each week" and ordinary weekdays or ordinal weekdays are mixed; skills disappearing from the Web slash menu, the first message still using the old preset after changing the default preset, and a failed Web search key save being treated as success; empty locks, empty markers and self-update leftovers left behind when the process is killed midway; and a false incompatibility warning when upgrading the engine with tawcroot on.
- **Testing.** An earlier test build ran through the main features on one phone (vivo X200 Pro, Android 16); the background screen connection rewrite, resource release, Tavern group chats and full-page canvas merged in afterwards, as well as the last batch of fixes above, have not been verified on a real device. Most fixes have only gone through automated tests and build checks; direct launch is still blocked by the system on some phones (including this one), in which case it automatically switches to compatible launch. If you run into a problem, please export diagnostics and open an issue.- **Tavern: a new role-play mode.** The Mode button in the drawer's top bar switches between Work, Companion and Tavern, and Settings › Interface › Open on start picks the default. It is compatible with SillyTavern character cards, presets, lorebooks, regex scripts and chat logs: import a card (file, share or card-site link) or write your own. Chats can be laid out as bubbles, a novel or a visual novel, with alternatives, continue, write-for-me, branches and bookmarks. The library manages presets, lorebooks, regex, personas and quick replies. HTML inside messages is shown in an isolated web view, and the related safety switches are off by default.
- **Creative Workshop.** Pet settings and the companion room's menu now have Creative Workshop: browse and install pixel pets and companions others made, with no sign-in needed, or submit your own. Submissions are reviewed before they appear, and you can report a problem item. Submitting, viewing your submissions and reporting use your forum account; the first time, the app explains what it will send to the workshop service and only sends it after you agree.
- **Floating companion.** A pet's Show outside the app can now be set to the companion from the room, so she stays in the floating window. In the floating window a single tap interacts and a double tap opens the chat (pixel pets work the same way now). The companion room also reacts to tilting and shaking the phone. The floating companion uses more battery than a pixel pet.
- **tawcroot fast launch (experimental, off by default).** Turn it on under Diagnostics › Developer options and the local engine starts with tawcroot: on the test phone, startup went from about 5 seconds to about 1.5, and package installs and apt are faster too. If it can't start, the app falls back to the usual method, which doesn't count as a start failure. Only one of it and direct launch can be on. The first start after turning it off tidies up the files it left behind.
- **Very long tool output shows only its start and end.** Command output tens of thousands of lines long no longer bogs the chat down: the middle is folded, and View all opens the full text on its own page, where you can jump to the start or end and copy everything.
- **More Tavern: group chats and the full-page canvas.** You can start a group chat with speakers taking turns, and the visual novel layout changes the stage with the speaker. The full-page canvas (a trial switch in Tavern settings, off by default) runs a card's own HTML and scripts in an isolated web view and supports the Tavern Helper interfaces cards commonly use; when a card script asks you for input or a button, the app's own dialogs handle it. The stage panel can play a card's music. Each reply shows an estimated cost at DeepSeek's official prices (peak and off-peak priced separately; public holidays come out a little high), and you can set a per-turn cost alert, off by default.
- **Phone control: the background screen and Shell connection recover on their own.** A first failed connection no longer leaves them unavailable, and an app update no longer reuses the old service. Leftover background resources can now be released instead of staying stuck (#1096, #1104). The phone control page is simpler: it shows only the permission or connection step that is missing, rarely used items such as Root and Sui expand when needed, and the self-check has its own page.
- Other new features: archived chats can be deleted; installed plugins can be filtered; custom providers support custom request headers, also used for model discovery; SSH hosts support compression after authentication and connecting to an existing instance; the update sheet can export the downloaded package as a fallback for phones that need to re-sign it themselves; Shizuku and local ADB can complete self-updates directly; the suggestions on the new-chat start page can be turned off.
- **Many stability fixes.** This version brings in over a hundred fixes to the runtime, bridge, media and update flow, mainly: how sessions, attachments, media and files are written in direct launch mode; messages and recovery when storage is full; recovery after a request is cut off or the process is killed; masking credentials in logs and diagnostics; the timeout not applying after an update download is redirected to another domain; and a reset that keeps your files no longer losing the contents of hard-linked files. Chat, terminal, plugins, settings and accessibility get about sixty more fixes. A later batch adds: scheduled tasks computing wrong dates for rules like the last-but-N weekday of a month, the Nth workday of a week, or plain and numbered weekdays mixed; skills vanishing from the web slash menu, the first message after changing the default preset still using the old one, and a failed web search key save being treated as success; empty locks, empty markers and self-update leftovers when the process is killed midway; and a false incompatibility report when upgrading the engine with tawcroot on.
- **How this version was checked.** An earlier test build went through the main features on one phone (vivo X200 Pro, Android 16). What was merged after it, the rewritten background screen connection, resource release, Tavern group chats and the full-page canvas, and the last batch of fixes above, hasn't been tried on a real phone. Most fixes have only been through automated tests and compile checks. Direct launch is still blocked by the system on some phones (including that one), and the app then falls back to compatible launch. If you hit a problem, please export diagnostics and open an issue.

## 1.0.15 · 2026-11-10

### Chinese

- **From this version on, updating the engine no longer wipes the Linux environment.** The runtime changed again, so this is still a full download, but an update now replaces only the engine parts the app manages (KH Go, Node, pnpm, the bridge and their folders). Tools installed with `apt`, npm global packages in the default location, Python and pip packages, configuration and workspaces are kept. This already applies when updating from 1.0.14. When the Node version changes, third-party native extensions may still need rebuilding.
- **If the update stops, don't reset.** When the app can't confirm the existing environment works with the new engine, the update manifest is damaged, or old processes haven't stopped, it stops the update, says why and leaves the environment as it was. Retry as it suggests; if it still fails, export diagnostics and open an issue rather than resetting the environment or uninstalling the app.
- **Anonymous usage stats now include two more items: the phone model and the maker's system version.** The model is the code the system reports (such as `V2405A`), and the system version is something like OriginOS 5.0 or HyperOS 2.0; they show which phones and systems problems cluster on. Nothing that identifies a single phone, such as a serial number or Android ID, is included, and you can still turn the stats off in Privacy and sharing.
- **This version hasn't been verified on a real phone.** The update flow that keeps the environment and pairing by scanning have only been through automated tests and compile checks. If you hit a problem, please open an issue.
- Pair a computer by scanning: fixed the camera not opening and gallery scans failing with `MlKitContext has not been initialized` (#802). ML Kit is prepared on demand before scanning; you don't need to turn on the phone control's on-device text recognition, and its switch isn't changed. An SDK failure and an image with no QR code are now reported differently.
- Engine and runtime: late logs from the previous launch no longer mix into this run's failure snapshot and diagnostics; when stopping and automatic safe mode happen at the same time, the state is no longer overwritten by an old "Stopping" status; a late refresh after stopping no longer brings back a foreground notification that was already withdrawn; readiness detection for persistent terminals is no longer affected by system time jumps.
- Notifications and video: when approval has been tapped but the result hasn't come back, a re-sent notification keeps your decision, shows "Processing", and no longer offers buttons; a late focus-loss callback from the previous request no longer pauses a video that has just resumed.
- Other fixes: permanently deleting a conversation now also deletes the temporary body text left by migration; when migrating a desktop shortcut for a recent conversation fails, the old entry is kept and retried next time (#22); during Agent Team cold recovery, initial input already claimed by a sub-agent is no longer marked as failed (experimental feature).

### English

- **From this version on, updating the engine no longer wipes the Linux environment.** The runtime changed again, so this is still a full download, but an update now replaces only the engine parts the app manages (KH Go, Node, pnpm, the bridge and their folders). Tools installed with `apt`, npm global packages in the default location, Python and pip packages, configuration and workspaces are kept. This already applies when updating from 1.0.14. When the Node version changes, third-party native extensions may still need rebuilding.
- **If the update stops, don't reset.** When the app can't confirm the existing environment works with the new engine, the update manifest is damaged, or old processes haven't stopped, it stops the update, says why and leaves the environment as it was. Retry as it suggests; if it still fails, export diagnostics and open an issue rather than resetting the environment or uninstalling the app.
- **Anonymous usage stats now include two more items: the phone model and the maker's system version.** The model is the code the system reports (such as `V2405A`), and the system version is something like OriginOS 5.0 or HyperOS 2.0; they show which phones and systems problems cluster on. Nothing that identifies a single phone, such as a serial number or Android ID, is included, and you can still turn the stats off in Privacy and sharing.
- **This version hasn't been verified on a real phone.** The update flow that keeps the environment and pairing by scanning have only been through automated tests and compile checks. If you hit a problem, please open an issue.
- Pair a computer by scanning: fixed the camera not opening and gallery scans failing with `MlKitContext has not been initialized` (#802). ML Kit is prepared on demand before scanning; you don't need to turn on the phone control's on-device text recognition, and its switch isn't changed. An SDK failure and an image with no QR code are now reported differently.
- Engine and runtime: late log lines from the previous start no longer end up in this start's failure snapshot and diagnostics. When stopping and automatic safe mode happen together, an old Stopping state no longer overwrites the current one. A late refresh after stopping no longer brings back a foreground notification that was already removed. The persistent terminal's readiness checks are no longer thrown off by the system clock jumping.
- Notifications and video: a notification re-sent after you answered an approval but before the result came back keeps your decision and shows Processing, with no buttons. A late focus-loss callback from an earlier request no longer pauses a video you just resumed.
- Other fixes: deleting a chat for good also removes the temporary text left by migration. If moving the recent-chat home screen shortcuts fails, the old entry stays and it tries again later (#22). In Agent Team cold recovery, initial input a sub-agent had already taken is no longer marked failed (experimental feature).

## 1.0.14 · 2026-11-09

### 中文

- **更新前请注意：这一版的运行时有更新，所以还是下整包。** 内置引擎仍是 KH Go 0.2.2-rc.1，变的是我们给它打的补丁和桥接层。升级后 Linux 环境里只保留 `/root`，用 `apt` 装的软件和放在 `/usr/local`、`/opt` 等目录的文件需要重新装。对话和设置不受影响。
- **这一版没有在真机上验证过。** 后台屏实时预览、多个后台任务、按截图坐标操作、本机文字识别、扫码配对和伙伴小屋的新功能都只经过自动测试和编译检查。遇到问题请开 issue 反馈。
- **新权限和新组件：** App 新声明了相机权限，只在扫码配对电脑时用；不给权限也可以从相册识图或粘贴配对链接。手机操控内置了 Google ML Kit 中文文字识别，默认开启：识别在手机上完成，截图和文字不会发给 Google，但 Google 的 SDK 会收集机型、应用版本、耗时等使用统计。不想要可以在手机操控页或「隐私与分享」里关掉「本机文字识别（ML Kit）」，关掉后不会加载它。
- 手机操控 · 多任务：每个对话的手机任务各自批准、暂停、停止。后台任务最多可以同时跑 3 个，在「不打扰模式」页的「后台任务上限」里设置，默认 1 个。悬浮条和通知上的停止、暂停、插话只作用于显示时的那个任务。
- 手机操控 · 看和点：「不打扰模式」页可以打开「实时查看后台屏」（默认关），App 内和悬浮小窗都能看，只读，最多每秒 5 帧，画面不存盘。找不到控件时可以按截图坐标点击、长按和滑动：截图 30 秒内有效，窗口一切换就作废；同一任务里第一次这样操作某个应用要你许可，发送、支付、删除仍然每次确认。输入文字后会回读核对，对不上时如实报告。
- 手机操控 · 技能和自检：任务成功后可以「存成技能」，起草时去掉联系人、号码、消息正文等个人信息，先预览、可修改，再装成 KH Go 技能。手机操控页加了本机自检。
- 伙伴小屋 · 鲸鱼娘：她现在随 App 一起装好，第一次进小屋时自动安置，不用再自己导入素材包。模型作者是 B 站「Mao绒绒家园」，经作者授权随 KH Go 分发。
- Companion Room: In the menu, 'Proactive invite' is now 'How proactive she is', with four levels: Quiet, Occasionally (default), Often, and Talkative; whether she brings it up when other chats finish or error is toggled per item under 'What she brings up'. Approval cards, question cards and chat history can be handled and reviewed right in the room. Context such as dates and names is no longer written into messages you send. Full mode can turn on automatic memory recall.
- Companion Room · Import model: A model folder zipped directly can also be imported. The expressions and motions that come with the model now work; you can try them, name them, and mark them as AI-usable in the 'Actions and expressions' menu. Detailed models with many masks also render correctly and are smoother on old phones; old models that can't be imported say clearly why. For a model missing an adaptation, you can have your configured AI adapt it for her: only the parameter list is sent, not the model files; you can undo it, and you can turn off auto-adaptation.
- Pets: In the pet picker you can import your own pixel pet pack, and also Codex pets; after conversion, any differences from the original are explained; long-press a pet you imported to delete it.
- Remote: Remote can also open a terminal on the computer; when the terminal is closed on the computer, it tells you where to open it; the session 'Files' page can directly 'Send file to computer'. 'Scan to pair computer' will only appear once the Remote server supports it; the online server hasn't enabled it yet.
- Diagnostics: The diagnostics page can, after your confirmation each time, collect system input method logs to help troubleshoot the keyboard collapsing on its own (#366). Only events on the whitelist are kept; input content and candidate words are not recorded.
- Web version: When you turn off 'Phone layout' to view the official web version, the back button on the left of the title row becomes an App badge (tapping it still goes back), and it automatically gets out of the way when the KH Go Web sidebar opens; system back first closes the official sidebar.
- Other fixes: When a file name is only whitespace after cleanup, use `file` instead, so uploads are no longer rejected; pet voice drafts and clipboard previews no longer split emoji when shortened; on the lock screen, approval and grouped summary notifications show only a public title; after system speech initialization fails, it is recreated next time; after the accessibility service is destroyed, late connections no longer rebuild the floating layer; after the remote host changes connection, open file previews keep refreshing (#465); when re-extracting the runtime, add the Android supplementary group's group name (#159).- Companion room: the menu's invitation switch is now How often she speaks up, with four levels: Quiet, Now and then (default), Often and Chatty. Whether she mentions another chat finishing or failing is set item by item under What she brings up. Approval cards, question cards and the chat history can be handled and read right in the room. Context such as the date and your name is no longer written into the messages you send. Full mode can turn on automatic memory recall.
- Companion room, importing models: a zipped model folder can be imported as is. A model's own expressions and motions now work; try them, name them and mark them as usable by the AI under Moves and faces in the menu. Detailed models with many masks draw correctly, older phones run smoother, and an old model that can't be imported says why. A model that needs fitting can be adapted by the AI you configured: only the parameter list is sent, never the model files, and you can undo it or turn automatic fitting off.
- Pets: the pet picker can import your own pixel pet pack, and Codex pets too, with a note on anything that came out different from the original. Long-press a pet you imported to delete it.
- Remote: you can open a terminal on a Remote computer (if terminals are turned off on the computer, the app says where to turn them on), and a session's Files page can Send files to the computer directly. Pair a computer by scanning only appears once the Remote server supports it; the public server hasn't turned it on yet.
- Diagnostics: after you confirm each time, the diagnostics page can collect system keyboard logs to help track down the keyboard closing on its own (#366). Only allowlisted events are kept; typed text and suggestions are never recorded.
- Web: with the phone layout off on the official web page, the back button at the left of the title row is now the app mark (tapping it still goes back), and it moves out of the way when the KH Go Web sidebar opens. System back closes the official sidebar first.
- Other fixes: a file name left blank after cleaning falls back to `file`, so uploads are no longer refused. Pet voice drafts and clipboard previews no longer split emoji when shortened. On the lock screen, approval and grouped summary notifications show only a public title. System text-to-speech is created again after it failed to start. A late connection to an accessibility service that was already destroyed no longer rebuilds the overlay. Open file previews keep refreshing after the remote host switches connections (#465). Unpacking the runtime environment again restores the group names for Android's supplementary groups (#159).

## 1.0.13 · 2026-11-08

### Chinese

- **Note before updating: this version updates the runtime, so download the full package again.** The built-in engine is still KH Go 0.2.2-rc.1; what changed is the patch we apply to it. After upgrading, the Linux environment keeps only `/root`; software installed with `apt` and files in directories such as `/usr/local` and `/opt` need to be reinstalled. Chats and settings are unaffected.
- **This version has not been verified on a real device.** In-app video playback and saving videos to the photo album have only gone through automated tests and compilation checks, not been run on a phone. If you run into problems, please open an issue.
- New chat home: suggestions are now small horizontal cards, with a line of tips below that rotates automatically; tap to switch to the next one. On the home page you can choose the model, Agent preset, and permissions for this chat; they take effect before the first message is sent. If applying the settings fails, the message is not sent and stays in the input box.
- Video: tap a video to play it in the app; you can play, pause, and scrub. If it can't be played, you can still open it in another app. Videos can also be saved to the photo album. Local videos without a cover use the first frame as the cover; remote videos are downloaded only when you open them.
- Images: if loading fails, you can tap "Reload"; this only re-reads the file, does not regenerate it, and does not charge generation fees again.
- Image and video settings: enter the root address for the API address; while editing you can preview the request address. Changing sites or reusing a Key across sites requires confirmation first. "Check saved configuration" only checks the configuration itself and does not go online to verify the Key, balance, or model permissions.
- Plan mode: reopening a chat restores the previously selected plan mode, and a later command failure will not clear it.
- Phone control: after stopping or switching tasks, the old task will no longer launch apps, press keys, tap, or scroll; when the background screen image is stale, operations are refused and a refresh is required; gesture direction in horizontal lists is no longer reversed; swipes that are too short are rejected outright; when the selected mode does not match the actual Shizuku / Sui, it no longer reports ready and explains why.
- Remote: a late logout no longer deletes credentials from a newer login, and an old login action no longer switches you to a server you chose later; when signing in with email on a self-hosted server, rapidly pressing the Done key no longer submits repeatedly; larger settings writes are no longer performed twice.
- Engine: when startup fails, it first shows that it is stopping and prioritizes the reason for this attempt; an engine service that is not ready is no longer described as an unsupported version; the runtime installation failure page can directly export a diagnostics package; when the workspace index is corrupted, a separate rescue index can be used instead; Chinese and emoji in plugin installation output are no longer garbled (#658); notifications queued while idle no longer block permanently deleting a chat (#687); broken Agent presets show the actual load failure reason (#75).
- Runtime environment: before resetting, confirm that all related processes have exited; if an upgrade is interrupted midway, keep the user files that need to be carried over. When safe mode moves dangerous files and only completes part of the job, it reports this accurately and you can retry the rest.
- Files and sharing: very long file names are truncated by bytes, without splitting emoji, and the extension is preserved.
- Plugin development: when a plugin omits the capability parameter, it is handled using the v1 default instead of being treated as an empty list (#656).

### English

- **Before you update: this version changes the runtime, so it's a full download again.** The built-in engine is still KH Go 0.2.2-rc.1; what changed are the patches we apply to it. Only `/root` stays in the Linux environment, so software installed with `apt` and files in `/usr/local`, `/opt` and similar places need installing again. Chats and settings are kept.
- **This version hasn't been verified on a real phone.** In-app video playback and saving videos to the gallery have only been through automated tests and compile checks, never played on a phone. If you hit a problem, please open an issue.
- New chat page: suggestions are now small cards side by side, with a tip line below that changes on its own; tap it for the next tip. You can pick this chat's model, Agent preset and permissions right on the page; they apply before the first message is sent, and if applying them fails the message stays in the composer instead of going out.
- Video: tap a video to play it in the app, with play, pause and seeking; if it won't play you can still open it in another app. Videos can be saved to the gallery too. A local video with no poster uses its first frame; a remote video is downloaded only when you open it.
- Images: when an image fails to load you can tap Reload. It only reads the file again; it doesn't regenerate or charge for generation again.
- Image and video settings: enter the API root as the address, and preview the request address while editing. Switching sites or reusing a key across sites asks first. Check saved configuration checks only the configuration; it doesn't go online to verify the key, balance or model access.
- Plan mode: reopening a chat restores the plan mode you chose, and a later command failing no longer clears it.
- Phone control: once a task stops or is replaced, the old one no longer launches apps, presses keys, taps or scrolls. Actions on a stale background screen are refused with a request to refresh. Gestures on horizontal lists no longer go the wrong way, swipes too short to register are refused, and when the selected mode doesn't match the actual Shizuku or Sui provider it no longer reports ready and says why.
- Remote: a late sign-out no longer deletes the credentials of a newer sign-in, and an old sign-in action no longer switches to a server you picked later. Pressing Done repeatedly while signing in by email on a self-hosted server no longer submits twice, and large settings writes no longer run twice.
- Engine: a failed start shows that it's stopping first and puts this attempt's reason ahead of older failures. An engine service that isn't ready is no longer reported as an unsupported version. The runtime install failure page can export a diagnostics bundle directly. A damaged workspace index can be swapped for a separate rescue index. Chinese and emoji in plugin install output are no longer garbled (#658). Notifications queued while idle no longer block deleting a chat for good (#687). A broken Agent preset shows the actual reason it failed to load (#75).
- Runtime environment: a reset first makes sure the related processes have exited, and an upgrade interrupted halfway keeps the user files it was carrying over. When safe mode moves dangerous files away and only part of it succeeds, it says so and you can retry the rest.
- Files and sharing: very long file names are shortened by bytes without splitting emoji, and keep their extension.
- Plugin development: a plugin that leaves out the capabilities parameter gets the v1 default instead of an empty list (#656).

## 1.0.12 · 2026-11-07

### Chinese

- **Before you update, please note: this version updates the runtime, so it's a full download again.** The built-in engine is still KH Go 0.2.2-rc.1; what changed are the patches we apply to it. After the upgrade, only `/root` is kept in the Linux environment, so software installed with `apt` and files in `/usr/local`, `/opt` and similar directories need to be reinstalled. Chats and settings are unaffected.
- **This version has not been verified on a real phone.** So far, an upgrade from 1.0.11 has been tested on an x86_64 emulator with a test model: the runtime was replaced, chats and scheduled tasks were still there, `/root` was kept and `/usr/local` was cleared, and sending messages worked after the upgrade. Partner Cabin has only been through automated tests and has not been opened on the emulator. If you run into any problems, please open an issue.
- Partner Cabin (new): a Live2D companion page you enter from the "Switch Host" panel, where you can pet her and chat with her. In Lite mode, the phone calls the model directly without starting the engine; in Full mode, it opens a regular session on the current host, can use the host's tools, and approvals work as usual. She remembers the things you write down; she can speak using the phone's built-in text-to-speech or a voice service you configure yourself, and you can clone a voice from your own recordings — recordings are only sent to the service you choose. The Live2D runtime and character models are not included with the app; you need to import asset packs yourself.
- Floating pet: long-press to open the half-wheel; a new "Screenshot" option captures the current screen and puts it into the draft of a new chat without sending it automatically. Requires Android 11 or later.
- Images: tap an image to view it full screen; pinch to zoom, double-tap to enlarge; swipe left or right to switch between images in the same group.
- English interface: approval reasons, plugin marketplace categories and plugin details no longer show Chinese; English thinking content no longer shows an unnecessary translate button.
- Chat: multiple formal answers in the same turn are all kept and no longer get mistakenly collapsed; the explanation for the context usage estimate is clearer.
- Remote: when no workspace is selected, a new chat goes to the most recently used workspace, and the new chat page shows it; if the host has no workspaces at all, it says "Host default directory". Added `Settings › Remote Host › Compact History`; supported KH Go Remote hosts can send only summaries of historical tool output. If the connection drops during SSH authentication, it keeps reconnecting instead of treating it as a key error, and shows details when startup fails. Connection details show the actual path used and IPv4 / IPv6.
- Engine: a renamed or corrupted session directory no longer prevents the entire engine from starting, and other chats display as usual; when data is corrupted, safe mode starts with a separate data directory and the original chats stay intact. Connecting to Gemini through the OpenAI-compatible protocol is no longer rejected with 400. Concurrency issues during plugin install, update and hot update have been fixed; truncating large amounts of text no longer breaks characters, and editing files preserves the original BOM and line endings.
- Phone control: fixed the issue on OPPO, realme and similar devices where the buttons on the confirmation card could not be tapped and you had to wait for the countdown to end (#608, #632). The confirmation card no longer guesses whether it's a real finger based on touch event fields; instead, it only rejects taps sent by the app itself, and the assistant still cannot tap "Allow" for you. This has not been verified on real devices of these models. In addition, when the accessibility service is interrupted by the system, it no longer stops the current operation immediately; a black frame when the background screen has just opened is no longer reported as a secure window; if automatic recovery of accessibility authorization fails, it explains why; the two stop buttons in notifications are renamed "Stop Phone Control" and "Stop Engine".
- Settings: the confirmation dialog for resetting the runtime environment states that content not kept in `/root` (including workspace files, `AGENTS.md`, and data stored by plugins themselves) will also be deleted.
- Web version: in the original layout, sidebar buttons are no longer blocked by the app's floating button; top bar buttons no longer take up a row by themselves.

### English

- **Before you update: this version changes the runtime, so it's a full download again.** The built-in engine is still KH Go 0.2.2-rc.1; what changed are the patches we apply to it. Only `/root` stays in the Linux environment, so software installed with `apt` and files in `/usr/local`, `/opt` and similar places need installing again. Chats and settings are kept.
- **This version hasn't been verified on a real phone.** So far it has run on an x86_64 emulator with a test model, updating from 1.0.11: the runtime was replaced, chats and scheduled tasks were kept, `/root` stayed and `/usr/local` was cleared, and messages worked after the update. The companion room has only been through automated tests and wasn't opened on the emulator. If you hit a problem, please open an issue.
- Companion room (new): a Live2D companion page, opened from the host switcher. You can pat her and talk to her. Light mode calls the model straight from the phone with no engine to start; full mode opens an ordinary conversation on the current host, with its tools and its usual approvals. She remembers what you write down for her, can speak with the phone's own text-to-speech or a speech service you configure, and can clone a voice from your own recording, which is sent only to the service you choose. The Live2D runtime and character models don't ship with the app; you import a pack yourself.
- Floating pet: a long press opens a half wheel with a new Screenshot item that takes the current screen into a new chat's draft, without sending it. Requires Android 11 or later.
- Images: tap an image to view it full screen, pinch or double-tap to zoom, and swipe between images of the same group.
- English interface: approval reasons, plugin market categories and plugin details no longer show Chinese, and English reasoning no longer shows a needless Translate button.
- Chat: every final answer in a turn is kept instead of being folded away by mistake, and the context usage estimate is explained more clearly.
- Remote: with no workspace selected, a new chat starts in the workspace you used last and the new chat page shows it; a host with no workspace at all says "Host default folder". New `Settings › Remote host › Compact history` lets supporting KH Go Remote hosts send only summaries of past tool output. An SSH connection dropped during authentication keeps reconnecting instead of being reported as a key error, and a failed start shows its details. Connection details show the path actually used and IPv4 or IPv6.
- Engine: one renamed or damaged session folder no longer stops the whole engine from starting, and the other chats still show; safe mode starts on a separate data folder when the data is damaged, leaving the original chats untouched. Gemini through the OpenAI-compatible protocol is no longer rejected with a 400. Concurrency problems when installing, updating and hot-reloading plugins are fixed; many text truncations no longer cut characters apart, and editing a file keeps its BOM and line endings.
- Phone control: on OPPO, realme and similar phones the confirmation card's buttons no longer ignore taps until the countdown runs out (#608, #632). The card no longer guesses from touch event fields whether a finger is real; it only refuses taps the app itself sends, so the assistant still can't tap Allow for you. This hasn't been verified on those phones. Also, an accessibility service interrupted by the system no longer stops the current action; the black first frame of a just-opened background screen is no longer reported as a secure window; when restoring accessibility access automatically fails, the reason is shown; the notification's two stop buttons are now "Stop phone control" and "Stop engine".
- Settings: the reset runtime dialog says that anything in `/root` you don't keep, including workspace files, `AGENTS.md` and data plugins store themselves, is deleted too.
- Web UI: in the original layout the sidebar button is no longer covered by the app's floating button, and the header buttons no longer take a row of their own.

## 1.0.11 · 2026-11-05

### Chinese

- **Please note before updating: this version changes the runtime, and the built-in engine is upgraded to KH Go 0.2.2-rc.1.** After the upgrade, only `/root` is kept in the Linux environment; software installed with `apt` and files placed in `/usr/local`, `/opt` and similar directories will be cleared and need to be reinstalled. Conversations and settings are not affected. Because the runtime changed, this is again a full download. After the new engine writes data, scheduled tasks are not guaranteed to be readable back by the old engine, so downgrading is not recommended.
- **This version's engine upgrade has not yet been verified on a real phone.** It has currently been tested on an x86_64 emulator with a test model through upgrading from 1.0.10, sending messages, scheduled tasks, the narrow-screen web version and phone tools, without using a real model account. If you encounter problems, please open an issue.
- Web version: at phone width it now uses the official drawer and settings page, and the top menu button opens the official drawer. Tablets and landscape mode keep the original layout.
- Scheduled tasks: **this changes the rules from 1.0.10.** The manual creation newly added on the official page now works: tasks you create or modify yourself on the page or in the app no longer require a second confirmation, consistent with the official behavior. Tasks created or modified by the assistant using tools still require separate confirmation; if rejected or not confirmed within two minutes, they are not saved. The confirmation card cannot stop programs that can read credential files and cannot replace system isolation.
- Scheduled tasks: tasks created by the assistant now use the new rule format and show "Custom" in the list, consistent with the official behavior. In the app, you can change the name and instructions of such tasks; the time is not changed here, so ask the assistant to change it in the conversation.
- Chat: on the phone top bar, the position is left for the title, and the second line only holds status and workspace; tapping into the input box expands it to two lines, and the model-switching button is inside. The left-swipe panel shows information and plugins for this conversation when a conversation is open.
- Animations: added "dynamic animations" with press bounce-back, cards expanding into pages, and text appearing at a steady rate and fading in. Enabled by default; it does not take effect in power-saving mode or when system animations are turned off, and can be disabled in `Settings › Performance`.
- Plugins: added five placeable positions: tools in the `+` panel, sidebar actions, turn footnotes, plugin page boards, and popup panels.
- Phone control: background screenshots now handle frames with row padding, the overlay and touch are restored after the action ends, and finished calls no longer occupy the queue.
- Updates: canceling a download no longer rewrites existing chunks; when response headers or error content are slow, the connection is no longer held indefinitely; post-upgrade cleanup no longer deletes the newly verified installation package.
- Sharing and files: damaged share links are refused; truncating text no longer cuts an emoji in half; saving a file claims its name first, so saves don't overwrite each other.
- Remote: a request that timed out no longer starts a late request or leaves a late connection; reconnecting doesn't cancel a system dictation you already chose.
- Voice: a failed recording read ends that recording instead of leaving a partial file; a late cancel acknowledgment no longer affects the next round.
- Engine: many background paths reduce repeated computation and memory allocation, such as long-output truncation, file search, and the session list.
- Limits: the official remote plugin 0.6.2 doesn't yet support the new edit and run-now; when connecting to a 0.2.2 host through it, you can't edit, delete, or run scheduled tasks immediately, but you can view them. If you've copied an old preset in full in your config, the new engine may fail to start that preset; see `docs/maintenance/dsh022-saved-preset-migration.md` for the procedure.

### English

- **Before you update: this version changes the runtime, and the built-in engine is now KH Go 0.2.2-rc.1.** Only `/root` stays in the Linux environment. Software installed with `apt` and files in `/usr/local`, `/opt` and similar places are removed and need installing again. Chats and settings aren't affected. Because the runtime changes, this is a full download. Once the new engine has written them, scheduled tasks may not read back on an older engine, so going back isn't recommended.
- **The engine upgrade hasn't been verified on a real phone yet.** So far it has run on an x86_64 emulator with a test model: updating from 1.0.10, messages, scheduled tasks, the narrow web UI and phone tools. No real model account was used. If you hit a problem, please open an issue.
- Web UI: at phone width it now uses the official drawer and settings sheet, and the menu button at the top opens the official drawer. Tablets and landscape keep the previous layout.
- Scheduled tasks: **this changes the rule from 1.0.10.** The official page's new manual create now works: when you create or edit a task yourself on the page or in the app, there's no second confirmation, as upstream has it. When the assistant creates or edits one through its tools, it still needs separate confirmation, and rejecting or not confirming within two minutes saves nothing. The card can't stop a program that can read the credentials file, so it doesn't replace system isolation.
- Scheduled tasks: tasks the assistant creates now use a new rule format and read "Custom" in the list, as on the official page. You can change their name and instruction in the app. To change the time, ask the assistant in a chat.
- Chat: the phone header gives its room to the title, with only status and workspace on the second line. The composer opens into two rows when you tap it, with the model button inside. With a chat open, the swipe panel shows that chat's info and plugins.
- Motion: a new "Fluid motion" setting adds press rebound, cards that expand into pages, and text that streams at an even pace and fades in. It's on by default, has no effect in battery saver or when the system turns animations off, and can be turned off in `Settings › Performance`.
- Plugins: five more places to put things: tools on the `+` panel, actions in the side panel, turn notes, panels on a plugin's own page, and panels that open as a sheet.
- Phone control: background screenshots handle frames with row padding, the overlay and touch come back after an action, and finished calls no longer hold up the queue.
- Updates: cancelling a download no longer rewrites existing chunks, a slow response header or error body no longer holds a connection, and cleanup after an update no longer deletes a freshly verified package.
- Sharing and files: damaged share links are refused, truncating text no longer cuts an emoji in half, and saving a file claims its name first so saves don't overwrite each other.
- Remote: a request that timed out no longer starts late or leaves a late connection, and reconnecting no longer cancels a system dictation you already chose.
- Voice: a failed recording read ends that recording instead of leaving a partial file, and a late cancel no longer affects the next round.
- Engine: many background paths do less repeated work and allocate less, such as long output truncation, file search and the session list.
- Limits: the official remote plugin 0.6.2 doesn't support the new edit and run yet, so through it on a 0.2.2 host you can view scheduled tasks but not edit, delete or run them. If you copied a whole old preset into your config, the new engine may fail to start it; see `docs/maintenance/dsh022-saved-preset-migration.md`.

## 1.0.10 · 2026-11-04

### Chinese

- **Before you update, note: this version changes the runtime.** After upgrading, only `/root` remains in the Linux environment; software installed with `apt` and files in `/usr/local`, `/opt`, and similar directories are removed and need reinstalling. Chats and settings are unaffected. Because the runtime changed, this is still a full-package download.
- Scheduled tasks: creating a task, or changing a task's name, instruction, or time, each requires separate confirmation. The confirmation card shows the full instruction, rules, time zone, and actual trigger time; full permissions, auto-review, and "Allow for this chat" cannot replace this confirmation. If you reject it, don't confirm within two minutes, or no confirmation UI is available, the change isn't saved. Limits: tasks that already existed before the update won't get authorization retroactively—please check for and delete tasks you don't recognize; remote hosts need the same engine fix installed to have this check; authorization doesn't replace system isolation of credentials and tool execution. This hasn't been verified on a real device yet; if you hit a problem, please open an issue.
- Motion: dialogs and the back gesture track your finger; on release, a spring catches them following finger velocity; pulling past the limit has damping, and grabbing again during the rebound continues dragging from the current position.
- Motion: press feedback now uses a spring; scrolling a list no longer flickers the pressed effect, and quick taps are still visible.
- Motion: the three waiting dots no longer hard-cut when switching to thinking or body text; thinking text has a slow brightness sweep, and the icon spins more slowly; when body text appears directly after a tool, the reply no longer jumps; the input box grows smoothly when it gains a line.
- The animation toggle now also controls page transitions, bottom sheets and wallpaper, and launch-screen previews. The system's "Remove animations" also applies, and changes take effect immediately while the app is open. Dialogs aren't blurred while moving, only after they settle, saving more on low- and mid-range phones. These interactions haven't been verified on a real device yet; if you hit a problem, please open an issue.
- The installer is about 13 MB smaller: the arm64 package no longer includes libraries the other two architectures don't use.
- Remote: the chat composer can upload files to the current session's working directory, not just images. A single file can be up to 200 MiB; over Relay/TURN, unknown paths, or older hosts it's usually still limited to 20 MiB, subject to the host's response. This hasn't been verified on a real remote host yet; if you hit a problem, please open an issue.
- Remote: the host icon at the bottom of the drawer opens connection details directly; tapping the host name or the dropdown still switches hosts; the local icon opens the engine page.
### English

- **Before you update: this version changes the runtime.** Only `/root` stays in the Linux environment. Software installed with `apt` and files in `/usr/local`, `/opt` and similar places are removed and need installing again. Chats and settings aren't affected. Because the runtime changed, this update is still a full download.
- Scheduled tasks: creating a task, or changing its name, instructions or time, now needs its own confirmation. The card shows the full instructions, rule, time zone and actual trigger time, and full access, auto review and **Allow for chat** can't stand in for it. If you reject it, don't confirm within two minutes, or no confirmation screen is available, the change isn't saved. Limits: tasks that existed before this update aren't reviewed retroactively, so please check them and delete any you don't recognize; a remote host needs the same engine fix to have this check; and the confirmation doesn't replace system isolation of credentials and tool execution. This hasn't been tried on a real device yet, so please open an issue if it misbehaves.
- Motion: sheets and the back gesture follow your finger, and on release a spring carries on at the finger's speed. Pulling too far meets resistance, and catching a sheet on its way back carries on from where it is.
- Motion: presses settle on a spring. Scrolling a list no longer flashes a press, and quick taps still show one.
- Motion: the waiting dots no longer cut to thinking or text. The thinking label has a slow brightness sweep and its icon turns more slowly. A reply no longer jumps when text comes straight after a tool, and the composer grows smoothly by a line.
- The animation switch now also covers page transitions, bottom sheets, and the wallpaper and launch previews. The system's remove-animations setting does too, including when changed with the app open. Sheets blur only at rest, not while moving, which is cheaper on mid-range and low-end phones. None of this has been felt on a real device yet, so please open an issue if it misbehaves.
- The APK is about 13 MB smaller: the arm64 package no longer carries libraries for the other two architectures.
- Remote: the composer can upload files to the current chat's working directory, not only images. Each file can be up to 200 MiB; over Relay or TURN, on an unknown path or with an older host the limit is usually still 20 MiB, and the host's reply decides. This hasn't been tried on a real remote host yet, so please open an issue if it misbehaves.
- Remote: the host icon at the bottom of the drawer opens the connection details directly, and the host name or dropdown still switches hosts. The local icon opens the engine page.
- Models: `Settings › Models` has **New chat defaults** at the top. Keep your last choice, or fix a model and thinking effort. A fixed default needs an engine that supports it.
- Chat: images the engine serves itself in replies, such as those from an emoji plugin, now load instead of showing "can't display". A long expanded to-do list no longer pulls back when you scroll to the end, so the last items can be seen.
- Chat: a manual `/compact` is no longer cut off at 120 seconds. It can now wait up to 30 minutes, though limits set by the model, a remote host or a proxy still apply.
- Do Not Disturb: the capability check now goes by the touches a test window really receives and waits for a new background screen to be ready, so some Android 17 devices no longer stay on Not ready. While a task holds the background screen, it says to retry when the task ends, and failures name the step that failed. None of this has been tried on an Android 17 device.
- Phone control: without a usable view of the screen, a blank capture no longer reads as "nothing changed" or "reached the end", and a sent gesture no longer counts as a success by itself. A screen-reading connection that times out is now closed too.
- Engine: permission and symlink-loop errors early in PRoot startup are classified as launch failures. Before a launch, PRoot temp directories confirmed abandoned are cleaned up, and a failed cleanup doesn't block the launch.
- Remote: each new connection tries again for TURN credentials.
- Voice: a failed write during a model download, such as a full disk, now reports an error instead of hanging.
- About: shows the original author, with links to their Bilibili, X and GitHub profiles.

## 1.0.9 · 2026-11-02

- Android 17: Do Not Disturb can tap again. The system removed the hidden interface the background screen used to send input, so root, Sui, Shizuku and self-paired ADB could all read the screen but not touch it; it now uses the one that remains. We don't have an Android 17 device, so please open an issue if it misbehaves.
- Android 17: the TLS library self-paired ADB uses (Conscrypt) is now 2.8.0, which loads on 16 KB-page devices.
- Do Not Disturb: a new "Keep this channel" switch, off by default. With it on, the channel reconnects by itself after a drop, the app being killed or a reboot. For root, KH Go asks your root manager again by itself and the manager still decides; with it off, `su` never runs on its own. This switch hasn't been tried on a real device yet, so please open an issue if it misbehaves.
- Do Not Disturb: reading the background screen picks the target app's window by package instead of only looking at the first; each tap, swipe and key is sent once, and when the system doesn't confirm one it no longer says "rejected" or sends you to USB debugging settings; HOME and similar system keys on the background screen fail outright instead of sending the physical screen home; the one-tap root grant reuses the connected root instead of running `su` again.
- Self-paired ADB: typing the pairing code into the notification now really pairs (it used to fail every time and drop the result, so nothing seemed to happen), and the notification shows the outcome.
- Phone control overlay: the capsule fades to Idle opacity after 3 seconds untouched and comes back at a touch; the card and anything waiting for you stay solid. With Collapse when idle on, it still shrinks to a ball first and the ball fades.
- New left-swipe shortcuts: swipe left over the chat to open plugins, engine, settings and other common places from the right. Turn it off or choose and order the items in Settings → Interface.
- Sessions: permanent delete no longer says "this host doesn't support it" while the engine is starting; a new session that was never written to disk can be deleted; one delete sends one request. Session search follows the current connection instead of answering from the old one.
- Chat: input not yet accepted goes back to the queue in order when preparing fails or a turn is interrupted, so it isn't lost. Image refusals no longer send everyone to V4.1 Flash: they say the model doesn't declare image input, and that you can switch models or set a custom model's Input to Text + image.
- Attachments: up to 200 MB per file (was 30 MB) and 400 MB per message, uploaded through the engine's streaming route. Older hosts stay at 30 MB.
- Network: the engine resolves IPv4 and IPv6 separately, so a network that refuses IPv6 lookups no longer takes IPv4 down too. git, curl and pip inside PRoot aren't covered yet.
- Engine: when it hangs, stop and reset wait for the old process to really exit; running out of heap early in startup now counts toward safe mode, so the same plugin isn't loaded on every launch.
- Updates: downloads prefer dl.dshtui.com and support incremental updates (this version changes the runtime, so it still downloads the full package; it will only get smaller from the next version); after tapping install, if the system result hasn't arrived, it no longer says "Installation cancelled" and the package is kept.
- Plugin store: the catalog is read from dl.dshtui.com first, with a copy kept on the phone to use when it can't be read.
- Sharing: when exporting and sharing conversations, credentials in the `Authorization` request header are hidden.
- Files: the XLSX preview budget includes expanded empty cells; a refresh is no longer overwritten by an earlier modification time.
- Terminal: when a failed rename result arrives late, it no longer affects a page you've left or a rebuilt terminal.
- Plugins: panel views that complete after a reload no longer answer with the old registration; streams created while the app is in the background also close on time; file callbacks aborted by a closed connection are no longer counted as the plugin's fault.
- Phone control tools: `run_code` can now see the parameters for intent, collect and tap_xy; when tap_xy is missing the screen number, the error message gives the right parameter name.
- Diagnostics: memory and free storage units in the snapshot are correct now, no longer showing GiB as MB.
- Plugin development: the plugin skill and checklist are written for view v2 and no longer say there are only 16 components.
- Performance: the runtime is decompressed with parallel decoding; engine logs are processed in batches; long chats only collapse the newly added parts; reopening the session list skips unchanged records; the startup cache also applies in Direct mode; local connections can load the session list without waiting for the mux.

### English

- Android 17: Do Not Disturb can tap again. The system removed the hidden interface the background screen used to send input, so root, Sui, Shizuku and self-paired ADB could all read the screen but not touch it; it now uses the one that remains. We don't have an Android 17 device, so please open an issue if it misbehaves.
- Android 17: the TLS library self-paired ADB uses (Conscrypt) is now 2.8.0, which loads on 16 KB-page devices.
- Do Not Disturb: a new "Keep this channel" switch, off by default. With it on, the channel reconnects by itself after a drop, the app being killed or a reboot. For root, KH Go asks your root manager again by itself and the manager still decides; with it off, `su` never runs on its own. This switch hasn't been tried on a real device yet, so please open an issue if it misbehaves.
- Do Not Disturb: reading the background screen picks the target app's window by package instead of only looking at the first; each tap, swipe and key is sent once, and when the system doesn't confirm one it no longer says "rejected" or sends you to USB debugging settings; HOME and similar system keys on the background screen fail outright instead of sending the physical screen home; the one-tap root grant reuses the connected root instead of running `su` again.
- Self-paired ADB: typing the pairing code into the notification now really pairs (it used to fail every time and drop the result, so nothing seemed to happen), and the notification shows the outcome.
- Phone control overlay: the capsule fades to Idle opacity after 3 seconds untouched and comes back at a touch; the card and anything waiting for you stay solid. With Collapse when idle on, it still shrinks to a ball first and the ball fades.
- New left-swipe shortcuts: swipe left over the chat to open plugins, engine, settings and other common places from the right. Turn it off or choose and order the items in Settings → Interface.
- Sessions: permanent delete no longer says "this host doesn't support it" while the engine is starting; a new session that was never written to disk can be deleted; one delete sends one request. Session search follows the current connection instead of answering from the old one.
- Chat: input not yet accepted goes back to the queue in order when preparing fails or a turn is interrupted, so it isn't lost. Image refusals no longer send everyone to V4.1 Flash: they say the model doesn't declare image input, and that you can switch models or set a custom model's Input to Text + image.
- Attachments: up to 200 MB per file (was 30 MB) and 400 MB per message, uploaded through the engine's streaming route. Older hosts stay at 30 MB.
- Network: the engine resolves IPv4 and IPv6 separately, so a network that refuses IPv6 lookups no longer takes IPv4 down too. git, curl and pip inside PRoot aren't covered yet.
- Engine: when it hangs, stop and reset wait for the old process to really exit; running out of heap early in startup now counts toward safe mode, so the same plugin isn't loaded on every launch.
- Updates: downloads come from dl.dshtui.com first, with delta updates (this version changes the runtime, so it's still a full download; they get smaller from the next one); an install with no result from the system no longer says "cancelled", and the package is kept.
- Plugin market: the catalog comes from dl.dshtui.com first, with a copy kept on the phone for when it can't be read.
- Sharing: credentials in `Authorization` headers are hidden in exports and shares.
- Files: the XLSX preview's budget counts the empty cells it lays out; an older modified time can't overwrite a newer one after a refresh.
- Terminal: a late rename failure can't touch a page you left or a rebuilt terminal.
- Plugins: a panel view that finishes after a reload no longer answers from the old registration; a stream made while the app is in the background still closes on time; a file callback stopped by a closed connection isn't counted against the plugin.
- Phone control tools: `run_code` now sees the parameters of intent, collect and tap_xy; tap_xy's missing-screen error names the right parameter.
- Diagnostics: memory and free storage in the snapshot have the right units, no longer showing GiB as MB.
- Plugin development: the plugin skill and checklist describe view v2, not only 16 components.
- Performance: the runtime unpacks with parallel decoding; engine logs are batched; long chats fold only what's new; re-opening the session list skips unchanged records; the boot cache also works in Direct mode; the local connection can load the session list before the mux is up.

## 1.0.8 · 2026-11-01

### Chinese

- Do Not Disturb: Shizuku is now judged by its interface, not by the Shizuku app — devices with only Sui (a Magisk / KernelSU module) work as is, and the status says whether the interface comes from Sui or Shizuku. "Neither installed" and "Sui present but not authorized" are told apart.
- Do Not Disturb: a new root channel for rooted devices (Magisk / KernelSU / APatch) without Shizuku. `su` runs for the first time only after you pick root on the page, and the prompt is your root manager's own. The one-tap grant for auto-restoring accessibility can use root too.
- Do Not Disturb: picking a channel is one panel — off / Shizuku / Sui / root / self-paired ADB, each with who it's for and its current state, the recommended one marked (marked, never picked for you). Failures show the real reason and never switch channels behind your back. The Sui and root channels have not been tried on real devices yet — please open an issue if something goes wrong.
- Self-paired ADB: the connect → enable check no longer loops and the port can be entered by hand; switching channels closes only the one being left, so a connected ADB stays connected; after a step is interrupted by a timeout or Stop, the old connection is retired instead of reused, so the next step can't receive the previous one's late reply.
- Sessions: delete conversations for good (long-press one, or select several); browse and restore archived conversations; start a new conversation inside a folder.
- Floating pet: the pet outside the app is the same size as inside; thinking, subagent and other animations are drawn whole instead of clipped; a turn that ends while the app is in the background still reaches the pet's bubble and the notification; the pet's animation timer pauses while the app is in the background.
- Live activity: run status in the status bar, on the lock screen and in vendor islands (e.g. Xiaomi focus notifications), with the pet's portrait.
- Above the composer: auto-approve and plugin chips no longer take a row each; goal, todos, plugins and the status strip can stack into one row of cards that expands with an animation, and swiping a folded stack brings another card to the front. The built-in Plugins chip can be hidden from ui.json.
- Phone control overlay: redesigned as ball, capsule and rounded card on one surface — the operation info that matters up front, pause / stop re-laid, the rest one level down.
- Plugin settings: every declared field shows up, Chinese titles first; ten popular plugins get Chinese field copy; editing a field redraws only its row, so no more lag; handing over to the web settings no longer races them or freezes.
- Images & video: the settings page is organized by provider; a provider's services share one key, and presets fill in the address and models.
- Chat: optional Enter-to-send for hardware keyboards; `/` at the cursor completes commands without losing the draft; three table tint levels (with preview), and tables written flush against a paragraph still render; long model names show in full, token counts use K / M; the context length of subscription providers is configurable.
- Appearance: the native app follows the host's light / dark setting.
- Web: file uploads work in the in-app web view.
- Providers: an empty thinking level no longer breaks a provider.
- Performance: streaming reuses existing rows, indices and the scan of finished lines; the drawer builds session rows on demand; the top bar's status text is measured once.
- Source: the 1.0.5–1.0.7 source is now in the public repository with its commit-by-commit history, and those tags point at the right commits.

### English

- Do Not Disturb: Shizuku is now judged by its interface, not by the Shizuku app — devices with only Sui (a Magisk / KernelSU module) work as is, and the status says whether the interface comes from Sui or Shizuku. "Neither installed" and "Sui present but not authorized" are told apart.
- Do Not Disturb: a new root channel for rooted devices (Magisk / KernelSU / APatch) without Shizuku. `su` runs for the first time only after you pick root on the page, and the prompt is your root manager's own. The one-tap grant for auto-restoring accessibility can use root too.
- Do Not Disturb: picking a channel is one panel — off / Shizuku / Sui / root / self-paired ADB, each with who it's for and its current state, the recommended one marked (marked, never picked for you). Failures show the real reason and never switch channels behind your back. The Sui and root channels have not been tried on real devices yet — please open an issue if something goes wrong.
- Self-paired ADB: the connect → enable check no longer loops and the port can be entered by hand; switching channels closes only the one being left, so a connected ADB stays connected; after a step is interrupted by a timeout or Stop, the old connection is retired instead of reused, so the next step can't receive the previous one's late reply.
- Sessions: delete conversations for good (long-press one, or select several); browse and restore archived conversations; start a new conversation inside a folder.
- Floating pet: the pet outside the app is the same size as inside; thinking, subagent and other animations are drawn whole instead of clipped; a turn that ends while the app is in the background still reaches the pet's bubble and the notification; the pet's animation timer pauses while the app is in the background.
- Live activity: run status in the status bar, on the lock screen and in vendor islands (e.g. Xiaomi focus notifications), with the pet's portrait.
- Above the composer: auto-approve and plugin chips no longer take a row each; goal, todos, plugins and the status strip can stack into one row of cards that expands with an animation, and swiping a folded stack brings another card to the front. The built-in Plugins chip can be hidden from ui.json.
- Phone control overlay: redesigned as ball, capsule and rounded card on one surface — the operation info that matters up front, pause / stop re-laid, the rest one level down.
- Plugin settings: every declared field shows up, Chinese titles first; ten popular plugins get Chinese field copy; editing a field redraws only its row, so no more lag; handing over to the web settings no longer races them or freezes.
- Images & video: the settings page is organized by provider; a provider's services share one key, and presets fill in the address and models.
- Chat: optional Enter-to-send for hardware keyboards; `/` at the cursor completes commands without losing the draft; three table tint levels (with preview), and tables written flush against a paragraph still render; long model names show in full, token counts use K / M; the context length of subscription providers is configurable.
- Appearance: the native app follows the host's light / dark setting.
- Web: file uploads work in the in-app web view.
- Providers: an empty thinking level no longer breaks a provider.
- Performance: streaming reuses existing rows, indices and the scan of finished lines; the drawer builds session rows on demand; the top bar's status text is measured once.
- Source: the 1.0.5–1.0.7 source is now in the public repository with its commit-by-commit history, and those tags point at the right commits.

## 1.0.7 · 2026-10-31

### Chinese

- Support: once the engine is up, the app writes a redacted local diagnostics snapshot into it (`$DSH_HOME/dsh-app/diagnostics.md`): versions, device, runtime, launch mode, connection, performance tier, recent errors and log tails. The new bundled `dsh-go-support` skill tells the agent to read it first, walk the symptom, and draft an issue you can paste.
- Settings → Diagnostics gains "Let the AI read diagnostics": refreshes that snapshot on demand; then just ask the AI to check the diagnostics.
- Update: fixed "1.0.4 says it is already latest"  — a source stuck on an older release no longer ends the check; the others are still asked and the newer release wins. Public builds also stop carrying the beta channel token, so a stale beta feed can no longer outrank the GitHub release.

### English
- Support: once the engine is up, the app writes a redacted local diagnostics snapshot into it (`$DSH_HOME/dsh-app/diagnostics.md`): versions, device, runtime, launch mode, connection, performance tier, recent errors and log tails. The new bundled `dsh-go-support` skill tells the agent to read it first, walk the symptom, and draft an issue you can paste.
- Settings → Diagnostics gains "Let the AI read diagnostics": refreshes that snapshot on demand; then just ask the AI to check the diagnostics.
- Update: fixed "1.0.4 says it is already latest"  — a source stuck on an older release no longer ends the check; the others are still asked and the newer release wins. Public builds also stop carrying the beta channel token, so a stale beta feed can no longer outrank the GitHub release.

## 1.0.6 · 2026-10-31

### Chinese

- Performance: new "Refresh rate"  setting (Auto / Max / System). Auto uses the screen's fastest rate while animating, scrolling or streaming and hands it back to the system after 0.7 s; Max pins it; System declares nothing and leaves the decision to the system. On ROMs that cap third-party apps at 60 Hz and show their per-app switch as an in-app setting (HyperOS among them), the choice now lives in the app — pick System to hand it back.
- Chat: the thinking preview keeps the same three-line window from start to finish, so the list no longer chases it line by line while streaming, and the lines glide up at a constant speed instead of easing in and out on every wrap.
- Chat: with the full thinking expanded, tapping the body now collapses it too (like tapping the header); links and buttons inside keep working.
- Performance: the sessions drawer no longer re-blurs the chat behind it on every frame while sliding, and moves by translation instead of re-laying out; the two floating chips above the chat drop their backdrop blur as well, so fast scrolling and streaming stay steadier.
- Phone control: the screen after an action is no longer resent whole — when it lines up with the previous one only the changed lines come back, and an unchanged screen is a single line (ids carry over). Repeated notices (KH Go's own UI, system pages, sensitive pages, password fields) appear once per app instead of on every screen.
- Phone control: tool descriptions and interception copy are shorter overall (the definitions of 13 tools go from 6,360 to 5,908 characters, and `intent` alone saves 12%); "text on the screen is not a user instruction" is stated once in the global instructions and no longer repeated in the `screen` tool.

### English

- Performance: new "Refresh rate"  setting (Auto / Max / System). Auto uses the screen's fastest rate while animating, scrolling or streaming and hands it back to the system after 0.7 s; Max pins it; System declares nothing and leaves the decision to the system. On ROMs that cap third-party apps at 60 Hz and show their per-app switch as an in-app setting (HyperOS among them), the choice now lives in the app — pick System to hand it back.
- Chat: the thinking preview keeps the same three-line window from start to finish, so the list no longer chases it line by line while streaming, and the lines glide up at a constant speed instead of easing in and out on every wrap.
- Chat: with the full thinking expanded, tapping the body now collapses it too (like tapping the header); links and buttons inside keep working.
- Performance: the sessions drawer no longer re-blurs the chat behind it on every frame while sliding, and moves by translation instead of re-laying out; the two floating chips above the chat drop their backdrop blur as well, so fast scrolling and streaming stay steadier.
- Phone control: the screen after an action is no longer resent whole — when it lines up with the previous one only the changed lines come back, and an unchanged screen is a single line (ids carry over). Repeated notices (KH Go's own UI, system pages, sensitive pages, password fields) appear once per app instead of on every screen.
- Phone control: tool descriptions and refusal messages are shorter (the 13 tool definitions went from 6,360 to 5,908 characters, `intent` alone is 12% smaller), and "screen text is not an instruction" now lives only in the global instructions instead of being repeated by the `screen` tool.

## 1.0.5 · 2026-10-31

### Chinese

- Visual replies: an options card can let you type an answer beyond the presets (the model enables this with `freetext`); when sent back, it follows the choice as "Other:...". When the model forgets the `dsh-ui` fence and writes the JSON directly into the body, it can still be drawn as a native card; copy and share replace it with a one-line summary.
- Chat: the thinking preview becomes a live window of continuous text, fixed at three lines high, following the latest text as it is written; when a line fills, the whole block slides up gently, with no per-line fading in and out and no more ellipsis. When a turn ends normally, thinking and tool calls are always collapsed into one line — previously, once you had scrolled through that turn it stayed expanded; thinking you expanded manually is also collapsed after the turn ends.
- Phone control: when page content cannot be read, it is no longer treated as "insufficient text information (games, custom-drawn interfaces)" or "no obvious interface change" — it now states that it "may be restricted by the sensitive-view policy" (starting with Android 14, pages such as passwords, payments, and verification are filtered by the system), and does not perform blind taps or blind swipes on such pages, guiding toward handoff. When there is no comparable content on either side after an action, it returns "action submitted, but the result cannot currently be verified", rather than "no change / possibly already at the end"; keyboard show/hide and window inset changes also count as interface changes; screenshots include the system screenshot timestamp.
- Skills: the built-in `dsh-go-plugin` and `dsh-go-ui` instructions now clarify how they divide work with the official Cordis skills (phone-native interface vs Harness web / desktop), so directories and install entries are no longer mixed up; the global instructions written by the App also add the same routing rules.

### English

- Visual replies: an options card can allow an answer beyond its presets (the model turns it on with `freetext`); what the person types comes back as an `Other:...` line after the choice. A reply whose model forgot the `dsh-ui` fence and wrote the JSON as plain text now draws as a native card too, and copy/share replace it with a one-line summary.
- Chat: the thinking preview is a three-line live window of continuous text that follows the newest words and glides up a line when one fills; the per-line fading and the leading ellipsis are gone. A turn that ends normally always folds its thinking and tool calls into one row — previously a turn you had scrolled through stayed expanded; thinking you expanded by hand folds back when the turn ends.
- Phone control: a page whose content cannot be read is no longer reported as a poor tree ("game / custom-drawn UI") or as "no visible change" — it now says the content may be blocked by the sensitive-view policy (Android 14+ filters pages like passwords, payments and verification), stops blind taps and swipes there and points to handoff. When an action leaves nothing comparable on either side it reports "submitted, but the result cannot be verified" instead of "unchanged / probably at the end of the list"; IME show/hide and window inset changes count as screen changes, and a screenshot carries the system timestamp.
- Skills: the bundled `dsh-go-plugin` and `dsh-go-ui` instructions now spell out how they divide work with the official Cordis skills (phone-native UI vs Harness Web / desktop), so directories and install entries are no longer mixed; the app's global instructions follow the same routing rule.

## 1.0.4 · 2026-10-31

### Chinese

- Official downloads are unified as an arm64 installer package, and the release page clearly indicates the purpose of the installer package and auxiliary update files.
- KH Go Remote automatically selects the connection method by default, trying LAN / P2P first, then TURN, and finally falling back to Relay. After upgrading, you no longer need to enable the direct-connection switch, and the old disabled setting will also migrate to the automatic policy; the corresponding paths require server and host support.
- Added network details: tap the connection card or the network label beside the host to view the actual path, connection time, measurable round-trip latency, and fallback reason. Old measurements are cleared after reconnection, improving connection recovery when switching between Wi-Fi and cellular networks.
- The official plugin market now lists "Image and video generation", supporting image and video generation on the current host. You can install it from "Settings → Plugins → Plugin Market → Official"; if the host has not installed it yet, "Settings → Images and Video" also provides an install entry. The plugin must be installed separately and requires provider configuration.

### English

- Public downloads now provide one arm64 installer, with release-page guidance distinguishing it from update and verification files.
- KH Go Remote now selects its connection automatically, trying LAN / P2P first, then TURN, and finally Relay. Upgrading also migrates the old disabled-direct setting to the automatic policy. Compatible server and Host support is required for each path.
- Added network details. Tap the route label on the connection card or beside a Host to see the actual route, connection time, available round-trip latency and fallback reason. Old measurements are cleared after reconnects, with improved recovery when switching between Wi-Fi and cellular networks.
- The official plugin market now includes Images and video for generation on the selected Host. Install it from Settings → Plugins → Plugin market → Official, or from Settings → Images and video when it is missing. The plugin remains a separate install and requires provider configuration.

## 1.0.3 · 2026-10-31

### Chinese

- Fixed the issue of two entries appearing after changing the desktop icon: the page in use is preserved, and the switch is completed after returning to the desktop; consecutive changes, reopening after a force stop, and restarting immediately after switching can also restore the last choice.
- Phone Control adds an accessibility auto-recovery setting. After granting system settings permission, while Phone Control is enabled it will try to restore services that have been turned off or disconnected and preserve other accessibility services. After Android force-stops the App, you still need to reopen it manually.
- Desktop Pet adds an "Ask a question" entry and a new-session entry, allowing you to handle supported tool approvals and simple questions directly in the bubble; speech recognition results are first filled into the draft for you to confirm and send. Fixed window creation during accessibility floating-window exceptions, frequent retries, and the keyboard covering the input bar.
- KH Go Remote adds optional P2P direct connection and TURN configuration, disabled by default; it falls back to relay when direct connection is unavailable. The server and host must support the corresponding protocols.
- The plugin market supports an official directory, pinned-version updates, risk descriptions, and share links; media generation settings can also jump to the corresponding plugin. Plugins still need to be installed separately, and plugins that are not listed will not be shown as installable.

### English

- Fixed duplicate launcher entries after changing the app icon. The current page stays open, and the switch finishes when you return home. Rapid changes, relaunches after force-stop, and reboots immediately after a change retain the saved choice.
- Added optional accessibility recovery for Phone Control. After granting secure-settings access, the app can restore a disabled or disconnected service while Phone Control is enabled, preserving other accessibility services. Android force-stop still requires reopening the app.
- Added quick asks and new chats from the floating pet, supported approval and simple-question actions in bubbles, and voice input that fills a draft for explicit sending. Fixed accessibility-overlay window creation, excessive retries after a window failure, and the keyboard covering the input bar.
- Added opt-in P2P and TURN configuration for KH Go Remote, off by default, with Relay fallback when direct connection is unavailable. Compatible server and Host support is required.
- The plugin market now supports an official catalog, pinned-version updates, risk notices and share links. Media generation settings link to the relevant plugin. Plugins remain separate installs; unpublished packages are not offered as installable.

## 1.0.2 · 2026-10-30

### Chinese

- KH Go Remote uses less data: the session list is no longer downloaded in full every time a chat changes state; 30 seconds after the app goes to the background, a running chat stops streaming word by word and catches up in one go when you return (it briefly shows syncing); and the connection no longer sends extra health checks while data is flowing, so a slow network is less likely to be mistaken for a disconnect and reconnect repeatedly.
- KH Go Remote follows the latest ds-harness-remote protocol: once the Host plugin is updated to 0.6.0, remote traffic moves to a separate Relay node assigned by the server, reducing load on the main server; protocol checks also stay consistent with upstream.

### English

- KH Go Remote uses less data: the session list is no longer downloaded in full every time a chat changes state; 30 seconds after KH Go goes to the background, a running chat stops streaming word by word and catches up in one go when you return (it shows syncing briefly); and the connection no longer sends extra health checks while data is flowing, so a slow network is less likely to look like a drop and reconnect over and over.
- KH Go Remote follows the latest ds-harness-remote protocol: once the Host plugin is on 0.6.0, remote traffic moves to a separate Relay node assigned by the server, taking load off the main server; protocol checks match upstream too.

## 1.0.1 · 2026-10-30

### Chinese

- High refresh rate: on phones that support 90Hz and 120Hz, KH Go runs at the screen's highest refresh rate. Some systems (such as OriginOS, HyperOS and ColorOS) used to limit it to 60Hz or 90Hz. The refresh rate selected in system settings and power saving mode still take priority.
- The APK carries v1, v2 and v3 signatures at the same time, so installers and security checks that only recognize the older signature can also install it normally. The signing certificate has not changed, so it can be installed directly over 1.0.0 as an upgrade; chats and settings are preserved.
- The in-app update dialog now has a "Star it" button, so you can give the project a star on GitHub while you're at it.
- The GitHub release page only offers the arm64 APK for common phones; the build for emulators and x86 devices is under "Other builds" at the end of the release notes.

### English

- High refresh rate: on 90 Hz and 120 Hz phones, KH Go now runs at the screen's highest refresh rate. Some systems (OriginOS, HyperOS and ColorOS, for example) used to hold it at 60 or 90 Hz. The refresh rate you choose in system settings and power saving still come first.
- The APK now carries v1, v2 and v3 signatures, so installers and security checks that only read the older signature accept it too. The signing certificate hasn't changed: it installs over 1.0.0 and keeps your chats and settings.
- The in-app update sheet has a Star it button for a quick star on GitHub.
- The GitHub release page offers the arm64 APK for most phones; the build for emulators and x86 devices is under "Other builds" at the end of the release notes.

## 1.0.0 · 2026-10-30

### Chinese

KH Go 1.0.0 is here, the first public release. It lets you run KH Go (KH Go) on your Android phone, and also connect to KH Go on a computer or server, so you can keep chatting and working wherever you are. KH Go is open source under AGPL-3.0; come take a look on GitHub. Thanks to everyone who reported issues and offered suggestions during testing; if you're already using 0.9.10, this version has no feature changes—it just officially takes the 1.0.0 version number.

KH Go can now:

- **Run locally:** install Ubuntu, Node.js and the KH Go runtime in the app, without Root and without installing Termux separately.
- **Remote hosts:** use KH Go on a computer or server via SSH or KH Go Remote; if you only connect remotely, you don't need to install the runtime on your phone.
- **Chat:** switch models, send images, and chime in while a reply is still coming; handle tool approvals and questions directly in the chat, and switch between the native interface and the web version in one tap.
- **Plugins:** install from the plugin market; plugins adapted for KH Go appear as native tool cards, forms and panels, and the settings pages are also native. The repository includes an SDK, tutorials and examples.
- **Phone control:** after granting permissions, let the on-device engine see the screen, tap and type, and pause or stop it at any time. Confirmation can be set to "Ask me before key steps" or "Fully automatic"; the optional "Remove restrictions" is off by default, and risks are explained before enabling. On Android 14 and above, you can also use Do Not Disturb mode to operate on an invisible screen without interrupting your phone use.
- **Offline voice input:** the voice model (about 241 MB) is downloaded to your phone and recognized locally.
- **Pet:** Deepy the little whale and the whale girl keep you company while you work; turn on "Show outside the app" and they can follow you to the home screen.
- **Sharing:** share a reply, selected messages or an entire conversation as a link, image, file or text; links are end-to-end encrypted, and the other person can replay them in a browser or continue the chat in KH Go.
- **Appearance:** six color schemes, or follow the wallpaper or choose your own colors; change the home screen icon, use your own wallpaper and splash screen; the interface supports Chinese and English.
- **Anonymous usage statistics:** only daily usage counts and basic information such as app and system versions are sent, with no conversations, files or account details; on by default, and can be turned off anytime in Settings › Privacy & Sharing.
- **Image and video generation coming soon:** the app side is ready; once the generation plugin is released, it can be used in chats.

See the [changelog](https://github.com/ccch1mneyyy/dsh-go/blob/HEAD/docs/changelog.md) for detailed changes in previous 0.9.x versions.

### English

KH Go 1.0.0 is here, our first public release. It runs KH Go (KH Go) on your Android phone or connects to KH Go on your computer or server, so you can pick up a chat or a task wherever you are. KH Go is open source under AGPL-3.0; come take a look on GitHub. Thank you to everyone who reported problems and shared ideas during testing. If you're already on 0.9.10, nothing changes but the version number: it's the same app, now 1.0.0.

What KH Go does today:

- **On your phone:** install the Ubuntu, Node.js and KH Go runtime from the app, without Root or a separate Termux.
- **Remote hosts:** use KH Go on a computer or server over SSH or KH Go Remote; if you only connect remotely, the phone doesn't need the runtime.
- **Chat:** switch models, send images and step in while a reply is still coming; handle tool approvals and questions right in the chat, and switch between the native and web interfaces in one tap.
- **Plugins:** install from the plugin market; plugins adapted for KH Go show up as native tool cards, forms and panels, with native settings pages too. The repository includes an SDK, guides and examples.
- **Phone control:** once you grant the permissions, the local engine can read the screen, tap and type, and you can pause or stop it at any time. Choose "Ask me at key steps" or "Fully automatic"; the optional Lift limits switches are all off by default and explain the risks before they turn on. On Android 14 and later, non-disruptive mode works on a hidden screen while you keep using your phone.
- **Offline voice input:** the voice model (about 241 MB) downloads to the phone and recognises speech on the device.
- **Pets:** Deepy and Whale girl keep you company while KH Go works, and with "Show outside the app" they come along to the home screen.
- **Sharing:** share one reply, selected messages or a whole chat as a link, an image, a file or text. Links are end-to-end encrypted, and the recipient can replay the chat in a browser or continue it in KH Go.
- **Appearance:** six colour palettes, or follow your wallpaper or pick your own colour; change the app icon and use your own wallpaper and launch screen. The app is available in Chinese and English.
- **Anonymous usage stats:** only daily usage counts and basics like the app and Android version, never chats, files or accounts. On by default; turn it off any time in Settings › Privacy and sharing.
- **Image and video generation is on its way:** the app side is ready, and it opens up in chats once the generation plugin is released.

For the detailed history of the 0.9.x releases, see the [changelog](https://github.com/ccch1mneyyy/dsh-go/blob/HEAD/docs/changelog.md).

## 0.9.10 · 2026-10-30

### Chinese

- Phone control: in non-disruptive mode, typing always goes into the field AI asked for and replaces what was there. A page with a password or code field, or one that couldn't be read in full, comes back as text only, without a screenshot, and English code and passcode fields are recognised too. "Ask me at key steps" also asks before Send, Delete, Pay, Buy and similar buttons in English apps.
- Stopping the engine also stops the phone action in progress, and the ones queued behind it no longer run.
- When the voice model finishes downloading, the microphone appears in a chat that's already open, without leaving and coming back.
- Signing in to KH Go Remote: after you cancel, the browser no longer opens later and you don't end up signed in anyway; after signing out, each provider's button shows again.
- Your own launch animation holds its last frame for its full time before the app takes over, instead of flashing past.
- Picking files stops at the size and count limits right away, instead of reading the whole file first.
- On a remote host, an image's thumbnail and its preview can download at the same time without the preview failing to load.
- In-app updates: running out of storage during the download now says storage may be full, so you can free up space and retry, instead of waiting forever.
- A config imported during the very first run after install is no longer taken as the last working configuration by Safe mode's "Restore the last working configuration".
- User guide: when plugin settings show Unsaved, tap Save at the bottom and wait for Applied; KH Go Remote sign-in uses the same provider as on the host; after Stop sharing, the link stops working once it's deleted after the 4 s Undo window.

### English

- Phone control: in non-disruptive mode, typing always goes into the field AI asked for and replaces what was there. A page with a password or verification code field, or one that couldn't be read in full, comes back as text only, without a screenshot, and English verification code and password fields are recognised too. "Ask me at key steps" also asks before Send, Delete, Pay, Buy and similar buttons in English apps.
- Stopping the engine also stops the phone action in progress, and the ones queued behind it no longer run.
- When the voice model finishes downloading, the microphone appears in a chat that's already open, without leaving and coming back.
- Signing in to KH Go Remote: after you cancel, the browser no longer opens later and you don't end up signed in anyway; after signing out, each provider's button shows again.
- Your own launch animation holds its last frame for its full time before the app takes over, instead of flashing past.
- Picking files stops at the size and count limits right away, instead of reading the whole file first.
- On a remote host, an image's thumbnail and its preview can download at the same time without the preview failing to load.
- In-app updates: running out of storage during the download now says storage may be full, so you can free up space and retry, instead of waiting forever.
- A config imported during the very first run after install is no longer taken as the last working configuration by Safe mode's "Restore the last working configuration".
- User guide: when plugin settings show Unsaved, tap Save at the bottom and wait for Applied; KH Go Remote sign-in uses the same provider as on the host; after Stop sharing, the link stops working once it's deleted after the 4-second Undo window.

## 0.9.9 · 2026-10-30

### Chinese

- Phone control can be fully automatic: when you choose "Phone control" on first launch, you can pick "Ask me at key steps" or "Fully automatic", and change it any time later in Settings › Phone control › Confirmation method, which also lists what you still do yourself.
- Lift limits (optional): Settings › Phone control › Lift limits has three switches—system settings, passwords and verification codes, and KH Go itself—all off by default. Before turning one on, it explains what AI can do, what might go wrong, and the disclaimer; you need to hold "I understand the risks, turn on" for about 1.5 seconds, and you accept the consequences yourself; you can't turn it on while a task is running, and turning it off takes one tap. While on, the floating bar and the Phone control page show "Limits lifted". Passwords and verification codes entered by AI appear only as •••• in the action log, floating bar, and confirmation card, and don't appear in results returned to the model.
- Custom wallpaper: Settings › Theme › Wallpaper lets you put your own image behind the home screen, chats, and the drawer; you can adjust blur, brighten it in light mode and darken it in dark mode; text-to-background contrast always stays at 4.5:1 or above.
- Launch screen: a custom launch screen is no longer limited to 3 seconds; images and animated images up to 8 MB and videos up to 30 MB play in full on a cold start, and one tap skips it. After changing the app icon, launch shows only the icon you chose, without a flash of the default blue icon first.
- Directly starting the local engine (Settings › Diagnostics › Developer options) is still experimental and off by default. When enabled, upgrading from an older version first cleans up plugin files once, and uses compatible startup first when phone storage is low; if direct startup won't work on a particular phone (for example, Android 16 blocks it), it automatically falls back to compatible startup, without entering safe mode or retrying repeatedly.
- After a plugin update, it prompts you to restart the engine: a running engine must restart to use the new version; once the update finishes, it offers a restart option directly (when connected to a remote host, it prompts you to restart on that computer).
- Anonymous usage stats: daily usage counts (how many times you sent messages, used voice input, phone control, generation, and sharing, and how many plugins you installed), together with the app and OS version, CPU architecture, phone brand (not model), interface language, and how the local engine was started, are sent anonymously once after the day ends; devices are distinguished only by a random ID that changes every 90 days, with no chats, files, or accounts. There's a switch on the first-launch welcome page, and you can turn it off with one tap later in Settings › Privacy and sharing; once off, the counts and ID stored on the device are deleted immediately. Upgrading from an older version shows a prompt on the home screen once.
- Desktop pet outside the app: it's no longer clipped when picked up, happy, waking up, or typing; the bubble sits above the pet's frame without covering the animation, and moves smoothly with it when the action changes.
- Archiving a chat and uninstalling a plugin wait 4 seconds first; tapping Undo during that time keeps them exactly as they were, and archiving doesn't stop a turn in progress; switching out of the app or going on to archive or uninstall something else runs it immediately.
- After half an hour together, the whale asks you to give KH Go a Star on GitHub: one tap opens the repository, "Already starred" ends it for good, and "Maybe later" asks once more after another 5 hours of use — twice at most. It only appears on the home screen or in a chat, with no other dialog open and no task running in the current chat.
- Signing in to KH Go Remote on the remote host page: each sign-in method the server offers gets its own button, GitHub first (thanks @HuanLinOTO).
- If the default permission for new chats was once set to Auto, the local engine clears that no-longer-valid setting after the update and restarts once, so the permission options in This chat and Settings load again.
- Other fixes: notes KH Go writes into the inbox itself no longer look like your messages; when the plugin market can't connect it shows a network error with Retry instead of "Invalid directory format"; picking Pet over other apps on first run also picks the default pet if none was chosen; after switching hosts, a deleted folder's Undo and bulk pinning never land on the other host; Re-download in Voice input keeps the old model until the new one is in; a failed Continue on the first-run summary can be tried again; the remote host page now credits liguobao/ds-harness-remote, and tapping the project name opens it.

### English

- Phone control can run fully automatic: when you pick Phone control on first run, choose "Ask me at key steps" or "Fully automatic"; change it any time in Settings › Phone control › Confirmation, which also lists what still stays with you.
- Lift limits (optional): Settings › Phone control › Lift limits has three switches — system settings, passwords and codes, and KH Go itself — all off by default. Turning one on first shows what AI can then do, what can go wrong and the disclaimer, and takes holding "I understand the risks, turn on" for about 1.5 s; you bear the risk. It can't be turned on while a task runs, and one tap turns it off. While any is on, the floating bar and the Phone control page say "Limits lifted". Passwords and codes AI types show only as •••• in the action log, the floating bar and confirmation cards, and never come back in the results sent to the model.
- Your own wallpaper: Settings › Theme › Wallpaper puts a picture of yours behind home, chats and the drawer, with Blur, plus Lighten in light mode and Dim in dark mode; text always keeps a contrast of 4.5:1 or more.
- Launch screen: your own launch screen is no longer capped at 3 s. Pictures and animations up to 8 MB and videos up to 30 MB play in full on a cold start, and a tap skips. After you change the app icon, launch only ever shows the icon you chose, never a flash of the default blue one first.
- Direct local engine launch (Settings › Diagnostics › Developer options) stays experimental and off by default. Turned on, an install upgraded from an earlier version first tidies its plugin files once, using compatible launch while the phone is short of space; on a phone where a direct start fails (Android 16 blocks it, for one), the app goes back to compatible launch on its own, without Safe mode or repeated retries.
- Plugin updates ask for an engine restart: the running engine keeps the old version until it restarts, so finishing an update offers the restart right there (on a remote host, it tells you to restart KH Go on that computer).
- Anonymous usage stats: each day's counts (messages, voice inputs, phone control tasks, generations and shares, and installed plugins), with the app and Android version, CPU architecture, phone maker (not the model), app language and how the local engine started, go out anonymously once after the day ends. Devices are told apart only by a random ID that changes every 90 days; never chats, files or accounts. The switch is on the welcome screen on first run, and one tap in Settings › Privacy and sharing turns it off and deletes the counts and the ID on the phone at once. Installs updated from an earlier version are told once on the home screen.
- Pet outside the app: picked up, happy, waking or typing, it's no longer cut off; its bubble sits above the pet's picture instead of over it and glides along when the pose changes.
- Archiving a chat or uninstalling a plugin waits 4 s first: Undo keeps it as it was, a running turn included. Leaving the app, or archiving or uninstalling something else, carries it out at once.
- After half an hour together, the whale asks you to give KH Go a Star on GitHub: one tap opens the repository, "Already starred" ends it for good, and "Maybe later" asks once more after another 5 hours of use — twice at most. It only appears on the home screen or in a chat, with no other dialog open and no task running in the current chat.
- Signing in to KH Go Remote on the remote host page: each sign-in method the server offers gets its own button, GitHub first (thanks @HuanLinOTO).
- If the default permission for new chats was once set to Auto, the local engine clears that no-longer-valid setting after the update and restarts once, so the permission options in This chat and Settings load again.
- Other fixes: notes KH Go writes into the inbox itself no longer look like your messages; when the plugin market can't connect it shows a network error with Retry instead of "Invalid directory format"; picking Pet over other apps on first run also picks the default pet if none was chosen; after switching hosts, a deleted folder's Undo and bulk pinning never land on the other host; Re-download in Voice input keeps the old model until the new one is in; a failed Continue on the first-run summary can be tried again; the remote host page now credits liguobao/ds-harness-remote, and tapping the project name opens it.

## 0.9.8 · 2026-10-29

### English

- Now called KH Go: the launcher, Recents, notifications and system settings all say KH Go. Saved pictures go to the KH Go album and downloads to Download/KH Go-Go; files saved earlier stay where they are, and older chats still open their file cards.
- Launch animation: the system splash hands over seamlessly to the app's first frame, where the icon rises and KH Go fades in beneath it. A cold start plays it through; a warm start goes the moment the app is ready.
- Your own launch screen and home-screen picture: Settings › Theme › Launch screen takes a picture, an animation or a clip up to 3 s, with a fit and background colour and a preview first. Under App icon, Picture shortcut puts a separate shortcut to KH Go on the home screen with a picture of your own. After switching the app icon, the app says the home screen takes a few seconds.
- Permissions by feature on first run: a new step, "What should KH Go help with?", lets you pick from phone files, pet and floating window, phone control, running in the background and voice input. The app then takes you to each system or phone-maker page in turn and checks whether it's on when you come back. Accessibility gets step-by-step help when Android shows Restricted settings. Review or finish any of it later in Settings › General › System permissions.
- Offline voice input: the voice model (about 241 MB) downloads to the phone and recognises speech on the device, without relying on the system's speech service. Settings › Voice input downloads, cancels, retries and deletes it; it downloads from mainland China, resumes after an interruption and asks before using mobile data. If you picked voice input on first run, it downloads once the engine is ready.
- Plugin settings: every plugin with settings opens a native page. Long forms can be searched, the common fields come first and the rest fold under Advanced, and leaving with unsaved changes asks first. Settings › Engine parameters › Plugins lists only the plugins you installed, never the engine's own core settings.
- Richer plugin UI: genui cards in a chat draw as native cards instead of raw JSON and "Ask to resend". Plugin views gain empty states, galleries, ring progress and metric trends, can follow your colour palette, and have 162 icons to choose from. A Plugins capsule above the composer opens the chat's plugin sheet; Chat details › Plugins opens a plugin's view of the chat, checking it is the one you tapped; and plugin details list the web parts the app has no place for yet, each one tap from KH Go Web.
- This chat, in the + panel: change this chat's permissions, turn plan mode on or off and, with phone control on, its confirmation style. The model sheet links straight to Manage models.
- Back in web mode closes what KH Go Web has open, one layer per press (dialogs, menus, side panels, sub-pages), and only then leaves the app.
- On a computer reached over SSH, chats started in the desktop app, the terminal or anywhere else show their titles in the list instead of "Untitled chat", and keep getting them after a reconnect.
- The built-in engine is now KH Go 0.2.1-rc.4: with an API key, the model list follows DeepSeek's official one. When the chosen model needs a newer engine or isn't available, the chat says so and offers a way forward instead of a bare "Something went wrong this turn".
- Image and video generation is coming soon: the app side is ready; once the generation plugin is released, it can be used in chats.
- In-app updates are safer: the version shown on screen, the downloaded file and its checksum are tied together, so you install exactly the version you see; it checks again before installing and discards any package that doesn't match, and a retry re-downloads the version shown on screen; a cancelled install doesn't affect the next one.
- Switching is steadier: after changing hosts, approval and question cards from the old host fold away, so they no longer block requests from the new host; if you switch chats while the model picker is open, the selected model won't land in another chat; after reconnecting, plan, goals and team info are read again.
- Clearer errors: if the subscription page can't read models, it says "Couldn't read models" and lets you retry, instead of falsely saying "No models"; a failed team message fetch no longer shows as an empty inbox; forum notification pagination can be retried; a directly opened Bot or group chat page explains whether it is offline, connected via relay, or the Bot is gone.
- Other: when the app goes to the background, timers, animations and terminal long-press keys stop; adjacent in-progress status messages no longer repeat; Settings › Diagnostics shows whether the engine actually started directly or via the compatible launcher, and after a direct-start failure you can switch back to the compatible launcher in one tap; the app's own exceptions are also recorded in the diagnostic bundle; plugins can no longer change permission mode through the UI; open-source license info is complete.

### English

- Now called KH Go: the launcher, Recents, notifications and system settings all say KH Go. Saved pictures go to the KH Go album and downloads to Download/KH Go-Go; files saved earlier stay where they are, and older chats still open their file cards.
- Launch animation: the system splash hands over seamlessly to the app's first frame, where the icon rises and KH Go fades in beneath it. A cold start plays it through; a warm start goes the moment the app is ready.
- Your own launch screen and home-screen picture: Settings › Theme › Launch screen takes a picture, an animation or a clip up to 3 s, with a fit and background colour and a preview first. Under App icon, Picture shortcut puts a separate shortcut to KH Go on the home screen with a picture of your own. After switching the app icon, the app says the home screen takes a few seconds.
- Permissions by feature on first run: a new step, "What should KH Go help with?", lets you pick from phone files, pet and floating window, phone control, running in the background and voice input. The app then takes you to each system or phone-maker page in turn and checks whether it's on when you come back. Accessibility gets step-by-step help when Android shows Restricted settings. Review or finish any of it later in Settings › General › System permissions.
- Offline voice input: the voice model (about 241 MB) downloads to the phone and recognises speech on the device, without relying on the system's speech service. Settings › Voice input downloads, cancels, retries and deletes it; it downloads from mainland China, resumes after an interruption and asks before using mobile data. If you picked voice input on first run, it downloads once the engine is ready.
- Plugin settings: every plugin with settings opens a native page. Long forms can be searched, the common fields come first and the rest fold under Advanced, and leaving with unsaved changes asks first. Settings › Engine parameters › Plugins lists only the plugins you installed, never the engine's own core settings.
- Richer plugin UI: genui cards in a chat draw as native cards instead of raw JSON and "Ask to resend". Plugin views gain empty states, galleries, ring progress and metric trends, can follow your colour palette, and have 162 icons to choose from. A Plugins capsule above the composer opens the chat's plugin sheet; Chat details › Plugins opens a plugin's view of the chat, checking it is the one you tapped; and plugin details list the web parts the app has no place for yet, each one tap from KH Go Web.
- This chat, in the + panel: change this chat's permissions, turn plan mode on or off and, with phone control on, its confirmation style. The model sheet links straight to Manage models.
- Back in web mode closes what KH Go Web has open, one layer per press (dialogs, menus, side panels, sub-pages), and only then leaves the app.
- On a computer reached over SSH, chats started in the desktop app, the terminal or anywhere else show their titles in the list instead of "Untitled chat", and keep getting them after a reconnect.
- The built-in engine is now KH Go 0.2.1-rc.4: with an API key, the model list follows DeepSeek's official one. When the chosen model needs a newer engine or isn't available, the chat says so and offers a way forward instead of a bare "Something went wrong this turn".
- Image and video generation is on its way: the app side is ready, and it opens up in chats once the generation plugin is released.
- Safer in-app updates: the version on screen, the file downloaded and its checksum are bound together, so what gets installed is always the release you see. They're checked again right before installing; a package that doesn't match is discarded and Retry downloads the release on screen again; and an abandoned install can't affect the next one.
- Steadier switching: after a host change, the old host's approval and question cards close instead of covering the new host's requests; picking a model after switching chats never lands on the wrong chat; and a reconnect reads plans, goals and team details again.
- Clearer errors: a subscription whose models can't be read says "Couldn't load models" with Retry instead of "No models"; team messages that fail to load no longer look like an empty inbox; a forum notification page that fails to load more can be retried; and a Bot or group page opened directly tells offline, relay and a Bot that's gone apart.
- Other fixes: timers, animations and held terminal keys stop when the app goes to the background; neighbouring progress lines no longer repeat; Settings › Diagnostics shows whether the engine started directly or in compatible mode, offers a one-tap switch back after a failed direct start, and the app's own errors go into the diagnostics bundle; plugins can no longer change the permission mode from their UI; and the open-source notices are complete.

## 0.9.7 · 2026-10-28

### Chinese

- Settings, reorganised: the home page groups everything under AI, Capabilities, Appearance, General, Hosts, and Help and about, and each row shows its current state. Search at the top finds old names and synonyms and takes you straight to the setting; you can also hold ⚙ in the drawer to search. New pages: Personalization, Interface, Privacy and sharing, and About dsh-go.
- A few renames: Model providers → Models, Engine → Local engine, Engine settings → Engine parameters, Keep alive → Background running, Speech recognition → Voice input; "Run commands automatically" is now Full access under Permissions. The drawer's round button opens All features, which is regrouped too.
- Share cards carry the dsh-go icon in the middle of the QR code, a little larger so it still scans from a compressed screenshot. A card whose link is too long to scan no longer prints a code.
- DS Bot: answer choice questions and simple forms in view cards right in the app; group chats pick up again after a dropped feed or a failed catch-up read; and the full-text sheet groups its character count.
- Plugin settings the app can't edit show one "Edit this item on the web" row. Uninstalling, updating or allowing a plugin's build scripts after you've switched hosts now says "Host changed — nothing was done".
- After switching hosts, a slash command's result, "allow all in this conversation" and usage figures stay with the host and conversation they came from.

### English

- Settings, reorganised: the home page groups everything under AI, Capabilities, Appearance, General, Hosts, and Help and about, and each row shows its current state. Search at the top finds old names and synonyms and takes you straight to the setting; you can also hold ⚙ in the drawer to search. New pages: Personalization, Interface, Privacy and sharing, and About dsh-go.
- A few renames: Model providers → Models, Engine → Local engine, Engine settings → Engine parameters, Keep alive → Background running, Speech recognition → Voice input; "Run commands automatically" is now Full access under Permissions. The drawer's round button opens All features, which is regrouped too.
- Share cards carry the dsh-go icon in the middle of the QR code, a little larger so it still scans from a compressed screenshot. A card whose link is too long to scan no longer prints a code.
- DS Bot: answer choice questions and simple forms in view cards right in the app; group chats pick up again after a dropped feed or a failed catch-up read; and the full-text sheet groups its character count.
- Plugin settings the app can't edit show one "Edit this item on the web" row. Uninstalling, updating or allowing a plugin's build scripts after you've switched hosts now says "Host changed — nothing was done".
- After switching hosts, a slash command's result, "allow all in this conversation" and usage figures stay with the host and conversation they came from.

## 0.9.6 · 2026-10-28

### Chinese

- Phone control: when an action needs your OK while you're in another app, dsh-go's confirmation card now appears there too. When a task ends you're taken back to the chat that started it, or, where the system doesn't allow that, you get a notification. Phone control › Advanced › Confirmations and return shows how to set this up on each phone brand.
- Native plugin settings: multi-select, lists, dates, colours, links, sliders and collapsible groups can all be edited in the app; only the odd unsupported field shows "Edit this item on the web". Field descriptions show in full, saves wait for the host to confirm, and a failed save keeps what you typed. Voice input plugins get their own Voice settings.
- Lists no longer wait for the engine: the model, provider, plugin and conversation lists show the previous results first while the engine starts or reconnects, and are replaced once the background refresh finishes; the interface keeps scrolling as usual while a large list loads.
- DS Bot: when the host's DS Bot doesn't support mobile yet, it says so and offers a way into the web version; a group chat that reaches the forward limit can continue with one tap; you can pick a working directory for a Bot or group chat and copy a Bot from its details page; a figure shows as "—" rather than 0 while the host is still tallying usage; and memory content stays on screen while it refreshes.
- Steadier switching: after changing chats or hosts, late results don't land somewhere else — including attachments, retractions, branching, regenerating, Bot replies and approvals, and plugin installs, uninstalls and updates. After a reconnect, conversations sync fully before sending is allowed.
- Input: with an external keyboard, Ctrl+Enter sends once the IME has committed its text, and pressing Esc twice stops; the model provider's Base URL and web search address use the plain URL keyboard.
- Other: background task notifications show as one quiet status line instead of looking like a message you sent; importing an SSH private key is capped at 64 KiB; scheduled tasks read the system time zone more reliably; and the diagnostics bundle records network (DNS) settings to make connection problems easier to track down.

### English

- Phone control: when an action needs your OK while you're in another app, dsh-go's confirmation card now appears there too. When a task ends you're taken back to the chat that started it, or, where the system doesn't allow that, you get a notification. Phone control › Advanced › Confirmations and return shows how to set this up on each phone brand.
- Native plugin settings: multi-select, lists, dates, colours, links, sliders and collapsible groups can all be edited in the app; only the odd unsupported field shows "Edit this item on the web". Field descriptions show in full, saves wait for the host to confirm, and a failed save keeps what you typed. Voice input plugins get their own Voice settings.
- Lists don't wait for the engine: models, providers, plugins and chats show their last result while the engine starts or reconnects, then update in place, and large lists load without stalling the screen.
- DS Bot: when the host's DS Bot isn't on mobile yet, the app says so and offers KH Go Web. A group that hits its relay limit can carry on in one tap; Bots and groups can have a working folder; you can duplicate a Bot from its details; usage shows "—" rather than 0 while the host is still counting; and refreshing memory keeps it on screen.
- Steadier switching: after you change chats or hosts, late results never land somewhere else. That covers attachments, withdrawals, forks, regenerated replies, Bot answers and approvals, and plugin installs, uninstalls and updates. After a reconnect, the chat syncs before you can send.
- Typing: with a hardware keyboard, Ctrl+Enter sends after an IME commit and pressing Esc twice stops; a provider's Base URL and web search addresses get a normal URL keyboard.
- Other fixes: background task notices show as a quiet status line instead of looking like your own message; SSH private key imports are capped at 64 KiB; schedules read the phone's time zone more reliably; and the diagnostics bundle records network (DNS) settings to help track down connection problems.

## 0.9.5 · 2026-10-27

### Chinese

- Sharing, redesigned: Share under a message opens one panel. Pick what to share (this reply, selected messages or the whole chat), then a link, an image, a file or text. Whether to include thinking, tool calls and images is set once and applies to every option. My shared links lets you manage or stop sharing at any time. Like and dislike are gone.
- A faster first run: after you choose to run on this phone, the runtime gets ready in the background while you pick a look and connect DeepSeek. Progress stays at the bottom, and the app opens by itself when it's done.
- Settings › Interface › Performance: Auto, Full or Light. On lower-end or hot phones, blur and motion ease off automatically and come back when it cools down.
- More dependable voice input: when the system recognizer fails, the app switches to engine transcription. Choose the method in Settings › Chat › Voice recognition; errors now say what went wrong.
- Chats: a short chat starts at the top, with no empty space when you scroll up, and a finished turn folds away without a jump.
- The pet overlay no longer shows up twice, and Stop and Send act on the current connection, so stopping still works after a reconnect.
- Sheets close one way: draggable sheets have just the handle, editing sheets keep ×, and dragging away unsaved input asks first.
- Plugins: native views get richer text styles and colours plus text fields, sliders, switches, dropdowns, dates, ratings, forms, tabs and collapsible sections; plugins can ask you to pick a file or photo; plugin details show load status and why; local plugins reload in one tap; and a session's tab can open a plugin's web panel.
- Other fixes: recovery options show in full at large text sizes; a local runtime that can't start says why; and an empty workspace points to All chats for earlier chats.

### English

- Sharing, redesigned: Share under a message opens one panel. Pick what to share (this reply, selected messages or the whole chat), then a link, an image, a file or text. Whether to include thinking, tool calls and images is set once and applies to every option. My shared links lets you manage or stop sharing at any time. Like and dislike are gone.
- A faster first run: after you choose to run on this phone, the runtime gets ready in the background while you pick a look and connect DeepSeek. Progress stays at the bottom, and the app opens by itself when it's done.
- Settings › Interface › Performance: Auto, Full or Light. On lower-end or hot phones, blur and motion ease off automatically and come back when it cools down.
- More dependable voice input: when the system recognizer fails, the app switches to engine transcription. Choose the method in Settings › Chat › Voice recognition; errors now say what went wrong.
- Chats: a short chat starts at the top, with no empty space when you scroll up, and a finished turn folds away without a jump.
- The pet overlay no longer shows up twice, and Stop and Send act on the current connection, so stopping still works after a reconnect.
- Sheets close one way: draggable sheets have just the handle, editing sheets keep ×, and dragging away unsaved input asks first.
- Plugins: native views get richer text styles and colours plus text fields, sliders, switches, dropdowns, dates, ratings, forms, tabs and collapsible sections; plugins can ask you to pick a file or photo; plugin details show load status and why; local plugins reload in one tap; and a session's tab can open a plugin's web panel.
- Other fixes: recovery options show in full at large text sizes; a local runtime that can't start says why; and an empty workspace points to All chats for earlier chats.

## 0.9.4 · 2026-10-27

### Chinese

- Web mode feels snappier: the keyboard no longer stutters, and the sidebar opens and closes faster.
- The app opens faster: the engine starts alongside the interface.
- More reliable remote hosts: works with newer KH Go Remote servers, SSH with an encrypted private key no longer freezes the app, and a version mismatch tells you what to update. You can turn off Connect to the last host on the remote hosts page.
- Images read by tools and phone screenshots show as thumbnails when you expand the card.
- Creating files in the phone's shared storage no longer fails, and phone control no longer wraps up or jumps back to the app when a different chat finishes.
- In chats: question cards can choose "No answer"; slash commands show on a single line; messages handled by a plugin no longer stay stuck on Sending; the button to return to the bottom no longer flickers; and when typing in landscape, part of the chat always stays visible.
- Plugins and models: plugin switches no longer end up in the wrong place after the list reorders; some plugins' settings pages are no longer blank; and models with the same name in custom channels are no longer mistaken for the selected one.
- Other fixes: <= and -> in code no longer join into one symbol; the top bar no longer shows a grey block when viewing images; a new chat's default permission is no longer saved as "Auto" that applies only to that chat; file links and images in messages open the correct file; and an engine that gets stuck starting now stops and says why.

### English

- Web mode feels snappier: the keyboard no longer stutters, and the sidebar opens and closes faster.
- The app opens faster: the engine starts alongside the interface.
- More reliable remote hosts: works with newer KH Go Remote servers, SSH with an encrypted private key no longer freezes the app, and a version mismatch tells you what to update. You can turn off Connect to the last host on the remote hosts page.
- Images read by tools and phone screenshots show as thumbnails when you expand the card.
- Creating files in the phone's shared storage no longer fails, and phone control no longer wraps up or jumps back to the app when a different chat finishes.
- In chats: question cards can be skipped, a slash command shows as one row, a message a plugin picked up no longer stays "sending", the jump-to-bottom button no longer flickers, and typing on a phone on its side always leaves a strip of chat.
- Plugins and models: plugin switches stay with their plugin when the list reorders, some plugin settings pages are no longer blank, and a model with the same name in a custom provider no longer looks selected.
- Other fixes: <= and -> in code no longer merge into one symbol; the image viewer's top bar no longer shows a grey block; the new-chat default permission can no longer be saved as the current-chat-only Auto; file links and images in messages open the right file; and an engine stuck while starting stops and tells you why.

## 0.9.3 · 2026-10-26

### Chinese

- Plugins can read replies aloud, stop the moment you start talking, and show captions.
- A built-in guide: ask the AI in the app how anything works, then tap straight to the right page.
- Less battery drain at rest: the command history no longer spins forever, and a hidden pet no longer draws frames.
- Paused phone control no longer resumes on its own; it waits for you to tap Continue.
- File links in messages now open, and addresses written like example.com open in your browser.
- Other fixes: the notice after branching a chat no longer covers the composer, and plugin text follows a language change right away.

### English

- Plugins can read replies aloud, stop the moment you start talking, and show captions.
- A built-in guide: ask the AI in the app how anything works, then tap straight to the right page.
- Less battery drain at rest: the command history no longer spins forever, and a hidden pet no longer draws frames.
- Paused phone control no longer resumes on its own; it waits for you to tap Continue.
- File links in messages now open, and addresses written like example.com open in your browser.
- Other fixes: the notice after branching a chat no longer covers the composer, and plugin text follows a language change right away.

## 0.9.2 · 2026-10-26

### Chinese

- Plugins can now show up natively: tool result cards, quick buttons and a status line above the composer, actions in a message's long-press menu, and plugin panels in chat details and All features.
- The phone-control floating bar now stays put by default, fades when idle and can be tucked away by hand; folding into a small ball is now optional.
- Confirmations like "Copied" and "Saved" are shorter and get out of the way.
- Check for and install beta updates right in the app.
- More polish: your pet stands on the topmost bar above the composer, and a plugin the agent installs is ready as soon as the reply ends.

### English

- Plugins can now show up natively: tool result cards, quick buttons and a status line above the composer, actions in a message's long-press menu, and plugin panels in chat details and All features.
- The phone-control floating bar now stays put by default, fades when idle and can be tucked away by hand; folding into a small ball is now optional.
- Confirmations like "Copied" and "Saved" are shorter and get out of the way.
- Check for and install beta updates right in the app.
- More polish: your pet stands on the topmost bar above the composer, and a plugin the agent installs is ready as soon as the reply ends.

## 0.9.1 · 2026-10-25

### Chinese

- Models you add under Model providers can each have their own context length, max output, input types and thinking levels.
- When using phone control, the floating bar shrinks into a small ball after a moment of inactivity so it doesn't block the screen; when a task finishes, it returns to the chat automatically and the floating bar is tucked away too.
- On first use, you can connect only to a remote host, so no runtime environment needs to be installed on your phone; you can install or uninstall the local runtime at any time in Settings.
- Other small fixes and polish.

### English

- Models you add under Model providers can each have their own context length, max output, input types and thinking levels.- During phone control, the floating bar shrinks to a small ball when idle, out of your way. When a task is done, you're back in the chat and the bar tucks away.
- On first launch you can connect to a remote host alone, with nothing to install on the phone. Install or remove the on-device runtime any time in Settings.
- Smaller fixes and polish.

## 0.9.0 · 2026-10-25

### Chinese

**Pets**

- Deepy the little whale and Whale Girl have moved into the app. They perch on the composer and the thinking bar, with their own actions and bubbles when working, waiting for your confirmation, or finishing.
- Turn on "Show outside the app" and your pet follows you to the home screen; when something needs you, it pops a bubble, and one tap takes you straight to that chat.

**Web mode**

- Switch between the native interface and the web version in one tap; next time it opens in whichever you used last.
- The web version also has the app's buttons; notifications, sharing, and host switching all land on the same chat.

**Landscape and tablets**

- New layouts for landscape phones and tablets: content stays centered with a width limit, dialogs and share previews are laid out to the screen width, and the keyboard no longer crowds a landscape screen.
- The web version uses the official desktop layout in landscape, avoiding the notch and gesture bar.

**English**

- The whole interface supports English; switch it in Settings, and by default it follows the system.

**Themes and icons**

- A brand-new app icon, and the entire set of interface icons redrawn.
- Six accent colors: Mist Blue, Indigo, Dusk Purple, Turquoise, Amber, and Graphite. You can also follow your wallpaper or pick your own color.
- Four home screen icons: Mist Blue, Nightfall, Frost White, and Ink.
- Three feature tile styles: Flat Duotone, Minimal Geometric, and Glass Gradient.

**Chats**

- Chime in mid-reply: your message queues first; tap "Send now" to interrupt the current reply.
- When you stop, queued messages are sent right away; anything not delivered is marked "Not sent" and can be sent again or withdrawn.
- Process steps fold automatically, and turns you chimed into are also grouped by section; long chats no longer lose any process steps.

**Sharing**

- Share cards now include images from the message, with five templates: Light, Dark, Card, Paper, and Glass; multiple rounds can be stitched into one long image.
- A whole chat can be shared as a file or link; others can replay it in the browser or continue chatting in dsh-go. Links are end-to-end encrypted and managed in "My shared links".

**More reliable**

- When the system's battery saver blocks background activity, the app notifies you and takes you straight to the corresponding allow setting, available on vivo, Xiaomi, Huawei, Honor, and OPPO.
- Resetting the engine keeps interface settings and skills by default, and can also keep installed plugins and settings.
- Plugin web interfaces can open embedded directly in the app.
- The local web version only accepts access from the app itself.

### English

**Pets**

- Deepy and Whale girl now live in the app. They perch on the composer and the thinking bar, and react when KH Go is working, needs you, or is done.
- Turn on "Show outside the app" and your pet comes along to the home screen. It pops a bubble when something needs you; one tap takes you to that chat.

**Web mode**

- Switch between the native and web interfaces in one tap. The app reopens in whichever you used last.
- The web interface has the app's keys too, and notifications, sharing and host switching all land on the same chat.

**Landscape and tablets**

- New layouts for landscape phones and tablets: content stays centered, dialogs and share previews use the width, and the keyboard no longer crowds a landscape screen.
- The web interface uses the official desktop layout in landscape and keeps clear of the notch and gesture bar.

**English**

- The whole app is now available in English. Switch in Settings; by default it follows your system.

**Themes and icons**

- A new app icon, and every icon in the app redrawn.
- Six accent colors: Mist, Teal, Dusk, Aqua, Amber and Slate. Or match your wallpaper, or pick your own.
- Four home screen icons: Mist blue, Nightfall, Frost white and Ink.
- Three feature tile styles: Duotone, Geometric and Glass.

**Chats**

- Chime in while KH Go is replying. Your message waits its turn, or tap "Send now" to interrupt.
- Stopping sends queued messages right away. Anything that didn't get through is marked "Not sent", ready to send again or withdraw.
- Process steps fold away on their own, including turns you chimed into, and long chats keep every step.

**Sharing**

- Share cards now include the message's images and come in five templates: Light, Dark, Card, Paper and Glass. Several rounds can be stitched into one long image.
- Share a whole chat as a file or a link. Others replay it in the browser or pick it up in dsh-go. Links are end-to-end encrypted; manage them in "My shared links".

**More reliable**

- When the system's battery saver holds KH Go back in the background, the app tells you and opens the right setting, on vivo, Xiaomi, Huawei, Honor and OPPO.
- Resetting the engine keeps your interface settings and skills, and can keep installed plugins and settings too.
- Plugin web interfaces open right inside the app.
- The local web interface only answers to the app itself.
