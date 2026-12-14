package io.github.ccch1mneyyy.dsh_app.phone.runtime

import io.github.ccch1mneyyy.dsh_app.phone.ScreenSnapshot
import io.github.ccch1mneyyy.dsh_app.phone.a11y.*
import org.junit.Assert.*
import org.junit.Test

class LocalDismissCandidatesTest {
    private val bounds = Box(0, 0, 400, 800)
    private fun button(label: String, y: Int = 10, viewId: String? = null, description: String? = null,
                       clickable: Boolean = true, checkable: Boolean = false, role: String? = null,
                       editable: Boolean = false, password: Boolean = false, enabled: Boolean = true) = UiNode(
        text = label, className = "android.widget.Button", bounds = Box(10, y, 200, y + 30),
        clickable = clickable, checkable = checkable, roleHint = role, editable = editable,
        password = password, desc = description, viewId = viewId, enabled = enabled)

    private fun frame(vararg nodes: UiNode, secure: Boolean = false, secret: Boolean = false,
                      secondWindow: UiNode? = null): RuntimeFrame {
        val windows = listOfNotNull(UiWindow(1, WindowKind.APP, "example.app", null, bounds,
            UiNode(bounds = bounds, children = nodes.toList())), secondWindow?.let {
            UiWindow(2, WindowKind.APP, "example.app", null, bounds, it)
        })
        val formatted = ScreenFormat.format(ScreenInput("s1", "Example", "example.app", 400, 800, false, windows))
        return RuntimeFrame(ScreenSnapshot("s1", formatted.text, "Example", "example.app", secure = secure),
            formatted, emptyList(), true, hasSecretFields = secret)
    }

    @Test fun onlyTheEightCompleteLiteralNamesMatch() {
        for (label in listOf("Skip", "Not now", "Got it", "Don't upgrade yet", "Skip", "Not now", "Got it", "Remind me later")) {
            val current = frame(button(label))
            assertEquals(label, current.formatted.elements.single().label)
            assertSame(current.formatted.elements.single(), LocalDismissCandidates.find(current))
        }
        for (label in listOf("Skip ad", "I understand and agree", "Don't skip", "skip", "SKIP", "OK", "Close", "Cancel", "Maybe later.")) {
            assertNull(label, LocalDismissCandidates.find(frame(button(label))))
        }
    }

    @Test fun textInputsListsAndCheckableControlsAreNotDismissalButtons() {
        assertNull(LocalDismissCandidates.find(frame(button("Skip", clickable = false))))
        assertNull(LocalDismissCandidates.find(frame(button("Skip", editable = true, description = "Skip"))))
        assertNull(LocalDismissCandidates.find(frame(button("Skip", checkable = true))))
        assertNull(LocalDismissCandidates.find(frame(UiNode(bounds = bounds, desc = "Skip", clickable = true,
            scrollable = true, children = listOf(button("ordinary"))))))
        for (role in listOf("switch", "checkbox", "radio"))
            assertNull(role, LocalDismissCandidates.find(frame(button("Skip", role = role))))
    }

    @Test fun sameOrDifferentDismissalNamesCannotChooseTheFirstMatch() {
        assertNull(LocalDismissCandidates.find(frame(button("Skip"), button("Skip", 100))))
        assertNull(LocalDismissCandidates.find(frame(button("Skip"), button("Got it", 100))))
        assertNull(LocalDismissCandidates.find(frame(button("Skip"), secondWindow = button("Skip", 100))))
    }

    @Test fun unrelatedPageTextDoesNotCreateAnotherActionCandidate() {
        val current = frame(button("Skip"), button("Regular content", 100), button("Skip", 200, clickable = false))
        assertEquals(1, LocalDismissCandidates.find(current)?.id)
    }

    @Test fun anIncompleteCaptureCannotProveTheDisplayedCandidateIsUnique() {
        val complete = frame(button("Skip"))
        assertNotNull(LocalDismissCandidates.find(complete))
        assertNull(LocalDismissCandidates.find(complete.copy(complete = false)))
    }

    @Test fun aClippedFormatCannotProveTheDisplayedCandidateIsUnique() {
        val current = frame(button("Skip"), *List(100) { index ->
            button("Detail $index " + "x".repeat(55), 100 + index * 4)
        }.toTypedArray(), button("Got it", 600))
        assertTrue(current.complete)
        assertTrue(current.formatted.hidden > 0)
        assertEquals("Skip", current.formatted.elements.first().label)
        assertNull(LocalDismissCandidates.find(current))
    }

    @Test fun disabledControlsCannotEndTheWaitBeforeTheyBecomeAvailable() {
        val disabled = frame(button("Skip", enabled = false))
        assertTrue(disabled.snapshot.text.contains("Unavailable"))
        assertFalse(disabled.formatted.elements.single().enabled)
        assertNull(LocalDismissCandidates.find(disabled))
        assertNotNull(LocalDismissCandidates.find(frame(button("Skip"))))
    }

    @Test fun sensitiveViewIdsAndDescriptionsNeverReceiveAnAutomaticTap() {
        for (id in listOf("example.app:id/btn_authorize", "example.app:id/payButton", "example.app:id/et_pwd"))
            assertNull(id, LocalDismissCandidates.find(frame(button("Got it", viewId = id))))
        for (description in listOf("Agree", "Pay", "verification code"))
            assertNull(description, LocalDismissCandidates.find(frame(button("Skip", description = description))))
        assertNotNull(LocalDismissCandidates.find(frame(button("Skip", viewId = "example.app:id/buyer_hint"))))
    }

    @Test fun descriptionClippingCannotHideTheNativeSensitiveVerdict() {
        val current = frame(button("Skip", description = "x".repeat(1000) + " Pay"))
        val element = current.formatted.elements.single()
        assertFalse(element.description.orEmpty().contains("Pay"))
        assertFalse(element.nativeDismissAllowed)
        assertNull(element.sensitiveWord)
        assertNull(LocalDismissCandidates.find(current))
    }

    @Test fun aSecretOrProtectedCaptureCannotYieldADismissal() {
        assertNull(LocalDismissCandidates.find(frame(button("Skip"), secure = true)))
        val hidden = frame(button("Skip")).let { it.copy(snapshot = it.snapshot.copy(hidden = true)) }
        assertNull(LocalDismissCandidates.find(hidden))
        assertNull(LocalDismissCandidates.find(frame(button("Skip"), secret = true)))
        assertNull(LocalDismissCandidates.find(frame(button("Skip", password = true))))
    }

    @Test fun sensitiveMergedContentIsNotHiddenByAShortButtonName() {
        val node = UiNode(text = "Skip", className = "android.widget.Button", clickable = true, bounds = bounds,
            children = listOf(UiNode(scrollable = true, bounds = Box(10, 20, 200, 100),
                children = listOf(UiNode(text = "Agree", bounds = Box(10, 20, 200, 50))))))
        val current = frame(node)
        assertEquals("Skip", current.formatted.elements.first().label)
        assertNull(LocalDismissCandidates.find(current))
    }
}
