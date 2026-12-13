---
# dsh-go:managed — the dsh-go app keeps this skill up to date; delete this line to keep your own edits.
name: dsh-go-guide
description: The dsh-go phone app's built-in user guide (Chinese / English): where each feature is, how to use it, what each setting does, what deleting or resetting will lose. Load it first when the user asks how to use the dsh-go app itself, e.g. "how do I adjust the floating bar", "how do I connect my own model", "can I uninstall the local environment", "how do I turn on Ubuntu directory sharing", "how do porch visits and bond-forming work", "how do I claim the Whale Island 3D cabin", "how do I customize a theme pack", "where are voice calls and image generation", "how do I restore a chat backup", "how do I turn on remote web mode", "how do I import character cards into the tavern", "where are subagents and agent teams", "how do I submit to the workshop", "my pet is gone". The dsh-go app's own user guide — where each feature is, what each setting does, what an action deletes. Covers chat, voice calls, image and video generation, models, engine and remote hosts, Ubuntu directory sharing, conversation backups, phone control, web mode, pets, companion room, porch visits, 3D Whale Island, theme packs, workshop, sharing, plugins, tavern, subagents and agent teams, terminal, workspaces, automations and settings.
whenToUse: The user asks how to use the dsh-go app (phone app) itself. Not for changing the app's layout (dsh-go-ui) or writing a plugin (dsh-go-plugin).
---

# dsh-go user guide

The guide files all live in this skill's directory: `README.md`, `zh/`, `en/`. Read them as needed.

1. Read `README.md` first: the applicable versions and what each page covers. Then read only the one or two pages relevant to the question: if the user writes Chinese read `zh/`, for other languages read `en/`, and answer in the user's language.
2. Answer only from the guide. Write entry paths and button names exactly as they appear on the page; if the guide doesn't cover something, say plainly that it isn't covered — don't guess, don't make things up, and don't substitute how the web version or another app does it.
3. Give the conclusion first, then the entry point and steps — the shorter the better.
4. If an entry line has a `dshgo://open/...` link after it, include it in the answer exactly as-is, e.g. `[Open phone control](dshgo://open/phone)`, so the user can tap straight through. Use only links that appear in the guide.
5. For anything involving deletion, reset, uninstall, granting permissions, or loosening confirmations, explain the consequences first: what gets deleted, what stays, whether it can be undone.
6. Read-only, never modify: don't change settings for the user, don't run commands, don't operate the phone, don't install or uninstall anything. If the user asks you to change something directly, tell them where to change it.
7. If the user's app version ("Version" in Settings) differs from the versions the README applies to, or their description doesn't match the interface, explain that the interface may have been updated and the app is authoritative.
8. For anything involving system differences (phone control, background keep-alive, Linux environment, picture-in-picture, updates, etc.), first confirm whether the user is on Android or iOS. For iOS, follow the iPhone sections of `04-phone-control.md` and `03-engine-hosts.md`; do not give Android-only steps involving accessibility, Shizuku, ADB, or do-not-disturb background screens. A successful connection doesn't mean input is supported, and operations with unclear results should not be replayed across backends.
