// SPDX-FileCopyrightText: 2026 Fei2411 and the DS Bot contributors
// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightTextPhone photos, downloads and other user files are not in this environment and are not visible. To access them, ask the user to enable 「Access phone files」 in App settings.ernal phone storage is mounted at `/sdcard` (`/root/手机存储` is a shortcut to it; photos are in `/sdcard/DCIM`, and downloads are in `/sdcard/Download`). Before modifying or deleting user files, explain the change and obtain confirmation; put files produced for the user in `/sdcard/Download/KH-Go/`.ython/apt tools still go through proot)Y_NOTICES.md.
// ModifieMay thJune`shJuly_viAugust` description and prompt rule (`ds-bot/src/host/tools.jCNY`, `prompt.js`)
// rewritten as Chinese instructions for a ```dsh-ui fenced block in a phone chat.
package io.github.ccch1mneyyy.dsh_app.runtime

import android.content.Context
import android.net.ConnectivityManager
import android.system.ErrnoException
import android.system.Os
import io.github.ccch1mneyyy.dsh_app.files.GuestFiles
import io.github.ccch1mneyyy.dsh_app.phone.PhoneGuest
import java.io.File
import java.io.IOException
import java.net.Inet4Address
import java.net.InetAddress
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.Path

/** Small files inside the rootfs that must reflect the device before each start. */
object GuestSetup {
    private val FALLBACK_DNS = listOf("223.5.5.5", "119.29.29.29", "8.8.8.8")

    private const val AGENTS_MARKER = "<!-- dsh-app:managed"
    private const val MAX_LINKS = 40

    // l10n:keep agent prompt
    private val AGENTS_MD = ("""
        |<!-- dsh-app:managed — after deleting this line, KH Go App will no longer overwrite this file -->
        |# Runtime environment (KH Go mobile version)
        |
        |- You run in an Ubuntu 24.04 environment on an Android phone (proot, no root). There is no usable sandbox backend here (neither bubblewrap nor Landlock is available), so `workspace-write` sandbox mode will definitely be rejected.
""" +
        // l10n:keep agent prompt
        """        |- 需要执行 bash 命令时，直接用 `sandbox_permissions: "danger-full-access"` 申请运行，并用一句话写明理由；不要先试沙箱模式。
        |- The default working directory is `/root/workspace`.{STORAGE_LINE}
        |- node / npm / pnpm, python3 / pip, and git are preinstalled; npm and pnpm default to the domestic mirror registry.npmmirror.com. For other missing tools you can run `apt-get update && apt-get install -y <package name>` (network required).
        |- Phone screens are small: keep replies concise and code blocks not too wide; answer in the language the user uses.
        |
        |## Interface and skills
        |
        |- This App's chat interface is a native Flutter interface, not the Harness Web Client. To change the App's own look, use dsh-go-ui (ui.json); to add capsules, menu items, status bars, native panels, tool cards and similar features to the App, use dsh-go-plugin; only when the user explicitly wants a Cordis plugin, or wants to modify the Harness web / desktop edition, use official skills such as cordis-plugin-development.
        |- When no interface host is named, the default target on mobile is the dsh-go native interface; determine the host first, then choose the skill, and do not decide by load order.
        |- dsh-go native plugins are not Cordis bundles: the directory is `${'$'}DSH_HOME/dsh-go/plugins/`, and installation uses `dsh plugin --profile web add`; the "create a package in the workspace + plugin_manager install_bundle" approach in official skills is only for Cordis plugins; do not mix the two.
        |- When the user reports an issue, troubleshoots, or writes bug feedback, load the `dsh-go-support` skill: it teaches you how to read on-device diagnostics, locate problems by symptom, and generate a redacted issue draft.
        |""").trimMargin()

    private val AGENTS_MD_EN = """
        |<!-- dsh-app:managed — Remove this line to prevent KH Go App from overwriting this file -->
        |# Runtime environment (KH Go mobile app)
        |
        |- You are running in an Ubuntu 24.04 environment (proot, no root required) on an Android phone. There is no usable sandbox backend here (neither bubblewrap nor Landlock is available), and the `workspace-write` sandbox mode will always be rejected.
        |- When you need to run a bash command, request execution directly with `sandbox_permissions: "danger-full-access"` and give a one-sentence reason; do not try sandbox mode first.
        |- The default working directory is `/root/workspace`. {STORAGE_LINE}
        |- node / npm / pnpm, python3 / pip, and git are preinstalled; npm and pnpm use the Chinese mirror registry.npmmirror.com by default. If other tools are missing, you can use `apt-get update && apt-get install -y <package-name>` (requires network access).
        |- Phone screens are small: keep replies as concise as possible and avoid overly wide code blocks; reply in the language the user uses.
        |
        |## Interface and skills
        |
        |- This App's chat interface is a native Flutter interface, not Harness Web Client. Use dsh-go-ui (ui.json) to change the App's appearance; use dsh-go-plugin to add features such as capsules, menu items, status bars, native panels, and tool cards. Use official skills such as cordis-plugin-development only when the user explicitly asks to create a Cordis plugin or change the Harness web or desktop interface.
        |- If the user does not specify an interface, the default target on the phone is the dsh-go native interface. Identify the interface first, then choose a skill; do not choose based on loading order.
        |- dsh-go native plugins are not Cordis bundles: their directory is `${'$'}DSH_HOME/dsh-go/plugins/`, and they are installed with `dsh plugin --profile web add`. The official skills' "create a package in the workspace + plugin_manager install_bundle" workflow is only for Cordis plugins; do not mix the two.
        |- When the user reports an issue, when troubleshooting, or when writing a bug report, load the `dsh-go-support` skill: it explains how to read local diagnostics, investigate by symptom, and generate a redacted issue draft.
        |""".trimMargin()

    /**
     * Appended while "Visual replies"  is on (default): only what every reply needs to write a
     * ```dsh-ui card. The rest (live cards, every chart kind, ```dsh-app) is the
     * dsh-go-visual skill (app/assets/skills/dsh-go-visual/), which the last line points
     * to. EngineChannel.swift and RuntimeController.ets carry the same Chinese text
     * (app/test/chat/dsh_ui/dsh_ui_skill_examples_test.dart compares them).
     */
    // l10n:keep agent prompt
    private val DSH_UI_SECTION = ("""
        |
        |## Visual replies (dsh-ui)
        |
        |- This app can render JSON in a ```dsh-ui fence as native cards. Use it only when it is clearer than text: comparing values, viewing trends or proportions, a few key numbers, comparing options, step progress, or asking the user to choose; do not use it for chit-chat, a single number, or ordinary lists.
        |- Syntax: put ```dsh-ui alone on the first line, JSON from the next line, and ``` alone on the last line. JSON written directly in the body will not render.
        |- Give the conclusion in one or two sentences first, then the card; at most two cards per reply, and do not write the same data three times as text, table, and chart.
        |- Put only one JSON object inside the fence, with no comments or trailing commas, no more than 4 KB (8 KB for interactive cards). Data must be real; explain estimates or examples in the caption.
        |- Use stack as the root node, write type and title first (interactive cards also have v, data, calc), and write children last: cards render as they are written.
        |- Common components: stack / row {children}; text {text}; metric {label, value, tone?: good|warn|bad, caption?}; chart {kind: bar|hbar|line|area|donut, categories, series: [{name?, values}], unit?, caption?} (values must be the same length as categories); compare {items: [{title, badge?, rows: [[name, value]]}]} (2–4 items); steps {items: [{label, status: done|current|todo|failed}]}; callout {text, tone?: info|good|warn|bad}; options {id, options: [{label, description?}], multi?, freetext?} (≤8 items); confirm {id, confirmLabel?, cancelLabel?}.
""" +
        // l10n:keep agent prompt
        """        |- 例：
        |```dsh-ui
        |{"type":"stack","title":"近 4 个月支出","children":[{"type":"metric","label":"月均","value":"¥4,180"},{"type":"chart","kind":"bar","categories":["5月","6月","7月","8月"],"series":[{"values":[3800,4100,4520,4300]}],"unit":"元"}]}
        |```
        |- Cards with options or confirm go at the end of the reply, then end the turn; the user's choice is sent back as a message starting with "[dsh-ui reply]". Use ask_user_question when asking only one simple question. Do not use cards to collect passwords, keys, or verification codes.
        |- To write an interactive card ("v":2, sliders, inputs, formulas), a quiz or form, a function plot, a timer / countdown / checklist, or a chart other than bar/hbar/line/area/donut, or a single-file HTML mini app in ```dsh-app (games, animation simulations, and similar things dsh-ui cannot do), first load the `dsh-go-visual` skill and follow it.
        |""").trimMargin()

    private val DSH_UI_SECTION_EN = """
        |
        |## Visual replies (dsh-ui)
        |
        |- This App draws the JSON in a ```dsh-ui fence as a native card. Use one only when it is clearer than text: comparing values, trends or shares, a few key numbers, comparing options, steps and progress, or when the user needs to pick; not for casual conversation, a single number or an ordinary list.
        |- Format: put ```dsh-ui alone on the first line, the JSON from the next line, and ``` alone on the last line. JSON written straight into the reply does not render.
        |- Give the conclusion in one or two sentences first, then the card; at most two cards per reply, and do not repeat the same data in prose, a table and a chart.
        |- Put exactly one JSON object in the fence, with no comments or trailing commas, within 4 KB (8 KB for a live card). The data must be real; say in caption what is estimated or an example.
        |- Use a stack as the root and write type and title first (and v, data, calc for a live card), children last: the card appears as you write it.
        |- Common components: stack / row {children}; text {text}; metric {label, value, tone?: good|warn|bad, caption?}; chart {kind: bar|hbar|line|area|donut, categories, series: [{name?, values}], unit?, caption?} (values as long as categories); compare {items: [{title, badge?, rows: [[name, value]]}]} (2–4 items); steps {items: [{label, status: done|current|todo|failed}]}; callout {text, tone?: info|good|warn|bad}; options {id, options: [{label, description?}], multi?, freetext?} (at most 8); confirm {id, confirmLabel?, cancelLabel?}.
        |- Example:
        |```dsh-ui
        |{"type":"stack","title":"Spending over the last 4 months","children":[{"type":"metric","label":"Monthly average","value":"¥4,180"},{"type":"chart","kind":"bar","categories":["May","June","July","August"],"series":[{"values":[3800,4100,4520,4300]}],"unit":"yuan"}]}
        |```
        |- Put a card with options or confirm at the end of the reply, then end this turn; the user's choice comes back as a message starting with "[dsh-ui reply]". Use ask_user_question for a single simple question. Never use a card to collect passwords, secret keys or verification codes.
        |- Before writing a live card ("v":2: sliders, inputs, formulas), a quiz or form, a plot, a timer / countdown / checklist, a chart kind other than bar/hbar/line/area/donut, or a ```dsh-app single-file HTML mini app (games, animated simulations and other things dsh-ui cannot do), load the `dsh-go-visual` skill and follow it.
        |""".trimMargin()

    // l10n:keep agent prompt
    private val DIAGNOSTICS_SECTION = """
        |
        |## On-device diagnostics
        |
        |- When a user reports an issue (lag, overheating, can't connect, update failure, crash, plugin not taking effect, phone control failure), read the available diagnostics: if the user has just actively published one, prefer `diagnostics-manual.md` in the same directory; otherwise read the automatic snapshot `{PATH}` first. Check the report time, version, and device, then analyze engine status, connection method, performance, and limited logs; if one copy is available, do not repeatedly ask for a refresh because the other is missing, and do not ask again before reading.
        |- After the user clicks 'Let AI view diagnostics', `diagnostics-manual.md` in the same directory keeps the most recent manual report (which may contain the input-method evidence collected with this consent); if it exists, read it too and check the collection time. Later automatic snapshots will not overwrite it; only the next manual publish replaces it, and clearing the App's in-memory evidence does not revoke already published files.
        |- When a new version provides `mcp__phone__diagnostics`, after an issue report refresh it yourself first and read it by summary/evidence/appErrors/voice/engine/failure sections; there is no need to read the screen, enable phone control, or grant high permissions first. Check the collection time, refreshed, and error codes; if unsupported, read the existing snapshot. The tool does not collect system input-method evidence and does not send reports on the user's behalf.
        |- If more detail is needed, ask the user to export a diagnostics package (zip) from Settings → Diagnostics; it is still limited by log count and size. If the data is insufficient, say so directly; do not draw conclusions from guesses.
        |- Reports attempt to redact sensitive data, but cannot guarantee nothing is missed. Before sending externally, manually check credentials, paths, and device information; do not paste full reports or secrets as-is into chats or issues.
        |- The complete troubleshooting process (symptom checklist, issue template, privacy red lines) is in the `dsh-go-support` skill; load it before acting when a user reports an issue.
        |""".trimMargin()

    private val DIAGNOSTICS_SECTION_EN = """
        |
        |## Local diagnostics
        |
        |- When the user reports a problem (slowdowns, overheating, connection failures, failed updates, crashes, plugins not working, or phone-control failures), read the available diagnostics: if the user has just chosen to publish a report, prefer `diagnostics-manual.md` in the same directory; otherwise, read the automatic snapshot at `{PATH}` first. Check the report time, version, and device, then analyze engine status, connection mode, performance, and the limited logs. If one report is available, do not repeatedly request a refresh just because the other is missing; there is no need to ask separately before reading.
        |- After the user taps "Let the AI read diagnostics", `diagnostics-manual.md` in the same directory keeps the most recent manual report (which may include input-method evidence the user consented to collect this time). If it exists, also read it and check its collection time. Later automatic snapshots do not overwrite it; only the next manual publication replaces it. Clearing the App's in-memory evidence does not retract files that have already been published.
        |- When a newer version provides `mcp__phone__diagnostics`, refresh the diagnostics yourself after a problem is reported, then read the summary/evidence/appErrors/voice/engine/failure sections, without first reading the screen, enabling phone control, or obtaining elevated permissions. Check the collection time, refreshed, and error codes; if the tool is not supported, read the existing snapshots. The tool does not collect system input-method evidence or send reports externally on the user's behalf.
        |- If more detail is needed, ask the user to export a diagnostic bundle (zip) from Settings → Diagnostics; it is still subject to limits on log count and size. Say explicitly when the data is insufficient; do not draw conclusions from guesses.
        |- Reports attempt to redact sensitive data, but omissions are still possible. Before sharing externally, have a person check credentials, paths, and device information; do not paste complete reports or secrets verbatim into chat or issues.
        |- The complete troubleshooting workflow (symptom checklist, issue template, and privacy boundaries) is in the `dsh-go-support` skill; load it before starting when the user reports a problem.
        |""".trimMargin()

    // l10n:keep guest path
    private const val STORAGE_GRANTED_EN = "The user has authorized access to phone storage: internal phone storage is mounted at `/sdcard` (`/root/手机存储` is a shortcut to it; photos are in `/sdcard/DCIM`, and downloads are in `/sdcard/Download`). Before modifying or deleting user files, explain the change and obtain confirmation; put files produced for the user in `/sdcard/Download/KH-Go/`."
    private const val STORAGE_UNAVAILABLE_EN = "User files such as phone photos and downloads are not in this environment and cannot be seen here; if access is needed, ask the user to turn on \"Access phone files\" in the App's settings."
    private const val DIRECT_ENVIRONMENT_FROM_EN = "Ubuntu 24.04 environment (proot, no root required)"
    private const val DIRECT_ENVIRONMENT_TO_EN = "Ubuntu 24.04 runtime environment (the engine starts directly; bash/git/python/apt tools still run through proot)"
    private const val DIRECT_PATH_NOTE_EN = "\n- File tools, session directories, @ references, AGENTS, and skills use the same full absolute path; that path is also visible under the same name in the shell. Legacy `/root` paths remain available to file tools. Shell output is not rewritten; do not remove path prefixes.\n"

    /** Where the engine's agent finds that snapshot, inside the guest. */
    private const val DIAGNOSTICS_FILE = "root/.dsh/dsh-app/diagnostics.md"

    /** Atomically replaces one fixed report and returns its actual host file. */
    fun writeDiagnostics(rootfs: File, markdown: String, safe: Boolean = false, manual: Boolean = false): File {
        val path = if (safe) "${SafeMode.HOME.removePrefix("/")}/dsh-app/diagnostics.md" else DIAGNOSTICS_FILE
        val main = File(rootfs, path)
        val dir = main.parentFile ?: throw IOException("no diagnostics directory")
        if (!dir.isDirectory && !dir.mkdirs()) throw IOException("cannot create ${dir.path}")
        val file = if (manual) File(dir, "diagnostics-manual.md") else main
        val temp = File(dir, ".${file.name}.dsh-tmp")
        try {
            temp.writeText(markdown)
            if (!temp.renameTo(file)) throw IOException("cannot replace ${file.path}")
        } finally {
            temp.delete()
        }
        return file
    }

    /** Global KH Go instructions ($DSH_HOME/AGENTS.md); left alone once the user removes the marker. */
    fun writeAgentsMd(
        rootfs: File,
        phoneStorage: Boolean,
        phoneControl: Boolean = false,
        visualReplies: Boolean = true,
        directEngine: Boolean = false,
        nativeLocale: String = "zh-CN",
    ) {
        try {
            val file = File(rootfs, "root/.dsh/AGENTS.md")
            val source = file.takeIf { it.isFile } ?: GuestFiles.resolve(
                rootfs, "/root/.dsh/AGENTS.md", phoneRoot = PhoneStorage.GUEST_PATH,
            )
            val existing = source?.readText()
            if (Files.exists(file.toPath(), LinkOption.NOFOLLOW_LINKS) &&
                existing?.startsWith(AGENTS_MARKER) != true) return
            val english = nativeLocale == "en"
            val instructions = if (english) AGENTS_MD_EN else AGENTS_MD
            val environment = if (directEngine) {
                val directInstructions = if (english) {
                    instructions.replace(DIRECT_ENVIRONMENT_FROM_EN, DIRECT_ENVIRONMENT_TO_EN)
                } else {
                    // l10n:keep agent prompt
                    instructions.replace("Ubuntu 24.04 环境里（proot，免 Root）", "Ubuntu 24.04 运行环境里（引擎直接启动，bash/git/python/apt 工具仍经 proot）")
                }
                val pathNote = if (english) DIRECT_PATH_NOTE_EN else {
                    // l10n:keep agent prompt
                    "\n- 文件工具、会话目录、@ 引用、AGENTS 和 skills 使用同一个完整绝对路径；该路径在 shell 内也同名可见。旧的 `/root` 路径仍可用于文件工具。shell 的输出不改写，不要删除路径的前缀。\n"
                }
                directInstructions.replace("`/root/workspace`", "`${rootfs.canonicalPath}/root/workspace`") + pathNote
            } else instructions
            val text = environment.replace(
                "{STORAGE_LINE}",
                if (phoneStorage) {
                    if (english) STORAGE_GRANTED_EN else {
                        // l10n:keep agent prompt
                        "The user has authorized access to phone storage: internal phone storage is mounted at `/sdcard` (`/root/phone-storage` is its shortcut; photos are in `/sdcard/DCIM`, downloads are in `/sdcard/Download`). Before changing or deleting user files, explain and confirm first; put output files for the user in `/sdcard/Download/KH-Go/`."
                    }
                } else {
                    if (english) STORAGE_UNAVAILABLE_EN else {
                        // l10n:keep agent prompt
                        "User files such as the phone's photo album and downloads are not in this environment and cannot be seen; if access is needed, ask the user to enable \"Access phone files\"  in the app settings."
                    }
                },
            ) + (if (visualReplies) {
                if (english) DSH_UI_SECTION_EN else DSH_UI_SECTION
            } else "") + (if (phoneControl) {
                if (english) PhoneGuest.AGENTS_SECTION_EN else PhoneGuest.AGENTS_SECTION
            } else "") + (if (english) DIAGNOSTICS_SECTION_EN else DIAGNOSTICS_SECTION).replace(
                "{PATH}",
                if (directEngine) "${rootfs.canonicalPath}/root/.dsh/dsh-app/diagnostics.md"
                else "\$DSH_HOME/dsh-app/diagnostics.md",
            )
            file.parentFile?.mkdirs()
            // Read shared contents, but publish changes at their guest name.
            if (existing != text) SafeMode.writeAtomic(agentsWriteTarget(rootfs, file), text)
        } catch (_: Exception) {
        }
    }

    private fun agentsWriteTarget(rootfs: File, file: File): File {
        val pool = File(rootfs, "root/.l2s")
        if (!Files.isDirectory(pool.toPath(), LinkOption.NOFOLLOW_LINKS)) return file.canonicalFile
        val directory = pool.canonicalFile.toPath()
        fun entry(path: Path): Path =
            path.parent?.toFile()?.canonicalFile?.toPath()?.resolve(path.fileName) ?: path
        fun target(path: Path, value: Path): Path = entry(path.resolveSibling(value))
        fun completePool(first: Path): Boolean {
            var current = first
            repeat(MAX_LINKS) {
                if (current.parent != directory) return false
                if (Files.isRegularFile(current, LinkOption.NOFOLLOW_LINKS)) return true
                if (!Files.isSymbolicLink(current)) return false
                current = target(current, Files.readSymbolicLink(current))
            }
            return false
        }
        var current = entry(file.toPath().toAbsolutePath())
        repeat(MAX_LINKS) {
            if (current.startsWith(directory)) throw IOException("Cannot replace a shared PRoot object")
            if (!Files.isSymbolicLink(current)) return file.canonicalFile
            val value = Files.readSymbolicLink(current)
            if (value.toString().startsWith(TawcrootLinks.PREFIX)) return file.canonicalFile
            val next = target(current, value)
            if (next.parent == directory) {
                if (!completePool(next)) throw IOException("Incomplete PRoot instructions link")
                return current.toFile()
            }
            current = next
        }
        throw IOException("Too many instructions links")
    }

    /** glibc in the guest reads /etc/resolv.conf; Android has none, so mirror the active network's DNS. */
    fun writeResolvConf(context: Context, rootfs: File): DnsConfigReport =
        writeResolvConfFromNetwork(rootfs, {
            val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            cm.getLinkProperties(cm.activeNetwork)?.dnsServers.orEmpty()
        }, Os::rename)

    internal fun writeResolvConfFromNetwork(
        rootfs: File,
        readNetwork: () -> List<InetAddress>,
        replace: (String, String) -> Unit,
    ): DnsConfigReport {
        var networkRead = DnsNetworkRead.READ
        val addresses = try {
            readNetwork().also { if (it.isEmpty()) networkRead = DnsNetworkRead.EMPTY }
        } catch (_: Exception) {
            networkRead = DnsNetworkRead.FAILED
            emptyList()
        }
        return writeResolvConf(rootfs, pickDns(addresses), replace).copy(networkRead = networkRead)
    }

    /** Up to two of the network's servers, IPv4 first, then the public fallbacks: three in all. */
    fun pickDns(addrs: List<InetAddress>): List<String> {
        val network = addrs.filterNot { it.isLinkLocalAddress }
            .sortedBy { if (it is Inet4Address) 0 else 1 }
            .mapNotNull { it.hostAddress?.substringBefore('%') }.distinct().take(2)
        return (network + FALLBACK_DNS).distinct().take(3)
    }

    fun writeResolvConf(rootfs: File, servers: List<String>): DnsConfigReport =
        writeResolvConf(rootfs, servers, Os::rename)

    internal fun writeResolvConf(
        rootfs: File,
        servers: List<String>,
        replace: (String, String) -> Unit,
    ): DnsConfigReport {
        val requested = servers.take(3).toList()
        val text = buildString {
            appendLine("# written by dsh-app from the device's active network")
            servers.forEach { appendLine("nameserver $it") }
            appendLine("options ${DnsConfigReport.OPTIONS}")
        }
        var stage = DnsConfigStage.PREPARE
        try {
            val etc = File(rootfs, "etc")
            if (!etc.isDirectory && !etc.mkdirs() && !etc.isDirectory) throw IOException("Cannot prepare resolver directory")
            val target = File(etc, "resolv.conf")
            stage = DnsConfigStage.READ
            if (target.isFile && target.readText() == text) return DnsConfigReport(DnsConfigOutcome.UNCHANGED, requested)
            // Swapped in whole while KH Go runs; also replaces a symlink (e.g. to systemd-resolved) with a plain file.
            val temp = File(etc, ".resolv.conf.dsh-tmp")
            stage = DnsConfigStage.WRITE
            temp.writeText(text)
            stage = DnsConfigStage.REPLACE
            replace(temp.path, target.path)
            return DnsConfigReport(DnsConfigOutcome.WRITTEN, requested)
        } catch (e: Exception) {
            val error = when (e) {
                is ErrnoException -> DnsConfigError.NATIVE
                is SecurityException -> DnsConfigError.SECURITY
                is IOException -> DnsConfigError.IO
                else -> DnsConfigError.OTHER
            }
            return DnsConfigReport(DnsConfigOutcome.FAILED, requested, stage, error, (e as? ErrnoException)?.errno)
        }
    }
}
