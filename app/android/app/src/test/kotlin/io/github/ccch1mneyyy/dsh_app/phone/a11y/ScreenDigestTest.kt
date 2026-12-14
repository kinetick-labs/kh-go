package io.github.ccch1mneyyy.dsh_app.phone.a11y

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ScreenDigestTest {
    private fun screen(vararg labels: String, id: String = "s7", pkg: String = "example.app", windowId: Int = 1): FormattedScreen {
        val frame = Box(0, 0, 400, 800)
        val nodes = labels.mapIndexed { i, text ->
            UiNode(className = "android.widget.Button", text = text, bounds = Box(0, 100 + i * 60, 400, 150 + i * 60), clickable = true)
        }
        val window = UiWindow(windowId, WindowKind.APP, pkg, "Example", frame, UiNode(bounds = frame, children = nodes))
        return ScreenFormat.format(ScreenInput(id, "Example", pkg, 400, 800, false, listOf(window)))
    }

    private fun digest(previousId: String?, previous: FormattedScreen?, currentId: String, current: FormattedScreen) =
        ScreenDigest.text(previousId, previous, currentId, current)

    @Test fun noPreviousScreenSendsEverything() {
        val now = screen("A", "B")
        assertEquals(now.text, digest(null, null, "s8", now))
    }

    @Test fun anIdenticalScreenCollapsesToOneLine() {
        val before = screen("A", "B")
        val after = screen("A", "B", id = "s8")
        val text = digest("s7", before, "s8", after)
        assertTrue(text, text.contains("(Same as s7, numbering unchanged)"))
        assertFalse(text, text.contains("[1]"))
        assertTrue(text, text.contains("Screen s8"))
    }

    @Test fun onlyChangedLinesComeBackWhenTheIdsStillLineUp() {
        val before = screen("A", "B", "C", "D")
        val after = screen("A", "B2", "C", "D", id = "s8")
        val text = ScreenDigest.text("s7", before, "s8", after, observationChanged = true)
        assertTrue(text, text.contains("B2"))
        assertFalse(text, text.contains("A"))
        assertTrue(text, text.contains("(Change summary: the other 3 items are the same as s7; numbering unchanged)"))
    }

    @Test fun aDifferentElementCountSendsTheWholeScreen() {
        val before = screen("A", "B")
        val after = screen("A", "B", "C", id = "s8")
        assertEquals(after.text, digest("s7", before, "s8", after))
    }

    @Test fun whenMostLinesChangedTheWholeScreenIsCheaperToRead() {
        val before = screen("A", "B", "C")
        val after = screen("A2", "B2", "C2", id = "s8")
        assertEquals(after.text, digest("s7", before, "s8", after))
    }

    @Test fun emptyScreensNeverClaimToMatch() {
        val after = screen(id = "s8")
        for (before in listOf(screen(), screen("A"))) {
            val text = digest("s7", before, "s8", after)
            assertEquals(after.text, text)
            assertTrue(text.contains("No readable elements"))
            assertFalse(text.contains("Same, numbering unchanged"))
        }
    }

    @Test fun differentAppsOrWindowsSendEverything() {
        val before = screen("A", "B")
        for (after in listOf(screen("A", "B", id = "s8", pkg = "another.app"), screen("A", "B", id = "s8", windowId = 2))) {
            assertEquals(after.text, digest("s7", before, "s8", after))
        }
    }

    @Test fun bracketedNumbersInLabelsCannotOverflowElementIds() {
        val label = "Stable [99999999999999999999]"
        val before = screen(label, "Before", "Stable 2", "Stable 3")
        val after = screen(label, "After", "Stable 2", "Stable 3", id = "s8")
        val text = digest("s7", before, "s8", after)
        assertTrue(text, text.contains("After"))
        assertFalse(text, text.contains(label))
        assertTrue(text, text.contains("Change summary"))
    }

    @Test fun aChangedContextCannotReuseThePreviousText() {
        val before = screen("A", "B")
        val after = screen("A", "B", id = "s8")
        assertEquals(after.text, ScreenDigest.text("s7", before, "s8", after, canReuse = false))
    }

    private fun zonedScreen(changed: Int? = null, appended: Boolean = false, id: String): FormattedScreen {
        val frame = Box(0, 0, 400, 1000)
        val tops = listOf(30, 110, 320, 500, 880, 920) + if (appended) listOf(960) else emptyList()
        val nodes = tops.mapIndexed { index, top ->
            UiNode(className = "android.widget.Button", text = if (index == changed) "Update $index" else "Project $index",
                bounds = Box(0, top, 400, top + 30), clickable = true)
        }
        val window = UiWindow(1, WindowKind.APP, "example.app", "Example", frame, UiNode(bounds = frame, children = nodes))
        return ScreenFormat.format(ScreenInput(id, "Example", "example.app", 400, 1000, false, listOf(window)))
    }

    @Test fun aDeltaOnlyKeepsZonesContainingReturnedElements() {
        val before = zonedScreen(id = "s7")
        for ((changed, zone) in listOf(0 to "Top", 2 to "Middle", 4 to "Bottom")) {
            val after = zonedScreen(changed = changed, id = "s8")
            val text = digest("s7", before, "s8", after)
            assertEquals(listOf(zone), text.lines().filter { it in setOf("Top", "Middle", "Bottom") })
            assertTrue(text, text.contains("[${changed + 1}] Button Update $changed"))
            assertTrue(text, text.endsWith("(Change summary: the other 5 items are the same as s7; numbering unchanged)"))
            assertEquals(after.text, ScreenDigest.text("s7", before, "s8", after, canReuse = false))
        }
    }

    @Test fun anAppendedDeltaKeepsTheNewElementsZoneAndExistingIds() {
        val before = zonedScreen(id = "s7")
        val after = zonedScreen(appended = true, id = "s8")
        val text = digest("s7", before, "s8", after)
        assertEquals(listOf("Bottom"), text.lines().filter { it in setOf("Top", "Middle", "Bottom") })
        assertTrue(text, text.contains("[7] Button Item 6"))
        assertFalse(text, text.contains("[1]"))
        assertTrue(text, text.endsWith("(Change summary: the other 6 items are the same as s7; numbering unchanged)"))
    }

    @Test fun aMiddleListDoesNotInheritAnOmittedTopZone() {
        fun withList(changed: Boolean, id: String): FormattedScreen {
            val frame = Box(0, 0, 400, 1000)
            val rows = (0..3).map { index ->
                UiNode(className = "android.widget.Button", text = if (changed && index == 0) "Update item" else "Project $index",
                    bounds = Box(0, 350 + index * 100, 400, 400 + index * 100), clickable = true)
            }
            val nodes = listOf(
                UiNode(className = "android.widget.Button", text = "Fixed top", bounds = Box(0, 30, 400, 80), clickable = true),
                UiNode(className = "androidx.recyclerview.widget.RecyclerView", bounds = Box(0, 300, 400, 800),
                    scrollable = true, children = rows),
                UiNode(className = "android.widget.Button", text = "Fixed bottom", bounds = Box(0, 920, 400, 970), clickable = true),
            )
            val window = UiWindow(1, WindowKind.APP, "example.app", "Example", frame, UiNode(bounds = frame, children = nodes))
            return ScreenFormat.format(ScreenInput(id, "Example", "example.app", 400, 1000, false, listOf(window)))
        }
        val before = withList(false, "s7")
        val after = withList(true, "s8")
        val text = digest("s7", before, "s8", after)
        assertTrue(after.text, after.text.lines().any { it.startsWith("List [") })
        assertTrue(text, text.lines().contains(after.text.lines().single { it.startsWith("List [") }))
        assertTrue(text, text.contains("Update item"))
        assertTrue(text, text.contains("Change summary"))
        assertFalse(text, text.lines().contains("Top"))
        assertFalse(text, text.lines().contains("Bottom"))
    }

    @Test fun changedChildrenKeepTheirWholeStableAncestorChain() {
        val before = nestedScreen("s7", listOf("Old name A", "Old name B"))
        val after = nestedScreen("s8", listOf("New name A", "New name B"))
        assertEquals(before.elements.map { Triple(it.id, it.parentId, it.listId) },
            after.elements.map { Triple(it.id, it.parentId, it.listId) })
        val text = digest("s7", before, "s8", after)
        for (label in listOf("Candidate list", "Nearby results", "Grouped items", "New name A", "New name B")) {
            val element = after.elements.single { it.label == label }
            val line = after.text.lines().single { it.contains("[${element.id}]") }
            assertEquals(text, 1, text.lines().count { it == line })
        }
        assertFalse(text, text.contains("Fixed items"))
        assertTrue(text, text.endsWith("(Change summary: the other ${after.elements.size - 2} items are the same as s7, numbering unchanged)"))
    }

    @Test fun appendedChildrenKeepTheSameAncestorContextAndExistingIds() {
        val before = nestedScreen("s7", listOf("Original target"))
        val after = nestedScreen("s8", listOf("Original target", "New target"))
        for (element in before.elements) {
            val current = after.element(element.id)!!
            assertEquals(element.observationKey, current.observationKey)
            assertEquals(element.parentId, current.parentId)
            assertEquals(element.listId, current.listId)
        }
        val text = digest("s7", before, "s8", after)
        for (label in listOf("Candidate list", "Nearby results", "Grouped items", "New target")) {
            val element = after.elements.single { it.label == label }
            val line = after.text.lines().single { it.contains("[${element.id}]") }
            assertEquals(text, 1, text.lines().count { it == line })
        }
        assertFalse(text, text.contains("Fixed items"))
        assertFalse(text, text.contains("Original target"))
        assertTrue(text, text.endsWith("(Change summary: the other ${before.elements.size} items are the same as s7; numbering unchanged)"))
    }

    @Test fun aChangedLeafWhoseAncestorsFillTheScreenUsesTheShorterFullSnapshot() {
        val before = nestedSwitchScreen(false, "s7")
        val after = nestedSwitchScreen(true, "s8")
        assertEquals(3, after.elements.size)
        assertEquals(before.elements.map { Triple(it.id, it.parentId, it.listId) },
            after.elements.map { Triple(it.id, it.parentId, it.listId) })
        assertEquals(2, after.element(3)!!.parentId)
        assertEquals(1, after.element(3)!!.listId)
        assertEquals(listOf(2), after.elements.indices.filter {
            before.elements[it].observationKey != after.elements[it].observationKey
        })
        val text = digest("s7", before, "s8", after)
        assertEquals(after.text, text)
        assertFalse(text, text.contains("Change summary"))
    }

    private fun nestedSwitchScreen(checked: Boolean, id: String): FormattedScreen {
        val frame = Box(0, 0, 400, 800)
        val control = UiNode(className = "android.widget.Switch", text = "Notification", clickable = true,
            checkable = true, checked = checked, bounds = Box(200, 300, 380, 350))
        val row = UiNode(className = "android.widget.LinearLayout", text = "Settings item", clickable = true,
            bounds = Box(10, 250, 390, 400), children = listOf(control))
        val list = UiNode(className = "android.widget.ScrollView", desc = "Notification settings", scrollable = true,
            scroll = Scroll.FORWARD, bounds = Box(0, 200, 400, 600), children = listOf(row))
        return ScreenFormat.format(ScreenInput(id, "Example", "example.app", 400, 800, false,
            listOf(UiWindow(1, WindowKind.APP, "example.app", null, frame, UiNode(bounds = frame, children = listOf(list))))))
    }

    private fun nestedScreen(id: String, labels: List<String>): FormattedScreen {
        val frame = Box(0, 0, 400, 1400)
        val fixed = (0..8).map { index -> UiNode(className = "android.widget.Button",
            text = "Fixed item $index: detailed description that stays unchanged", clickable = true,
            bounds = Box(0, 100 + index * 80, 400, 150 + index * 80)) }
        val children = labels.mapIndexed { index, label -> UiNode(className = "android.widget.Button",
            text = label, clickable = true, bounds = Box(40, 1120 + index * 80, 360, 1170 + index * 80)) }
        val parent = UiNode(className = "android.widget.Button", text = "Grouped items", clickable = true,
            bounds = Box(20, 1060, 380, 1320), children = children)
        val group = UiNode(className = "android.widget.Button", text = "Nearby results", clickable = true,
            bounds = Box(0, 1000, 400, 1360), children = listOf(parent))
        val list = UiNode(className = "android.widget.ScrollView", desc = "Candidate list", scrollable = true,
            scroll = Scroll.FORWARD, bounds = Box(0, 80, 400, 1380), children = fixed + group)
        return ScreenFormat.format(ScreenInput(id, "Example", "example.app", 400, 1400, false,
            listOf(UiWindow(1, WindowKind.APP, "example.app", null, frame, UiNode(bounds = frame, children = listOf(list))))))
    }
}
