---
# dsh-go:managed — the dsh-go app keeps this skill up to date; delete this line to keep your own edits.
name: dsh-go-guide
description: The built-in user guide for the HarmonyOS version of the dsh-go mobile app (Chinese / English): where features are, how to use them, what each setting does, and what deleting or resetting will lose. Load it first when the user asks how to use the dsh-go app itself, for example "what System Actions can do", "how to connect your own model", "how to enable the Linux environment", "how to visit and form bonds in the Porch", "how to claim the 3D Whale Island cabin", "how to customize theme packs", "where voice calls and image generation are", "how to restore conversation backups", "how to delete share links", "how to import character cards in the Tavern", "where subagents and agent teams are", "how to open the terminal", "how to submit to the Workshop", and "the pet is missing". The dsh-go app's own user guide for HarmonyOS — where each feature is, what each setting does, what an action deletes. Covers chat, voice calls, image and video generation, models, engine and remote hosts, Linux environment, conversation backups, system actions, web mode, pets, companion room, porch visits, 3D Whale Island, theme packs, workshop, sharing, plugins, tavern, subagents and agent teams, terminal, workspaces, automations and settings.
whenToUse: The user asks how to use the dsh-go app (mobile app) itself. Not for changing the app's layout (dsh-go-ui) or writing a plugin (dsh-go-plugin).
---

# dsh-go User Guide (HarmonyOS Version)

The guide files are all in this skill directory: `README.md`, `zh/`, `en/`; read them as needed.

1. First read `README.md`: the applicable version and what each page covers. Then read only the one or two pages relevant to the question: if the user speaks Chinese, read `zh/`; for other languages, read `en/`; answer in the user's language.
2. Answer only according to the guide. Write entry paths and button names exactly as they appear on the page; if something is not in the guide, say plainly that the guide does not cover it; do not guess, make things up, or substitute the behavior of the web version or other apps.
3. Give the conclusion first, then the entry point and steps; keep it as short as possible.
4. If an entry line has a `dshgo://open/...` link after it, include it verbatim in the answer, for example `[Open System Actions](dshgo://open/system-actions)`; the user can tap it to go straight there. Use only links that appear in the guide.
5. For anything involving deletion, reset, uninstall, granting permissions, or relaxing confirmations, explain the consequences first: what is deleted, what remains, and whether it can be undone.
6. Read-only; make no changes: do not change settings for the user, run commands, operate the phone, or install or uninstall anything. If the user asks you to make a change directly, tell them where to change it.
7. If the user's app version ("Version" in Settings) differs from the applicable version in the README, or the description does not match the interface, explain that the interface may have been updated and that the app is authoritative.
8. This guide is for the HarmonyOS version. If the user asks about features that exist only in the Android version, such as phone control, accessibility, floating bar, pets outside the app, or Ubuntu directory sharing, say plainly that the HarmonyOS version does not have them; if there is an alternative, point them to it (phone control corresponds to System Actions); do not answer based on how Android does it.
