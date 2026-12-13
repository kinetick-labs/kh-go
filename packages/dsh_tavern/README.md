# dsh_tavern

A pure-Dart SillyTavern 1.19-compatible roleplay and tavern engine (`package:dsh_tavern/dsh_tavern.dart`). For product design, see [docs/design/roleplay.md](../../docs/design/roleplay.md); for the SPreset / Helper host wiring contract, see [docs/SPRESET-HOST.md](docs/SPRESET-HOST.md); for third-party license notices, see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Responsibilities and Module Map

| Path | Responsibility |
|---|---|
| `lib/dsh_tavern.dart` | Unified public export entry point |
| `lib/src/engine*.dart` | Core engine orchestration: single/group chat (`engine_group`), background director (`engine_director`), story chapters and endings (`engine_story`), dynamic secrets (`engine_secrets`), card event bridge (`engine_card_events`), MVU (`engine_mvu`), SPreset/Helper script bridge (`engine_spreset` / `engine_helper_*` / `engine_scripts*` / `engine_slash_*`), authoring and gameplay (`engine_authoring*` / `engine_gameplay*`) |
| `lib/src/prompt/` | Preset parsing and lenient reading, PromptManager assembly, DeepSeek post-processing |
| `lib/src/worldinfo/`, `lorebook_library.dart` | In-card and standalone world info activation, entry preview and editing |
| `lib/src/macros/`, `regex/`, `slash/` | Macro expansion, display/send regex with isolated Worker, limited STscript command execution |
| `lib/src/state/`, `spreset/`, `mvu/` | Node state and declarative rules (JsonLogic), SPreset protocol, MagVarUpdate native variable system |
| `lib/src/store/`, `io/`, `backup.dart` | SQLite chat tree/branch persistence, character card (PNG/JSON)/preset/JSONL/DeepSeek export codecs, full-database backup and restore |
| `lib/src/llm/` | Model request and SSE streaming decode client |
| `assets/spreset_page_runtime.js` | SPreset page runtime script mounted by the App WebView host |
| `tool/st_differential/` | SillyTavern 1.19.0 raw request byte-for-byte differential harness and upstream source pin (see [tool/st_differential/README.md](tool/st_differential/README.md)) |

## Core Invariants and Compatibility Boundaries

- **Upstream baseline**: Behavior is referenced against SillyTavern 1.19.0 (`7e8663cd`), Helper 4.12.2 (`29331c36`), and SPreset (`53bd585d`); all code is an independent Dart/JS implementation and does not bundle or run upstream source code.
- **Persistence and streaming durability**: The branch tree and node state use SQLite as the single source of truth; streaming body text is checkpointed to disk with 500 ms throttling, and the final turn state is forcibly persisted; deleting nodes/personas and undoing deletion maintain tree consistency.
- **Script and host isolation**: `TavernScriptHost` / `TavernSPresetScriptHost` are plugged in via `engine.scripts.attachHost(host)`; `dsh_tavern` remains pure Dart with no Flutter dependency, and the WebView realm and UI routing are handled by `app/`.
- **Third-party license protection**: `lib/src/slash/{FUSE,UNICODE-NAME}-LICENSE.txt`, `lib/src/state/JSONLOGIC-LICENSE.txt`, and `THIRD_PARTY_NOTICES.md` are compliance files required by ported source code and must not be deleted.

## Verification Commands

```sh
(cd packages/dsh_tavern && dart pub get && dart analyze && dart test)
```
