package io.github.ccch1mneyyy.dsh_app.shortcuts

import org.junit.Assert.*
import org.junit.Test

class ShortcutLabelsTest {
    @Test fun shortTitlesStayWhole() {
        assertEquals("Fix login", ShortcutLabels.short("Fix login"))
        assertEquals("Fix duplicate login submission", ShortcutLabels.long("  Fix login\nDuplicate submit ").replace(" ", ""))
    }

    @Test fun longTitlesEndInAnEllipsisWithinTheLimit() {
        val title = "Turn the weekly report into a table and send it to everyone on the team"
        val short = ShortcutLabels.short(title)
        assertEquals(ShortcutLabels.SHORT, short.codePointCount(0, short.length))
        assertTrue(short.endsWith("…"))
        assertEquals("Turn the weekly report into a table and...", short)
    }

    @Test fun emojiAreNeverCutInHalf() {
        val title = "🎉".repeat(12)
        val short = ShortcutLabels.short(title)
        assertEquals("🎉".repeat(9) + "…", short)
    }

    @Test fun whitespaceCollapses() {
        assertEquals("a b", ShortcutLabels.long("a \n\t b"))
    }
}
