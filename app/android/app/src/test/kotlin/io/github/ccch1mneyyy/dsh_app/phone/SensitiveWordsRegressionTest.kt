package io.github.ccch1mneyyy.dsh_app.phone

import org.junit.Assert.*
import org.junit.Test

class SensitiveWordsRegressionTest {
    @Test fun englishActionsMatchWholeWordsAndPhrasesWithoutAResourceId() {
        for (label in listOf("Send", "DELETE", "Buy now", "Submit", "Pay", "Publish", "Sign out", "Log out", "Place order")) {
            assertNotNull(label, SensitiveWords.confirmHit(label, null))
        }
        assertEquals("Send", SensitiveWords.confirmHit("Send", null))
        assertEquals("send", SensitiveWords.confirmHit("", "example.app:id/btnSend"))
    }

    @Test fun ordinaryProseAndEmbeddedWordFragmentsDoNotBecomeActions() {
        for (label in listOf("Buyer guide", "Paymentology", "Resend history", "Calling hours",
            "Recent sent history", "View payment details", "Your call history", "Open post history",
            "A guide showing how to buy supplies from local shops")) {
            assertNull(label, SensitiveWords.confirmHit(label, null))
        }
        assertNotNull(SensitiveWords.confirmHit("Delete all saved messages permanently", null))
    }

    @Test fun navigationAndReceivingControlsOverrideAmbiguousResourceIds() {
        for ((label, id) in listOf(
            "Alipay" to "pay_button", "Purchase history" to "purchase_button", "Order history" to "checkout_button",
            "Send verification code" to "btnSend", "Get verification code" to "btn_send", "Clear search history" to "btnDelete",
            "Search history" to "delete_button", "Delete search history" to "btnDelete",
            "Claim red packet" to "send_hongbao", "Open red packet" to "send_redpacket",
        )) {
            assertNull(label, SensitiveWords.confirmHit(label, "example.app:id/$id"))
        }
        for (label in listOf("Agree and continue", "Clear search", "Agree and continue", "Receive red packet")) {
            assertNull(label, SensitiveWords.confirmHit(label, null))
        }
        for (id in listOf("cb_agree", "clear_button", "receiveRedpacket", "openHongbao")) {
            assertNull(id, SensitiveWords.confirmHit("", "example.app:id/$id"))
        }
    }

    @Test fun outgoingActionsStillMatchAtEitherLabelEdge() {
        for (label in listOf("Pay now", "Send", "Confirm delete", "Submit order", "Transfer", "Send red packet", "Put money in red envelope",
            "Confirm sending red envelope", "Send red packet", "Alipay payment", "Delete search history and sign out")) {
            assertNotNull(label, SensitiveWords.confirmHit(label, null))
        }
        assertEquals("Delete", SensitiveWords.confirmHit("Delete photo", "example.app:id/iv_delete"))
        for (id in listOf("btnSend", "btnDelete", "payButton", "sendRedpacket", "send_hongbao")) {
            assertNotNull(id, SensitiveWords.confirmHit("", "example.app:id/$id"))
        }
    }

    @Test fun pricesCountsAndArrowsDoNotHideTheActionWord() {
        for ((label, word) in listOf(
            "Confirm payment ¥23.50" to "Pay", "Buy now ¥99.00" to "Buy", "Pay now (¥12)" to "Pay",
            "¥23.50 Confirm payment" to "Pay", "Send (3)" to "Send", "Go to pay >" to "Pay", "Confirm transfer 100 yuan" to "Transfer",
            "Place order \$12.99" to "place order",
        )) {
            assertEquals(label, word, SensitiveWords.confirmHit(label, null))
        }
        assertNull(SensitiveWords.confirmHit("Claim red envelope >", null))
        assertNull(SensitiveWords.confirmHit("Recent sent records 12", null))
    }

    @Test fun moneyAndDeletionWordsInsideShortControlsStillAsk() {
        for ((label, word) in listOf(
            "Confirm delete photo" to "Delete", "Permanently delete photo" to "Delete", "Confirm payment ¥10.00" to "Pay", "Clear all" to "Clear",
            "Clear cart" to "Clear", "Confirm payment of \$10" to "payment", "Clear all data" to "clear all",
        )) {
            assertEquals(label, word, SensitiveWords.confirmHit(label, null))
        }
        for (label in listOf("View payment details", "My purchase history", "Clear search")) {
            assertNull(label, SensitiveWords.confirmHit(label, null))
        }
        // An icon-only deletion control asks even under the common search-clear id.
        assertEquals("delete", SensitiveWords.confirmHit("", "example.app:id/iv_delete"))
    }

    @Test fun sharedSecretHintsKeepOtpCompatibilityWithoutHotpotFalsePositives() {
        for (hint in listOf("Verification code", "Passcode", "OTP", "Enter otp code", "One-time code", "Verification code", "Check code")) {
            assertNotNull(hint, SensitiveWords.secretHit(hint, null, null))
        }
        assertNotNull(SensitiveWords.secretHit(null, "Security passcode", null))
        assertNotNull(SensitiveWords.secretHit(null, null, "example.app:id/smsCode"))
        assertNotNull(SensitiveWords.secretHit(null, null, "example.app:id/otp"))
        for (hint in listOf("hotpot search", "Hotpot", "Search", "order number")) {
            assertNull(hint, SensitiveWords.secretHit(hint, null, null))
        }
        assertNull(SensitiveWords.secretHit(null, null, "example.app:id/hotpotSearch"))
    }

    @Test fun automaticTapsKeepTheBroadRulesWithoutChangingExplicitActionConfirmation() {
        for (label in listOf("Agree", "Clear search history", "Claim red packet", "Alipay", "View payment details", "Your call history")) {
            assertNull(label, SensitiveWords.confirmHit(label, null))
            assertTrue(label, SensitiveWords.autoTapBlocked(label, null))
        }
        for (id in listOf("cb_agree", "btnClear", "receiveRedpacket")) {
            assertNull(id, SensitiveWords.confirmHit("", "example.app:id/$id"))
            assertTrue(id, SensitiveWords.autoTapBlocked("", "example.app:id/$id"))
        }
        for (label in listOf("Send", "Pay", "Authorize", "Confirm delete")) {
            assertNotNull(label, SensitiveWords.confirmHit(label, null))
            assertTrue(label, SensitiveWords.autoTapBlocked(label, null))
        }
        for (label in listOf("Skip", "Skip", "Not now", "A guide showing how to buy supplies from local shops"))
            assertFalse(label, SensitiveWords.autoTapBlocked(label, null))
    }
}
