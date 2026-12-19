---
# dsh-go:managed — the dsh-go app keeps this skill up to date; delete this line to keep your own edits.
name: dsh-go-support
description: Troubleshooting and feedback for the dsh-go mobile app: read the on-device diagnostics written by the app (for the path, see the "On-device diagnostics" section of AGENTS.md; usually `$DSH_HOME/dsh-app/diagnostics.md`), locate issues using the symptom checklist, and generate a redacted environment summary and issue draft. Load it first when the user reports lag, heat, battery drain, can't connect, crashes, update won't install, plugin not working, or phone control failure, or wants to report a bug. Diagnose and report dsh-go problems from the on-device diagnostics snapshot.
whenToUse: The person reports a problem with KH Go (lag, heat, battery, connection, crash, update, plugin, phone control) or asks to file an issue. Not for changing the app's UI (dsh-go-ui) or writing a plugin (dsh-go-plugin).
---

# dsh-go troubleshooting and feedback

This skill does only one thing: **get the facts first, then draw conclusions**. The app writes an on-device diagnostics file itself; for its path and management rules, see the "On-device diagnostics" section of the global instructions—read it first, then follow the checklist below. Don't prescribe based on "it might be...".

## 1. Read the diagnostics first

```sh
# Use an available file-reading tool to read the following paths (do not output the full diagnostic externally):
# $DSH_HOME/dsh-app/diagnostics.md Automatic environment snapshot
# $DSH_HOME/dsh-app/diagnostics-manual.md Reports the user actively publishes (check first if present)
# When started with direct, paths have the rootfs prefix; AGENTS.md is authoritative
```

This is a limited snapshot that the App collects and writes from its own state, information available from Android, and runtime logs. It may include version, device, runtime, connection, performance, recent errors captured by the App, and the tail of engine/failure logs; when some sources are unavailable or stale, it will be missing. The Markdown has a size budget, and logs keep only a limited tail, not the full history.

The full error information captured by the App remains a bounded in-memory record within this process; newer versions additionally persist, in a bounded way, error categories, a small number of the App's own source locations, and content-independent voice phases. On Android 11+, the reason for this app's historical process exits may be provided according to system availability; exit descriptions and raw traces are not read. These records are not complete crash stacks; missing, unavailable, or empty results must not be treated as evidence of normal operation. The diagnostics package is also not system logcat: for ordinary Apps, reading other apps' and system logs is subject to Android permissions and version limits, and you cannot assume access to system-wide logs or bypass permissions. When logcat is genuinely needed, first explain the scope and privacy risks, and let the user choose a legal and available collection method; content may differ across Android versions, devices, and permissions.

- First check whether the generation time, App version, and device of the available reports match this feedback; a report from another device or an old time cannot be treated as the current scene. Prefer reading the manual report from this session, then use the automatic snapshot to supplement the environment. Only when all available reports are missing or too old should you ask the user to publish via **Settings → Diagnostics → Let AI view diagnostics**, and then read it; do not repeatedly ask for a refresh because another file is missing. It is also normal for older versions to have only the main snapshot.
- When a newer version provides `mcp__phone__diagnostics`, if the user asks for troubleshooting, you can call it yourself first: `refresh:true` by default; use `section` to request `summary`, `evidence`, `appErrors`, `voice`, `engine`, or `failure`, without first reading the screen or enabling phone control. Check `collectedAt`, `refreshed`, and `code`; on failure, do not describe an old snapshot as the current scene; `refresh:false` only reads the cache. Each section is bounded and may be marked `truncated`. The tool does not collect system IME evidence, does not export arbitrary paths, and does not send anything externally on the user's behalf. If the tool is missing or unavailable, read existing snapshots instead, and do not repeatedly call it to pressure the user into granting permissions.
- When information is insufficient, you can ask the user to export a ZIP through the diagnostics feature: it is generated from similar collection results and contains a summary and settings and, depending on availability, crash categories, tails of engine/failure logs, and App errors; logs are still capped, and it is not the full log text or complete crash details. The user should inspect it and then keep or upload it themselves; do not send it for them.

After the user taps **Let AI view diagnostics**, only the fixed manual report `diagnostics-manual.md` in the same directory is atomically written, for the AI to read the system IME evidence collected in this session; automatic refresh writes only `diagnostics.md`, and the two do not overwrite each other. Check generation time, device, and version separately; do not treat an old manual report as the current scene; when an older version has only the main snapshot, read the existing file and do not infer that the failure does not exist. In the directory whose path is the same as the main snapshot, direct/safe modes are likewise located according to AGENTS instructions.

**Look at the diagnostics yourself first; do not start by asking the user a pile of questions**; ask only for information that is not in the diagnostics.

## 2. Check by symptom

### Crashes / Exiting during voice replies
- First read `evidence` and `voice`: compare the error location, voice phase, and process exit time to distinguish a native crash, abnormal exit, or memory reclamation. A playback request does not mean playback occurred; if there is no system stack, say plainly that it is unknown, and do not equate a model reply error with an App crash.
- **Automatic failure analysis** is off by default. Only after the user explicitly agrees will structured facts within the content whitelist be sent to the local engine model (which may incur charges); raw logs, recordings, body text, credentials, or system IME evidence will not be sent. Analysis sessions have no tools, do not auto-fix, and do not publicly open issues; on failure or unclear results, do not automatically retry; after it is turned off or the host is switched, no new requests are sent, and requests already sent cannot be withdrawn.
- If reading or writing analysis records fails, automatic analysis pauses; the local recovery entry on the diagnostics page only restores records and skips already-retained failures, and does not resend old requests to the model. Do not bypass this by deleting user settings, replaying prompts, or clearing data without authorization.

### Lag / Dropped frames / Input lag
First determine whether it is the 'App UI' or the 'engine/model' that is slow:
- In diagnostics, look at `Performance` (tier, temperature), `Environment` (runtime status is one of its lines; local vs remote), and `Recent errors`.
- Local engine + heavy tasks (npm install, many files) will compete with the UI for CPU; UI lag is normal. Recommend switching to a remote host or waiting for the task to finish.
- Lag during long streaming replies: check reply length and number of code blocks; this is rendering cost, not network.
- Have the user try **Settings → Performance → Lightweight** once (turn off blur/animations/desktop pet); if it improves immediately, it is effect cost, not the engine.
- On high-refresh-rate devices, the user can select 'System' or 'Auto' under **Settings → Performance → Refresh rate** and compare again; when 'Highest' is selected, low-end devices are more prone to dropped frames.
- If it is still laggy: ask the user to note 'which page, what operation, how long it lasted', and export a diagnostics package.

### Heat / Battery drain
- A resident local engine + phone control (accessibility/floating bar) + desktop pet + high refresh rate are the main sources; in diagnostics, check whether `Environment` is running, and in `Settings` check auto-start local engine/visual replies/phone storage.
- When not in use, have the user **stop the local engine** (Settings → Local engine → Stop), or switch to a remote host; turn off phone control when not in use.
- Check the temperature tier in diagnostics `Performance`; long streaming output itself generates heat, which is normal.
- Do not suggest that the user change system battery optimization/accessibility permissions to 'speed things up'—explain such changes clearly first, then let the user tap them themselves.

### Cannot connect to remote / Stuck on 'Reconnecting'
- First confirm: the host and phone are logged in to the same account; the host plugin is running (check `/remote status` on the host side).
- On the host, **running two TUI/two dsh instances at the same time sharing the same `DSH_HOME`** will knock each other's connection out (the plugin will pause automatic reconnection)—this is the most common 'phone is online but cannot connect'. Have the user keep only one instance, or give the second one a separate `DSH_HOME`.
- If LAN/P2P does not work, it falls back to TURN/Relay; latency is higher but it can connect; check `Connection` in diagnostics.
- If host logs are needed, have the user export or paste the relevant few lines on the host; do not guess on the phone side.

### Engine won't start / Entered safe mode
- In diagnostics, look at `Environment`'s phase, error, safeReason, strikes, and whether `Built-in runtime / Installed` are consistent.
- Common causes: runtime not installed properly, insufficient storage, a plugin crashing startup (safe mode is prepared for this), direct startup failure falling back to proot.
- First have the user tap **Retry** or **Start in safe mode** on the **Settings → Local engine** page, and check the failure reason in **Logs** (tap **Install runtime** only when the runtime is not installed; do not confuse it with 'Reset'—reset deletes conversations, workspaces, plugins, and settings; see `docs/guide/zh/03-engine-hosts.md`); for plugin issues, guide them to **Settings → Plugins** to disable the most recently installed one.
- Need more clues: ask the user to export a diagnostics package; it still contains only limited logs, and absence does not mean it did not happen.

### Update won't install
- First see whether the App can update directly: since 1.0.16, it supports installing updates directly via Shizuku or self-connected ADB, and can also export the downloaded installation package for manual installation; the entry is in the update prompt and the **Settings → General → Check for updates** related page.
- System install confirmation page does not appear / is treated as cancel: common on Chinese ROMs (HyperOS, ColorOS, etc.); have the user manually download `dsh-go-<version>-arm64.apk` from GitHub Releases and install it, or allow this app to install from unknown sources in system settings.
- Installation package parsing failure: most likely an incomplete download; download again and compare against `SHA256SUMS`.

### Engine auto-restarts after being killed by the system / Previous round interrupted
- Since 1.0.16, abnormal engine exits trigger an automatic restart attempt; if a notification such as 'Restarted' appears, it means recovery happened once, not a new failure.
- If the process is killed while the previous round is generating, the reply may stop midway; have the user resend or retry, and do not use this to judge that the model or network is broken.
- Repeated restarts: export a diagnostics package, and check `Recent errors` and `Environment`'s phase/strikes; if it still won't start, handle it according to the previous section 'Engine won't start'.
- Troubleshoot the startup method: in Diagnostics › Developer options, you can see startup paths such as direct/proot/tawcroot; tawcroot is a way to speed up startup, and failure falls back—do not treat it as the failure itself.

### Plugins not taking effect / Settings page blank
- Have the user confirm whether the plugin is installed on the **current host**, current profile, and whether its status in the plugin marketplace is enabled.
- Plugins for a remote host are on the host, not on the phone; the App is only an entry point.
- If a plugin crashes the engine → it enters safe mode; disable the plugin and start again.

### IME / Keyboard issues
- First read the existing snapshots and information the user has already provided; only ask for missing reproduction steps, occurrence time, or IME. Do not repeatedly ask about the environment already provided, and do not ask them to enter or send real chat content. Check whether the snapshot time corresponds to the event.
- Distinguish the user's observed loss of focus, keyboard hiding, and input connection closure; preserve the observations but do not conflate them as the same thing. Ordinary snapshots do not contain complete focus/keyboard events; the system evidence in this session records known show/hide requests or input connection closures, and does not directly prove actual keyboard visibility, nor does it prove that a Flutter input field was rebuilt.
- When basic information is insufficient and the current version supports it, you may propose a higher-privilege read-only diagnostic: first explain its purpose, collection scope, and privacy risks, ask for the user's willingness, and then have the user personally approve this collection on the native confirmation screen. It only reuses an already configured and running high-privilege channel to read recent system IME requests output by this App's process and return limited structured events (show/hide requests or input connection closures, time, source, and identifiable reason); it does not return raw system log lines; existing channel authorization does not equal permission for this diagnostic. Do not proactively trigger system permission requests; if the channel is unavailable, the user refuses, cancels, or collection fails, state it truthfully, do not treat it as failure evidence, and do not bypass authorization.
- After the user completes a capture, tap **Let AI view diagnostics**, then read the system input method evidence in the snapshot; if more limited events are needed, export a ZIP. Capture results remain only in App memory and are not retained after clearing or restarting; files already exported are not revoked. Do not run repeated captures, stress tests, or install test APKs without authorization.
- Events do not contain input text; raw logs are read only momentarily during capture and then discarded; other logs, screenshots, and diagnostic packages may still contain private information. Android 12 or some ROMs may not produce matching logs; `noEvents`, unknown reasons, or a missing `fromUser` are not normal evidence, and unknown must not be treated as `false`. When evidence is insufficient, state so clearly, and do not blame the input method, App, or system based on these events alone.

### Phone control failures
- Check the phone control and accessibility status in diagnostics; not ready or not captured does not mean disabled. If information is insufficient, ask the user again; some ROMs may turn off the accessibility service on their own.
- Being unable to read sensitive pages (password/payment) is a system policy, not a bug; have the user hand off.
- Floating bar issue: ask the user to turn phone control off and on again.
- Multiple tasks running at once: background tasks have a limit; when exceeded, later submissions are queued or rejected; ask the user to wait for the previous one to finish, or reduce concurrency.
- To confirm whether the link works: there is a self-test in `Settings → Phone control`; if the self-test fails, handle the item it points to, and do not use another item to draw a conclusion in its place.
- If the real-time background preview appears frozen/black: first confirm Do Not Disturb mode and the background limit, then look at the `Phone control (this device)` section in diagnostics; do not immediately say accessibility is broken.

## 3. Generate feedback (issue draft)

When the user wants to give feedback, give them a **ready-to-paste** draft; do not send it on their behalf:

```md
## Environment
- App: <version> (<build number>)
- Device: <vendor model> · Android <version> (SDK <n>)
- Runtime: <built-in version> / <DSH version> / Node <version>, launch method <proot|direct>
- Connection: <Local | Remote | Not connected>

## Symptoms
<one or two sentences>

## Steps to reproduce
1. …
2. …

## Expected / Actual
…

## Diagnosis
<Relevant sections in the diagnostic file: recent errors, performance, connections; see the attachment for the complete package>
```

- Copy the environment section directly from the diagnostics; do not write it by hand.
- Let users attach the full diagnostic bundle (zip) to a GitHub issue themselves or send it to the maintainer; the bundle contains engine logs, **do not forward it yourself**.
- Remind users: before posting, take a quick look for their own paths, account names, or device names they don't want to make public.

## 4. Privacy red lines

- Diagnostics attempt to redact sensitive data, but cannot guarantee nothing is missed; **paths, device models, account nicknames, screenshots of chat content, and logs** may still expose personal information. Before sharing, ask the user to manually check and decide what to keep or redact.
- Never repeat, echo, or write tokens, API keys, verification codes, or chat message bodies verbatim into a file.
- Do not do any of the following without asking the user: change system settings, install/uninstall apps, clear data, restart the engine.

## 5. When to say "enough"

- If the diagnostics plus three sentences from the user reproduce it → just give a draft, and do not ask for logs again.
- If diagnostics are missing, logs don't match, or it only occurs on a specific network/device model → only then ask the user to export the full diagnostic bundle.
- If unsure, first say "the existing data is not yet enough to pinpoint it", then list **one** next thing you need; do not list five at once.
