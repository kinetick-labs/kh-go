// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.
package io.github.ccch1mneyyy.dsh_app.phone.background

import io.github.ccch1mneyyy.dsh_app.BuildConfig

import android.os.Bundle
import android.os.Parcel
import java.io.InputStream
import java.io.OutputStream

// The one request/response contract the privileged engine speaks, independent of how
// it is reached: a Shizuku Binder (IPrivilegedDisplay) or an adb `app_process` stdin/
// stdout stream (PrivilegedDisplayMain). Both carry the same [Bundle]; the engine
// ([PrivilegedDisplayCore]) only ever sees a Bundle in and a Bundle out. The engine
// accepts only this fixed verb set — no shell commands, paths or display ids from callers.

object Proto {
    const val REPLAY_NAVIGATION = "replayNavigation"
    const val OP_REPLAY_NAVIGATION = "replayNavigation"
    const val NAVIGATION = "navigation"
    // A running service whose revision differs is refused at connect and replaced (see the starters).
    const val REVISION = "dsh-vdisplay-12"

    // request keys
    const val OP = "op"
    const val OWNER = "owner"
    const val OWNER_SCOPE_VERSION = "ownerScopeVersion"
    const val SCOPE_LIMIT = "scopeLimit"
    const val SCOPE_ACCEPTED = "scopeAccepted"
    const val REQUEST_MUX_VERSION = "requestMuxVersion"
    const val MAX_IN_FLIGHT = "maxInFlight"
    const val PEER_INSTANCE = "peerInstance"
    const val REQUEST_ID = "requestId"
    const val CALL = "call"
    const val PKG = "pkg"
    const val TARGET_IDENTITY_VERSION = "targetIdentityVersion"
    const val BACKGROUND_OPEN_EVIDENCE = "backgroundOpenEvidenceVersion"
    const val TARGET_UID = "targetUid"
    const val VIEWPORT_VERSION = "viewportVersion"
    const val VIEWPORT_PRESET = "viewportPreset"
    const val SHORT_SIDE = "shortSide"
    const val ASPECT_W = "aspectW"
    const val ASPECT_H = "aspectH"
    const val ELEMENT = "element"
    const val EXPECT_ROLE = "expectRole"
    const val EXPECT_LABEL = "expectLabel"
    const val EXPECT_VIEW_ID = "expectViewId"
    /** Optional real native identity, independent of screenshot coordinate receipts. */
    const val ELEMENT_MATCH_VERSION = "elementMatchVersion"
    const val EXPECT_WINDOW_ID = "expectWindowId"
    const val EXPECT_BOUNDS = "expectBounds"
    const val EXPECT_KIND = "expectKind"
    const val EXPECT_CLASS_NAME = "expectClassName"
    const val EXPECT_CHECKED = "expectChecked"
    const val EXPECT_MATCH_COUNT = "expectMatchCount"
    const val EXPECT_CAPTURE_COMPLETE = "expectCaptureComplete"
    const val EXPECT_LABEL_HASH = "expectLabelHash"
    /** OP_OBSERVE only: match this native reference on the same read, without input authorization. */
    const val OBSERVE_TARGET_VERSION = "observeTargetVersion"
    const val OBSERVE_TARGET_RESULT = "observeTargetResult"
    const val OBSERVE_TARGET_INDEX = "observeTargetIndex"
    const val OBSERVE_TARGET_COUNT = "observeTargetCount"
    const val OBSERVE_TARGET_INCOMPLETE = "observeTargetIncomplete"
    const val OBSERVE_TARGET_PREVIOUS_COUNT = "observeTargetPreviousCount"
    const val OBSERVE_TARGET_REPLACED_LABEL = "observeTargetReplacedLabel"
    const val DISPATCH_SELECTOR = "dispatchSelector"
    const val DISPATCH_TARGET_AUTHORIZATION = "dispatchTargetAuthorization"
    /** The peer has selected this current target but has not dispatched any input. */
    const val DISPATCH_TARGET_RECHECK = "dispatchTargetRecheck"
    const val DISPATCH_TARGET_INDEX = "dispatchTargetIndex"
    const val DISPATCH_TARGET_FACTS = "dispatchTargetFacts"
    const val DISPATCH_TARGET_CANDIDATES = "dispatchTargetCandidates"
    const val DISPATCH_TARGET_AMBIGUOUS = "dispatchTargetAmbiguous"
    const val DISPATCH_TARGET_MISSING = "dispatchTargetMissing"
    const val TEXT = "text"
    const val SUBMIT = "submit"
    /** `text` only: submit consent depended on this same field remaining search. */
    const val REQUIRE_SEARCH_SUBMIT = "requireSearchSubmit"
    /** Prepared `text` only: G1 must retain the original target and it must remain focused. */
    const val REQUIRE_PREPARED_FOCUS = "requirePreparedFocus"
    /** One native text call awaiting ordinary submit consent; returned and consumed only once. */
    const val PENDING_SEARCH_SUBMIT = "pendingSearchSubmit"
    const val SEARCH_SUBMIT_INPUT_APPLIED = "searchSubmitInputApplied"
    const val SEARCH_SUBMIT_TARGET = "searchSubmitTarget"

    /** `text` only: the person allowed password / code inputs (absent, as from an older app: no). */
    const val ALLOW_SECRET = "allowSecret"
    const val LONG = "long"
    const val DIR = "dir"
    const val WANT_IMAGE = "image"
    const val DETAIL = "detail"
    /** Private auxiliary tap only; integer 1 requests revalidation on its existing fresh tree. */
    const val LOCAL_DISMISS = "localDismiss"
    /** Absolute elapsedRealtime in the same device boot, never a duration to restart at receipt. */
    const val ACTION_DEADLINE_ELAPSED_MS = "actionDeadlineElapsedMs"

    // ops
    const val OP_PREVIEW = "preview"
    const val PREVIEW_VERSION = "previewVersion"
    const val PREVIEW_ENABLED = "previewEnabled"
    const val PREVIEW_AFTER_SEQUENCE = "previewAfterSequence"
    const val PREVIEW_STATE = "previewState"
    const val PREVIEW_GENERATION = "previewGeneration"
    const val PREVIEW_SEQUENCE = "previewSequence"
    const val PREVIEW_REASON = "previewReason"
    const val PREVIEW_BYTES = "previewBytes"
    const val PREVIEW_WIDTH = "previewWidth"
    const val PREVIEW_HEIGHT = "previewHeight"

    const val OP_PROBE = "probe"
    const val OP_SELF_CHECK_PROBE = "selfCheckProbe"
    const val SELF_CHECK_PROBE_VERSION = "selfCheckProbeVersion"
    const val SELF_CHECK_DISPLAY_READY = "selfCheckDisplayReady"
    const val OP_SELF_CHECK_TARGET_CREATE = "selfCheckTargetCreate"
    const val OP_SELF_CHECK_TARGET_READ = "selfCheckTargetRead"
    const val OP_SELF_CHECK_TARGET_TAP = "selfCheckTargetTap"
    const val SELF_CHECK_TARGET_VERSION = "selfCheckTargetVersion"
    const val SELF_CHECK_TARGET_C2_VERSION = "selfCheckTargetC2Version"
    const val OP_SELF_CHECK_TARGET_TEXT_ASCII = "selfCheckTargetTextAscii"
    const val OP_SELF_CHECK_TARGET_TEXT_ZH = "selfCheckTargetTextZh"
    const val OP_SELF_CHECK_TARGET_CAPTURE = "selfCheckTargetCapture"
    const val OP_SELF_CHECK_TARGET_CONTINUITY = "selfCheckTargetContinuity"
    const val TEXT_MATCHED = "textMatched"
    const val FRAME_MATCHED = "frameMatched"
    const val MAIN_VECTOR_RESULT = "mainVectorResult"
    const val GLOBAL_FOCUS_RESULT = "globalFocusResult"
    const val SELF_CHECK_FINAL_MAIN = "selfCheckFinalMain"
    const val RELEASE_NONCE = "releaseNonce"
    const val FINAL_MAIN_VECTOR = "finalMainVector"
    const val FINAL_GLOBAL_FOCUS = "finalGlobalFocus"
    const val TARGET_RUN = "targetRun"
    const val STEP_NONCE = "stepNonce"
    const val TARGET_MATCHED = "targetMatched"
    const val INITIAL_COUNTER_MATCHED = "initialCounterMatched"
    const val ACTION_ATTEMPTED = "actionAttempted"
    const val COUNTER_MATCHED = "counterMatched"
    const val OP_CREATE = "create"
    const val OP_LAUNCH = "launch"
    const val OP_OBSERVE = "observe"
    // Optional local summary only; independent of image delivery.
    const val LOCAL_VISUAL = "localVisual"
    const val AFTER_LOCAL_VISUAL = "afterLocalVisual"
    /** Opt-in: the App runs the shared waiter instead of the peer's fixed post-action sleep. */
    const val RUNTIME_WAIT = "runtimeWait"
    /** Ordinary element actions only: reuse their existing native tree for a passive diagnostic. */
    const val CAPTURE_DISPATCH_OBSERVATION = "captureDispatchObservation"
    const val DISPATCH_OBSERVATION = "dispatchObservation"
    const val DISPATCH_OBSERVATION_VERSION = "dispatchObservationVersion"
    const val DISPATCH_CLIPPED_SOURCE_TARGET = "dispatchClippedSourceTarget"
    const val DISPATCH_CLIPPED_SOURCES = "dispatchClippedSources"
    const val DISPATCH_HAS_SECRETS = "dispatchHasSecrets"
    const val DISPATCH_READ_PACKAGES = "dispatchReadPackages"
    const val AFTER_VISUAL = "afterVisual"
    const val VISUAL_CHANGE = "visualChange"
    const val COORDINATE_SCOPE_VERSION = "coordinateScopeVersion"
    const val COORDINATE_SCOPE_KNOWN = "coordinateScopeKnown"
    const val COORDINATE_TARGETS_VERSION = "coordinateTargetsVersion"
    const val COORDINATE_TARGET_INDICES = "coordinateTargetIndices"
    const val COORDINATE_TARGET_BOUNDS = "coordinateTargetBounds"
    const val COORDINATE_SENSITIVE_INDICES = "coordinateSensitiveIndices"
    const val COORDINATE_SENSITIVE_BOUNDS = "coordinateSensitiveBounds"
    const val COORDINATE_SENSITIVE_WORDS = "coordinateSensitiveWords"
    const val BACKGROUND_COORDINATES = "backgroundCoordinates"
    const val COORDINATE_OBSERVATION = "coordinateObservation"
    const val COORDINATE_WIDTH = "coordinateWidth"
    const val COORDINATE_HEIGHT = "coordinateHeight"
    // Response-only same-request native tree captured before coordinate injection.
    const val COORDINATE_BEFORE = "coordinateBefore"
    const val COORDINATE_BEFORE_VERSION = "coordinateBeforeVersion"
    const val OP_COORDINATE = "coordinate"
    const val GESTURE = "gesture"
    const val X = "x"
    const val Y = "y"
    const val X2 = "x2"
    const val Y2 = "y2"
    const val DURATION_MS = "durationMs"
    const val OP_TAP = "tap"
    const val OP_SCROLL = "scroll"
    const val OP_KEY = "key"
    const val OP_TEXT = "text"
    const val RELEASE_RECEIPT = "releaseReceipt"
    const val TASK_SCOPE_EMPTY = "taskScopeEmpty"
    const val OP_RELEASE = "release"
    const val OP_HANDOFF_TO_MAIN = "handoffToMain"
    const val HANDOFF_STATE = "handoffState"
    const val OP_DESTROY = "destroy"
    const val OP_COLLECT_SYSTEM_IME = "collectSystemIme"
    const val IME_PID = "imePid"
    const val IME_REQUESTED_AT = "imeRequestedAt"

    /** Auto-restore accessibility: grants [APP_PACKAGE] WRITE_SECURE_SETTINGS in [USER]; nothing else is grantable. */
    const val OP_GRANT_SECURE_SETTINGS = "grantSecureSettings"
    const val USER = "user"
    const val APP_PACKAGE = BuildConfig.APPLICATION_ID

    const val INJECT_OK = "injectOk"
    /** Gate only, with INJECT_OK false: the failing injection's [ERROR] code. Older cores omit it. */
    const val INJECT_ERROR = "injectError"
    /** With [ERROR] deviceUnavailable: the failing step's exception type, never its message. Older cores omit it. */
    const val ERROR_DETAIL = "errorDetail"

    // response keys
    const val OK = "ok"
    const val ERROR = "error"
    const val DISPLAY_ID = "displayId"
    const val UID = "uid"
    const val SECURE = "secure"
    /** Optional observation after an accepted action; no image or element content accompanies it. */
    const val FRAME_NOT_READY = "frameNotReady"
    const val POOR = "poorTree"
    const val PORTRAIT = "portrait"
    const val KEYBOARD_UP = "keyboardUp"
    const val IMAGE_OMITTED = "imageOmitted"
    /** Capture produced no usable image; the same observation still has native elements. */
    const val IMAGE_UNAVAILABLE = "imageUnavailable"
    const val APP_LABEL = "appLabel"
    const val FG_PKG = "foregroundPkg"
    // The app the task opened (request), and where it is when it is not the one on top (reply:
    // a TargetIdentity.Placement wire value).
    const val OPENED_PKG = "openedPkg"
    const val SHOWN_NOTE = "shownNote"
    const val ACCEPTED = "accepted"
    const val READBACK = "readback"
    const val COUNT = "n"
    // parallel element arrays (index i ↔ element id i+1)
    const val A_ROLE = "role"
    const val A_LABEL = "label"
    const val A_LABEL_HASH = "labelHash"
    const val A_CLASS_NAME = "nativeClassName"
    const val A_MATCH_COUNT = "matchCount"
    const val A_INPUT_LABEL = "inputLabel"
    const val A_VIEW_ID = "viewId"
    const val A_STATES = "states"       // states joined by \u0001
    const val A_FLAGS = "flags"         // bit0 password, 1 secret, 2 editable, 3 clickable,
    //                                     4 longClickable, 5 scrollable, 6 sensitiveWord, 7 focused
    const val A_REGION = "region"       // 0 top, 1 middle, 2 bottom
    const val A_INDENT = "indent"
    /** Optional observation fields. Absence on older peers means unknown; bounds remain detail-only. */
    const val A_BOUNDS = "bounds" // flattened left, top, right, bottom for each emitted element
    const val A_WINDOW_ID = "nativeWindowId"
    const val A_NATIVE_BOUNDS = "nativeBounds"
    /** -1 is not checkable; 0/1 are the actual native unchecked/checked state. */
    const val A_CHECKED = "nativeChecked"
    const val ELEMENT_OVERFLOW = "elementOverflow" // read primary elements minus emitted prefix
    const val TREE_COMPLETE = "treeComplete" // bounded accessibility/privacy scan only
    const val NATIVE_READ = "nativeRead" // optional local traversal coverage, not image/coordinate evidence

    const val FLAG_PASSWORD = 1
    const val FLAG_SECRET = 1 shl 1
    const val FLAG_EDITABLE = 1 shl 2
    const val FLAG_CLICKABLE = 1 shl 3
    const val FLAG_LONGCLICK = 1 shl 4
    const val FLAG_SCROLLABLE = 1 shl 5
    const val FLAG_SENSITIVE = 1 shl 6
    const val FLAG_FOCUSED = 1 shl 7
    /** Positive raw description check, emitted only from a complete single window without secrets. */
    const val FLAG_DISMISS_DESCRIPTION_SAFE = 1 shl 8
    const val FLAG_SEARCH_FIELD = 1 shl 9
}

/** Stable reason codes → one short Chinese sentence for the model (after Phase's set). */
object Reasons {
    fun of(code: String?, detail: String?, textAccepted: Boolean = false, actionAttempted: Boolean? = null): String {
        // Only this native matching failure supplies a complete, already masked sentence.
        if (code == "targetMatchRefused" && !textAccepted && actionAttempted == false && detail != null) return detail
        if (textAccepted) {
            // l10n:keep agent input receipt
            if (code == "treeCleanupPending") return "The input box has accepted the text request, but tree connection cleanup is unconfirmed. Cleanup will be retried automatically the next time the background screen is read; do not automatically repeat input or submit."
            val after = when (code) {
                // l10n:keep agent input receipt
                "textTargetChanged", "preparedFocusChanged" -> "The input field or focus then changes"
                // l10n:keep agent input receipt
                "textReadbackMismatch" -> "Readback does not match expected"
                // l10n:keep agent input receipt
                "textSearchChanged" -> "The input box is no longer a search box; keyboard submission was not initiated"
                "textSubmitUnconfirmed" -> "Tried keyboard submission in the original input box, but the system did not confirm it" // l10n:keep agent input receipt
                // l10n:keep agent input receipt
                "deadlineReached" -> "The deadline was reached before further operations"
                // l10n:keep agent input receipt
                else -> "Follow-up verification or submission was not confirmed"
            }
            // No text/readback is included, and an accepted request is not a verified write.
            // l10n:keep agent input receipt
            return "The input box accepted the text request, but $after. Please observe again first; do not automatically repeat input or submission."
        }
        if (actionAttempted == true && code in setOf("staleSnapshot", "foregroundChanged", "targetMatchRefused", "inputNotDispatched"))
            return of("inputRejected")
        if (code == "deadlineReached") {
            // Focus alone can have happened even when SET_TEXT was never accepted.
            // l10n:keep agent action receipt
            return if (actionAttempted != false) "The deadline has been reached and further operations have stopped; earlier operations may have had partial effects—check first and do not retry automatically."
                // l10n:keep agent action receipt
                else "The deadline has been reached; this step has not started executing."
        }
        return withDetail(of(code), detail)
    }

    fun withDetail(reason: String, detail: String?): String = reason + detail?.let { "($it)" }.orEmpty()

    fun of(code: String?): String = when (code) {
        // l10n:keep agent resource protocol
        "scopeUnsupported" -> "The selected backend service does not support task resource ownership; update and reconnect explicitly. No new resource request was sent."
        // l10n:keep agent resource protocol
        "scopeBusy", "scopeCapacity" -> "Background resources are in use or being cleaned up; wait for the original task to finish before starting"
        // l10n:keep agent resource protocol
        "scopeModeMismatch" -> "The background service is still using the original compatibility mode; clear and close the channel first, then explicitly reconnect"
        // l10n:keep agent resource protocol
        "scopeIdentityUnavailable" -> "Background reply ownership is unconfirmed; keep the original task and try to clean up; do not resend the action"
        // l10n:keep agent background protocol
        "viewportUnsupported" -> "The current privileged side does not support landscape viewport; update or reconnect and try again; the app was not opened"
        // l10n:keep agent background protocol
        "viewportConflict" -> "The current background screen's viewport differs from the new settings; please end or return the background screen first, then create a new one; the current viewport was not changed."
        null -> ""
        // l10n:keep privileged protocol
        "identityChanged" -> "The privileged channel identity has changed; please restart the task"
        // l10n:keep privileged protocol
        "permissionRequired", "channelDisabled" -> "Do Not Disturb is not enabled or authorization was revoked"
        // l10n:keep privileged protocol
        "systemOperationDenied" -> "The system rejected the background screen operation"
        // l10n:keep privileged protocol
        "launchDenied" -> "The system refused to launch this app on the background screen"
        // l10n:keep privileged protocol
        "launchCancelled" -> "Background screen app launch request was canceled; not retried automatically"
        // l10n:keep privileged protocol
        "notLaunchable" -> "This app has no launchable interface"
        // l10n:keep privileged protocol
        "launchUnconfirmed" -> "Requested to open on the background screen, but no app UI appeared on the background screen within 4 seconds; you can re-read the background screen to confirm, or open it again"
        // l10n:keep privileged protocol
        "displayUnsupported" -> "This system does not support the required independent-focus virtual screen; the main screen was not used instead"
        // l10n:keep privileged protocol
        "taskScreenRetained" -> "The background screen has been retained and not released; the user can take over on the main screen."
        // l10n:keep privileged protocol
        "displayReleaseFailed" -> "Did not receive full acknowledgement of background screen resource release"
        // l10n:keep privileged protocol
        "displayMissing" -> "This task has no background screen yet; start the target app first"
        // l10n:keep privileged protocol
        "displayTargetChanged" -> "The background-screen foreground task doesn't belong to the target app; operation not continued"
        // l10n:keep agent target identity
        "targetIdentityUnsupported" -> "The current backend service does not support target app identity verification; update and reconnect. No new launch request was dispatched."
        // l10n:keep agent target identity
        "targetIdentityChanged" -> "The target app's identity has changed; further operations have stopped. Reopen the app or end the task first; don't automatically repeat the previous input or actions"
        // l10n:keep agent target identity
        "targetIdentityUnavailable" -> Could not confirm the target app's identity, so subsequent actions have stopped. Reopen the app or end the task first; check whether the previous action completed, and do not retry automatically.
        // l10n:keep agent target identity
        "foregroundChanged" -> The app on the background screen has changed; nothing was executed this time. Please reread the background screen first and operate according to the new interface
        // l10n:keep agent target identity
        "targetLeftDisplay" -> "The app left the background screen and is now on the main screen (it may already have been running on the main screen, or it may not support running on the background screen). You can switch to operating on the main screen, or ask the user to close this app on the main screen and then open it again"
        // l10n:keep privileged protocol
        "secureWindow" -> "This page is protected (payment or password); please hand it back to the user to complete on the main screen"
        // l10n:keep privileged protocol
        "frameNotReady" -> "The screen is not ready yet; later, only read the screen again and do not replay the previous action"
        // l10n:keep privileged protocol
        "staleSnapshot" -> "The background screen snapshot has expired; please observe again before operating"
        // l10n:keep native target receipt
        "targetMatchRefused" -> "The target has changed; nothing was executed this time. Look at the new screen and choose again."
        // l10n:keep native target receipt
        "dispatchTargetRecheck" -> "The current target requires re-verifying the existing authorization; this time it was not executed."
        // l10n:keep native target receipt
        "dispatchTargetUnverified" -> "The background channel did not return a target verification result, so this action cannot be confirmed; please update and reconnect, then observe. Do not automatically repeat the action."
        // l10n:keep privileged protocol
        "elementMissing" -> "This element is no longer on the current background screen interface"
        // l10n:keep privileged protocol
        "textUnsupported" -> "This input field does not support writing text directly"
        // l10n:keep privileged protocol
        "textConnectionUnavailable" -> "Text input service is unavailable on the background screen"
        // l10n:keep privileged protocol
        "treeCleanupPending" -> "Cleanup of the background screen tree connection was not confirmed; cleanup will be retried automatically the next time the background screen is read; do not automatically repeat the previous action."
        // l10n:keep privileged protocol
        "preparedFocusChanged" -> "Focus has changed; no further input or submission was made; check the new screen."
        // l10n:keep privileged protocol
        "textFocusMissing" -> "There is no focused input field on the background screen"
        // l10n:keep privileged protocol
        "textTargetChanged" -> "The background screen input box or focus has changed; input was not continued"
        // l10n:keep privileged protocol
        "textSearchChanged" -> "The background screen input field is no longer a search box; nothing was entered or submitted. Observe again and confirm submission"
        // l10n:keep privileged protocol
        "textRequiresManual" -> "This input field requires manual user input"
        // l10n:keep privileged protocol
        "textReadbackMismatch" -> "Text was submitted, but the input box content does not match expectations"
        // l10n:keep privileged protocol
        "inputApiUnavailable" -> "This system has no available background-screen input interface; tapping or input is not possible"
        // l10n:keep privileged protocol
        "inputRejected" -> "Could not confirm the background-screen input result; the action may have been sent. Observe again and do not repeat the action."
        // l10n:keep agent screen result
        "inputNotDispatched" -> "No background-screen input was sent; you can reselect based on the new screen and retry"
        // l10n:keep agent screen result
        "targetChanged" -> "The background screen target has changed; no further operation was performed. Re-select based on the new screen."
        // l10n:keep agent screen result
        "targetUnavailable" -> "Currently unable to read the background screen target; read the screen again before operating"
        // l10n:keep privileged protocol
        "screenshotFailed" -> "Failed to get the background screen image; you may observe again. Do not replay actions already dispatched."
        // l10n:keep privileged protocol
        "treeUnavailable" -> "Failed to read the background screen control tree; observe again"
        // l10n:keep privileged protocol
        "locked" -> "Device locked; background screen operations stopped"
        // l10n:keep privileged protocol
        "invalidArguments" -> "Invalid background screen action parameters"
        // l10n:keep privileged protocol
        "cancelled" -> "Background-screen operation stopped; dispatching an action doesn't mean it was undone"
        // l10n:keep agent action receipt
        "deadlineReached" -> "Deadline reached; further operations stopped"
        // l10n:keep privileged protocol
        "timeout" -> "The background-screen operation timed out; a dispatched action does not mean it was undone"
        // l10n:keep privileged protocol
        else -> "Do Not Disturb mode is temporarily unavailable; check authorization, service, and device support."
    }
}

/** Length-prefixed frames for the adb stream transport. Pure java.io, JVM-testable. */
object Frames {
    const val MAX = 8 * 1024 * 1024

    /** Written once before the first frame so the reader can skip leading shell/stderr noise. */
    val MAGIC = byteArrayOf('D'.code.toByte(), 'S'.code.toByte(), 'H'.code.toByte(), 'V'.code.toByte())

    /** Reads and discards input until [MAGIC] is matched; false at end of stream. */
    fun syncToMagic(input: InputStream): Boolean {
        var matched = 0
        while (matched < MAGIC.size) {
            val b = input.read()
            if (b < 0) return false
            matched = if (b.toByte() == MAGIC[matched]) matched + 1
            else if (b.toByte() == MAGIC[0]) 1 else 0
        }
        return true
    }

    fun write(out: OutputStream, payload: ByteArray) {
        require(payload.size <= MAX) { "frame too large" }
        val n = payload.size
        out.write(byteArrayOf((n ushr 24).toByte(), (n ushr 16).toByte(), (n ushr 8).toByte(), n.toByte()))
        out.write(payload)
        out.flush()
    }

    /** Blocks for a full frame; null at clean end of stream. */
    fun read(input: InputStream): ByteArray? {
        val header = readFully(input, 4) ?: return null
        val n = ((header[0].toInt() and 0xff) shl 24) or ((header[1].toInt() and 0xff) shl 16) or
            ((header[2].toInt() and 0xff) shl 8) or (header[3].toInt() and 0xff)
        if (n < 0 || n > MAX) throw java.io.IOException("bad frame length $n")
        return readFully(input, n) ?: throw java.io.IOException("truncated frame")
    }

    private fun readFully(input: InputStream, n: Int): ByteArray? {
        val buf = ByteArray(n)
        var off = 0
        while (off < n) {
            val r = input.read(buf, off, n - off)
            if (r < 0) return if (off == 0) null else throw java.io.IOException("truncated")
            off += r
        }
        return buf
    }
}

/** Bundle ↔ bytes via Parcel (Android only). Requests/responses hold primitives, String[] and byte[]. */
object Bundles {
    fun marshal(bundle: Bundle): ByteArray {
        val parcel = Parcel.obtain()
        try {
            parcel.writeBundle(bundle)
            return parcel.marshall()
        } finally {
            parcel.recycle()
        }
    }

    fun unmarshal(bytes: ByteArray): Bundle {
        val parcel = Parcel.obtain()
        try {
            parcel.unmarshall(bytes, 0, bytes.size)
            parcel.setDataPosition(0)
            return parcel.readBundle(Bundles::class.java.classLoader) ?: Bundle()
        } finally {
            parcel.recycle()
        }
    }
}
