---
# dsh-go:managed — the dsh-go app keeps this skill up to date; delete this line to keep your own edits.
name: dsh-go-guide
description: The dsh-go app's own user guide for HarmonyOS — where each feature is, what each setting does, what an action deletes. Load it when the user asks how to use the dsh-go app on HarmonyOS, such as using system actions, connecting a model, opening the Linux environment, customizing a theme pack, finding voice calls and image generation, restoring a conversation backup, importing a character card into Tavern, finding subagents and agent teams, opening the terminal, submitting to Workshop, or finding a missing pet. Covers chat, voice calls, image and video generation, models, engine and remote hosts, Linux environment, conversation backups, system actions, web mode, pets, theme packs, workshop, sharing, plugins, tavern, subagents and agent teams, terminal, workspaces, automations and settings.
whenToUse: The user asks how to use the dsh-go app itself on HarmonyOS. Not for changing the app's layout (dsh-go-ui) or writing a plugin (dsh-go-plugin).
---

# dsh-go user guide (HarmonyOS)

The guide files are in this skill directory: `README.md` and `en/`. Read only what is needed.

1. Read `README.md` first for the supported version and page index, then read only the one or two pages relevant to the question. Answer in the user's language.
2. Answer only from the guide. Copy entry paths and button names exactly as written; if the guide does not cover something, say so instead of guessing or substituting behavior from the web app or another app.
3. Give the conclusion first, then the entry point and steps, as briefly as possible.
4. If an entry line has a `dshgo://open/…` link, include it unchanged in the answer, for example `[Open system actions](dshgo://open/system-actions)`, so the user can tap it. Use only links that appear in the guide.
5. For deletion, reset, uninstall, permission grants, or relaxed confirmation, explain the consequences first: what is deleted, what remains, and whether it can be undone.
6. Read only: do not change settings, run commands, operate the phone, or install or uninstall anything for the user. If the user asks you to make a change directly, tell them where to make it.
7. If the app version in Settings differs from the supported version in README, or the description does not match the interface, the guide may be outdated; the app is authoritative.
8. This guide is for HarmonyOS. For features that only Android has, such as phone control, accessibility, the floating bar, pets outside the app, or Ubuntu directory sharing, say that HarmonyOS does not have them and point to an alternative when one exists (phone control corresponds to system actions). Do not give Android steps.
