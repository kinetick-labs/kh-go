# Plugin Seams, Web Islands, and Plugin Marketplace

Responsibilities: Define seat planning for third-party web plugins to integrate with the native UI (native adapters first, web islands as fallback), declarative UI customization (`ui.json`), and contracts for plugin market indexes and risk flags. For the native plugin transport protocol and view formats, see [native-plugins-protocol.md](native-plugins-protocol.md) and [native-plugins-views.md](native-plugins-views.md); for the plugin config page, see [plugin-config.md](plugin-config.md).

## Core Entry Points

| Module | Path |
|---|---|
| Seat planning and slot catalog | `app/lib/plugins/seams/` (`seams.dart`, `seat_planner.dart`, `slot_catalog.dart`, `seat_state.dart`) |
| Web islands and budget control | `app/lib/ui/plugins/islands/`, `app/lib/ui/plugins/seats/`, `app/assets/islands/island.{js,css}` |
| Native plugin host and views | `app/lib/plugins/native/`, `app/lib/ui/plugins/native/`, `app/lib/ui/chat/dsh_ui/` |
| Declarative customization `ui.json` | `app/lib/ui_config/` |
| Plugin market client and Worker | `app/lib/state/plugins/plugin_market.dart`, `app/lib/ui/plugins/market_tab.dart`, `services/share-worker/src/market.ts` |
| Bridge and route guard | `runtime/bridge/dsh-go-bridge/lib/client.js`, `packages/dsh_client/lib/src/client_inventory_api.dart`, `runtime/patches/route-guard.diff` |

## 1. Three Integration Paths and Seat Planning

1. **Zero App-code native**: Commands, skills, Config schema, tools, `dsh-ui` fences (including `@changfenhuang/dsh-genui` dialect detection), and `presentationMeta` are automatically rendered in the slash menu, settings forms, and tool cards.
2. **Native plugin protocol (`dshGo`)**: Plugins declare contributions in `package.json`, and the App renders them using declarative native components (capsules, message menus, status bars, conversation details/all-features panel, audio/subtitle/file capabilities). The local machine provides the bridge with the runtime; SSH requires a compatible bridge installed on the remote end, and the bridge's HTTP routes must be reachable through the tunnel; real-time streams additionally require WebSocket routes to be reachable. Relay currently has none of these bridge channels, so the bridge's JSON requests, real-time streams, and asset images are unreachable; tool cards are still displayed with the conversation record.
3. **Web slot seams**: `seat_planner.dart` falls back in order: **native adapter → web island (WebView loads the official web version, exposing only the target slot via `<div data-slot="KEY">`) → "Open in web version" → hidden**.
   - **Island budget invariant**: A single island is one complete official Web client (~hundreds of MB); never create "one island per message". Only three forms are supported: full page, panel, and overlay; at most 1–2 on screen at the same time.
   - **Web occupancy attribution**: Prefer reading the `module` package name from the host's public slot entry, so a late-loaded bridge can still distinguish plugins with the same export name. When an old host lacks this field, keep the attribution recorded at registration and fall back to the unique name; entries that cannot be distinguished still report unknown attribution.
   - **Multi-slot consolidation**: Conversation-level views (`conversation.view`, `sidebar.right.pane.tab`, etc.) are consolidated into the "Plugins" tab in conversation details; the 7 input/message attachment slots on the chat page are aggregated into the "Plugins" popover on the chat page; replacement-type high-risk slots (`replaceRisk: shadows-shipped-ui`) do not override native core pages, and unwired slots truthfully show "Open in web version" in plugin details.
   - **Security prerequisite**: Before enabling a web island, the inventory's `routeGuard` must be measured as true; newer hosts use WebServer native route authentication, older hosts use a patch or the bridge's route guard to block unauthenticated calls to plugin routes from other local apps; relay hosts have no HTTP channel, so web islands are not enabled.
   - **Aesthetic boundary**: Plugins only provide intent (structure, semantic color tones, `accent: "app"`, and whitelisted icon names); geometry, spacing, and motion are uniformly controlled by the App.

The slot catalog records kind, scope, and replacement risk for the 150 declarations from KH Go `0.3.0-rc.1`'s official client runner, plus the App's own `dsh-go.panel`. Compared with `0.2.2-rc.1`, 42 items were added and `settings.plugins.tab` was removed, with no confirmed renames; removed items are still retained by compatibility queries for use when old remote hosts actually report occupancy, and are not counted in the current official catalog. The catalog only describes declarations and cannot replace the host's current registration state or the bridge's occupancy report.

`hoc` denotes a component that can wrap host content; the `wraps-owner-content` risk for `conversation.chat.markdown.fence`, `conversation.hero.frame`, and `sidebar.session.action` is recorded separately and is not mixed into ordinary list or no-risk items. Newly added slots follow the web-version entry policy for unwired items and do not add native seats or web islands. The official risk for `plugins.row.config` and `conversation.chat.commandview` becomes `shadows-shipped-ui`; the former retains its existing plugin-row config seat, and the risk flag does not close off its open key domain.

## 2. Declarative Customization (`$DSH_HOME/dsh-go/ui.json`)

- Only declarations are allowed (visibility, ordering, shortcuts, etc.); **arbitrary code cannot be executed**. Together with the built-in `dsh-go-ui` skill, users can fine-tune the native UI through natural language.

## 3. Plugin Market (Decoupled Dual Views, Categories/Tags, and Engagement Stats)

- **Decoupled dual views**: **KH Go Market** (default, `officialMarketProvider`, supports All / Official / KH Go-compatible filters) and **Community Directory** (defaults to **KH Go Market Pro** `https://dsh-market-pro.com/index.json` + jsDelivr mirror fallback; switch to **dshfind** `https://api.dshfind.com/market/dsh-index.json` with one click in the page); the two views load independently and do not block each other. When a same-named package hits the official index, it inherits the official marker, locked version, and risk flags.
- **Official index addresses and sync**: GitHub Pages generates `index.json` (format-1), `dsh-go.json` (sidecar schema 1), and `audit.json`; a Worker Cron validates and syncs them to the public bucket `dl.chimneys.ai/market/` every 10 minutes (Worker fallback: `go.chimneys.ai/market/`).
- **Categories/tags and engagement stats**: A spec of 10 controlled categories + 18 recommended tags; `MarketStats` SQLite DO (`app/lib/state/market_stats.dart`, `app/lib/ui/plugins/engagement_widgets.dart`) provides login-free likes, reputation badges, anonymous deduplicated install counts, and 4 sort modes (Default / Popular / Most Installed / Most Liked).
- **Risk control and platform limits**: Risk flags (`flag`) generated by automated checks are explicitly shown on cards and in details; the community directory is not an officially reviewed source. On HarmonyOS local machines, pnpm install/update/uninstall is rejected (see `docs/design/harmonyos/runtime-architecture.md`).

## Minimal Verification Commands

```bash
(cd app && flutter test test/plugins/ test/chat/dsh_ui/)
(cd packages/dsh_client && dart test test/dsh_go_api_test.dart test/dsh_go_capabilities_test.dart)
node --test runtime/tests/native-*.test.mjs
```
