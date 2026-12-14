package io.github.ccch1mneyyy.dsh_app.phone.background

import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized

@RunWith(Parameterized::class)
class BackgroundCompactCompletenessTest(
    private val complete: Boolean?,
    private val nativeOverflow: Int?,
    private val expected: String,
) {
    @Test fun compactOutputSeparatesScanEvidenceFromKnownSerializationOmissions() {
        val elements = listOf(
            Element(1, "Button", "Keep A", Region.MIDDLE),
            Element(2, "Text", "Keep B", Region.MIDDLE),
        )
        // Omitted argument models absent metadata without a test-only sentinel.
        val text = if (nativeOverflow == null) {
            BackgroundTree.render("b1", "Demo", true, false, elements,
                background = true, poorTree = false, detailed = false, treeComplete = complete)
        } else {
            BackgroundTree.render("b1", "Demo", true, false, elements,
                background = true, poorTree = false, overflow = nativeOverflow,
                detailed = false, treeComplete = complete)
        }
        assertTrue(text, text.endsWith(expected))
        assertTrue(text.contains("[1] Button KeepA"))
        assertTrue(text.contains("[2] Text KeepB"))
    }

    @Test fun detailedOutputCarriesTheSameScanAndOmissionEvidenceForPrelaunch() {
        val elements = (1..5).map { id ->
            Element(id, "Button", "Item $id", Region.MIDDLE,
                bounds = ElementBounds(0, id * 10, 100, id * 10 + 10))
        }
        val text = BackgroundTree.render("b2", "Maps", true, false, elements,
            background = true, poorTree = false, overflow = nativeOverflow,
            detailed = true, treeComplete = complete)
        assertTrue(text, text.lineSequence().any { it == expected })
        assertTrue(text.contains("[1] Button Item 1 @[0,10,100,20]"))
        assertTrue(text.contains("[5] Button Item 5 @[0,50,100,60]"))
        if (nativeOverflow != null && nativeOverflow > 0) {
            assertTrue(text.contains("Another $nativeOverflow items among the elements read this time are not listed"))
        }
        if (complete == false) assertTrue(text.contains("Number of unread nodes is unknown"))
    }

    companion object {
        @JvmStatic @Parameterized.Parameters(name = "scan={0}, nativeOverflow={1}")
        fun cases(): List<Array<Any?>> = listOf(
            arrayOf<Any?>(true, null, "(Tree scan complete; number of omitted read elements unknown)"),
            arrayOf<Any?>(true, 0, "(Tree scan complete; all read elements are listed)"),
            arrayOf<Any?>(true, 3, "(Tree scan complete; 3 additional read elements not listed)"),
            arrayOf<Any?>(false, null, "(Tree scan incomplete; number of omitted read elements unknown)"),
            arrayOf<Any?>(false, 0, "(Tree scan incomplete; all read elements are listed)"),
            arrayOf<Any?>(false, 3, "(Tree scan incomplete; 3 additional read elements are not listed)"),
            arrayOf<Any?>(null, null, "(Tree scan unknown; number of omitted read elements unknown)"),
            arrayOf<Any?>(null, 0, "(Tree scan unknown; all read elements are listed)"),
            arrayOf<Any?>(null, 3, "(Tree scan unknown; 3 additional read elements not listed)"),
        )
    }
}
