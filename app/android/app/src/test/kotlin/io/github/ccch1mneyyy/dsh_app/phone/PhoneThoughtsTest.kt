package io.github.ccch1mneyyy.dsh_app.phone

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** What the island's card says KH Go thinks: kept per conversation, the newest words, forgotten on request. */
class PhoneThoughtsTest {
    @After fun tearDown() {
        PhoneThoughts.listener = null
        PhoneThoughts.clear()
    }

    @Test fun keptPerConversationAndForgottenWithNull() {
        var heard = 0
        PhoneThoughts.listener = { heard++ }
        PhoneThoughts.set("a", "  Open WeChat ")
        PhoneThoughts.set("b", "Check settings")
        assertEquals("Open WeChat", PhoneThoughts.get("a"))
        assertEquals("Check settings", PhoneThoughts.get("b"))
        assertNull(PhoneThoughts.get(null))
        // The same words again are no news.
        PhoneThoughts.set("a", "Open WeChat")
        assertEquals(2, heard)
        PhoneThoughts.set("a", null)
        assertNull(PhoneThoughts.get("a"))
        PhoneThoughts.set("b", " ")
        assertNull(PhoneThoughts.get("b"))
        assertEquals(4, heard)
    }

    @Test fun longWordsKeepTheirEnd() {
        PhoneThoughts.set("a", "A".repeat(PhoneThoughts.MAX_CHARS) + "B")
        val kept = PhoneThoughts.get("a")!!
        assertEquals(PhoneThoughts.MAX_CHARS, kept.length)
        assertEquals('B', kept.last())
    }

    @Test fun onlyAHandfulOfConversationsAreKept() {
        for (i in 1..20) PhoneThoughts.set("s$i", "Item $i")
        // The newest always stays.
        assertEquals("Item 20", PhoneThoughts.get("s20"))
        assertEquals(8, (1..20).count { PhoneThoughts.get("s$it") != null })
    }
}
