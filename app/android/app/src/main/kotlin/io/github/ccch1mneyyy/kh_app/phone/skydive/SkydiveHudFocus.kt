package io.github.ccch1mneyyy.kh_app.phone.skydive

import java.util.Locale

/** What the capsule says: the task while it runs, the exception when there is one. Never telemetry. */
internal object HudFocusFormatter {
    data class Strings(
        val waitingConfirm: String,
        val safetyPaused: String,
        val reconnecting: String,
        val connecting: String,
        val steps: (Int) -> String,
    )

    data class State(
        val phase: String,
        val statusHint: String? = null,
        val pendingConfirm: Boolean = false,
        val voiceEnabled: Boolean = false,
        val micMuted: Boolean = false,
        val taskTitle: String? = null,
        val topPackage: String? = null,
        val appLabel: String? = null,
        val actionsExecuted: Int = 0,
    )

    data class Formatted(val primary: String, val indicator: HudStatusIndicator.Mode)

    private val KNOWN_APPS = mapOf(
        "com.android.settings" to "Settings",
        "com.tencent.mm" to "WeChat",
        "com.eg.android.AlipayGphone" to "Alipay",
        "com.android.chrome" to "Chrome",
        "com.vivo.browser" to "Browser",
        "com.android.browser" to "Browser",
        "com.bbk.launcher2" to "Home",
        "com.android.launcher3" to "Home",
        "com.ss.android.ugc.aweme" to "Douyin",
        "com.taobao.taobao" to "Taobao",
        "com.jingdong.app.mall" to "JD.com",
        "com.xingin.xhs" to "Xiaohongshu",
        "tv.danmaku.bili" to "Bilibili",
        "com.autonavi.minimap" to "AMap",
        "com.sankuai.meituan" to "Meituan",
        "com.tencent.mobileqq" to "QQ",
        "com.android.contacts" to "Contacts",
        "com.android.mms" to "Messages",
        "com.android.camera" to "Camera",
        "com.android.camera2" to "Camera",
        "com.vivo.gallery" to "Gallery",
        "com.android.gallery3d" to "Gallery",
        "com.vivo.weather" to "Weather",
        "com.android.calendar" to "Calendar",
        "com.android.deskclock" to "Clock",
        "com.android.calculator2" to "Calculator",
    )

    fun friendlyAppName(topPackage: String?, appLabel: String? = null): String? {
        val cleanLabel = appLabel?.trim()?.takeIf { it.isNotEmpty() }
        if (cleanLabel != null) return cleanLabel.take(12)
        val pkg = topPackage?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        KNOWN_APPS[pkg]?.let { return it }
        val tail = pkg.substringAfterLast('.').trim()
        if (tail.isEmpty() || tail.equals("app", ignoreCase = true) || tail.equals("android", ignoreCase = true)) {
            return pkg.substringBeforeLast('.').substringAfterLast('.').takeIf { it.isNotEmpty() }
                ?.replaceFirstChar { it.titlecase(Locale.ROOT) }
        }
        return tail.replaceFirstChar { it.titlecase(Locale.ROOT) }.take(12)
    }

    fun format(state: State, strings: Strings): Formatted = when {
        state.pendingConfirm -> Formatted(strings.waitingConfirm, HudStatusIndicator.Mode.ASK)
        state.phase == SkydiveController.PHASE_PAUSED_SAFETY ->
            Formatted(strings.safetyPaused, HudStatusIndicator.Mode.PAUSED)
        state.phase == SkydiveController.PHASE_RECONNECTING ->
            Formatted(state.statusHint?.takeIf { it.isNotBlank() } ?: strings.reconnecting, HudStatusIndicator.Mode.RETRY)
        state.phase != SkydiveController.PHASE_STREAMING -> Formatted(strings.connecting, HudStatusIndicator.Mode.BUSY)
        else -> Formatted(
            primary = state.taskTitle?.trim()?.takeIf { it.isNotEmpty() }
                ?: friendlyAppName(state.topPackage, state.appLabel)
                ?: "Skydive",
            indicator = when {
                !state.voiceEnabled -> HudStatusIndicator.Mode.LIVE
                state.micMuted -> HudStatusIndicator.Mode.MUTED
                else -> HudStatusIndicator.Mode.VOICE
            },
        )
    }

    /** The opened capsule's line: where it is and how much it has done. */
    fun detail(state: State, strings: Strings): String = listOfNotNull(
        friendlyAppName(state.topPackage, state.appLabel),
        state.actionsExecuted.takeIf { it > 0 }?.let(strings.steps),
    ).joinToString(" · ")
}
