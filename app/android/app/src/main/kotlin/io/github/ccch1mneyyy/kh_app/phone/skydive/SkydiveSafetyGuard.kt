package io.github.ccch1mneyyy.kh_app.phone.skydive

import io.github.ccch1mneyyy.kh_app.BuildConfig
import io.github.ccch1mneyyy.kh_app.phone.PhonePolicies
import io.github.ccch1mneyyy.kh_app.phone.SafetyRules

/**
 * Pure-Kotlin safety guard for the autonomous Skydive vision loop.
 *
 * Reuses [SafetyRules.DEFAULT_DENY], [SafetyRules.SYSTEM_PACKAGES], [SafetyRules.OWN_PACKAGE],
 * [BuildConfig.APPLICATION_ID], and live [PhonePolicies] without modifying [SafetyGate].
 */
class SkydiveSafetyGuard(
    private val policiesProvider: () -> PhonePolicies = { PhonePolicies() },
    private val installedPackage: String = BuildConfig.APPLICATION_ID,
    liveGrants: Set<String> = emptySet(),
) {
    private val allowOwnApp = "ownApp" in liveGrants
    private val allowSystemUi = "systemUi" in liveGrants
    private val allowProtectedApps = "protectedApps" in liveGrants
    val allowSecretFields = "secretFields" in liveGrants

    sealed class Verdict {
        object Allow : Verdict()
        data class Block(
            val rule: String,
            val reason: String,
            val packageName: String? = null,
            val pauseSession: Boolean = true,
        ) : Verdict()
    }

    private var consecutiveSmallIdrs: Int = 0

    @Synchronized
    fun resetFrameMonitor() {
        consecutiveSmallIdrs = 0
    }

    fun checkEnvironment(
        isLocked: Boolean,
        topPackage: String?,
        allowSettings: Boolean = false,
    ): Verdict {
        if (isLocked) {
            return Verdict.Block(
                rule = RULE_LOCKED,
                reason = "Device is locked; control blocked pending manual unlock.",
            )
        }
        return checkPackage(topPackage, allowSettings)
    }

    fun checkPackage(pkg: String?, allowSettings: Boolean = false): Verdict {
        if (pkg.isNullOrBlank()) return Verdict.Allow
        return checkPackage(pkg, allowSettings, policiesProvider())
    }

    private fun checkPackage(pkg: String, allowSettings: Boolean, policies: PhonePolicies): Verdict {
        if (isOwnPackage(pkg) && !allowOwnApp && !policies.unlocks.ownApp) {
            return Verdict.Block(
                rule = RULE_OWN_APP,
                reason = "KH Go is protected. Stop, allow KH Go in Control permissions, then restart.",
                packageName = pkg,
            )
        }
        // A grant for the built-in list must never override a custom app exclusion.
        val denied = if (pkg in SafetyRules.DEFAULT_DENY) !allowProtectedApps else pkg in policies.denyPackages
        if (denied) {
            return Verdict.Block(
                rule = RULE_DENY_LIST,
                reason = "Current app is on the finance/privacy protection list; control paused.",
                packageName = pkg,
            )
        }
        if (pkg in HARD_SECURITY_SYSTEM_PACKAGES && !allowSystemUi) {
            return Verdict.Block(
                rule = RULE_SECURITY_SYSTEM,
                reason = "Current screen is a system security or authorization screen; paused for manual handling.",
                packageName = pkg,
            )
        }
        if (pkg == SETTINGS_PACKAGE) {
            if (allowSettings || policies.unlocks.systemPages) return Verdict.Allow
            return Verdict.Block(
                rule = RULE_SYSTEM_SETTINGS,
                reason = "System settings are protected. Stop, allow system settings in Control permissions, then restart.",
                packageName = pkg,
            )
        }
        if (SafetyRules.isSystemPackage(pkg) && !allowSystemUi && !policies.unlocks.systemPages) {
            return Verdict.Block(
                rule = RULE_SYSTEM_PACKAGE,
                reason = "Current screen is a protected system interface ($pkg); control paused.",
                packageName = pkg,
            )
        }
        return Verdict.Allow
    }

    fun checkKeyCode(keyCode: Int): Verdict {
        if (keyCode == KEYCODE_SLEEP || keyCode == KEYCODE_POWER) {
            return Verdict.Block(
                rule = RULE_FORBIDDEN_KEY,
                reason = "Sleep/power key blocked (keyCode=$keyCode).",
                pauseSession = false,
            )
        }
        return Verdict.Allow
    }

    /**
     * Tracks consecutive abnormally small IDR keyframes (< [SMALL_IDR_THRESHOLD_BYTES]) as a
     * black-frame / `FLAG_SECURE` signal. Once [BLACK_FRAME_IDR_THRESHOLD] consecutive small IDRs
     * are observed, trips `black_frame_suspect` and pauses for manual handoff.
     */
    @Synchronized
    fun recordIdrFrame(sizeBytes: Int, topPackage: String? = null): Verdict {
        if (sizeBytes < SMALL_IDR_THRESHOLD_BYTES) {
            consecutiveSmallIdrs++
            if (consecutiveSmallIdrs >= BLACK_FRAME_IDR_THRESHOLD) {
                return Verdict.Block(
                    rule = RULE_BLACK_FRAME,
                    reason = "Detected $consecutiveSmallIdrs consecutive very small keyframes (possibly FLAG_SECURE protection or a black screen); paused for manual handoff.",
                    packageName = topPackage,
                    pauseSession = true,
                )
            }
        } else {
            consecutiveSmallIdrs = 0
        }
        return Verdict.Allow
    }

    /** Exact package set refused for `launch_app` in privileged process pre-checks. */
    fun blockedLaunchPackages(allowSettings: Boolean = false): Set<String> {
        val policies = policiesProvider()
        // Launch preflight and foreground monitoring must agree on the exact same session grants.
        val candidates = buildSet {
            addAll(SafetyRules.DEFAULT_DENY)
            addAll(policies.denyPackages)
            addAll(HARD_SECURITY_SYSTEM_PACKAGES)
            addAll(SafetyRules.SYSTEM_PACKAGES)
            add(SafetyRules.OWN_PACKAGE)
            add(installedPackage)
        }
        return candidates.filterTo(linkedSetOf()) { checkPackage(it, allowSettings, policies) is Verdict.Block }
    }

    private fun isOwnPackage(pkg: String): Boolean =
        pkg == SafetyRules.OWN_PACKAGE || pkg == installedPackage

    companion object {
        const val SETTINGS_PACKAGE = "com.android.settings"

        const val RULE_LOCKED = "screen_locked"
        const val RULE_SCREEN_OFF = "screen_off"
        const val RULE_OWN_APP = "own_app"
        const val RULE_DENY_LIST = "deny_list"
        const val RULE_SECURITY_SYSTEM = "security_system_package"
        const val RULE_SYSTEM_SETTINGS = "system_settings"
        const val RULE_SYSTEM_PACKAGE = "system_package"
        const val RULE_FORBIDDEN_KEY = "forbidden_key"
        const val RULE_BLACK_FRAME = "black_frame_suspect"

        const val KEYCODE_POWER = 26
        const val KEYCODE_SLEEP = 223

        const val SMALL_IDR_THRESHOLD_BYTES = 1_200
        const val BLACK_FRAME_IDR_THRESHOLD = 3

        /**
         * Security-critical system surfaces that remain hard-blocked even when `allowSettings`
         * is enabled for `com.android.settings` experiments.
         */
        val HARD_SECURITY_SYSTEM_PACKAGES = setOf(
            "com.android.systemui",
            "com.android.permissioncontroller",
            "com.google.android.permissioncontroller",
            "com.android.packageinstaller",
            "com.google.android.packageinstaller",
            "com.miui.packageinstaller",
            "com.miui.securitycenter",
            "com.miui.securityadd",
            "com.miui.securitycore",
            "com.coloros.safecenter",
            "com.oplus.safecenter",
            "com.coloros.securitypermission",
            "com.oplus.securitypermission",
            "com.vivo.permissionmanager",
            "com.iqoo.secure",
            "com.huawei.systemmanager",
            "com.hihonor.systemmanager",
            "com.huawei.security",
            "com.hihonor.security",
            "com.samsung.android.lool",
            "com.samsung.android.sm",
            "com.android.keychain",
            "com.android.vpndialogs",
            "com.android.certinstaller",
        )
    }
}
