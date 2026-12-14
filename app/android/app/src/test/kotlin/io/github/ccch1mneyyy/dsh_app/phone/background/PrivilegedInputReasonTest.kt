package io.github.ccch1mneyyy.dsh_app.phone.background

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PrivilegedInputReasonTest {

    @Test fun aNativeScrollPreflightCodeIdentifiesZeroWritesEvenWithoutTheOptionalAttemptBit() {
        assertTrue(BackgroundRuntime.stoppedBeforeWrite("inputNotDispatched", null, null))
        assertTrue(BackgroundRuntime.stoppedBeforeWrite("deadlineReached", false, null))
        assertFalse(BackgroundRuntime.stoppedBeforeWrite("inputNotDispatched", true, null))
        assertFalse(BackgroundRuntime.stoppedBeforeWrite("inputNotDispatched", null, true))
        assertFalse(BackgroundRuntime.stoppedBeforeWrite("inputRejected", null, null))
        assertFalse(BackgroundRuntime.stoppedBeforeWrite("deadlineReached", null, null))
    }
    @Test fun positiveReceiptsTakePrecedenceOverPreflightErrors() {
        for (code in listOf("inputNotDispatched", "staleSnapshot", "foregroundChanged", "targetMatchRefused")) {
            assertFalse(BackgroundRuntime.stoppedBeforeWrite(code, true, false))
            assertFalse(BackgroundRuntime.stoppedBeforeWrite(code, false, true))
            org.junit.Assert.assertEquals(Reasons.of("inputRejected"), Reasons.of(code, "detail", actionAttempted = true))
            assertTrue(Reasons.of(code, null, textAccepted = true, actionAttempted = false).contains("Text request accepted"))
        }
        assertTrue(BackgroundRuntime.stoppedBeforeWrite("staleSnapshot", null, null))
        assertFalse(BackgroundRuntime.stoppedBeforeWrite("foregroundChanged", null, null))
        assertFalse(BackgroundRuntime.stoppedBeforeWrite("targetMatchRefused", null, null))
    }

    @Test fun refusalBeforeDispatchExplicitlyAllowsAnotherAttempt() {
        val reason = Reasons.of("inputNotDispatched")
        assertTrue(reason, reason.contains("Not sent"))
        assertTrue(reason, reason.contains("Retry"))
        assertFalse(reason, reason.contains("Possibly"))
    }

    @Test fun nativeTargetFailuresDescribeTheTargetInsteadOfAnUnavailableService() {
        for (code in listOf("targetChanged", "targetUnavailable")) {
            val reason = Reasons.of(code)
            assertTrue(reason, reason.contains("Target"))
            assertTrue(reason, reason.contains("Again"))
            assertFalse(reason, reason.contains("Do Not Disturb mode is currently unavailable"))
        }
    }

    // InputManager answers false for a dispatch timeout too, after the event may have landed (#288).
    @Test fun anUnconfirmedInputIsNotCalledRejected() {
        val reason = Reasons.of("inputRejected")
        assertFalse(reason, reason.contains("Reject"))
        assertTrue(reason, reason.contains("May have been sent"))
        assertTrue(reason, reason.contains("Don't repeat"))
    }

    @Test fun acceptedTextThenChangedTargetDoesNotClaimThatNoInputHappened() {
        for (code in listOf("textTargetChanged", "preparedFocusChanged")) {
            val reason = Reasons.of(code, null, textAccepted = true)
            assertTrue(reason, reason.contains("Text request accepted"))
            assertTrue(reason, reason.contains("Focus changed"))
            assertTrue(reason, reason.contains("Do not automatically re-enter or submit"))
            assertFalse(reason, reason.contains("No further input"))
            assertFalse(reason, reason.contains("No further input"))
        }
    }

    @Test fun changedPreparedFocusBeforeTheWriteExplicitlyRefusesInput() {
        val reason = Reasons.of("preparedFocusChanged", null, textAccepted = false)
        assertTrue(reason, reason.contains("Focus changed"))
        assertTrue(reason, reason.contains("Did not continue typing or submit"))
        assertFalse(reason, reason.contains("Text request accepted"))
        assertFalse(reason, reason.contains("Possibly"))
    }

    @Test fun acceptedTextKeepsUnverifiedStatusForReadbackCancellationAndSubmitFailure() {
        for (code in listOf("textReadbackMismatch", "cancelled", "inputRejected", "deviceUnavailable", null)) {
            val reason = Reasons.of(code, null, textAccepted = true)
            assertTrue(reason, reason.contains("Text request accepted"))
            assertTrue(reason, reason.contains("Do not auto-repeat"))
            assertFalse(reason, reason.contains("Succeeded"))
        }
        assertTrue(Reasons.of("textReadbackMismatch", null, true).contains("Readback does not match expected"))
    }

    @Test fun identityFailurePreservesAcceptedTextWithoutReplayingOrClaimingSuccess() {
        for (code in listOf("targetIdentityChanged", "targetIdentityUnavailable", "foregroundChanged")) {
            val accepted = Reasons.of(code, null, textAccepted = true)
            assertTrue(accepted.contains("Text request accepted"))
            assertTrue(accepted.contains("Do not auto-repeat"))
            assertFalse(accepted.contains("Succeeded"))
            val unknown = Reasons.of(code)
            assertFalse(unknown.contains("Not executed"))
            assertFalse(unknown.contains("Closed"))
        }
    }

    @Test fun absentAcceptanceKeepsExistingFailureAndDetailSemantics() {
        val expected = mapOf(
            "textTargetChanged" to "Background screen input field or focus has changed; no further input (detail)",
            "textUnsupported" to "This input box does not support writing text directly (detail)",
            "deviceUnavailable" to "Do Not Disturb mode is temporarily unavailable; please check authorization, service, and device support (detail)",
            null to "(detail)",
        )
        for ((code, message) in expected) {
            org.junit.Assert.assertEquals(message, Reasons.of(code, "detail", textAccepted = false))
            assertFalse(Reasons.of(code, null, false).contains("Text request accepted"))
        }
    }

    @Test fun cleanupPendingAfterAcceptedTextNamesCleanupAndDoesNotInviteAnotherWrite() {
        val reason = Reasons.of("treeCleanupPending", "private detail", textAccepted = true)
        assertTrue(reason, reason.contains("Text request accepted"))
        assertTrue(reason, reason.contains("Tree connection cleanup unconfirmed"))
        assertTrue(reason, reason.contains("Auto-retry cleanup"))
        assertTrue(reason, reason.contains("Do not automatically re-enter or submit"))
        assertFalse(reason, reason.contains("private detail"))
        assertFalse(reason, reason.contains("Please observe again first"))
    }

    @Test fun cleanupPendingWithoutAcceptanceDoesNotClaimTheActionWasUnexecuted() {
        val reason = Reasons.of("treeCleanupPending")
        assertTrue(reason, reason.contains("Auto-retry cleanup"))
        assertFalse(reason, reason.contains("Accepted"))
        assertFalse(reason, reason.contains("Not executed"))
    }

    // The generic message hides which step failed; a report can only name it through the detail (#342).
    @Test fun aGenericFailureNamesTheStepWhenItIsKnown() {
        assertTrue(Reasons.of("deviceUnavailable", "adb closed").endsWith("(adb closed)"))
        assertFalse(Reasons.of("deviceUnavailable", null).contains("("))
        assertTrue(Reasons.withDetail("gate", "adb closed").endsWith("(adb closed)"))
    }

    @Test fun anExactDeadlineReceiptCanDistinguishNoAttemptFromPriorFocus() {
        val before = Reasons.of("deadlineReached", null, actionAttempted = false)
        assertTrue(before, before.contains("Not started yet"))
        for (attempted in listOf(true, null)) {
            val partial = Reasons.of("deadlineReached", null, actionAttempted = attempted)
            assertTrue(partial, partial.contains("Partial effect"))
            assertFalse(partial, partial.contains("Not started yet"))
            assertFalse(partial, partial.contains("Text request accepted"))
        }
    }

    @Test fun expiryBeforeSubmitPreservesTheAcceptedWriteWithoutClaimingSuccess() {
        val result = Reasons.of("deadlineReached", "private detail", textAccepted = true, actionAttempted = true)
        assertTrue(result, result.contains("Text request accepted"))
        assertTrue(result, result.contains("Deadline"))
        assertTrue(result, result.contains("Do not automatically re-enter or submit"))
        assertFalse(result, result.contains("Not started yet"))
        assertFalse(result, result.contains("Succeeded"))
        assertFalse(result, result.contains("private detail"))
    }
}
