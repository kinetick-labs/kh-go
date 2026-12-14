package io.github.ccch1mneyyy.dsh_app.links

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertTrue
import org.junit.Assert.assertEquals
import org.junit.Test

class LinkFileNameTest {
    @Test fun longShareCodeNameRetainsItsImportRoute() {
        assertEquals("a".repeat(114) + ".dshgo", LinksPlugin.safeName("a".repeat(120) + ".dshgo"))
        assertEquals("a".repeat(114) + ".DSHGO", LinksPlugin.safeName("folder/" + "a".repeat(120) + ".DSHGO"))
    }

    @Test fun shortAndExtensionlessNamesKeepTheirExistingShape() {
        assertEquals("profile.dshgo", LinksPlugin.safeName("folder/profile.dshgo"))
        assertEquals("shared", LinksPlugin.safeName("  "))
        assertEquals("a".repeat(120), LinksPlugin.safeName("a".repeat(130)))
        assertEquals("a".repeat(120), LinksPlugin.safeName("a".repeat(120) + "."))
        assertEquals("a." + "b".repeat(118), LinksPlugin.safeName("a." + "b".repeat(120)))
    }

    @Test fun wholeNameIncludingSuffixFitsUtf8Bytes() {
        assertEquals("a".repeat(120), LinksPlugin.safeName("a".repeat(120) + "." + "world".repeat(90)))
        assertEquals("world".repeat(83) + ".dshgo", LinksPlugin.safeName("world".repeat(120) + ".dshgo"))
        assertEquals("world".repeat(85), LinksPlugin.safeName("world".repeat(100)))
    }

    @Test fun truncationNeverSplitsAValidSurrogatePair() {
        val emoji = "\uD83D\uDE00"
        assertEquals("a".repeat(119), LinksPlugin.safeName("a".repeat(119) + emoji))
        assertEquals("a".repeat(113) + ".dshgo", LinksPlugin.safeName("a".repeat(113) + emoji + ".dshgo"))
        val exact = "a".repeat(112) + emoji + ".dshgo"
        assertEquals(exact, LinksPlugin.safeName(exact))
        assertEquals(emoji.repeat(60), LinksPlugin.safeName(emoji.repeat(100)))
    }

    @Test fun byteBoundedNamesCreateRealCacheFiles() {
        val root = Files.createTempDirectory("link-file-name").toFile()
        try {
            val inputs = listOf("a".repeat(120) + "." + "world".repeat(90), "world".repeat(120) + ".dshgo")
            for (input in inputs) {
                val name = LinksPlugin.safeName(input)
                assertTrue(name.toByteArray(Charsets.UTF_8).size <= 255)
                val file = File(root, name)
                file.writeBytes(byteArrayOf(1, 2, 3))
                assertEquals(3L, file.length())
                assertEquals(name, file.name)
            }
        } finally { root.deleteRecursively() }
    }

}
