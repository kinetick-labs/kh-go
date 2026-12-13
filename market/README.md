# DSH Go Official Plugin Market (dsh-go-market)

This repository is the official plugin market catalog for [DSH Go](https://github.com/ccch1mneyyy/dsh-Go) (`ccch1mneyyy/dsh-go-market`). It only maintains plugin manifests with **locked exact versions** and reproducible static check results, and does not host or execute plugin code.

Published artifacts are built by GitHub Pages (`https://ccch1mneyyy.github.io/dsh-go-market/`) and synced by a Worker to:

- **Format 1 index**: `https://dl.chimneys.ai/market/index.json` (backup: `https://go.chimneys.ai/market/index.json`)
- **DSH Go sidecar (schema 1)**: `https://dl.chimneys.ai/market/dsh-go.json` (backup: `https://go.chimneys.ai/market/dsh-go.json`)
- **Structured static scan evidence**: `https://ccch1mneyyy.github.io/dsh-go-market/audit.json`
- **Plugin share page**: `https://go.chimneys.ai/p/<encodeURIComponent(package name)>`

---

## Quick Submission and Upgrade

1. **Publish the npm package first**: Publish a DSH bundle with an **OSI open-source license** to the public npm registry (`dsh.bundle.patch` in `package.json` points to a single patch file that exists in the package, or an ordered file array). The market only accepts exact SemVer versions (e.g. `1.2.3`), not `latest`, ranges, or Git URLs.
2. **Add or modify a single manifest file**: Fork this repository and add a JSON file under `plugins/`:
   - Non-scoped package: `plugins/<package-name>.json` (e.g. `plugins/dsh-context.json`)
   - Scoped package: `plugins/@scope__name.json` (replace `/` with double underscore `__`, e.g. `plugins/@someone__dsh-weather.json`)
3. **Local single-file precheck (recommended)**: After installing dependencies, check only the entry you modified, without scanning the entire directory:
   ```sh
   npm ci --ignore-scripts
   node scripts/check.mjs plugins/@someone__dsh-weather.json
   # or npm run check -- plugins/@someone__dsh-weather.json
   ```
4. **Submit a PR to `main`**: Each PR only adds or modifies **one** `plugins/*.json`. To upgrade a version, directly modify the `version` in the same file; do not append historical versions.
5. **Automatic checks and auto-merge**: `Check market submission` pulls the exact npm tarball on the trusted base and completes full validation. Once it passes, it is automatically squash-merged without manual approval. Risk characteristics (such as `network` and `shell`) will not block listing, but will be faithfully written into the App display.

### Minimal and complete entry examples

```json
{
  "name": "@someone/dsh-weather",
  "version": "1.2.0",
  "title": { "zh": "Weather", "en": "Weather" },
  "summary": { "zh": "Check live weather and forecasts", "en": "Check live weather and forecasts" },
  "category": "search",
  "tags": ["web-search", "android"],
  "keywords": ["weather", "forecast", "weather"],
  "screenshots": [],
  "homepage": "https://github.com/someone/dsh-weather"
}
```

### Field Specification (`schema/plugin.schema.json`)

| Field | Required | Type and Limits | Description |
|---|---|---|---|
| `name` | Yes | npm package name (≤214 chars) | Must exactly match the npm package name and the `plugins/` filename |
| `version` | Yes | Exact SemVer (≤128 chars) | Must already be published on npm; no `^` / `~` / `latest` |
| `title` | Yes | Multilingual object (must include `en`, recommended to include `zh`) | Language keys must be all lowercase (e.g. `zh`, `en`), non-empty and ≤1000 chars |
| `summary` | Yes | Multilingual object (must include `en`, recommended to include `zh`) | Briefly describe the plugin's core functionality and applicable environment |
| `category` | Yes | Single-select enum (choose 1 of 10) | Primary category, see the table below |
| `tags` | No (recommended) | String array (1–4 items, deduplicated) | Secondary controlled tags (choose 0–4 of 18), determines tag filtering on the market page |
| `keywords` | No | String array (max 8 items, each 1–40 chars, deduplicated) | Additional search aliases/Chinese and English keywords |
| `screenshots` | No | HTTPS URL array (max 4, deduplicated) | Only `https://` allowed and no credentials |
| `homepage` | No | HTTPS URL (≤2048 chars) | Project homepage or repository URL |

> **Fields forbidden to submit**: `tier`, `risk`, `integrity`, `dshGo`, `platforms`, or any review conclusion. Official status is determined only by the maintainer-controlled `policy.json.officialPackages`; historically blocked versions are managed in `policy.json.blockedVersions`.

---

## Category and Tag Specification (`schema/taxonomy.json`)

Category and tag definitions are also written into `metadata.categories` and `metadata.labels` of the Format 1 `index.json` (bilingual Chinese and English), for filtering and display by the App and all compatible clients.

### Primary Categories (`category`, single-select required)

| ID | Chinese Name | English | Boundaries and Typical Examples |
|---|---|---|---|
| `usage` | Usage & Cost | Usage & Cost | Token statistics, API balance, subscription quota, billing, peak/off-peak pricing, speedometer and status bar monitoring |
| `memory` | Memory & Context | Memory & Context | Long-term memory, cross-session memory, history recall, context monitoring, window adjustment, and compression/folding |
| `models` | Models & Providers | Models & Providers | Model provider integration, account pool/Key pool, local models (Ollama), LAN model sharing, and channel repair |
| `media` | Media & Voice | Media & Voice | Text-to-image/image editing, image understanding (Vision), video generation, text-to-speech (TTS), and speech recognition (ASR) |
| `search` | Search & Knowledge | Search & Knowledge | Web search, web scraping, academic literature verification, knowledge base, and information verification |
| `productivity` | Productivity & Writing | Productivity & Writing | Presets and prompt boards, style polishing, reply suggestions, document formatting, research/teaching material/task workbench, and itinerary assistant |
| `communication` | Messaging & Bridges | Messaging & Bridges | IM bot channels such as Feishu/WeChat/QQ, cross-device connectivity, SSH remote workspace, LAN sync, and call bridging |
| `tools` | Dev & System Tools | Dev & System Tools | MCP management, ADB/Root phone enhancements, browser bridging, workspace files, session import/migration, IDE and development debugging tools |
| `fun` | Games & Fun | Games & Fun | Gacha game assistants/calendars/cloud game dailies, text/sidebar mini-games, desktop pets |
| `other` | Other | Other | Plugins that truly cannot fit the above 9 categories (prefer a specific category) |

### Secondary Controlled Tags (`tags`, optional multi-select, 1–4 recommended)

| ID | Chinese Name | English | Use Cases |
|---|---|---|---|
| `quota` | Quota & Balance | Quota & Balance | Check balance, subscription quota, points check-in, cost statistics |
| `context` | Context | Context | Context usage monitoring, window adjustment, compression/folding |
| `long-memory` | Long-term Memory | Long-term Memory | Cross-session persistent memory, history retrieval/recall |
| `provider` | Model Provider | Model Provider | Model gateway, provider adaptation, account/Key pool, local models |
| `web-search` | Web Search | Web Search | Web retrieval, web scraping, browser automation |
| `image` | Image & Vision | Image & Vision | Image generation, retouching/layer editing, image understanding/OCR |
| `video` | Video | Video | Video generation or processing |
| `voice` | Voice & TTS | Voice & TTS | TTS voice reading, ASR speech recognition, voice calls |
| `mcp` | MCP | MCP | MCP management console, diagnostics, or exposing core capabilities through MCP |
| `preset` | Presets & Prompts | Presets & Prompts | Preset panels, system prompts, style/reply suggestions |
| `import` | Import & Migration | Import & Migration | Chat history import, migrating sessions from other clients |
| `im` | IM & Chatbots | IM & Chatbots | Bots on messaging platforms such as Feishu, WeChat, and QQ |
| `remote` | Remote & Sync | Remote & Sync | Phone-PC connectivity, SSH, LAN sync, external network tunnels |
| `android` | Android & Mobile | Android & Mobile | For Android / DSH Go native mobile experience or device capabilities |
| `desktop` | Desktop | Desktop | For Windows/macOS/Linux desktop or DSH Web |
| `dev` | Dev & Debug | Dev & Debug | IDE, build packaging, reverse engineering, diagnostics, permissions, and development scaffolding |
| `research` | Research & Docs | Research & Docs | Literature verification, research workbench, textbook/Word formatting, question bank knowledge base |
| `game` | Games & Gacha | Games & Gacha | Game queries, banner calendars, daily scripts, mini-games, and desktop pets |

---

## How long after merging is it visible in the App?

After a PR is merged into `main`, it goes through the following chain and is usually visible online within **10–20 minutes**:

1. **Automatic merge (immediate)**: After `Check market submission` passes, `GITHUB_TOKEN` automatically squash-merges (GitHub specifies that merges by `GITHUB_TOKEN` do not directly trigger the `push` workflow).
2. **GitHub Pages publishing (≤10 minutes)**: The `Publish market` workflow scans and rebuilds/deploys online to GitHub Pages every **10 minutes** on a schedule (maintainers can also manually `workflow_dispatch` to publish immediately).
3. **Worker / CDN sync (≤10 minutes)**: The scheduled sync and cache TTL for `dl.chimneys.ai/market/` and `go.chimneys.ai/market/` are both **10 minutes**.
4. **App local cache (pull-to-refresh takes effect immediately)**: DSH Go caches the official catalog for **6 hours** by default (with ETag 304 negotiation); **pull to refresh** on the plugin market page to immediately fetch the latest catalog.

---

## Local Check and Build Commands

Requires Node.js 22 or later:

```sh
npm ci --ignore-scripts
npm test # offline unit tests (including real npm tarball fixtures and full catalog validation)
node scripts/check.mjs plugins/<file>.json # online precheck of a single plugin entry (recommended before submission)
npm run check # online full scan of the plugins/ directory, report written to reports/
npm run build # re-run the full online scan and generate dist/{index,dsh-go,audit}.json
npm run watch # query dist-tags.latest and check new versions, output reports/updates.json
```

Both `check` and `build` accept a directory argument (e.g. `node scripts/check.mjs candidates`); `check` also supports passing a single `.json` file path directly.

The build never consumes scan results provided by submitters; it always re-downloads the tarball, verifies the npm SHA-512 (automatically retries up to 2 times on network jitter/429/5xx; packument limit 25 MiB), reads the actual `package.json` and files inside the package, and then queries npm security advisories; it does not execute scripts inside the package or extract to a host path. The generator directly calls `parseMarketIndex` from the lockfile-pinned `@deepseek-ai/dsh-plugin-market-index@0.2.1-rc.2` to validate output.

---

## Check Rules, Risk Flags, and Common Rejection Troubleshooting

### Common Rejection Error Codes

| Error Code / Symptom | Common Cause | Troubleshooting and Fix |
|---|---|---|
| `filename-mismatch` | Filename does not match `name` | For non-scoped, use `<name>.json`; for scoped, replace `/` with `__` (`@scope__name.json`) |
| `schema:*` | Missing required fields, language keys not lowercase, category/tag not in the enum, or exceeding the count limit | Refer to the field table and 10-category / 18-tag tables; use `zh` / `en` for language keys, not `zh-CN` |
| `version-not-exact` | `version` uses `^1.0.0`, `latest`, or non-standard SemVer | Change to the exact version number on npm (e.g. `1.0.0`) |
| `version-not-found` | npm has not synced yet or the package is private | Use `npm view <name>@<version> dist.integrity` to confirm it is publicly published |
| `license-not-osi` | `package.json` lacks `license`, is not an OSI license, or has an exception expression | Use an SPDX OSI open-source license such as MIT / Apache-2.0 and republish |
| `not-dsh-bundle` | Missing `dsh.bundle.patch` or the patch file it points to is not in the tarball | Check `dsh.bundle.patch` in `package.json` (string or non-empty ordered array) and the `files` packaging list |
| `package-too-large` | Tarball compressed or unpacked size exceeds 50 MiB, or packument exceeds 25 MiB | Exclude irrelevant large files/build caches and republish |
| `tier-forbidden` | `tier` is filled in the entry JSON | Remove `tier` and all review fields |
| `high-advisory` | The exact version hits `high` / `critical` in npm security advisories | Upgrade to a fixed version and resubmit |
| `unsafe-tarball` / `integrity-mismatch` | The archive contains symlinks, path traversal, case conflicts, or a SHA-512 mismatch | Repack using standard `npm pack` / `npm publish` |
| Allowed but marked `not-adapted` | No valid `package.json.dshGo` (v1) declared, or only empty `contributes` declared with no implementation | Fill in valid slots or `dsh-go/view` / `dsh-go/media` according to the "Native Adaptation Declaration" below |

### Risk Flag Boundaries

- **Allowed and flagged**: install lifecycle scripts / native binaries (`high`), child processes / file writes / large compressed obfuscated source (`medium`), network / undeclared but statically passing native protocols (`low`). The risk level is the highest value, and up to 12 file paths per item are recorded in `audit.json`.
- **Heuristic scan statement**: **Features found by automated checks do not mean the plugin is malicious**; conversely, dynamic imports/indirect calls may be missed, and npm bulk advisory only queries that exact package version, **without resolving the dependency tree**. `integrity` proves the tarball hash npm gave at scan time; actual installation by the host is still subject to the current engine's installation interface.

---

## Native Adaptation Declaration and HarmonyOS Static Compatibility

### Native Adaptation Declaration (`package.json.dshGo`)

Reuse DSH Go's existing protocol v1 (Schema see `vendor/native-schema/`):

```json
{ "dshGo": { "v": 1, "minApp": "1.0.3", "contributes": {} } }
```

After the checker passes the SDK manifest JSON Schema, it requires at least one valid contribution slot (supports `composer.actions`, `message.actions`, `composer.strip`, `panels`, `composer.tools`, `session.actions`, `turn.note`, with globally unique `id` across slots), or the source contains `dsh-go/view` / `dsh-go/media`. Declaring only empty `contributes: {}` with no implementation is still marked `not-adapted`.

### HarmonyOS Compatibility (Static)

The checker generates `platforms.ohos` from actual package bytes and writes it into each plugin entry in `dsh-go.json` as well as `metadata.platforms.ohos` in the Format 1 index (authors' `plugins/*.json` does not accept self-filled values for this field). The report statically screens native modules, child processes, Wasm, command entry points, and install scripts; results are classified as `usable` / `partial` / `unavailable` (all marked `deviceValidated: false`) and do not represent proof of real-device operation. See [HarmonyOS scan notes](docs/ohos-compatibility.md) for details.

---

## Maintenance and Publishing Architecture

- The default branch `main` has strict branch protection, auto-merge, and squash enabled, and requires the `market/catalog` status check from GitHub Actions. Because `GITHUB_TOKEN` cannot read repository branch protection rules, `check.yml` verifies that the repository allows auto-merge, the PR target is `main`, and the head has not changed; branch protection is continuously enforced by repository settings.
- Single-plugin PRs run trusted base code via `pull_request_target`, read the only regular JSON blob by the fixed `base...head` SHA, and never checkout or execute PR code; maintenance PRs involving scripts/policies/multiple files do not use auto-merge and require maintainer review before merging.
- Daily `watch.yml` scans `dist-tags.latest`, opens single-file upgrade PRs for new versions that pass checks, and dispatches `check.yml`.
- Candidate entries not yet included are placed in `candidates/` and do not participate in official index generation; move them into `plugins/` after all check conditions are met.
