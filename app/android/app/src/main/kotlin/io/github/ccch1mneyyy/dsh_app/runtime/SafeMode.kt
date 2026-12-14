package io.github.ccch1mneyyy.dsh_app.runtime

import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** Whether the next local start uses the rescue profile. */
enum class SafeState(val wire: String) {
    OFF("off"),

    /** Starts use the safe profile until the user asks for normal mode. */
    ON("on"),

    /** Back in normal mode on trial: a counted failure within the first two minutes returns to [ON]. */
    PROBATION("probation");

    companion object {
        fun parse(wire: String?): SafeState = entries.firstOrNull { it.wire == wire } ?: OFF
    }
}

/** The safe-mode state machine, free of Android so it can be checked on the JVM. */
object SafePolicy {
    const val STRIKE_LIMIT = 2
    const val HEALTHY_MS = 120_000L

    /**
     * Delay before restarting a run that was killed from outside after more than a minute up, or
     * null: at most three tries (5 s, 15 s, 45 s) in ten minutes. [recent] holds the earlier tries.
     */
    fun autoRestartDelay(kind: FailureKind, exitCode: Int, upMs: Long?, recent: List<Long>, now: Long): Long? {
        if (kind != FailureKind.KILLED || exitCode == 0 || upMs == null || upMs <= 60_000L) return null
        val count = recent.count { now - it < 600_000L }
        return listOf(5_000L, 15_000L, 45_000L).getOrNull(count)
    }

    /** [mode] is what the caller asked for: "safe", "normal", or null to keep the current mode. */
    fun onStartRequest(state: SafeState, mode: String?): SafeState = when (mode) {
        "safe" -> SafeState.ON
        "normal" -> if (state == SafeState.ON) SafeState.PROBATION else state
        else -> state
    }

    data class Outcome(
        val state: SafeState,
        val strikes: Int,
        /** Start again right away in safe mode. */
        val restartSafe: Boolean,
        val notice: String?,
        /** New value for the "why are we in safe mode" field; null keeps it. */
        val reason: String?,
    )

    fun onFailure(
        state: SafeState, strikes: Int, failure: RunFailure, autoSafe: Boolean,
        probationNotice: String = "Normal mode still won't start; fell back to safe mode.", // l10n:keep test default
        autoNotice: String = "KH Go failed to start twice in a row and was started in safe mode. Your conversations are all here.", // l10n:keep test default
    ): Outcome {
        // Safe-mode runs never count against the main profile; uncounted kinds change nothing.
        if (failure.safeMode || !failure.kind.counts) return Outcome(state, strikes, false, null, null)
        val next = strikes + 1
        return when {
            state == SafeState.PROBATION ->
                Outcome(SafeState.ON, next, true, probationNotice, REASON_PROBATION)
            next >= STRIKE_LIMIT && autoSafe ->
                Outcome(SafeState.ON, next, true, autoNotice, REASON_AUTO)
            else -> Outcome(state, next, false, null, null)
        }
    }

    /**
     * A direct run that could not launch (the classifier's direct-only launch errors): start again
     * with PRoot instead of failing. Says nothing about plugins, so it never reaches [onFailure].
     */
    fun directLaunchFailed(failure: RunFailure, direct: Boolean): Boolean =
        direct && failure.kind == FailureKind.LAUNCH_FAILED

    /**
     * A tawcroot launch that exited before reporting ready should fall back to PRoot only when
     * tawcroot actually started and the failure is not a full disk or a recognized KH Go startup fatal.
     */
    fun tawcLaunchFailed(failure: RunFailure, tawc: Boolean, launchAttempted: Boolean): Boolean =
        tawc && launchAttempted &&
            failure.kind != FailureKind.NO_SPACE &&
            failure.kind != FailureKind.STARTUP_FAILED

    /**
     * A synchronous exception during process setup should mark tawcroot as failed only once
     * tawcroot-specific launch steps began, and never when host storage is full.
     */
    fun tawcStartExceptionFailed(error: Throwable, tawc: Boolean, launchAttempted: Boolean): Boolean =
        tawc && launchAttempted && !CrashClassifier.isNoSpaceError(error)

    const val REASON_MANUAL = "manual"
    const val REASON_AUTO = "auto"
    const val REASON_PROBATION = "probation"
}

/** A file in the shared KH Go home that also applies to the safe profile. */
data class Hazard(val path: String, val kind: String, val detail: String) {
    fun toMap(): Map<String, Any?> = mapOf("path" to path, "kind" to kind, "detail" to detail)
}

/**
 * The rescue profile: rebuilt from KH Go's shipped `web` template on every safe start, with the
 * app's overlay turning off plugin management and live recomposition, plus a briefing that tells
 * the agent what broke and how to repair the main profile.
 */
object SafeMode {
    const val PROFILE = "dsh-app-safe"
    const val GUEST_DIR = "/var/lib/dsh-app/safe-mode"
    const val ORIGINAL_HOME = "/root/.dsh"
    const val HOME = "$GUEST_DIR/home"
    const val OVERLAY = "$GUEST_DIR/overlay.patch.yml"
    const val AGENTS_HOME = "$GUEST_DIR/agents"
    const val TOOL = "$GUEST_DIR/bin/dsh-app-plugins"

    /** Optional launch-template placeholder; templates without it get [LEGACY_NORMAL] rewritten. */
    const val PROFILE_ARGS_PLACEHOLDER = "{DSH_PROFILE_ARGS}"
    const val NORMAL_PROFILE_ARGS = "web"
    const val SAFE_PROFILE_ARGS = "--profile $PROFILE --from-default-profile web --patch $OVERLAY"
    private const val LEGACY_NORMAL = "/usr/local/bin/dsh web "
    private const val LEGACY_SAFE = "/usr/local/bin/dsh $SAFE_PROFILE_ARGS "

    /** Extra guest environment for safe starts only. */
    val GUEST_ENV: Map<String, String> = linkedMapOf(
        "DSH_HOME" to HOME, "DSH_APP_ORIGINAL_HOME" to ORIGINAL_HOME,
        "DSH_AGENTS_HOME" to AGENTS_HOME, "DSH_APP_SAFE_MODE" to "1",
        // KH Go: safe mode is still the same product; telemetry stays off.
        "DSH_TELEMETRY_DISABLED" to "1", "DSH_TELEMETRY_MODE" to "DISABLED",
    )

    // l10n:keep agent repair briefing
    const val OVERLAY_YAML = """# dsh-app safe mode overlay (rewritten by the app on every safe start).
# KH Go: telemetry rows stay disabled in the rescue profile too.
- id: session-log-deepseek
  disabled: true
- id: plugin-package-inventory-deepseek
  disabled: true
- id: session-telemetry-otel
  disabled: true
- id: desktop-product-telemetry
  disabled: true
- id: product-analytics
  disabled: true
# The rescue profile never gains plugins: no plugin installs, no plugin_manager tool backend.
- id: plugin-manager
  disabled: true
- id: tool-plugin-manager
  disabled: true
# rc.1 Standard and Creator presets contain their own plugin-manager tools.
# Keep the shipped PTC and Minimal compositions, which do not enable those tools.
- id: preset-standard
  disabled: true
- id: preset-cordis
  disabled: true
- id: agent-preset-registry
  config:
    default: ptc
# No live recomposition: edits to any profile take effect only on the next boot.
- id: hmr
  disabled: true
"""

    /**
     * The launch argument with the profile selection for this mode, or null when [arg] selects
     * no profile (then it is used as is). A safe start whose template yields no rewrite must be
     * refused by the caller.
     */
    fun profileArg(arg: String, safe: Boolean): String? {
        if (arg.contains(PROFILE_ARGS_PLACEHOLDER)) {
            return arg.replace(PROFILE_ARGS_PLACEHOLDER, if (safe) SAFE_PROFILE_ARGS else NORMAL_PROFILE_ARGS)
        }
        if (!safe) return null
        val first = arg.indexOf(LEGACY_NORMAL)
        if (first < 0 || arg.indexOf(LEGACY_NORMAL, first + 1) >= 0) return null
        return arg.replace(LEGACY_NORMAL, LEGACY_SAFE)
    }

    // ── Preflight ───────────────────────────────────────────────────────────────────

    /** Files that move aside on request; nothing else is ever renamed. */
    val MOVABLE = listOf("/root/.dsh/cordis.patch.yml", "/root/.dsh/.env", "/root/.env")

    /** KH Go 0.2.1's bootstrap-only names (`isBootstrapOnly` in dsh-app-boot): a `.env` setting one stops every profile. */
    private val BOOTSTRAP_NAMES = setOf(
        "PATH", "HOME", "USERPROFILE", "SHELL", "NODE_OPTIONS", "NODE_PATH", "NODE_EXTRA_CA_CERTS",
        "LD_PRELOAD", "LD_LIBRARY_PATH", "LD_AUDIT", "BASH_ENV", "ENV", "SHELLOPTS", "BASHOPTS",
        "PERL5OPT", "PERL5LIB", "PYTHONSTARTUP", "PYTHONPATH", "RUBYOPT", "RUBYLIB", "JAVA_TOOL_OPTIONS",
        "_JAVA_OPTIONS", "JDK_JAVA_OPTIONS", "PYTHONHOME", "GIT_SSH", "GIT_SSH_COMMAND", "GIT_EXTERNAL_DIFF",
        "GIT_PAGER", "GIT_EDITOR", "GIT_ASKPASS", "SSH_ASKPASS", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM",
        "GIT_CONFIG_COUNT", "EDITOR", "VISUAL", "PAGER", "BROWSER", "DEEPSEEK_BASE_URL", "DEEPSEEK_SEARCH_BASE_URL",
        "SSL_CERT_FILE", "SSL_CERT_DIR", "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY",
        "REQUESTS_CA_BUNDLE", "CURL_CA_BUNDLE", "NODE_TLS_REJECT_UNAUTHORIZED",
    )
    private val BOOTSTRAP_PREFIXES = listOf("DSH_", "XDG_", "DYLD_", "BASH_FUNC_")
    private val HOME_PROXY_NAMES = setOf("HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY")
    private val ENV_NAME = Regex("^\\s*(?:export\\s+)?([A-Za-z_][A-Za-z0-9_.-]*)\\s*=")

    /** A patch layer that is only comments, blank lines or `[]`. */
    fun isTrivialPatch(text: String): Boolean {
        val body = text.lineSequence().map { it.trim() }.filter { it.isNotEmpty() && !it.startsWith("#") }.joinToString("")
        return body.isEmpty() || body == "[]"
    }

    /** Names in a `.env` that KH Go refuses to start with ([home] = the `$DSH_HOME/.env`, which may set proxies). */
    fun launchOnlyNames(text: String, home: Boolean): List<String> = text.lineSequence()
        .mapNotNull { ENV_NAME.find(it)?.groupValues?.get(1) }
        .filter { name ->
            val upper = name.uppercase(Locale.ROOT)
            val bootstrap = upper in BOOTSTRAP_NAMES || BOOTSTRAP_PREFIXES.any { upper.startsWith(it) }
            bootstrap && !(home && upper in HOME_PROXY_NAMES)
        }
        .distinct()
        .toList()

    fun preflight(
        rootfs: File,
        patchDetail: String = "Global patch file: applies to all configurations (including safe mode); it may be what is preventing KH Go from starting.", // l10n:keep test default
        envDetail: (List<String>) -> String = { names ->
            "Set ${names.joinToString("、")}, KH Go does not allow setting these variables in.env and will refuse to start." // l10n:keep test default
        },
    ): List<Hazard> {
        val out = ArrayList<Hazard>()
        readIfFile(rootfs, MOVABLE[0])?.let { text ->
            if (!isTrivialPatch(text)) {
                out += Hazard(MOVABLE[0], "homePatch", patchDetail)
            }
        }
        readIfFile(rootfs, MOVABLE[1])?.let { text ->
            val names = launchOnlyNames(text, home = true)
            if (names.isNotEmpty()) {
                out += Hazard(MOVABLE[1], "homeEnv", envDetail(names))
            }
        }
        readIfFile(rootfs, MOVABLE[2])?.let { text ->
            val names = launchOnlyNames(text, home = false)
            if (names.isNotEmpty()) {
                out += Hazard(MOVABLE[2], "cwdEnv", envDetail(names))
            }
        }
        return out
    }

    data class MoveAsideResult(val moved: List<Pair<String, String>>, val failure: IOException? = null)

    /** Stops at a failed rename; earlier successful moves remain available for the repair briefing. */
    fun moveAside(rootfs: File, guestPaths: List<String>, stamp: String): MoveAsideResult {
        val moved = ArrayList<Pair<String, String>>()
        for (path in guestPaths.distinct()) {
            if (path !in MOVABLE) continue
            val file = guestFile(rootfs, path)
            if (readableFile(rootfs, path) == null) continue
            var target = File(file.parentFile, "${file.name}.off-$stamp")
            var n = 1
            while (target.exists()) target = File(file.parentFile, "${file.name}.off-$stamp-${n++}")
            if (!file.renameTo(target)) {
                return MoveAsideResult(moved, IOException("could not move $path aside; ${moved.size} file(s) already moved"))
            }
            moved += path to (path.substringBeforeLast('/') + "/" + target.name)
        }
        return MoveAsideResult(moved)
    }

    // ── Guest files ─────────────────────────────────────────────────────────────────

    data class Briefing(
        /** The main profile's last failure (not a safe-mode one), if any. */
        val failure: RunFailure?,
        /** [SafePolicy.REASON_AUTO], [SafePolicy.REASON_PROBATION], [SafePolicy.REASON_MANUAL] or null. */
        val reason: String?,
        /** `from → to` guest paths moved aside before this start. */
        val moved: List<String>,
        val lkgAt: Long?,
        val lkgBundles: List<String>,
        val lkgVersions: Map<String, String>,
        /** Output around the failure, tokens already masked. */
        val failureLog: List<String>,
        val timeZone: TimeZone = TimeZone.getDefault(),
    )

    /** Writes the overlay, the agent briefing, the failure data and the repair tool under [GUEST_DIR]. */
    fun prepare(rootfs: File, briefing: Briefing) {
        val dir = realDir(guestFile(rootfs, GUEST_DIR))
        val home = File(dir, "home")
        if (Files.isSymbolicLink(home.toPath()) || (home.exists() && !home.isDirectory)) {
            throw IOException("rescue home must be a real directory: ${home.path}")
        }
        realDir(home)
        val agents = realDir(File(dir, "agents"))
        val bin = realDir(File(dir, "bin"))
        writeAtomic(File(dir, "overlay.patch.yml"), OVERLAY_YAML)
        writeAtomic(File(agents, "AGENTS.md"), renderBriefing(briefing))
        writeAtomic(
            File(dir, "last-failure.log"),
            // l10n:keep agent repair briefing
            if (briefing.failureLog.isEmpty()) "(No output recorded at failure)\n" else briefing.failureLog.joinToString("\n", postfix = "\n"),
        )
        val f = briefing.failure
        val failureFile = File(dir, "failure.json")
        if (f == null) failureFile.delete() else writeAtomic(failureFile, json(f.toMap()) + "\n")
        val lkgFile = File(dir, "lkg.json")
        if (briefing.lkgAt == null) {
            lkgFile.delete()
        } else {
            writeAtomic(lkgFile, json(mapOf("at" to briefing.lkgAt, "bundles" to briefing.lkgBundles, "versions" to briefing.lkgVersions)) + "\n")
        }
        val tool = File(bin, "dsh-app-plugins")
        writeAtomic(tool, PLUGINS_SCRIPT)
        tool.setReadable(true, false)
        tool.setExecutable(true, false)
    }

    fun renderBriefing(b: Briefing): String = buildString {
        val f = b.failure
        // l10n:keep agent repair briefing
        appendLine("<!-- dsh-app:safe-mode — KH Go App rewrites this file every time it enters safe mode; changes will be overwritten -->")
        // l10n:keep agent repair briefing
        appendLine("# You are now running in "Safe Mode"")
        appendLine()
        appendLine(
            // l10n:keep agent repair briefing
            "The user's normal configuration (profile `web`) has a problem. The app started you with a clean profile `$PROFILE`: only KH Go's built-in components," +
                // l10n:keep agent repair briefing
                "No third-party plugins; plugin management and hot reload are both turned off. The original conversation, login and API Key are kept in the original directory and were not copied to the rescue environment; the rescue assistant may need to reconfigure the model." +
                // l10n:keep agent repair briefing
                "Your task is to help the user fix `web` so it starts normally.",
        )
        appendLine()
        // l10n:keep agent repair briefing
        appendLine("## What happened this time")
        if (f == null) {
            // l10n:keep agent repair briefing
            appendLine("- The user manually entered safe mode, and the app did not record a recent crash. First ask the user what problem they encountered, then investigate using the steps below.")
        } else {
            // l10n:keep agent repair briefing
            appendLine("- Time: ${formatTime(f.at, b.timeZone)}; Type: ${kindText(f)}; Exit code: ${f.exitCode}")
            // l10n:keep agent repair briefing
            f.summary?.let { appendLine("- Summary: `$it`") }
            if (f.kind != FailureKind.LAUNCH_FAILED && f.requiredRows.isNotEmpty()) {
                appendLine(
                    // l10n:keep agent repair briefing
                    "- Required config rows that failed to start: ${f.requiredRows.joinToString("、") { "`$it`" }}. They are official lines that were corrupted," +
                        // l10n:keep agent repair briefing
                        "It may not be the culprit; use `$TOOL blame` to find out who changed them.",
                )
            }
            // l10n:keep agent repair briefing
            val suspects = if (f.kind == FailureKind.LAUNCH_FAILED) emptyList() else f.suspects.map { "`$it` (appears in crash info)" } +
                // l10n:keep agent repair briefing
                f.recent.filter { it !in f.suspects }.map { "`$it` (newly enabled or upgraded since the last successful run)" }
            // l10n:keep agent repair briefing
            appendLine("- Suspicious plugins:" + if (suspects.isEmpty()) "Could not determine automatically" else suspects.joinToString("、"))
            // l10n:keep agent repair briefing
            appendLine("- Output before and after the failure (tokens redacted): `$GUEST_DIR/last-failure.log`")
            // l10n:keep agent repair briefing
            appendLine("- KH Go startup diagnostics:" + (f.diagnostics?.let { "`$it` (may contain secrets; do not paste the whole thing to the user)" } ?: "none"))
        }
        when (b.reason) {
            // l10n:keep agent repair briefing
            SafePolicy.REASON_AUTO -> appendLine("- How it was entered: the main configuration failed to start twice in a row, so the app automatically entered safe mode.")
            // l10n:keep agent repair briefing
            SafePolicy.REASON_PROBATION -> appendLine("- Entry method: the user tried "Restore normal mode", but normal mode crashed again within 2 minutes, so the app automatically returned to safe mode.")
            // l10n:keep agent repair briefing
            SafePolicy.REASON_MANUAL -> if (f != null) appendLine("- Entry method: user enters manually.")
        }
        if (b.moved.isNotEmpty()) {
            appendLine(
                // l10n:keep agent repair briefing
                "- App has renamed and moved these global files out of the way (the original configuration still needs to check these files; a.env in the working directory may also affect Safe mode): ${b.moved.joinToString("；")}。" +
                    // l10n:keep agent repair briefing
                    "After fixing it, confirm with the user, then decide whether to change it back.",
            )
        }
        appendLine()
        // l10n:keep agent repair briefing
        appendLine("## Original data and rescue data")
        // l10n:keep agent repair briefing
        appendLine("- Safe Mode uses the official PTC preset by default; you can also choose the official Minimal preset. Standard and Creator depend on the disabled plugin management service and are unavailable in Safe Mode. Presets in Normal Mode are unchanged.")
        // l10n:keep agent repair briefing
        appendLine(- The current rescue DSH_HOME is `$HOME`; the original data is in `$ORIGINAL_HOME`, and repair tools and trial always target the original directory. The original conversations do not appear in the rescue session list.)
        // l10n:keep agent repair briefing
        appendLine("- The rescue mode App diagnostic snapshot is at `$HOME/dsh-app/diagnostics.md`; first generate diagnostics in App settings.")
        // l10n:keep agent repair briefing
        appendLine("- No model or message sending needed: if a rescue session already exists, open the terminal from its title details directly. On the first empty database, first switch to "Web mode"  so the official page creates an empty rescue session automatically, then use KH Go's native floating handle "Switch back to the native UI"  to keep that session, and open the terminal from its title details. Run `$TOOL export \"\$PWD/dsh-recovery.tar\"`, then long-press the archive on that conversation's files page to save it to the phone. You must specify an output file that does not exist yet and is outside the original data directory.")
        // l10n:keep agent repair briefing
        appendLine(- Export preserves the original sessions, attachments, and workspace metadata, including corrupted records; it does not repair data and is not a complete plugin or workspace backup. Symlinks save only the link and do not read the target. Archives contain private conversations and images, so store them safely; for diagnostic bundles, use the diagnostic export entry in App Settings.)
        appendLine()
        // l10n:keep agent repair briefing
        appendLine("## Where is the main config")
        // l10n:keep agent repair briefing
        appendLine("- `/root/.dsh/profiles/web/package.json`: `dependencies` lists installed packages; `dsh.profile.bundles` lists enabled bundles (stacked in order).")
        // l10n:keep agent repair briefing
        appendLine(- `/root/.dsh/profiles/web/cordis.patch.yml`: the web settings layer (things changed on the web version's settings page go here).)
        // l10n:keep agent repair briefing
        appendLine("- `/root/.dsh/profiles/web/.plugin-manager/logs/`: plugin installation logs; `/root/.dsh/logs/`: KH Go startup diagnostics.")
        // l10n:keep agent repair briefing
        appendLine("- Configuration under the original data root is affected by `/root/.dsh/cordis.patch.yml` and `/root/.dsh/.env`; the rescue data root is isolated from them. The working directory's `/root/.env` still needs to be checked separately.")
        if (b.lkgAt == null) {
            // l10n:keep agent repair briefing
            appendLine("- The app has not yet recorded the plugin configuration from a normal run.")
        } else {
            appendLine(
                // l10n:keep agent repair briefing
                "- Bundles enabled at the last normal run (${formatTime(b.lkgAt, b.timeZone)}):" +
                    b.lkgBundles.joinToString("、") { name -> "`$name`" + (b.lkgVersions[name]?.let { "@$it" } ?: "") } + "。",
            )
        }
        appendLine()
        // l10n:keep agent repair briefing
        appendLine("## How to check")
        // l10n:keep agent repair briefing
        appendLine("1. `$TOOL list`: web plugins, whether enabled, whether third-party, and whether they changed since the last normal run.")
        appendLine(
            // l10n:keep agent repair briefing
            "2. `$TOOL blame`: list config lines added / changed by third-party plugins, settings layers, or global patches;" +
                // l10n:keep agent repair briefing
                "When the startup failure message says `some line (required)`, use `$TOOL blame some line`; the package after `patched by` is usually the culprit.",
        )
        appendLine(
            // l10n:keep agent repair briefing
            3. For a runtime crash, read the stack: the `/root/.dsh/profiles/web/node_modules/<package-name>/` in the path is the package that failed; +
                // l10n:keep agent repair briefing
                "It may also just be a dependency of some plugin; use `grep -l '\"<package name>\"' /root/.dsh/profiles/web/node_modules/*/package.json` to find out who depends on it.",
        )
        appendLine()
        // l10n:keep agent repair briefing
        appendLine("## How to fix (do reversible steps first)")
        // l10n:keep agent repair briefing
        appendLine(1. Disable suspicious plugins: `$TOOL disable <package name>`. Only changes the enabled list, doesn't delete files, no network needed; `$TOOL enable <package name>` can undo it.)
        appendLine(
            // l10n:keep agent repair briefing
            "2. Settings got broken: first back up `cp /root/.dsh/profiles/web/cordis.patch.yml /root/.dsh/profiles/web/cordis.patch.yml.bak-\$(date +%Y%m%d%H%M)`, then edit the original file.",
        )
        // l10n:keep agent repair briefing
        appendLine(3. Once the user confirms they no longer want this plugin, uninstall it: `DSH_HOME=$ORIGINAL_HOME dsh plugin --profile web remove <package name>`.)
        appendLine(
            // l10n:keep agent repair briefing
            "4. If it really can't be fixed, ask the user first, then `mv /root/.dsh/profiles/web /root/.dsh/profiles/web.broken-\$(date +%Y%m%d%H%M)`: " +
                // l10n:keep agent repair briefing
                "The next normal launch will rebuild a clean web; plugins and settings must be reinstalled, but conversations are unaffected.",
        )
        // l10n:keep agent repair briefing
        appendLine("Tell the user what was changed at each step.")
        appendLine()
        // l10n:keep agent repair briefing
        appendLine("## How to verify")
        appendLine(
            // l10n:keep agent repair briefing
            "- `$TOOL trial`: try starting web on another port; only call it fixed once you see PASS. It uses a few hundred MB more memory and may take a minute or two;" +
                // l10n:keep agent repair briefing
                "When `free -m` shows less than 1 GB of available memory, ask the user before running.",
        )
        // l10n:keep agent repair briefing
        appendLine("- Finally, ask the user to tap "Restore normal mode"  in the App. If normal mode crashes again within 2 minutes, the App will automatically return to safe mode, and you can continue investigating.")
        appendLine()
        // l10n:keep agent repair briefing
        appendLine("## Do not do")
        // l10n:keep agent repair briefing
        appendLine("- Do not install plugins into `$PROFILE`, do not modify the rescue tools, instructions, `/opt/dsh`, `/opt/node`: they will be rebuilt or overwritten. New conversations in the rescue HOME are kept separate from the original conversations.")
        // l10n:keep agent repair briefing
        appendLine("- Do not kill the process in `/tmp/dsh-web.pid` (that is yourself), and do not `pkill node`.")
        // l10n:keep agent repair briefing
        appendLine("- Do not delete `/root/.dsh/sessions`, `/root/.dsh/storages`, `/root/.dsh/.credentials.yaml`.")
        // l10n:keep agent repair briefing
        appendLine("- Diagnostic files and logs may contain keys; don't paste entire sections to the user.")
    }

    private fun kindText(f: RunFailure): String = when (f.kind) {
        // l10n:keep agent repair briefing
        FailureKind.LAUNCH_FAILED -> "The local runtime could not execute KH Go (login URL not printed yet)"
        // l10n:keep agent repair briefing
        FailureKind.STARTUP_FAILED -> "Startup failed (exited before printing the login address)"
        // l10n:keep agent repair briefing
        FailureKind.CRASHED_EARLY -> "启动后很快崩溃（打印登录地址 ${f.upSeconds ?: 0} 秒后退出）"
        // l10n:keep agent repair briefing
        FailureKind.CRASHED_LATE -> "运行中崩溃（打印登录地址 ${f.upSeconds ?: 0} 秒后退出）"
        // l10n:keep agent repair briefing
        FailureKind.KILLED -> "Killed by the system (no fatal KH Go error message, possibly out of memory or battery-saving policy)"
        // l10n:keep agent repair briefing
        FailureKind.NO_SPACE -> "Insufficient storage"
    }

    fun formatTime(at: Long, zone: TimeZone = TimeZone.getDefault()): String =
        SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.ROOT).apply { timeZone = zone }.format(Date(at))

    /** `yyyyMMdd-HHmmss`, for `.off-` / `.bak-` suffixes. */
    fun stamp(at: Long = System.currentTimeMillis()): String =
        SimpleDateFormat("yyyyMMdd-HHmmss", Locale.ROOT).format(Date(at))

    // ── Small file helpers (plain java.io, so this file runs on the JVM too) ────────

    fun guestFile(rootfs: File, guestPath: String): File = File(rootfs, guestPath.removePrefix("/"))

    private fun readIfFile(rootfs: File, guestPath: String): String? = try {
        readableFile(rootfs, guestPath)?.readText()
    } catch (_: Exception) {
        null
    }

    // Preflight precedes the safe launch's tawc materialization. Resolve bytes for reading;
    // moveAside must still rename the original guest name, never its shared store object.
    private fun readableFile(rootfs: File, guestPath: String): File? = try {
        guestFile(rootfs, guestPath).takeIf { it.isFile }
            ?: io.github.ccch1mneyyy.dsh_app.files.GuestFiles.resolve(rootfs, guestPath, phoneRoot = PhoneStorage.GUEST_PATH)
    } catch (_: Exception) {
        null
    }

    /** A real directory at [dir]: a symlink or file planted there is removed first (never followed). */
    private fun realDir(dir: File): File {
        if (Files.isSymbolicLink(dir.toPath()) || (dir.exists() && !dir.isDirectory)) {
            if (!dir.delete()) throw IOException("could not remove ${dir.path}")
        }
        if (!dir.isDirectory && !dir.mkdirs()) throw IOException("could not create ${dir.path}")
        return dir
    }

    /** Writes a sibling temp file and renames it over [file] (replacing, not following, a symlink). */
    fun writeAtomic(file: File, text: String) {
        val tmp = File(file.parentFile, ".${file.name}.dsh-app-${System.nanoTime()}.tmp")
        try {
            tmp.writeText(text)
            if (!tmp.renameTo(file)) throw IOException("could not replace ${file.path}")
        } finally {
            if (tmp.exists()) tmp.delete()
        }
    }

    /** Minimal JSON for the guest-side data files (strings, numbers, booleans, lists, maps). */
    fun json(value: Any?): String = when (value) {
        null -> "null"
        is String -> quote(value)
        is Boolean, is Number -> value.toString()
        is Map<*, *> -> value.entries.joinToString(",", "{", "}") { quote(it.key.toString()) + ":" + json(it.value) }
        is Iterable<*> -> value.joinToString(",", "[", "]") { json(it) }
        else -> quote(value.toString())
    }

    private fun quote(s: String): String = buildString {
        append('"')
        for (c in s) {
            when {
                c == '"' -> append("\\\"")
                c == '\\' -> append("\\\\")
                c == '\n' -> append("\\n")
                c == '\r' -> append("\\r")
                c == '\t' -> append("\\t")
                c < ' ' -> append(String.format(Locale.ROOT, "\\u%04x", c.code))
                else -> append(c)
            }
        }
        append('"')
    }

    /**
     * `bin/dsh-app-plugins`, the agent's repair tool (list / disable / enable / blame / trial).
     * Written without `$` so the raw string needs no escaping; verified on a PC KH Go 0.2.1 home.
     */
    // l10n:keep agent repair briefing
    const val PLUGINS_SCRIPT = """#!/usr/bin/env node
// dsh-app safe mode helper. The KH Go App rewrites this file on every safe start.
//   list plugins of the main profile (web): enabled, third-party, changed since the last good run
//   disable <pkg>...     drop packages from dsh.profile.bundles (files stay; enable undoes it)
//   enable <pkg>...      put installed packages back into dsh.profile.bundles
//   blame [row-id...] which package inserted / patched each config row (dsh --dump-config)
//   trial [profile] boot the original profile on a spare port and report PASS / FAIL
//   export <output.tar>  preserve raw original conversations outside the original HOME
'use strict'
const fs = require('fs')
const path = require('path')
const cp = require('child_process')
const { randomUUID } = require('crypto')

const HOME = process.env.DSH_APP_ORIGINAL_HOME || process.env.DSH_HOME || '/root/.dsh'
const SAFE = process.env.DSH_APP_SAFE_DIR || '/var/lib/dsh-app/safe-mode'
const APP_PATCH = process.env.DSH_APP_PATCH || '/etc/dsh-app/dsh-web.patch.yml'
const SHIPPED = '@deepseek-ai/'
const CORE = ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app']
const PROFILE = 'web'

function profileDir () { return path.join(HOME, 'profiles', PROFILE) }
function manifestPath () { return path.join(profileDir(), 'package.json') }
function readText (file) { try { return fs.readFileSync(file, 'utf8') } catch (e) { return null } }
function readJson (file, fallback) {
  const text = readText(file)
  if (text === null) return fallback
  try { return JSON.parse(text) } catch (e) { return fallback }
}
function out (line) { process.stdout.write(line + '\n') }
function when (ms) {
  const d = new Date(ms)
  const p = function (n) { return String(n).padStart(2, '0') }
  return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' ' + p(d.getHours()) + ':' + p(d.getMinutes())
}
function die (line) { process.stderr.write(line + '\n'); process.exit(1) }
function redact (line) { return line.replace(/token=[A-Za-z0-9._~%-]+/g, 'token=***') }
function sleep (ms) { Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms) }
function alive (pid) {
  try { process.kill(pid, 0); return true } catch (e) { return e.code === 'EPERM' }
}

function readManifest () {
  const m = readJson(manifestPath(), null)
  if (!m || typeof m!== 'object') die('cannot read ' + manifestPath() + ' (file does not exist or is not valid JSON)')
  return m
}
function bundlesOf (m) {
  const b = m.dsh && m.dsh.profile && m.dsh.profile.bundles
  return Array.isArray(b)? b.slice(): []
}
function depsOf (m) { return m.dependencies && typeof m.dependencies === 'object'? m.dependencies: {} }
function installedVersion (name) {
  const pkg = readJson(path.join(profileDir(), 'node_modules', name, 'package.json'), null)
  return pkg && typeof pkg.version === 'string'? pkg.version: null
}

// Match KH Go's installation-first package lookup without requiring a package
// to export package.json. Resolve metadata only; enabling does not boot code.
function requireInstalledBundle (name) {
  if (!/^(@[^/\\]+\/)?[^/\\]+$/.test(name) || name.split('/').some(function (part) { return part === '.' || part === '..' })) {
    throw new Error('not a valid package name: ' + name)
  }
  const createRequire = require('module').createRequire
  const anchors = ['/opt/dsh/node_modules/@deepseek-ai/dsh/package.json', manifestPath()]
  for (const anchor of anchors) {
    const paths = createRequire(anchor).resolve.paths(name) || []
    for (const directory of paths) {
      const file = path.join(directory, name, 'package.json')
      try {
        fs.statSync(file)
      } catch (e) {
        if (e.code === 'ENOENT' || e.code === 'ENOTDIR') continue
        throw e
      }
      // A broken installation copy must not silently select a profile copy.
      const pkg = JSON.parse(fs.readFileSync(file, 'utf8'))
      const bundle = pkg && pkg.dsh && pkg.dsh.bundle
      if (!bundle || typeof bundle!== 'object' || Array.isArray(bundle)) {
        throw new Error(name + ' package.json has no valid dsh.bundle; cannot enable')
      }
      // Reuse the installed runtime's read-only patch dialect (including!!js
      // data and ordered/empty arrays). Never boot plugins or rewrite layers.
      // Keep this import lazy: a damaged runtime must not break list/disable.
      const boot = createRequire(anchors[0])('@deepseek-ai/dsh-app-boot')
      for (const patch of boot.bundlePatchFiles(bundle)) {
        boot.loadOverlayPatches('dsh-app-plugins', path.join(path.dirname(file), patch))
      }
      return
    }
  }
  throw new Error(name + ' cannot be resolved in either the KH Go installation or the web profile; cannot enable')
}

// Publish a complete pid record at <file>.lock; the other writers follow symlinks.
// Dead-pid takeover stays the same, and new manifest content still lands by rename.
function withLock (file, fn) {
  const lock = file + '.lock'
  const deadline = Date.now() + 5000
  const owner = path.join(path.dirname(file), '.dsh-helper-lock-' + randomUUID() + '.pid')
  const fd = fs.openSync(owner, 'wx', 0o600)
  let published = false
  try {
    try { fs.writeFileSync(fd, process.pid + '\n') } finally { fs.closeSync(fd) }
    for (;;) {
      try {
        fs.symlinkSync(path.basename(owner), lock)
        published = true
        break
      } catch (e) {
        if (e.code!== 'EEXIST') throw e
        const pid = parseInt(String(readText(lock) || '').trim(), 10)
        if (pid > 0 &&!alive(pid)) {
          fs.rmSync(lock, { force: true })
          continue
        }
        if (Date.now() > deadline) break
        sleep(100)
      }
    }
    if (published) return fn()
  } finally {
    // If unlink fails, keep the owner so the remaining lock is still readable.
    if (published) fs.rmSync(lock, { force: true })
    fs.rmSync(owner, { force: true })
  }
  die('package.json is being modified by another process (lock file ' + lock + '), try again later')
}
function writeAtomic (file, text) {
  const tmp = file + '.' + process.pid + '.' + Date.now() + '.tmp'
  try {
    fs.writeFileSync(tmp, text)
    fs.renameSync(tmp, file)
  } finally {
    fs.rmSync(tmp, { force: true })
  }
}
function updateBundles (change) {
  const file = manifestPath()
  return withLock(file, function () {
    const m = readManifest()
    const before = bundlesOf(m)
    const after = change(before, depsOf(m))
    if (JSON.stringify(before) === JSON.stringify(after)) return false
    if (!m.dsh || typeof m.dsh!== 'object') m.dsh = {}
    if (!m.dsh.profile || typeof m.dsh.profile!== 'object') m.dsh.profile = {}
    m.dsh.profile.bundles = after
    writeAtomic(file, JSON.stringify(m, null, 2) + '\n')
    return true
  })
}

function lastGood () {
  const lkg = readJson(path.join(SAFE, 'lkg.json'), null)
  return lkg && Array.isArray(lkg.bundles)? lkg: null
}

function list () {
  const m = readManifest()
  const bundles = bundlesOf(m)
  const deps = depsOf(m)
  const lkg = lastGood()
  const names = bundles.concat(Object.keys(deps).filter(function (n) { return bundles.indexOf(n) < 0 }))
  out('web bundles (' + manifestPath() + ', dsh.profile.bundles layered in order):')
  for (const name of names) {
    const enabled = bundles.indexOf(name) >= 0
    const thirdParty = Object.prototype.hasOwnProperty.call(deps, name) || name.indexOf(SHIPPED)!== 0
    const version = installedVersion(name) || deps[name] || ''
    const notes = []
    if (!thirdParty) notes.push('Bundled with KH Go')
    if (thirdParty &&!Object.prototype.hasOwnProperty.call(deps, name)) notes.push('Enabled but not installed')
    if (lkg) {
      const was = lkg.bundles.indexOf(name) >= 0
      const lkgVersion = lkg.versions && lkg.versions[name]
      if (enabled &&!was) notes.push('Newly enabled since last good run')
      if (enabled && was && lkgVersion && version && lkgVersion!== version) notes.push('Was ' + lkgVersion + ' at last good run')
      if (!enabled && was) notes.push('Was enabled at last good run')
    }
    out((enabled? '  [enabled] ': '  [disabled] ') + name + (version? '@' + version: '') + (notes.length? '  — ' + notes.join('; '): ''))
  }
  if (!names.length) out('  (empty)')
  out(lkg? 'Last good configuration recorded at ' + when(lkg.at) + '.': 'No last good configuration recorded.')
}

function disable (names) {
  if (!names.length) die('Usage: dsh-app-plugins disable <package>...')
  for (const name of names) if (CORE.indexOf(name) >= 0) die(name + ' is a core KH Go component and cannot be disabled')
  const notEnabled = []
  const changed = updateBundles(function (bundles) {
    for (const name of names) if (bundles.indexOf(name) < 0) notEnabled.push(name)
    return bundles.filter(function (b) { return names.indexOf(b) < 0 })
  })
  for (const name of notEnabled) out(name + ' was already not enabled')
  if (changed) out('Disabled: ' + names.filter(function (n) { return notEnabled.indexOf(n) < 0 }).join(', ') + '. Files were not deleted; use enable to undo. Takes effect after restarting in normal mode.')
}

function enable (names) {
  if (!names.length) die('Usage: dsh-app-plugins enable <package>...')
  let changed
  try {
    changed = updateBundles(function (bundles, deps) {
      for (const name of names) {
        if (!Object.prototype.hasOwnProperty.call(deps, name) && name.indexOf(SHIPPED)!== 0) throw new Error(name + ' is not installed in web (not in dependencies) and cannot be enabled')
        requireInstalledBundle(name)
      }
      const next = bundles.slice()
      for (const name of names) if (next.indexOf(name) < 0) next.push(name)
      return next
    })
  } catch (e) {
    die(e.message)
  }
  out(changed? 'Enabled: ' + names.join(', ') + '. Takes effect after restarting in normal mode.': 'These packages were already enabled')
}

// A raw rescue copy, independent of session parsing and model credentials.
function exportOriginal (args) {
  if (args.length!== 1 ||!args[0]) die('Usage: dsh-app-plugins export <output.tar>')
  let output
  let fd
  try {
    const home = fs.realpathSync(HOME)
    const requested = path.resolve(args[0])
    output = path.join(fs.realpathSync(path.dirname(requested)), path.basename(requested))
    const relative = path.relative(home, output)
    if (!relative || (relative!== '..' &&!relative.startsWith('..' + path.sep) &&!path.isAbsolute(relative))) {
      throw new Error('Output file must be outside the original DSH_HOME')
    }
    const sessions = fs.lstatSync(path.join(home, 'sessions'))
    if (!sessions.isDirectory()) throw new Error('The original sessions must be a real directory, not a symbolic link')
    const entries = ['sessions']
    function optional (name, directory) {
      let info
      try { info = fs.lstatSync(path.join(home, name)) } catch (e) {
        if (e.code === 'ENOENT') return
        throw e
      }
      if (info.isSymbolicLink()) throw new Error('Refusing to read symbolic link: ' + name)
      if (directory?!info.isDirectory():!info.isFile()) throw new Error('Unsupported file type: ' + name)
      entries.push(name)
    }
    optional('attachments', true)
    let storage
    try { storage = fs.lstatSync(path.join(home, 'storages')) } catch (e) {
      if (e.code!== 'ENOENT') throw e
    }
    if (storage) {
      if (!storage.isDirectory()) throw new Error('The original storages must be a real directory, not a symbolic link')
      optional('storages/workspace.json', false)
      optional('storages/workspace', true)
    }
    fd = fs.openSync(output, 'wx', 0o600)
    const env = Object.assign({}, process.env)
    delete env.TAR_OPTIONS
    const result = cp.spawnSync('tar', ['--create', '--file', '-', '--directory', home, '--'].concat(entries), {
      env: env, stdio: ['ignore', fd, 'pipe'], encoding: 'utf8'
    })
    if (result.error) throw result.error
    if (result.status!== 0) throw new Error('tar export failed: ' + (result.stderr || result.signal || result.status))
    fs.fsyncSync(fd)
    fs.closeSync(fd)
    fd = undefined
    out('Exported raw conversation backup: ' + output)
    out('Includes: ' + entries.join(', ') + '. Excludes the full workspace, plugins, credentials, and diagnostic logs; symbolic link targets are not read.')
  } catch (e) {
    if (fd!== undefined) {
      try { fs.closeSync(fd) } catch (_) {}
      try { fs.unlinkSync(output) } catch (_) {}
    }
    die('Export failed: ' + e.message)
  }
}

function cleanEnv () {
  const env = Object.assign({}, process.env)
  delete env.DSH_AGENTS_HOME
  delete env.DSH_APP_SAFE_MODE
  delete env.DSH_APP_ORIGINAL_HOME
  env.DSH_HOME = HOME
  return env
}
function patchArgs () { return fs.existsSync(APP_PATCH)? ['--patch', APP_PATCH]: [] }

function describeSource (src) {
  if (src === path.join(profileDir(), 'cordis.patch.yml')) return 'web settings layer (' + src + ')'
  if (src === path.join(HOME, 'cordis.patch.yml')) return 'global patch (' + src + ', applies to all profiles)'
  return src
}
function isOwnSource (src) { return src.indexOf(SHIPPED) === 0 || src === APP_PATCH }

function blame (ids) {
  if (!ids.length) {
    const failure = readJson(path.join(SAFE, 'failure.json'), null)
    if (failure && Array.isArray(failure.requiredRows)) ids = failure.requiredRows
  }
  const r = cp.spawnSync('dsh', ['--profile', PROFILE].concat(patchArgs(), ['--dump-config']), {
    encoding: 'utf8', env: cleanEnv(), maxBuffer: 64 * 1024 * 1024
  })
  if (r.error) die('Failed to run dsh: ' + r.error.message)
  if (r.status!== 0) {
    out('dsh --dump-config failed (exit code ' + r.status + '); the patch layer of the main configuration may itself contain a syntax error:')
    out(redact(String(r.stderr || '').split('\n').slice(-30).join('\n')))
    process.exit(1)
  }
  const rows = []
  let header = null // one header covers every row up to the next one
  for (const line of String(r.stdout).split('\n')) {
    if (line.indexOf('# == ') === 0) { header = line.slice(5).trim(); continue }
    if (line.indexOf('- id: ') === 0) {
      const id = line.slice(6).trim().replace(/['"]/g, '')
      const parts = (header || '').split(', patched by ')
      const by = parts.length > 1? parts.slice(1).join(', patched by ').split(', '): []
      rows.push({ id: id, inserted: parts[0] || '?', patched: by })
    }
  }
  const describe = function (row) {
    let text = row.id + ': added by ' + describeSource(row.inserted)
    if (row.patched.length) text += ', modified by ' + row.patched.map(describeSource).join(', ')
    const suspects = [row.inserted].concat(row.patched).filter(function (s) { return!isOwnSource(s) })
    if (suspects.length) text += ' → suspicious: ' + suspects.map(describeSource).join(', ')
    return text
  }
  if (ids.length) {
    for (const id of ids) {
      const row = rows.find(function (x) { return x.id === id })
      out(row? describe(row): id + ': no such line in the current web configuration')
    }
    return
  }
  const touched = rows.filter(function (row) {
    return [row.inserted].concat(row.patched).some(function (s) { return!isOwnSource(s) })
  })
  out('Configuration lines added / modified by third-party plugins, the settings layer, or global patches (total ' + rows.length + ' lines):')
  for (const row of touched) out('  ' + describe(row))
  if (!touched.length) out('  (none; all web configuration lines come from KH Go\'s bundled components)')
}

function trial (args) {
  const profile = args[0] || PROFILE
  const hold = parseInt(process.env.TRIAL_HOLD || '30', 10)
  const limit = parseInt(process.env.TRIAL_LIMIT || '240', 10)
  const started = Date.now()
  const tail = []
  let upAt = 0
  let passed = false
  let finished = false
  const child = cp.spawn('dsh', ['--profile', profile].concat(patchArgs(), ['--host', '127.0.0.1', '--port', '0', '--no-open']), {
    env: cleanEnv(), stdio: ['ignore', 'pipe', 'pipe']
  })
  const seconds = function (ms) { return Math.round(ms / 1000) }
  const capture = function (stream) {
    let pending = ''
    let line = ''
    const saveLine = function () {
      if (line) {
        const text = line.length > 2000? line.slice(0, 2000).replace(/[\uD800-\uDBFF]$/, '') + '...': line
        tail.push(redact(text))
        if (tail.length > 60) tail.shift()
      }
      line = ''
    }
    stream.setEncoding('utf8')
    stream.on('data', function (chunk) {
      const text = pending + String(chunk)
      if (!upAt && text.indexOf('token=') >= 0) upAt = Date.now()
      // A pipe can split the six-byte marker anywhere; streams stay separate.
      pending = text.slice(-5)
      const lines = String(chunk).split('\n')
      for (let i = 0; i < lines.length; i++) {
        // One extra character records truncation without retaining an unbounded line.
        line += lines[i].slice(0, 2001 - line.length)
        if (i + 1 < lines.length) saveLine()
      }
    })
    return saveLine
  }
  const flushOutput = [capture(child.stdout), capture(child.stderr)]
  const finish = function (code, text, showTail) {
    if (finished) return
    finished = true
    clearInterval(timer)
    flushOutput.forEach(function (flush) { flush() })
    out(text)
    if (showTail) out(tail.slice(-40).join('\n'))
    else {
      const warnings = tail.filter(function (l) { return /warning|skipping/i.test(l) })
      if (warnings.length) out(warnings.slice(0, 20).join('\n'))
    }
    process.exit(code)
  }
  child.on('error', function (e) { finish(1, 'FAIL: Could not run dsh: ' + e.message, false) })
  child.on('exit', function (code, signal) {
    if (passed) return finish(0, 'PASS: ' + profile + ' started in ' + seconds(upAt - started) + ' seconds and ran stably for ' + hold + ' seconds', false)
    finish(1, 'FAIL: ' + profile + ' exited after ' + seconds(Date.now() - started) + ' seconds (' + (signal? 'signal ' + signal: 'exit code ' + code) + ')' +
      (upAt? ', it had already printed the login address at ' + seconds(upAt - started) + ' seconds': ', it did not print the login address') + '. Last output:', true)
  })
  const stop = function () {
    child.kill('SIGTERM')
    setTimeout(function () { try { child.kill('SIGKILL') } catch (e) {} }, 5000).unref()
  }
  const timer = setInterval(function () {
    if (upAt && Date.now() - upAt >= hold * 1000 &&!passed) { passed = true; stop() }
    if (!upAt && Date.now() - started >= limit * 1000 &&!finished) {
      child.kill('SIGKILL')
      finish(1, 'FAIL: ' + profile + ' did not print the login address within ' + limit + ' seconds (it may be stuck). Last output:', true)
    }
  }, 500)
}

const argv = process.argv.slice(2)
const command = argv[0]
const rest = argv.slice(1)
if (command === 'list') list()
else if (command === 'disable') disable(rest)
else if (command === 'enable') enable(rest)
else if (command === 'blame') blame(rest)
else if (command === 'trial') trial(rest)
else if (command === 'export') exportOriginal(rest)
else {
  out('Usage: dsh-app-plugins list | disable <package name>... | enable <package name>... | blame [config line id...] | trial [profile] | export <output.tar>')
  process.exit(command? 1: 0)
}
"""
}
