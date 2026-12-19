# Tavern (SillyTavern Compatibility Layer and Agent Enhancement Layer)

Responsibility: define the mobile-side, fully local standalone Tavern engine (`packages/dsh_tavern`) and native canvas UI (`app/lib/tavern/`, `app/lib/ui/tavern/`), covering full-chain SillyTavern (ST) compatibility, rule-layer-driven state/director/ensemble/memory enhancements, and isolated rendering of frontend cards.

## Core Entry Paths

| Module | Path |
|---|---|
| Pure Dart core engine | `packages/dsh_tavern/lib/` (character cards, world books, presets, macros, regex, MVU, branch tree, SQLite) |
| Differential comparison tool | `packages/dsh_tavern/tool/st_differential/` |
| App business and storage adapters | `app/lib/tavern/` (canvas controller, script bridge, bookshelf, islands, Live2D, slash commands, quick replies) |
| Tavern pages and components | `app/lib/ui/tavern/` (home page, chat canvas, stage panel, character/world book/preset/regex editors, branch tree) |

## 1. Core Architecture Invariants

- **Fully local with no engine dependency**: the entire Tavern runs locally on the phone in pure Dart + SQLite, requiring only a model API key (only when doing card assistance that needs to scrape web pages / modify batch files may it optionally borrow the host).
- **Two switchable layers**:
  - **Classic compatibility layer**: verbatim alignment with SillyTavern (AGPL-3.0, source see `THIRD_PARTY_NOTICES.md`) semantics for Chat Completion prompt assembly, world books, macros, regex, and the display pipeline (no text completion/instruct). Card-embedded regex and scripts are enabled directly by default, with safety restrictions implemented as a toggle that is off by default.
  - **Agent enhancement layer** (per-conversation toggle; data written into the card's `extensions.dshgo`, and automatically downgraded to plain text when exported back to ST): **facts belong to the rule layer, words belong to the model**—numbers, inventory, dice, and ensemble-perspective ground truth are all validated by deterministic code; the model only tells the story.
- **Only one wait for the main model per turn**: in-turn presentation markers (expressions/scenes/embedded components) take effect as they stream; state changes and dice rolls go through tool validation; director prompts, state consolidation, recaps, and memory book updates are all run asynchronously in the background after the turn while the user reads/types, adding no first-token latency.
- **Compatibility and companion interop**: any character card can be invited into the companion room (prefer `extensions.dshgo.live2d`; otherwise fall back to the default character).

## 2. Data and Format Contracts

- **Library files**: `characters/<id>/` (V3 `card.json`, PNG `ccv3` + fallback `chara` dual-write, CHARX zip, and `icon`/`background`/`emotion`/`user_icon` assets), `lorebooks/`, `presets/`, `regex/global.json`, `personas/`, `quickreplies/`; supports two-way ST `.jsonl` import/export.
- **Conversation SQLite**: tree-structured message nodes (supporting branches and bookmarks), character/group-bound world books/presets/author's notes, conversation variables (natively compatible with the MVU protocol), and structured state snapshots after rule validation.
- **UI and frontend card rendering**: a single canvas hosts the conversation; HTML/Tavern Helper frontend blocks run inside controlled isolation islands (lazy-loaded, unloaded when scrolled out of the viewport to free memory); components fall into two categories—message-scoped ones (letters, items, clues, in-story phones, illustrations, mini-games) embedded in the canvas, and conversation-scoped ones (suggested replies, status, inventory, map, branch tree) belonging to the shell/stage panel.

## Minimal Verification Commands

```bash
(cd packages/dsh_tavern && dart analyze && dart test)
(cd app && flutter test test/tavern/)
```
