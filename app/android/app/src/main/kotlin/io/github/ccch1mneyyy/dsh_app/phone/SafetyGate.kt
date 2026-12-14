package io.github.ccch1mneyyy.dsh_app.phone

/**
 * The person-editable part of the rules: apps the agent may neither read nor
 * operate, apps where every write is confirmed, how much is asked, and the hard rules the
 * person lifted ([unlocks]). Defaults ship with the APK.
 */
data class PhonePolicies(
    val denyPackages: List<String> = SafetyRules.DEFAULT_DENY,
    val confirmEveryWritePackages: List<String> = SafetyRules.DEFAULT_CONFIRM_EVERY_WRITE,
    val confirmMode: ConfirmMode = ConfirmMode.ASK,
    val unlocks: PhoneUnlocks = PhoneUnlocks(),
    /** Always allow: the master switch for [alwaysAllowPackages]. Off by default. */
    val alwaysAllowEnabled: Boolean = false,
    /** Always-allowed apps: set only from Settings › Phone control › Always allow, never from a confirmation. */
    val alwaysAllowPackages: List<String> = emptyList(),
    /** Allows local dismissal of known ordinary prompts during a wait. */
    val autoDismissEnabled: Boolean = true,
) {
    fun toMap(): Map<String, Any?> = linkedMapOf(
        "denyPackages" to denyPackages,
        "confirmEveryWritePackages" to confirmEveryWritePackages,
        "confirmMode" to confirmMode.wire,
        "unlocks" to unlocks.toMap(),
        "alwaysAllowEnabled" to alwaysAllowEnabled,
        "alwaysAllowPackages" to alwaysAllowPackages,
        "autoDismissEnabled" to autoDismissEnabled,
    )

    companion object {
        /** Reads `setPolicies` arguments / the stored JSON; a missing entry keeps [base]'s value. */
        fun fromMap(map: Map<*, *>?, base: PhonePolicies = PhonePolicies()): PhonePolicies {
            fun list(key: String, keep: List<String>): List<String> {
                val raw = map?.get(key) as? List<*> ?: return keep
                return raw.mapNotNull { (it as? String)?.trim()?.takeIf { s -> PACKAGE.matches(s) } }.distinct()
            }
            return PhonePolicies(
                denyPackages = list("denyPackages", base.denyPackages),
                confirmEveryWritePackages = list("confirmEveryWritePackages", base.confirmEveryWritePackages),
                confirmMode = ConfirmMode.fromWire(map?.get("confirmMode") as? String) ?: base.confirmMode,
                unlocks = PhoneUnlocks.fromMap(map?.get("unlocks") as? Map<*, *>, base.unlocks),
                alwaysAllowEnabled = map?.get("alwaysAllowEnabled") as? Boolean ?: base.alwaysAllowEnabled,
                alwaysAllowPackages = list("alwaysAllowPackages", base.alwaysAllowPackages),
                autoDismissEnabled = map?.get("autoDismissEnabled") as? Boolean ?: base.autoDismissEnabled,
            )
        }

        /** `setPolicies`: null when it would lift a hard rule while [busy] (some task may still act). */
        fun update(map: Map<*, *>?, base: PhonePolicies, busy: () -> Boolean): PhonePolicies? =
            fromMap(map, base).takeUnless { it.unlocks.lifts(base.unlocks) && busy() }

        private val PACKAGE = Regex("[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z0-9_]+)+")
    }
}

/**
 * Lifting restrictions: hard rules the person lifted one by one, at their own risk, behind a confirmation
 * page in the app. Each is off by default, and anything missing or unreadable reads as off: a
 * value that isn't a boolean keeps [base]'s, and stored policies are read on top of the
 * defaults. Changed only by a `setPolicies` that names it (the app sends nothing else with it).
 */
data class PhoneUnlocks(
    /** System settings, permission controllers, installers, OEM security centres, SystemUI. */
    val systemPages: Boolean = false,
    /** Password, verification-code and payment-code inputs. Typed values never reach a log. */
    val secretFields: Boolean = false,
    /** KH Go's own screens (not its overlay, which the screen reader never sees). */
    val ownApp: Boolean = false,
) {
    val any: Boolean get() = systemPages || secretFields || ownApp

    /** Lifts some rule [before] kept; turning rules back on never counts. */
    fun lifts(before: PhoneUnlocks): Boolean =
        systemPages && !before.systemPages || secretFields && !before.secretFields || ownApp && !before.ownApp

    fun toMap(): Map<String, Any?> = linkedMapOf(
        "systemPages" to systemPages,
        "secretFields" to secretFields,
        "ownApp" to ownApp,
    )

    companion object {
        fun fromMap(map: Map<*, *>?, base: PhoneUnlocks = PhoneUnlocks()): PhoneUnlocks {
            fun flag(key: String, keep: Boolean) = map?.get(key) as? Boolean ?: keep
            return PhoneUnlocks(
                flag("systemPages", base.systemPages),
                flag("secretFields", base.secretFields),
                flag("ownApp", base.ownApp),
            )
        }
    }
}

/**
 * How much the person is asked. Whatever the mode, the hard refusals still apply (own app, deny
 * list, system pages, password / code fields) unless the person lifted them ([PhoneUnlocks]):
 * those are where one wrong tap costs money or an account, and what prompt injection aims at.
 */
enum class ConfirmMode(val wire: String) {
    /** Ask every time (default): first step in each app, sensitive words, every-write apps, tap_xy. */
    ASK("ask"),

    /** Allow this turn = Don't ask again this turn: the same Allow this turn button waives the rest of this turn. */
    TASK("task"),

    /** Confirmation waiver; hard rules still apply. */
    ALWAYS("always");

    companion object {
        fun fromWire(value: String?): ConfirmMode? = entries.firstOrNull { it.wire == value }
    }
}

/**
 * Fixed safety rules that are not the overlay's own UI. Native and not configurable: the defence
 * against prompt injection is here, not in AGENTS.md (a web page saying "transfer money" can fool
 * the model, not this code). Public so the screen reader can mark `⚠` with the same word list.
 */
object SafetyRules {
    const val OWN_PACKAGE = "com.kineticklabs.khgo"
    internal const val OWN_APP_NO_PAGING = "This is KH Go's own interface; it only reads the current page and does not page through." // l10n:keep agent result
    internal fun isOwnCollectPackage(pkg: String?, installedPackage: String): Boolean =
        pkg == OWN_PACKAGE || pkg == installedPackage

    /**
     * The word that makes tapping [label] sensitive, or null. Delegates to [SensitiveWords] (shared
     * with the screen reader's `⚠` marks) so what is marked is exactly what gets confirmed.
     */
    fun sensitiveWord(label: String?, viewId: String? = null): String? = SensitiveWords.confirmHit(label, viewId)

    /** An input the agent must never fill unless the person allowed it ([PhoneUnlocks.secretFields]). */
    fun isSecret(label: String?, viewId: String? = null): Boolean = SensitiveWords.secretHit(label, null, viewId) != null

    /** A password / code input: refused while locked, its typed value masked everywhere once allowed. */
    fun isSecretTarget(t: TargetInfo?): Boolean =
        t != null && (t.isPassword || t.isSecretField || (t.isEditable && isSecret(t.label, t.viewId)))

    /** System widget/IME facts only; app-authored labels and ids cannot waive submit consent. */
    fun isSearchInput(className: String?, imeSearch: Boolean = false): Boolean = imeSearch || when (className) {
        "android.widget.SearchView", "android.widget.SearchView\$SearchAutoComplete",
        "androidx.appcompat.widget.SearchView", "androidx.appcompat.widget.SearchView\$SearchAutoComplete",
        "android.support.v7.widget.SearchView", "android.support.v7.widget.SearchView\$SearchAutoComplete" -> true
        else -> false
    }

    internal fun isSearchTarget(t: TargetInfo?): Boolean = t?.isEditable == true && t.isSearchField

    /** What a typed secret shows as in the log, the status line and a confirmation. */
    const val MASK = "••••"

    /**
     * System pages where the agent may read but never act: settings (accessibility, device admin,
     * developer options live there), permission controllers, package installers, OEM security
     * centres, and SystemUI (quick settings, the notification shade with our own confirm buttons,
     * the lock screen). The contract gives us packages, not pages, so the whole app counts.
     */
    val SYSTEM_PACKAGES = setOf(
        "com.android.settings",
        "com.android.systemui",
        "com.android.permissioncontroller", "com.google.android.permissioncontroller",
        "com.android.packageinstaller", "com.google.android.packageinstaller", "com.miui.packageinstaller",
        "com.android.settings.intelligence",
        "com.miui.securitycenter", "com.miui.securityadd", "com.miui.securitycore",
        "com.coloros.safecenter", "com.oplus.safecenter", "com.coloros.securitypermission", "com.oplus.securitypermission",
        "com.vivo.permissionmanager", "com.iqoo.secure",
        "com.huawei.systemmanager", "com.hihonor.systemmanager", "com.huawei.security", "com.hihonor.security",
        "com.samsung.android.lool", "com.samsung.android.sm", "com.samsung.accessibility",
        "com.google.android.marvin.talkback",
        "com.android.keychain", "com.android.vpndialogs", "com.android.certinstaller",
    )

    fun isSystemPackage(pkg: String?): Boolean = pkg != null && pkg in SYSTEM_PACKAGES

    /** Banks, brokers, payment: neither read nor write by default. Wrong guesses just never match. */
    val DEFAULT_DENY = listOf(
        // payment
        "com.eg.android.AlipayGphone", "com.unionpay", "com.chinatelecom.bestpayclient", "com.jd.jrapp",
        "cn.gov.pbc.dcep", "com.paypal.android.p2pmobile", "com.mybank.android.phone", "com.webank.wemoney",
        // banks
        "com.icbc", "com.chinamworld.main", "com.android.bankabc", "com.chinamworld.bocmbci", "com.bankcomm.Bankcomm",
        "cmb.pb", "com.cmbchina.ccd.pluto.cmbActivity", "com.yitong.mbank.psbc", "cn.com.spdb.mobilebank.per",
        "cn.com.cmbc.newmbank", "com.ecitic.bank.mobile", "com.cebbank.mobile.cemb", "com.pingan.paces.ccms",
        "com.cgbchina.xpt", "com.bankofbeijing.mobilebanking",
        // brokers
        "com.hexin.plat.android", "com.eastmoney.android.berlin", "com.lphtsccft", "com.xueqiu.android",
        "cn.futu.trader", "com.tigerbrokers.stock",
    )

    /** WeChat: readable, every write confirmed. */
    val DEFAULT_CONFIRM_EVERY_WRITE = listOf("com.tencent.mm")

    fun quoteText(text: String, max: Int = 60): String {
        val t = text.replace('\n', ' ').trim()
        return if (t.length <= max) t else t.take(max) + "…"
    }
}

/** The kinds of writes the gate distinguishes. */
enum class WriteKind { TAP, LONG_TAP, TYPE, TAP_XY, SCROLL, KEY }

/**
 * Applies the safety rules to one action and asks the person when a rule says so, through [gate]
 * (`PhoneRegistry.gate()`: the overlay, else the heads-up notification). Plain Kotlin; the
 * calling worker passes its [SerialWorker.Scope] so waiting for the person isn't charged
 * to the action's time budget.
 */
class SafetyGate(
    private val policies: () -> PhonePolicies,
    private val tasks: PhoneTasks,
    private val gate: () -> UserGate?,
    private val ownPackage: String = SafetyRules.OWN_PACKAGE,
    private val uiText: PhoneUiText = PhoneUiText.DEFAULT,
    private val installedPackage: String = ownPackage,
) {
    sealed interface Verdict {
        object Allow : Verdict
        class Refuse(val message: String, val rule: String) : Verdict
        class Confirm(
            val request: ConfirmRequest,
            val packageName: String?,
            val reason: String,
            /** This step only: no Allow this turn offer. */
            internal val onlyOnce: Boolean = false,
            /** This round's allow key (app + kind); null when this question offers no round grant. */
            internal val grant: String? = null,
        ) : Verdict
    }

    /** The outcome of asking (or of not needing to ask). */
    sealed interface Result {
        /** [decision] null when no question was needed. */
        class Go(val decision: String) : Result
        class No(val message: String, val decision: String) : Result
    }

    // l10n:keep agent safety result
    fun labelOf(pkg: String?, appLabel: String?) = appLabel ?: pkg ?: "Current app"

    /** Reads (screen, collect, the screen attached to results): own app and deny list refuse. */
    fun checkRead(pkg: String?, appLabel: String?): Verdict.Refuse? = checkRead(policies(), pkg, appLabel)

    /** Shares the caller's final result snapshot with screen filtering; per-page gates stay live. */
    internal fun checkReadSources(p: PhonePolicies, packages: Iterable<String?>): Verdict.Refuse? =
        packages.firstNotNullOfOrNull { checkRead(p, it, null) }

    private fun checkRead(p: PhonePolicies, pkg: String?, appLabel: String?): Verdict.Refuse? {
        if (isOwnPackage(pkg) && !p.unlocks.ownApp) return Verdict.Refuse(OWN_APP, "own-app")
        if (pkg != null && pkg in p.denyPackages) return Verdict.Refuse(denied(labelOf(pkg, appLabel)), "deny-list")
        return null
    }

    /** Opening an app (main or background screen). */
    fun checkOpen(pkg: String, appLabel: String?): Verdict.Refuse? {
        val p = policies()
        // l10n:keep agent safety result
        if (isOwnPackage(pkg) && !p.unlocks.ownApp) return Verdict.Refuse("KH Go itself does not need to be opened with open.", "own-app")
        if (pkg in p.denyPackages) return Verdict.Refuse(denied(labelOf(pkg, appLabel)), "deny-list")
        return null
    }

    private fun isOwnPackage(pkg: String?): Boolean = pkg == ownPackage || pkg == installedPackage

    /** Moves only known first-in-app questions before a plan; action-specific checks stay live. */
    internal fun checkPlanApps(apps: Map<String, String?>): Verdict {
        val p = policies()
        if (waived(p)) return Verdict.Allow
        val pending = apps.filterKeys { pkg ->
            !tasks.isApproved(pkg) && !roundGranted(p, pkg, "first-in-app") &&
                pkg !in p.confirmEveryWritePackages && pkg !in p.denyPackages &&
                !isOwnPackage(pkg) &&
                (!SafetyRules.isSystemPackage(pkg) || p.unlocks.systemPages)
        }
        if (pending.isEmpty()) return Verdict.Allow
        val shown = pending.entries.joinToString("\n") { (pkg, label) ->
            if (label.isNullOrBlank() || label == pkg) pkg else "${SafetyRules.quoteText(label)} · $pkg"
        }
        val sentence = uiText.get("phone_confirm_plan_apps", "Allow KH Go to operate the following apps in this task?\n%1\$s", shown) // l10n:keep test default
        return Verdict.Confirm(ConfirmRequest(sentence, null, null, firstInApp = false,
            appPackages = pending.keys.toSet()), null, "first-in-app")
    }

    /**
     * One write on a screen. [target] is the resolved element (null for tap_xy / key / scroll
     * without an element); [pkg] is the app in front of that screen.
     */
    fun checkWrite(
        kind: WriteKind,
        target: TargetInfo?,
        pkg: String?,
        appLabel: String?,
        typed: String? = null,
        submit: Boolean = false,
        point: Pair<Int, Int>? = null,
        coordinate: PhoneAction.TapXY? = null,
        screen: PhoneScreen = PhoneScreen.MAIN,
        visual: VisualTarget? = null,
        inputApplied: Boolean = false,
        retryConsent: ((String?, String?) -> Boolean)? = null,
    ): Verdict {
        val app = labelOf(pkg, appLabel)
        if (kind == WriteKind.KEY) return Verdict.Allow // back / home / recents / shade: always a way out
        val p = policies()
        val lifted = p.unlocks
        if (isOwnPackage(pkg) || isOwnPackage(target?.packageName))
            return Verdict.Refuse(OWN_WRITE, "own-app")
        if (pkg != null && pkg in p.denyPackages) return Verdict.Refuse(denied(app), "deny-list")
        // A known background window can veto a coordinate action even if the node's app is unknown.
        val window = visual?.scope
        if (kind == WriteKind.TAP_XY && window is VisualScope.Background) {
            if (isOwnPackage(window.packageName)) return Verdict.Refuse(OWN_WRITE, "own-app")
            checkRead(p, window.packageName, null)?.let { return it }
        }
        if (kind == WriteKind.SCROLL) return Verdict.Allow
        if (SafetyRules.isSystemPackage(pkg) && !lifted.systemPages) {
            // l10n:keep agent safety result
            return Verdict.Refuse(" "$app"  restricts this operation. You can continue reading the screen; for lists you can try scroll. When a tap or input is needed, use handoff to give it to the user.", "system-page")
        }
        val secret = SafetyRules.isSecretTarget(target)
        if (secret && !lifted.secretFields) {
            // l10n:keep agent safety result
            return Verdict.Refuse("Do not fill or tap password / verification code / payment fields on the user's behalf. Please handoff so the user can enter them.", "secret-field")
        }
        // Everything above is a hard rule (or one the person lifted); everything below only asks.
        val unreadableCoordinate = kind == WriteKind.TAP_XY && visual?.unreadable == true
        val eligibleVisual = kind == WriteKind.TAP_XY && !unreadableCoordinate && coordinate != null && eligibleCoordinate(coordinate, visual, p)
        val forceOnce = kind == WriteKind.TAP_XY && !eligibleVisual
        val everyWrite = pkg != null && pkg in p.confirmEveryWritePackages
        val firstInApp = !forceOnce && !everyWrite && (pkg == null || !tasks.isApproved(pkg))
        val word = when {
            // eligibleCoordinate already checked the label and view id of this exact target.
            eligibleVisual && visual?.target === target -> null
            kind == WriteKind.TAP || kind == WriteKind.LONG_TAP || kind == WriteKind.TAP_XY ->
                SafetyRules.sensitiveWord(target?.label, target?.viewId)
            else -> null
        }
        val retryKey = word ?: "submit".takeIf { kind == WriteKind.TYPE && submit && !SafetyRules.isSearchTarget(target) }
        val retryOnce = retryConsent?.invoke(pkg, retryKey) == true
        val reason = when {
            forceOnce -> "tap_xy"
            kind == WriteKind.TYPE && submit && !SafetyRules.isSearchTarget(target) -> "submit"
            word != null -> "sensitive:$word"
            everyWrite -> "every-write"
            firstInApp -> "first-in-app"
            else -> return Verdict.Allow
        }
        // App consent covers ordinary taps, including points without a native target.
        val approvedCoordinate = kind == WriteKind.TAP_XY &&
            (coordinate?.gesture ?: PhoneAction.CoordinateGesture.TAP) == PhoneAction.CoordinateGesture.TAP &&
            !everyWrite && word == null && pkg != null && tasks.isApproved(pkg)
        if (!retryOnce && !unreadableCoordinate && (waived(p) || approvedCoordinate || (!forceOnce && roundGranted(p, pkg, reason)))) return Verdict.Allow
        val actionApp = appLabel ?: pkg ?: uiText.get("phone_current_app", "Current app") // l10n:keep test default
        val action = describe(kind, target, actionApp, if (secret) SafetyRules.MASK else typed, submit, point, coordinate, inputApplied) +
            if (kind == WriteKind.TAP_XY && screen == PhoneScreen.BACKGROUND)
                uiText.get("phone_confirm_background_coordinate", ". This is the location of the most recent background screenshot; please verify the target. This confirmation card does not include the original screenshot.") else "" // l10n:keep test default
        if (retryOnce) return confirmationOnce(action, pkg, appLabel, reason)
        if (unreadableCoordinate) return confirmationOnce(
            uiText.get("phone_confirm_unreadable_coordinate", "This is a coordinate gesture on a page whose content cannot be read. %1\$s", action), // l10n:keep test default
            pkg, appLabel, "tap_xy")
        val sentence = if (reason == "first-in-app") uiText.get("phone_confirm_first_app", "Allow KH Go to operate "%1\$s"  in this task? Step 1: %2\$s", actionApp, action) else action // l10n:keep test default
        return Verdict.Confirm(
            ConfirmRequest(sentence = sentence, appLabel = appLabel ?: pkg, packageName = pkg, firstInApp = firstInApp),
            pkg,
            reason,
            grant = PhoneTasks.grantKey(pkg, reason),
        )
    }

    /** This turn → Always: either grant answers without asking. */
    private fun roundGranted(p: PhonePolicies, pkg: String?, reason: String): Boolean =
        tasks.hasGrant(pkg, reason) || (p.alwaysAllowEnabled && pkg != null && pkg in p.alwaysAllowPackages)

    /** Re-read at native admission; current explicit submit grants need no search fact. */
    internal fun requiresSearchSubmit(target: TargetInfo?, pkg: String?): Boolean {
        val p = policies()
        return SafetyRules.isSearchTarget(target) && !waived(p) && !roundGranted(p, pkg, "submit")
    }

    /** A driver proof never waives sensitive, per-write or non-tap policy. */
    private fun eligibleCoordinate(action: PhoneAction.TapXY, visual: VisualTarget?, policy: PhonePolicies): Boolean {
        val scope = visual?.scope ?: return false
        if (action.gesture != PhoneAction.CoordinateGesture.TAP) return false
        val target = visual.target
        return target.screenId == action.screenId && target.packageName == scope.packageName &&
            !SafetyRules.isSecretTarget(target) && SafetyRules.sensitiveWord(target.label, target.viewId) == null &&
            scope.packageName !in policy.confirmEveryWritePackages
    }

    /** App consent also covers ordinary visual taps; a separate visual grant remains supported. */
    fun checkVisual(action: PhoneAction.TapXY, visual: VisualTarget, owner: PhoneTasks.Owner): Verdict {
        val t = visual.target
        val ordinary = checkWrite(WriteKind.TAP_XY, t, t.packageName, t.appLabel,
            coordinate = action, point = action.x to action.y, screen = visual.scope?.screen ?: PhoneScreen.MAIN, visual = visual)
        if (ordinary is Verdict.Refuse) return ordinary
        if (ordinary is Verdict.Confirm && ordinary.reason == "tap_xy") return ordinary
        val visualScope = visual.scope ?: return Verdict.Allow
        if (waived() || tasks.isApproved(visualScope.packageName) || tasks.hasVisualGrant(owner, visualScope)) return Verdict.Allow
        val app = labelOf(visualScope.packageName, t.appLabel)
        val sentence = if (visualScope.screen == PhoneScreen.MAIN)
            uiText.get("phone_confirm_visual_main", "Allow this task to use screenshot taps on clearly identified ordinary targets within the current window of "%1\$s"? Unknown or sensitive targets are still confirmed each time.", app) // l10n:keep test default
        else uiText.get("phone_confirm_visual_background", "Allow this task, within the current background task scope of "%1\$s", to use screenshot taps on clearly identified ordinary targets? Unknown or sensitive targets are still confirmed each time; this card does not contain the original screenshot.", app) // l10n:keep test default
        return Verdict.Confirm(ConfirmRequest(sentence, t.appLabel ?: t.packageName, t.packageName,
            firstInApp = false, allowRound = false, visualScope = visualScope), t.packageName, "first-visual")
    }

    /** Nothing more to ask: Always Skip Confirmation, or Skip Confirmation for This Task already granted for this task. */
    fun waived(p: PhonePolicies = policies()): Boolean =
        p.confirmMode == ConfirmMode.ALWAYS || (p.confirmMode == ConfirmMode.TASK && tasks.isWaived)

    /**
     * A plain confirmation the core needs outside [checkWrite] (moving an app to the background
     * screen, or an unknown intent handler). Allow for this turn answers the same app and kind for this turn.
     */
    fun confirmation(sentence: String, pkg: String?, appLabel: String?, reason: String,
                     acceptAppGrant: Boolean = false): Verdict {
        val p = policies()
        if (waived(p)) return Verdict.Allow
        if (acceptAppGrant && pkg in p.confirmEveryWritePackages)
            return confirmationOnce(sentence, pkg, appLabel, reason)
        if (roundGranted(p, pkg, reason) || acceptAppGrant && pkg != null && tasks.isApproved(pkg)) return Verdict.Allow
        val request = ConfirmRequest(sentence = sentence, appLabel = appLabel ?: pkg, packageName = pkg, firstInApp = false)
        return Verdict.Confirm(request, pkg, reason, grant = PhoneTasks.grantKey(pkg, reason))
    }

    /** Independent operation consent only; callers must check target/policy hard rules first.
     * This never grants authority over a new target or waives subsequent checks.
     */
    internal fun confirmationOnce(sentence: String, pkg: String?, appLabel: String?, reason: String): Verdict =
        Verdict.Confirm(ConfirmRequest(sentence = sentence, appLabel = appLabel ?: pkg,
            packageName = pkg, firstInApp = false, allowRound = false), pkg, reason, onlyOnce = true)

    /** Resolves a verdict, asking the person if needed. InterruptedException means stop. */
    fun resolve(verdict: Verdict, scope: SerialWorker.Scope, owner: PhoneTasks.Owner? = null): Result = when (verdict) {
        Verdict.Allow -> Result.Go("allowed")
        is Verdict.Refuse -> Result.No(verdict.message, "refused:${verdict.rule}")
        is Verdict.Confirm -> ask(verdict, scope, owner)
    }

    private fun ask(v: Verdict.Confirm, scope: SerialWorker.Scope, admittedOwner: PhoneTasks.Owner?): Result {
        val g = gate() ?: return Result.No(PhoneTasks.NO_CONFIRM_MESSAGE + "。", "refused:no-gate")
        val owner = admittedOwner ?: tasks.activeOwner() ?: return stopped()
        val decision = scope.userWait { g.confirm(v.request.copy(owner = owner)) }
        // A real tap is not authority over a task that replaced the one being asked about.
        if (!tasks.isCurrent(owner)) return stopped()
        if (v.onlyOnce && decision != Decision.ALLOW_ONCE && decision != Decision.DENY && decision != Decision.TIMEOUT &&
            decision != Decision.STOP && decision != Decision.UNAVAILABLE)
            return Result.No("The confirmation returned a permission not provided by this request; the operation was not continued; do not retry automatically.", "denied") // l10n:keep
        if (v.request.visualScope != null && decision == Decision.ALLOW_APP_FOR_TASK)
            return Result.No("The confirmation returned a permission not provided by this request; the operation was not continued; do not retry automatically.", "denied") // l10n:keep
        if (v.request.appPackages.isNotEmpty() && decision in setOf(Decision.ALLOW_ONCE, Decision.ALLOW_VISUAL_FOR_TASK))
            return Result.No("The confirmation returned a permission not provided by this request; the operation was not continued; do not retry automatically.", "denied") // l10n:keep
        return when (decision) {
            Decision.ALLOW_VISUAL_FOR_TASK -> {
                val visual = v.request.visualScope
                if (visual != null && tasks.confirmVisualIfCurrent(owner, visual)) Result.Go("confirmed-visual") else stopped()
            }
            Decision.ALLOW_ONCE -> if (tasks.confirmIfCurrent(owner)) Result.Go("confirmed") else stopped()
            Decision.ALLOW_APP_FOR_TASK -> {
                // A plan list grants only its displayed apps. Original action cards keep the TASK waiver.
                val policy = policies()
                val approved = (v.request.appPackages + listOfNotNull(v.packageName))
                    .filterNot { it in policy.confirmEveryWritePackages }.toSet()
                val waive = v.request.appPackages.isEmpty() && policy.confirmMode == ConfirmMode.TASK
                if (tasks.confirmIfCurrent(owner, packages = approved, waiveTask = waive, grant = v.grant))
                    Result.Go("confirmed-app") else stopped()
            }
            Decision.DENY -> Result.No(PhoneTasks.CANCELLED_MESSAGE + "。", "denied")
            Decision.TIMEOUT -> Result.No("Confirmation wait timed out; the user has not responded. This phone action was not executed. Tell the user first and wait for their response before continuing.", "denied") // l10n:keep agent confirmation result
            Decision.STOP -> {
                tasks.stopIfCurrent(owner, "The user chose to stop during confirmation")
                Result.No(PhoneTasks.STOPPED_MESSAGE + "。", "stopped")
            }
            Decision.UNAVAILABLE -> Result.No(PhoneTasks.NO_CONFIRM_MESSAGE + "。", "refused:no-gate")
        }
    }

    private fun stopped() = Result.No(PhoneTasks.STOPPED_MESSAGE + "。", "stopped")

    /**
     * The screen the model gets back: replaced by a one-line refusal for KH Go itself, deny-listed
     * apps and hidden accessibility content. Native card/ID text still withholds the image.
     * OCR masking is qualified separately, only for its exact returned text and encoded frame.
     */
    fun filterScreen(s: ScreenSnapshot): ScreenSnapshot = filterScreen(s, policies())

    internal fun filterScreen(s: ScreenSnapshot, p: PhonePolicies): ScreenSnapshot {
        val sourceRefusal = s.readPackages.firstNotNullOfOrNull { checkRead(p, it, null) }
        val imageText = s.ocrPublication?.takeIf { it.imageRedacted(s) }?.nativeText ?: s.text
        val refusal = when {
            isOwnPackage(s.packageName) && !p.unlocks.ownApp -> OWN_APP
            s.packageName != null && s.packageName in p.denyPackages -> denied(labelOf(s.packageName, s.appLabel))
            sourceRefusal != null -> sourceRefusal.message
            // l10n:keep agent safety result
            s.hidden -> "The current app has hidden accessibility content; it cannot be read or operated. Please handoff."
            s.ocrPublication != null && !s.ocrPublication.matches(s) ->
                // l10n:keep agent safety result
                return withoutVisual(s, "The screen, text, or image source recognized on this device has changed; the visual operation was not retained. Please observe again.")
            s.secure -> return withoutVisual(s, SCREENSHOT_BLOCKED)
            s.image != null && s.imageReadPackages.any { checkRead(p, it, null) != null } ->
                // l10n:keep agent safety result
                return withoutVisual(s, "Hint: the screenshot range includes an app that is currently not allowed to be read; no screenshot was attached this time.")
            s.image != null && s.ocrPublication?.let { it.requiresImageMask && !it.imageRedacted(s) } == true ->
                // l10n:keep agent safety result
                return withoutVisual(s, "On-device recognition involved sensitive text, but same-frame masking was not confirmed, so screenshots and visual actions were omitted.")
            // l10n:keep agent safety result
            s.image != null && ("«Bank card" in imageText || "«ID card" in imageText) ->
                // l10n:keep agent safety result
                return withoutVisual(s, "Note: this screen contains a bank card or ID number; no screenshot was attached this time.")
            else -> return s
        }
        val app = s.appLabel?.let { " · $it" } ?: ""
        // l10n:keep agent safety result
        return s.copy(text = "Screen ${s.id}$app\n$refusal", image = null, imageMime = null, focus = null, ocrPublication = null)
    }

    private fun withoutVisual(s: ScreenSnapshot, note: String): ScreenSnapshot {
        val text = when {
            s.ocrPublication == null -> s.text
            s.ocrPublication.sameText(s) -> s.ocrPublication.readOnlyText
            else -> "Screen ${s.id}" // l10n:keep agent screen header
        }
        return s.copy(text = if (text.endsWith(note)) text else text + "\n" + note,
            image = null, imageMime = null, ocrPublication = null,
            focus = s.focus.takeIf { s.ocrPublication?.sameText(s) != false })
    }

    private fun describe(kind: WriteKind, t: TargetInfo?, app: String, typed: String?, submit: Boolean, point: Pair<Int, Int>?, coordinate: PhoneAction.TapXY?, inputApplied: Boolean = false): String {
        val label = t?.label?.takeIf { it.isNotBlank() }?.let { SafetyRules.quoteText(it, 30) } ?: t?.role?.let(uiText::role) ?: uiText.get("phone_confirm_element", "Element") // l10n:keep test default
        if (kind == WriteKind.TYPE && submit && inputApplied) {
            val input = t?.inputLabel?.takeIf { it.isNotBlank() }?.let { SafetyRules.quoteText(it, 30) } ?: label
            return uiText.get("phone_confirm_existing_submit", "Text has been entered into "%2\$s" of "%1\$s": "%3\$s". Only send / submit this existing text.", // l10n:keep test default
                app, input, if (typed == SafetyRules.MASK) typed else SafetyRules.quoteText(typed ?: ""))
        }
        return when (kind) {
            WriteKind.TAP -> uiText.get("phone_confirm_tap", "Tap "%2\$s"  at "%1\$s" ", app, label) // l10n:keep test default
            WriteKind.LONG_TAP -> uiText.get("phone_confirm_long_tap", "Long-press "%2\$s"  in "%1\$s" ", app, label) // l10n:keep test default
            WriteKind.TYPE -> uiText.get("phone_confirm_type", "Enter in "%2\$s"  of "%1\$s": \"%3\$s\"", app, label, if (typed == SafetyRules.MASK) typed else SafetyRules.quoteText(typed ?: "")) + if (submit) uiText.get("phone_confirm_submit", ", then send / submit") else "" // l10n:keep test default
            WriteKind.TAP_XY -> when (coordinate?.gesture) {
                PhoneAction.CoordinateGesture.LONG -> uiText.get("phone_confirm_coordinate_long", "Long-press the screenshot position in "%1\$s"  (%2\$s, %3\$s)", app, point?.first.toString(), point?.second.toString())
                PhoneAction.CoordinateGesture.SWIPE -> uiText.get("phone_confirm_coordinate_swipe", "Swipe in "%1\$s"  from (%2\$d,%3\$d) to (%4\$d,%5\$d), %6\$d milliseconds", app, coordinate.x, coordinate.y, coordinate.x2 ?: -1, coordinate.y2 ?: -1, coordinate.durationMs)
                else -> uiText.get("phone_confirm_tap_xy", "Tap the position (%2\$s, %3\$s) on the screenshot in "%1\$s" ", app, point?.first.toString(), point?.second.toString())
            } // l10n:keep test defaults
            WriteKind.SCROLL -> uiText.get("phone_confirm_scroll", "Scroll in "%1\$s"", app) // l10n:keep test default
            WriteKind.KEY -> uiText.get("phone_confirm_key", "Press system key") // l10n:keep test default
        }
    }

    companion object {
        // l10n:keep agent screenshot result
        private const val SCREENSHOT_BLOCKED = "Note: screenshotting is disabled for this window; only text is available, no screenshots; tap_xy or OCR cannot be used."
        // l10n:keep agent safety result
        private const val OWN_WRITE = "This is KH Go's own UI; no action will be taken." // l10n:keep agent safety result
        const val OWN_APP = "This is KH Go's own interface; it is neither read nor operated."
        fun denied(app: String) =
            // l10n:keep agent safety result
            ""$app" is left alone by default (banking, brokerage, payment apps). To use it, hand off to the user, or have the user remove it in Settings → Phone control → App list."
    }
}
