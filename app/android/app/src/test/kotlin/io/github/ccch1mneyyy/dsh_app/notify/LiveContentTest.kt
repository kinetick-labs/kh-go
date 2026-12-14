package io.github.ccch1mneyyy.dsh_app.notify

import io.github.ccch1mneyyy.dsh_app.phone.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class LiveContentTest {
    private val running = mapOf(
        "kind" to "running",
        "title" to "Fix the login page",
        "text" to "Working · 2 conversations running",
        "chip" to "Working",
        "publicText" to "KH Go is working",
        "sinceMs" to 1_793_000_000_000L,
        "packId" to "deepy",
        "mood" to "working",
        "sessionId" to "s1",
        "host" to "local",
    )

    @Test fun readsTheAgentsActivity() {
        val c = LiveContent.fromMap(running)!!
        assertEquals(LiveContent.Kind.RUNNING, c.kind)
        assertEquals("Fix the login page", c.title)
        assertEquals("Working", c.chip)
        assertEquals(1_793_000_000_000L, c.sinceMs)
        assertEquals("deepy", c.packId)
        assertEquals("s1", c.sessionId)
        assertTrue(c.busy)
        assertFalse(c.ending)
    }

    @Test fun rejectsWhatDartNeverSends() {
        assertNull(LiveContent.fromMap(null))
        assertNull(LiveContent.fromMap(running - "title"))
        assertNull(LiveContent.fromMap(running + ("title" to "  ")))
        assertNull(LiveContent.fromMap(running + ("kind" to "sleeping")))
        // Phone control is native's alone: Dart can't post a "Operating phone".
        assertNull(LiveContent.fromMap(running + ("kind" to "phone")))
    }

    @Test fun noPetAndNoClockAreReadAsNone() {
        val c = LiveContent.fromMap(running + ("packId" to "none") + ("sinceMs" to 0))!!
        assertNull(c.packId)
        assertNull(c.sinceMs)
    }

    @Test fun longTextIsCut() {
        val c = LiveContent.fromMap(running + ("title" to "long".repeat(500)) + ("chip" to "A very very very very long capsule"))!!
        assertEquals(LiveContent.TITLE_MAX, c.title.length)
        assertEquals(LiveContent.CHIP_MAX, c.chip!!.length)
    }

    @Test fun aRunsChipShowsItsClockAndTheRestTheirWords() {
        val run = LiveContent.fromMap(running)!!
        assertNull(run.chipWords)
        assertEquals("Working", run.copy(sinceMs = null).chipWords)
        assertEquals("Pending confirmation", run.copy(kind = LiveContent.Kind.WAITING, chip = "Pending confirmation").chipWords)
        val done = run.copy(kind = LiveContent.Kind.DONE, chip = "Done")
        assertEquals("Done", done.chipWords)
        assertTrue(done.ending)
        assertFalse(done.busy)
    }

    @Test fun phoneControlOutranksTheAgent() {
        val agent = LiveContent.fromMap(running)!!
        val phone = LiveContent(LiveContent.Kind.PHONE, "KH Go is operating the phone", "Click 'Send'", "In progress", "KH Go is operating the phone")
        assertSame(phone, LiveContent.pick(phone, agent))
        assertSame(agent, LiveContent.pick(null, agent))
        assertNull(LiveContent.pick(null, null))
    }

    @Test fun xiaomiFocusTemplate() {
        val c = LiveContent.fromMap(running + ("kind" to "waiting") + ("chip" to "Pending confirmation") + ("text" to "Run: git push"))!!
        @Suppress("UNCHECKED_CAST")
        val v2 = (Json.parse(XiaomiFocus.param(c)) as Map<String, Any?>)["param_v2"] as Map<String, Any?>
        assertEquals("dsh_live_waiting", v2["business"])
        assertEquals(true, v2["updatable"])
        assertEquals(false, v2["enableFloat"])
        assertEquals("Pending confirmation", v2["aodTitle"])
        @Suppress("UNCHECKED_CAST")
        val island = v2["param_island"] as Map<String, Any?>
        val big = (island["bigIslandArea"] as Map<*, *>)["imageTextInfoLeft"] as Map<*, *>
        assertEquals(XiaomiFocus.PIC_ICON, (big["picInfo"] as Map<*, *>)["pic"])
        assertEquals("Pending confirmation", (big["textInfo"] as Map<*, *>)["title"])
        val base = v2["baseInfo"] as Map<*, *>
        assertEquals("Fix the login page", base["title"])
        assertEquals("Run: git push", base["content"])
    }

    @Test fun xiaomiFocusTemplateStaysWithinItsCap() {
        val huge = LiveContent(LiveContent.Kind.WAITING, "topic".repeat(LiveContent.TITLE_MAX), "character".repeat(5000), "Pending confirmation", "x")
        val json = XiaomiFocus.param(huge)
        assertTrue(json.toByteArray(Charsets.UTF_8).size <= XiaomiFocus.PARAM_MAX_BYTES)
        Json.parse(json)
    }
}
