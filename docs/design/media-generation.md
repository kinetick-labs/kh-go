# Image and Video Generation (`dsh-media` and App Media Display)

Responsibilities: define the host-side media generation plugin `@ccch1mneyyy/dsh-media`, the user message parameter header syntax `HEADER-V1`, the tool presentation metadata `dsh-go/media` v1, budget ledger guardrails, and the App-side image/video card and gallery contract.

## Core Entry Paths

| Module | Path |
|---|---|
| Media plugin source and tests | `runtime/media/dsh-media/` (`src/header.js`, `src/config.js`, `test/header.test.js`) |
| Parameter header parsing and shared test vectors | `app/lib/media/generate_header.dart`, `app/test/media/fixtures/header_grammar_v1.json` |
| State, catalog, and presentation metadata | `packages/dsh_client/lib/src/media_meta.dart`, `app/lib/state/media_{generation,catalog,settings}.dart` |
| Generation entry, media cards, and gallery UI | `app/lib/ui/chat/media/` (`generate_mode.dart`, `generate_sheet.dart`, `media_card.dart`, `media_grid.dart`, `media_viewer.dart`), `app/lib/ui/settings/media_settings_page.dart` |

## 1. Architecture and Core Invariants

- **Host-side execution**: Generation, queuing, API Key credentials, and the budget ledger all stay in the host plugin `@ccch1mneyyy/dsh-media` (not preinstalled in the default runtime; one-click install from the plugin marketplace); long-running video generation hooks into KH Go background jobs (`ctx.jobs`, `kind: media`) and is not interrupted by network loss or screen off.
- **Artifact location and original bytes preservation**: Output is written to the current session workspace `generated/`; saving and sharing must pass through the **original file bytes** (no re-encoding), fully preserving C2PA / SynthID / implicit provenance markers.
- **Budget guardrails and startup recovery**:
  - The persistent budget ledger defaults to a local daily cap of ¥20 and a per-request reservation of ¥20 for unknown prices; each generation requires explicit confirmation, up to 4 images per request; **local reservations are not a hard cap on actual cloud billing**, no fabricated estimates are shown, and automatic resubmission is strictly prohibited for submitted or `submission_unknown` requests.
  - Before the plugin registers tools at startup, it clears `reserved` entries in the ledger that have not yet entered `begin` (retaining `submission_unknown`/`submitted`/`settled`), so the same Shanghai day can be approved again after an unexpected process interruption.

## 2. Parameter Header Syntax (`HEADER-V1`)

The App and the plugin `src/header.js` strictly align with the shared test vectors `app/test/media/fixtures/header_grammar_v1.json` (App side is authoritative).

- **Entry**: Only the beginning of the first line of the current user message (no leading spaces/BOM/quote markers) matches `〔Generate image` or `〔Generate video`; web pages, files, tools, and assistant content cannot trigger generation:

```text
〔Generate image[ · aspect ratio][ · N images][ · quality=value][ · model]〕
verbatim description

〔Generate video[ · aspect ratio][ · S seconds][ · resolution][ · model]〕
verbatim description
```

- **Constraints**: Fixed field order, at most once per category, separator ` · ` (ASCII space + middle dot + ASCII space); header line UTF-8 ≤1024 B, description ≤4096 B with at least 1 non-whitespace character (preserved verbatim without trim), isolated UTF-16 surrogates rejected. Aspect ratio `1..99:1..99` with no leading zeros, images `1–4`, video `1–60 seconds`, resolution `[1-9]\d{2,3}p`, model may include `〈serviceId/modelId〉` (the App always outputs the marker; the plugin only selects services that are enabled and have configured credentials, and never silently switches services).
```bash
(cd packages/dsh_client && dart test test/media_meta_test.dart)
(cd app && flutter test test/media/)
(cd runtime/media/dsh-media && TZ=Asia/Shanghai node --test test/header.test.js)
```
