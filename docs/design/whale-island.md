# Whale Island 3D Miniature Box Garden

> 2026-12-07. Architecture design for a personalized procedural 3D miniature box garden built around the "Settings › About" GitHub Stargazer collection ritual: covering the 9-dimensional constrained procedural DNA protocol, Cloudflare Durable Object global sequential number issuance and DNA deduplication service, pure offline Three.js + CC0 KayKit rendering kernel, and Flutter static WebP caching with on-demand WebView lifecycle.

## 0. Conclusion

- **Zero persistent GPU memory on the About page; enter the 360° box garden on demand.** When the About page is idle, it only renders a locally cached static WebP preview or a lightweight pure-Flutter miniature collection card (zero persistent WebView / WebGL overhead); only when `WhaleIslandStageSheet` is opened does it spin up a local loopback server on a random `127.0.0.1` port with a one-time token to host the fully offline single-file `app/assets/whale_island/index.html`, and on exit it immediately calls `window.__WHALE_API__.dispose()` and closes the port.
- **9-dimensional constrained procedural DNA: personalized per user with strictly zero clipping.** `WhaleIslandDNA v1` (`schemaVersion: 1`) consists of `6 themes × 4 layouts × 3 windows × 8 whalePalettes × 5 whaleAccessories × 6 accentPalettes × 4 plants × 4 heroProps × 3 moods = 829,440` full combinations (of which the 8-dimensional spatial and object-form combinations excluding the initial period `defaultMood` are `276,480`). All 4 furniture layouts use pre-validated slot coordinates, eliminating clipping or floating caused by random placement.
- **Cloudflare SQLite Durable Object authoritative sequential number issuance and global deduplication.** Incrementally extend the existing `services/share-worker` (`https://go.chimneys.ai`) and add `WhaleIslandRegistry` (`v3` SQLite DO migration). The server only issues a globally incrementing `serialNo` (`1, 2, 3,...`) in order to accounts verified by GitHub `GET /user/starred/ccch1mneyyy/dsh-go` returning `204`, and after `attempt = 0..63` collision avoidance locks a unique `dnaHash`; repeated claims by the same `github_id` are absolutely idempotent (only refresh `github_login` after a rename; never change the number or the room).
- **Preview first to seed interest, one-click Star conversion with zero write permissions.** Strictly adhere to the zero write scope privacy baseline (reuse the workshop's zero-permission GitHub OAuth App; never request repository write permissions such as `public_repo`). Users who have not starred can also preview the card on the About page and enter the 360° box garden to rotate freely (the base nameplate is an understated matte titanium-gray blank body: `NO.????? · Light the Star to claim your exclusive number`); after clicking "one-click go Star" to jump to GitHub, returning to the foreground automatically re-verifies `204` and claims a number (if not logged in, launches the zero-permission Device Flow in one step), triggering on the spot the gilded lighting animation of the wall star badge and base nameplate.
- **Pure offline assets consistent across Android / HarmonyOS.** Three.js and selected CC0 1.0 KayKit furniture models are bundled offline into a single HTML at build time (target size approx. `1.2–1.8 MB`, zero external CDN requests); Android and HarmonyOS share the same Flutter UI, `WhaleIslandServer`, and `webview_flutter` protocol, with no platform-specific hacks.
- **Fully compatible with the existing easter egg and badge system.** Backward-compatibly extend `StargazerRecord`, preserving the deep-sea collection box easter egg triggered by 10 consecutive taps on the author row in "Settings › About" and `EasterEggBadgeId.wireId` (see [companion-social.md](companion-social.md) and `app/lib/state/star_prompt.dart`).

---

## 1. Global Architecture Overview

```text
┌──────────────────────── Build-time offline bundling (tooling/whale-island/)────────────────────────┐
│  pack_kaykit.mjs (CC0 1.0 KayKit .gltf) + build.mjs (Three.js + src/*)                │
│         │                                                                             │
│         ├─► app/assets/whale_island/index.html (~1.2–1.8 MB fully offline single file) │
│         └─► app/assets/licenses/kaykit-furniture-bits.txt (full text of upstream CC0 1.0 license) │
└───────────────────────────────────────┬───────────────────────────────────────────────┘
│ Bundled with APK / HAP assets
┌─────────────────────── Flutter App (Android / HarmonyOS share one Dart codebase)───────────────────────┐
│                                                                                       │
│  AboutPage                                                                            │
│   └─ StargazerPlaqueCard ── preferentially reads ──► WhaleIslandPreviewCache (static WebP, zero WebGL) │
│        │ Click 'Enter 360° Whale Island'                                                         │
│        ▼                                                                              │
│  WhaleIslandStageSheet                                                                │
│   ├─ WhaleIslandServer (127.0.0.1:<random port>/<random token>/index.html) │
│   ├─ WebViewController                                                                │
│   │    ── runJavaScript: window.__WHALE_API__.applyConfig / setMood /                 │
│   │                      captureWebP / playStarUnlockFx / dispose                     │
│   │    ◄── JS Channel WhaleIslandBridge: ready / preview / event                      │
│   │        (whale_pet / letter_open / star_unlocked ──► haptic feedback + WebP cache persisted to disk) │
│   └─ EasterEggController / StargazerVerifyController                                  │
│        └─ WhaleIslandClient ── HTTPS Bearer <zero-scope GitHub token> ──┐             │
└─────────────────────────────────────────────────────────────────────────┼─────────────┘
                                                                          ▼
┌───────────────────── Cloudflare services/share-worker (go.chimneys.ai) ───────────────┐
│  POST /api/island/claim   ──► GitHub API (/user + /user/starred/... == 204)           │
│                                └─► WhaleIslandRegistry (SQLite DO, single-instance atomic txn) │
│                                     • islands (serial_no AUTOINCREMENT, github_id     │
│                                       UNIQUE, dna_hash UNIQUE, dna_json, claimed_at)  │
│                                     • meta (dna_salt: 32-byte random hex)             │
│  GET /api/island/stats ──► public read-only { schemaVersion: 1, totalClaimed } (no PII) │
└───────────────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. 9-Dimension Constrained Procedural DNA Protocol (`WhaleIslandDNA v1`)

### 2.1 Byte-Level Unified Enum Table Across All Three Implementations

The names, writing order, and JSON key names of the following 9 enum groups must be **byte-for-byte identical** across the three implementations:
- 3D rendering engine: `tooling/whale-island/src/dna.js`
- Cloudflare backend: `services/share-worker/src/whale-island-dna.ts`
- Flutter client: `app/lib/whale_island/whale_island_dna.dart`

Total combination space: `6 × 4 × 3 × 8 × 5 × 6 × 4 × 4 × 3 = 829,440` (the first 8 dimensions determine the cabin architecture, placement, little-whale appearance, color scheme, and collectible objects, for `276,480` static forms; the 9th dimension `defaultMood` determines the default lighting period when first pushing the door open, `× 3`).

| # | JSON key | Value count | Full enum (strict order) | Visual / spatial responsibility and zero-clipping constraint |
|---|---|---|---|---|
| 1 | `theme` | 6 | `cream_studio`, `midnight_galaxy`, `forest_letter`, `sunset_amber`, `deepsea_cabin`, `sakura_loft` | Overall architectural style: wall materials, floor parquet, wood tone temperature, outdoor scenery, and coordinated base rare-metal plaque finishes (antique brushed brass / starry obsidian titanium / rose gold / champagne platinum) |
| 2 | `layout` | 4 | `classic_studio`, `window_desk`, `cozy_loft`, `collector_gallery` | Real furniture spatial arrangement: 4 independent hand-tuned slot coordinate tables; every KayKit furniture piece and custom prop is validated with bounding-box spacing to guarantee zero overlap, zero wall clipping, and zero floating |
| 3 | `windowStyle` | 3 | `arched_french`, `porthole_brass`, `bay_lattice` | Real cut-out architectural window types: French arched window, brass porthole, lattice bay window; with matching window frame, sill, and outdoor depth layer |
| 4 | `whalePalette` | 8 | `deepy_royal`, `sakura_mochi`, `matcha_mint`, `taro_lavender`, `honey_butter`, `glacier_cyan`, `midnight_ink`, `peach_sunset` | Matte mochi plush little-whale colors: all retain the original white belly, blush, embroidered closed eyes, and the iridescent sleep bubble that swells with breathing (aligned with `app/assets/pets/deepy-whale/sleeping.png`) |
| 5 | `whaleAccessory` | 5 | `starry_cap`, `gold_crown`, `beret_artist`, `sprout_leaf`, `sleep_mask` | Sleep / trendy accessories on the little whale's head: attached to the whale's dedicated head bone anchor, moving in sync with breathing and bouncing, with zero poke-through from the front |
| 6 | `accentPalette` | 6 | `terracotta_oat`, `emerald_brass`, `nordic_cobalt`, `dusty_rose`, `mustard_walnut`, `sage_linen` | Fabric and accent palette: dynamically re-tints CC0 KayKit sofa / armchair / rug / cushion textures, and drives the blanket, lamp shade, vinyl sleeve, and coffee-cup glaze colors in sync |
| 7 | `plantStyle` | 4 | `monstera`, `fiddle_cactus`, `olive_tree`, `bonsai_pine` | Finely sculpted plants (monstera / fiddle-leaf cactus / olive tree / shaped pine bonsai), placed in the layout's plant slots; no sphere stand-ins |
| 8 | `heroProp` | 4 | `vinyl_turntable`, `brass_telescope`, `ship_bottle`, `retro_arcade` | Corner thematic collectible ornaments (vinyl turntable / brass telescope / ship in a bottle / retro arcade), placed in the dedicated display slots reserved by each layout |
| 9 | `defaultMood` | 3 | `night`, `sunset`, `morning` | Default lighting period on first entry (late night / sunset / morning); users can switch between the three periods at any time in the 360° inspection |

### 2.2 Normalized DNA Payload and Claim Response Contract

The protocol version fixed field is `schemaVersion: 1`. The claim API and client persistence share the following top-level field names (renaming, adding, or removing required keys is strictly prohibited):

```json
{
  "schemaVersion": 1,
  "serialNo": 42,
  "githubId": 123456,
  "handle": "octocat",
  "dnaHash": "9f86d081884c7d659a2feaa0c55ad015",
  "dna": {
    "schemaVersion": 1,
    "theme": "cream_studio",
    "layout": "classic_studio",
    "windowStyle": "arched_french",
    "whalePalette": "deepy_royal",
    "whaleAccessory": "starry_cap",
    "accentPalette": "terracotta_oat",
    "plantStyle": "monstera",
    "heroProp": "vinyl_turntable",
    "defaultMood": "night"
  },
  "claimedAt": "2026-12-07T10:00:00.000Z",
  "totalClaimed": 42
}
```

### 2.3 Boundary Between Local Preview DNA and Server-Authoritative DNA

- **Unclaimed / offline preview**: `app/lib/whale_island/whale_island_dna.dart` provides pure Dart deterministic derivation (FNV / SHA-256 seeds mapped to the above 9 enum groups), so users who have not starred or are offline can still display a stable, consistent room preview. Everyone only sees their own room; the 360° inspection view provides no entry to browse others' rooms.
- **Claimed authoritative lock**: After the user completes GitHub `204` verification and claims a number via `POST /api/island/claim`, the server-returned `serialNo`, `dna`, and `dnaHash` are the sole authority and are written to the local `StargazerRecord`; afterward, regardless of reinstall or device switch, as long as the same `githubId` claims again, the same sequence number and the same room are restored.

---

## 3. Cloudflare `WhaleIslandRegistry` Sequential Number Issuance and DNA Deduplication Protocol

### 3.1 Hosting Service and Wrangler Migration

Directly attach to the existing `services/share-worker` (custom domain `go.chimneys.ai`); do not create a separate backend domain or server:

- `services/share-worker/wrangler.jsonc` adds a new Durable Object binding:
  - `binding`: `WHALE_ISLAND_REGISTRY`
  - `class_name`: `WhaleIslandRegistry`
- Append a `v3` SQLite class migration to the `migrations` array (fully preserving the existing `v1` `BetaGuard` and `v2` `StatsSalt`, without breaking production state):
  ```jsonc
  { "tag": "v3", "new_sqlite_classes": ["WhaleIslandRegistry"] }
  ```
- `services/share-worker/src/env.ts` adds the optional binding `WHALE_ISLAND_REGISTRY?: DurableObjectNamespace`, and `src/index.ts` exports `WhaleIslandRegistry` and dispatches `/api/island/*` routes.

### 3.2 SQLite Schema (Single Global DO Instance with Strongly Consistent Transactions)

All number issuance and DNA deduplication converge on the same globally named DO instance (e.g., `idFromName('global')`), leveraging Cloudflare SQLite DO's single-threaded serial transactions to naturally guarantee that `serial_no` strictly increases with no gap races and `dna_hash` never collides globally:

```sql
CREATE TABLE IF NOT EXISTS meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS islands (
  serial_no    INTEGER PRIMARY KEY AUTOINCREMENT,
  github_id    INTEGER UNIQUE NOT NULL,
  github_login TEXT NOT NULL,
  dna_hash     TEXT UNIQUE NOT NULL,
  dna_json     TEXT NOT NULL,
  claimed_at   TEXT NOT NULL
);
```

- **Server-side salt initialization**: On first access, if `meta` lacks `dna_salt`, immediately use `crypto.getRandomValues(new Uint8Array(32))` to generate a 32-byte random hex salt and persist it to `meta`. This salt is never exposed to clients, preventing outsiders from offline enumeration or credential-stuffing prediction of others' room types in advance.
- **Deterministic DNA derivation (`deriveWhaleIslandDna`)**:
  - `services/share-worker/src/whale-island-dna.ts` exports the pure function `deriveWhaleIslandDna(githubId: number, saltHex: string, attempt = 0)`, which uses Web Crypto `HMAC-SHA256` to deterministically map `(githubId, saltHex, attempt)` to 9-dimensional indices, and computes a stable `dnaHash` from canonical DNA fields via `computeWhaleIslandDnaHash` (`SHA-256`).
  - When a new user claims, derive sequentially with `attempt = 0..63` and query whether `islands.dna_hash` is already taken; after finding the first collision-free combination, atomically `INSERT` in the same transaction to obtain `serial_no` (if all 64 attempts collide, roll back without skipping numbers and return `503 dna_exhausted`).

### 3.3 HTTP Interface Contract

#### `POST /api/island/claim` (claim / query your own exclusive Whale Island)

1. **Auth extraction**: Read the request header `Authorization: Bearer <token>`. If missing, empty, or malformed, directly return `401 { "error": "unauthorized" }`.
   - **Security iron rule**: Never log, echo, or persist the user's GitHub Token in `console.log` / `console.error`, error response bodies, or SQLite.
2. **Real-time GitHub upstream verification** (supports injecting a fetcher in tests to replace network requests):
   - `GET https://api.github.com/user` → obtain the immutable numeric `id` (`githubId`) and current `login` (`handle`);
   - `GET https://api.github.com/user/starred/ccch1mneyyy/dsh-go` → verify the actual starred status:

| GitHub upstream response | Worker HTTP status code | Response JSON | Meaning |
|---|---|---|---|
| Missing/invalid `Bearer` header, or GitHub returns `401` | `401` | `{ "error": "unauthorized" }` | Token invalid or expired; client marks for re-login |
| `/user/starred/...` returns `404` | `403` | `{ "error": "not_starred" }` | Account has not starred `ccch1mneyyy/dsh-go` |
| Other non-`204` status codes, network errors, or malformed responses | `502` | `{ "error": "github_upstream_error" }` | GitHub upstream temporarily unavailable; retry later |
| DO binding missing or 64 collision probes exhausted | `503` | `{ "error": "registry_unavailable" \| "dna_exhausted" }` | Service registry not configured or attempts exhausted (no number skipping) |
| `/user/starred/...` returns `204` | `200` | See §2.2 for full JSON | Verification passed; returns authoritative sequence number and DNA |

3. **DO atomic idempotent write**:
   - If `github_id` already exists in `islands`: if `github_login` has changed, only `UPDATE islands SET github_login =? WHERE github_id =?`, and return the existing `serialNo`, `dna`, `dnaHash`, `claimedAt`, and current `totalClaimed` unchanged.
   - If `github_id` does not exist: perform `attempt = 0..63` collision avoidance and `INSERT`, returning `200` JSON.

#### `GET /api/island/stats` (public read-only stats)

- No auth required, contains no PII, returns:
  ```json
  { "schemaVersion": 1, "totalClaimed": 42 }
  ```

---

## 4. 3D Diorama Engine, Dual-State Plaque, and Mobile-Adaptive Rendering

### 4.1 Fully Offline Single-File Build and Craft Details

`tooling/whale-island/` uses `pack_kaykit.mjs` + `build.mjs` to compile Three.js, the `three/addons` post-processing components, and curated CC0 1.0 KayKit `.gltf` furniture offline into the single file `app/assets/whale_island/index.html` (size kept around `1.2–1.8 MB`, zero external requests at runtime).

The cabin retains the following core craft and emotional-value details:
- **Architecture and lighting**: double-layer chamfered museum wood base, 360° cutaway of the exterior walls (warm wall lamps, dynamic numbered doorplate, flower boxes), 3 real cut-out architectural window types, three complete lighting and post-processing presets for morning / sunset / late night (restrained `UnrealBloomPass`, no washout in the morning).
- **Personalized real memory objects**:
  - Wooden flip calendar dynamically renders the real `daysTogether` (≥ 1 day) and the current date;
  - Polaroid hemp-rope memory wall carries the user's `@handle` and sequential `NO. xxxxx`;
  - The red wax-sealed welcome letter on the coffee table can be clicked open, its body dynamically incorporating `@handle`, the globally unique Whale Island No. `N`, days together, the cabin theme name, and the little whale's fur color / accessory name;
  - Anti-glare dual-screen KH Go-Go terminal (secondary screen `Deepy chat screen`) and the warm companion lines shown when clicking the little whale switch dynamically with the local time of day (late night / morning / afternoon / evening);
  - A 3D polyhedral GitHub Star gilded badge display case with dedicated spotlight, a steaming heart latte and cookies, a firefly terrarium, and trailing pothos.
- **Whale-petting combo interaction**: a single click triggers a bouncy little hop, deeper blush, floating pink-gold hearts, and a warm line; 3 consecutive pets trigger a happy stardust heart rain, sleep bubbles scattering into starlight, and a special line, and sends `{ type: 'event', name: 'whale_pet', combo }` to the host via `WhaleIslandBridge`.

### 4.2 Collector-Grade Dual-State Metal Plaque

| State | Base front metal plaque material and finish | Plaque engraving and animation |
|---|---|---|
| **Unstarred blank body (`starLit: false`)** | Understated matte titanium-grey blank, retaining the chamfered outer frame and 4 miniature rivets; the cabin body remains fully detailed and rotatable | `NO.????? · Star it to claim your exclusive number` |
| **Starred gilded (`starLit: true`)** | Rare-metal finish driven by `theme` (antique brushed brass / rose gold / starry obsidian titanium / champagne platinum), with chamfered outer frame, 4 miniature rivets, a 3D miniature five-pointed-star badge, and a diagonal brushed-metal light sweep | `NO. 00042 · Whale Island No. 42` + `@handle · ★ VERIFIED STARGAZER · N DAYS`; calling `playStarUnlockFx()` plays the wall star badge lighting up, a soft light sweep across the plaque, warm-gold stardust rising, and the little whale's celebratory bounce |

### 4.3 Mobile Performance Adaptation and Memory Reclamation

The `quality: 'auto' | 'high' | 'balanced'` setting automatically adapts to phone WebViews and desktop browsers:
- **Pixel ratio and shadows**: on mobile capped at `pixelRatio = Math.min(window.devicePixelRatio || 1, 1.5)`, shadow map `1024` (desktop `2048`);
- **Render pipeline**: single-pass physically based transparency (high-cost `transmission` disabled); on mobile, lightweight single-pass rendering or 2x MSAA enabled on demand; on desktop, 4x MSAA WebGL2 `EffectComposer`;
- **Dynamic frame-rate throttling**: when the scene is static with no dragging, throttle to `30fps` to reduce heat; immediately return to full `60fps` on gesture drag or unlock-animation playback;
- **Thorough VRAM release**: when `applyConfig()` switches the whole room and when closing the page calls `dispose()`, recursively release all `BufferGeometry`, `Material`, `Texture`, `RenderTarget`, and the WebGL context, preventing VRAM growth from repeated open/close cycles.

### 4.4 Unified JS ↔ Flutter Bridge Protocol

- **Host calls renderer (`window.__WHALE_API__`)**:
  - `ready`: `boolean`
  - `applyConfig({ serialNo, handle, daysTogether, starLit, dna, mood, quality? })`
  - `setMood(mood)` / `setCamera(preset)` / `setHudVisible(bool)` / `randomizePreview()` / `playStarUnlockFx()` / `captureWebP(w, h, cam?)` / `renderAt(t, dt)` / `dispose()`
  - The page's built-in HUD (top number bar + bottom button bar) is hidden by default and only enabled by `boot.js` when `index.html` is opened standalone in a browser; the App loads it with `?embed=1` and draws its own title row and bottom segmented control, so the page HUD never flashes over the phone's status bar.
  - The third parameter of `captureWebP` specifies the camera framing (the App passes `overview`): the cached preview therefore always captures the interior, never freezing on an exterior wall the user happened to rotate to.
  - When the third parameter is `'cutout'`, it captures the transparent-background whole room used for the Whale Island card: rendering a separate frame at the target pixel size (not cropping from the screen canvas), framing the entire diorama including its base from a full overview angle, removing the outdoor light spots and base glow while keeping contact shadows, with 6% feathering on all four edges so the shadow leaves no hard edge on paper; resizing, rendering, and restoring all happen in the same task, so no intermediate frame is visible on screen.
- **Renderer notifies host (`window.WhaleIslandBridge?.postMessage(json)`)**:
  - `{ type: 'ready' }`: WebGL stage initialization complete, ready to receive the first `applyConfig`
  - `{ type: 'preview', dataUrl | base64, mimeType, width, height }`: static preview payload output by `captureWebP`
  - `{ type: 'event', name: 'whale_pet' | 'letter_open' | 'star_unlocked', combo? }`: interaction events, for Flutter to trigger haptic feedback and state sync

---

## 5. Flutter Static WebP Caching, On-Demand WebView Lifecycle, and Cross-Platform Consistency

### 5.1 Static WebP Cache (Zero Persistent WebGL on the About Page)

- `app/lib/whale_island/whale_island_preview_cache.dart` persists static WebP/PNG previews in the app cache directory keyed by the composite `(dnaHash, serialNo, starLit)`.
- Display rules for `StargazerPlaqueCard` at the top of `AboutPage`:
  1. If a local cached image for the current state hits → the entry row itself shows no image: like other rows in Settings, it is "circular color-block icon + title + one status line + chevron" (once a number has been claimed the status line reads `Whale Island No. 42 · Enter the 360° diorama`); the cached 3D static WebP is only used on the preview card in the Star tap dialog;
  2. If the user has never opened the 3D inspection (cache miss) → render a lightweight pure-Flutter miniature collectible card with gentle microcopy, plus an "Enter 360° Whale Island" entry;
  3. While the entire About page is static, **never create a WebView, zero persistent GPU/WebGL usage**.

### 5.2 On-Demand WebView and Loopback Service Lifecycle

`app/lib/whale_island/whale_island_server.dart` reuses the proven security pattern from `app/lib/companion/companion_server.dart`: binds `127.0.0.1` on a random port + generates a 24-byte random path token with `Random.secure()` on every start, responds only to `GET`/`HEAD`, adds `X-Content-Type-Options: nosniff` and `Cache-Control: no-store`, and the WebView rejects navigation to any non-loopback address and any device permission requests.

Full lifecycle loop:

| Phase | Trigger | Action | Failure / exception path |
|---|---|---|---|
| **1. Open inspection** | User taps `StargazerPlaqueCard` | Start `WhaleIslandServer` → mount the `WebViewController` in `WhaleIslandStageSheet` to load `http://127.0.0.1:<port>/<token>/index.html` | On loopback startup or asset load failure, show an explicit dismissible error state, no white-screen hang |
| **2. Handshake delivery** | Receive `WhaleIslandBridge` `type: 'ready'` | Call `window.__WHALE_API__.applyConfig(...)` passing through `serialNo`, `handle`, `daysTogether`, `starLit`, `dna`, `mood` | When unclaimed, deliver the deterministic local preview `dna` + `starLit: false` |
| **3. Capture first-frame cache** | First frame ready | Asynchronously trigger `captureWebP(640, 460, 'overview')` and write to `WhaleIslandPreviewCache` | Capture failure is only logged and falls back to the pure-Flutter card, without blocking 3D interaction |
| **4. Haptic linkage** | Receive `WhaleIslandBridge` `type: 'event'` | `whale_pet` → `lightImpact`; `letter_open` → `selectionClick`; `star_unlocked` → gentle number-claim celebration rhythm vibration | Respect system haptics/motion switches |
| **5. Exit and destroy** | Close the Sheet / `dispose()` | First execute `window.__WHALE_API__.dispose()` to free VRAM → unload the WebView → `await server.close()` to release the port | Idempotent shutdown; repeated calls are safe with no leaks |

### 5.3 Unstarred → One-Tap Conversion → Automatic Verification and Number Issuance Loop

1. **Zero write-permission principle**: continue using the workshop's zero-scope GitHub Device Flow (`WORKSHOP_GITHUB_CLIENT_ID`); never request repo write permissions such as `public_repo`.
2. **Primary entry guidance**: for unstarred users, the About page `StargazerPlaqueCard` and the 360° Whale Island dialog show a restrained primary button "★ One tap to Star and claim my exclusive Whale Island", opening `https://github.com/ccch1mneyyy/dsh-go` directly via `starLinkOpenerProvider`.
3. **Automatic loop when returning to foreground**:
   - **Signed in to the workshop GitHub account**: listen for `AppLifecycleState.resumed` to automatically and silently re-verify `204` and call `WhaleIslandClient.claim()` to claim the globally unique sequential number and DNA; if the user is currently in the 360° diorama, immediately `applyConfig(...)` + `playStarUnlockFx()` to light up the star badge and plaque on the spot.
   - **Not signed in to GitHub**: guide through a one-step zero-permission Device Flow (one-tap copy of the short code plus a direct link to the GitHub verification page), and after successful authorization automatically run `204` verification and then `claim()` in sequence.
4. **Recoverable error handling**:
   - `WhaleIslandClient` (`app/lib/whale_island/whale_island_client.dart`) maps API errors to clear enums: `unauthorized`, `notStarred`, `networkError`, never silently swallowing errors and never retrying in a loop.
   - If GitHub `204` verification has already succeeded but `go.chimneys.ai` is temporarily unreachable, explicitly retain the verified Star status locally (so the user's star certification is not lost), while showing a manually triggerable "Sync Whale Island number" recovery entry.

### 5.4 Android and HarmonyOS (OHOS) Consistency

- **Frontend-first, one codebase**: strictly follow the HarmonyOS guidelines in `AGENTS.md`. `StargazerPlaqueCard`, `WhaleIslandStageSheet`, `WhaleIslandPreviewCache`, `WhaleIslandServer` (`dart:io` `HttpServer`), and `webview_flutter` all use cross-platform Dart/Flutter implementations; **do not use** Android-only native channels, and **do not hide** the Whale Island entry under `androidSystemFeaturesProvider`.
- **Assets consistent per package**: `app/pubspec.yaml` uniformly declares `assets/whale_island/` and `assets/licenses/kaykit-furniture-bits.txt`; the Android APK and the HarmonyOS HAP `flutter_assets` carry the same fully offline `index.html` and license file, without touching or changing Android runtime bytes.
- **Physical-device verification boundary**: desktop headless Chrome 2x screenshots and Flutter unit tests can verify geometry clipping, the DNA contract, and the state machine, but WebGL2 real frame rate, thermal behavior, `captureWebP` latency, and HarmonyOS system WebView compatibility must be verified separately on real Android and HarmonyOS devices before drawing conclusions.

---

### 5.5 Whale Island Card (Share Image)

`app/lib/ui/whale_island/whale_island_poster.dart`: 3:4 paper card, fixed 360×480 artboard, exported at 3x as 1080×1440 PNG.

- **Layout**: double-line frame + four corner stars; header "Whale Island No. N — Whale Tail — Room English Name" (the English UI swaps Chinese and English); serif room name as the title; capture time-of-day drawn on the horizon (half sunset sun, full morning sun, crescent late-night moon); transparent-background cabin standing on the paper; the bottom-right stamp holds the repo QR code (`https://github.com/ccch1mneyyy/dsh-go`, level M, module ~1.5pt, ~4.5px after export); bottom-left a one-line room phrase; bottom "@handle | date | N days together".
- **Color scheme**: six paper colors correspond to the six room themes; defaults to the user's own room and can be switched in the dialog. On dark paper the stamp is still light paper, and the QR code is always printed dark on a light background.
- **Fonts**: title, phrase, and signature use a Noto Serif SC subset; the English name and English phrase use a Cormorant Garamond italic subset (about 145 KB total, generated by `app/tool/make_whale_island_fonts.py`; rerun after changing card copy); characters outside the subset are filled in by the system serif font.
- **Fallback image**: when a live transparent capture is unavailable, use `app/assets/whale_island/cutouts/<theme>.webp` (one per theme, 720×590).

---

## 6. Wiring Checklist and Verification Commands

### 6.1 Module File List

| Slice | Path | Responsibility |
|---|---|---|
| **3D diorama engine (`room-engine`)** | `tooling/whale-island/` (`package.json`, `pack_kaykit.mjs`, `build.mjs`, `verify_render.mjs`, `src/{dna,materials,architecture,whale_and_props,layouts,main,boot}.js`) | 9-dimension constrained procedural 3D scene source, CC0 KayKit model packaging script, offline single-file build, and headless Chrome 2x batch capture script |
| | `app/assets/whale_island/index.html` | Production-grade fully offline single-file 3D diorama (embedded Three.js + Postprocessing + KayKit furniture) |
| | `app/assets/licenses/kaykit-furniture-bits.txt` | Full text of the upstream original `LICENSE.txt` for `KayKit: Furniture Bits (1.0)` |
| **Sequential numbering backend (`worker-registry`)** | `services/share-worker/src/whale-island-dna.ts` | 9-dimension unified enums and `deriveWhaleIslandDna(githubId, saltHex, attempt)` deterministic derivation / `dnaHash` computation |
| | `services/share-worker/src/whale-island.ts` | `WhaleIslandRegistry` SQLite DO, `POST /api/island/claim` and `GET /api/island/stats` |
| | `services/share-worker/src/{index,env}.ts`, `services/share-worker/wrangler.jsonc` (reusing the existing `GITHUB_REPO` in `routes.ts`) | Bind `WHALE_ISLAND_REGISTRY`, `v3` SQLite migration, and route wiring |
| | `services/share-worker/test/whale-island.test.ts` | Unit tests for sequential numbering, rename idempotency, DNA collision probing, 401/403/502, and stats |
| **Flutter wiring and UI (`app-ui`)** | `app/lib/whale_island/whale_island_dna.dart` | Pure Dart `WhaleIslandDna` model, 9 groups of unified enums, local deterministic preview, and Chinese/English trait labels |
| | `app/lib/whale_island/whale_island_client.dart` | Strongly typed HTTP client for `POST /api/island/claim` and error code mapping |
| | `app/lib/whale_island/whale_island_server.dart` | `127.0.0.1` random port + single-token loopback static server |
| | `app/lib/whale_island/whale_island_preview_cache.dart` | Local static WebP/PNG cache keyed by `(dnaHash, serialNo, starLit)` |
| | `app/lib/whale_island/whale_island_stage_sheet.dart` | 360° interactive diorama dialog, JS bridge, haptic feedback, and VRAM disposal |
| | `app/lib/state/easter_egg_state.dart` | Backward-compatible extension of `StargazerRecord` (`serialNo`, `githubId`, `islandDna`, `dnaHash`) chained with `204` verification for number claiming |
| | `app/lib/ui/settings/stargazer_plaque.dart`, `app/lib/ui/settings/about_page.dart` | About page Whale Island miniature diorama card and the one-tap Star conversion loop for unstarred users; retain the 10-combo easter egg |
| | `app/pubspec.yaml`, `app/lib/l10n/parts/hub_{zh,en}.arb` | Asset registration and bilingual copy (must run `l10n_merge.py` to generate outputs) |
| | `app/test/whale_island/` | DNA contract, client error codes, loopback service, cache, and widget tests |
| **Docs and third-party compliance (`docs-notices`)** | `THIRD_PARTY_NOTICES.md` | Register attribution and license boundaries for `KayKit: Furniture Bits (1.0)` (CC0 1.0) and `Three.js` (MIT) |
| | `docs/design/whale-island.md` | This architecture and protocol design document |

> **Merge and licenses-page follow-up note**: after merging all slices, if `KayKit: Furniture Bits (1.0)` and `Three.js` are also included on the in-app "Settings › Open Source Licenses" page, you must update `app/lib/ui/common/third_party_licenses.dart` and `app/test/settings/third_party_licenses_test.dart` accordingly and verify loading of the `app/assets/licenses/kaykit-furniture-bits.txt` asset.

### 6.2 Verification Commands

```bash
# 1. Cloudflare Worker sequential number issuance and DNA deduplication tests
(cd services/share-worker && npm test)

# 2. UI bilingual copy generation check
python3 app/tool/l10n_merge.py --check

# 3. Flutter static analysis and Whale Island / easter egg / license tests
(cd app && flutter analyze && flutter test test/whale_island/ test/settings/easter_egg_state_test.dart test/settings/third_party_licenses_test.dart)

# 4. 3D Engine Offline Build and Headless Chrome 2x Real-Capture Verification (under tooling/whale-island/)
node tooling/whale-island/build.mjs
node tooling/whale-island/verify_render.mjs
```
