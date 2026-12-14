package io.github.ccch1mneyyy.dsh_app.phone.a11y

import io.github.ccch1mneyyy.dsh_app.phone.TargetInfo
import org.junit.Assert.*
import org.junit.Test

/**
 * A `type` whose read-back differs (the field cut or filtered what was typed): the result goes to
 * the model, so a password or code field never says what it holds, while an ordinary one keeps
 * its diagnostic.
 */
class ReadBackMismatchTest {
    /** The single input of a screen, as the driver hands it to the core and the gate. */
    private fun field(hint: String? = null, viewId: String? = null, password: Boolean = false): TargetInfo {
        val bounds = Box(0, 0, 400, 800)
        val node = UiNode(className = "android.widget.EditText", hint = hint, viewId = viewId,
            bounds = Box(0, 100, 300, 150), editable = true, password = password)
        val screen = ScreenFormat.format(ScreenInput("s1", "Example", "example.app", 400, 800, false,
            listOf(UiWindow(1, WindowKind.APP, "example.app", null, bounds, UiNode(bounds = bounds, children = listOf(node))))))
        val e = screen.elements.single()
        return TargetInfo("s1", e.id, e.role, e.label, e.packageName, "Example", e.password, e.secret, e.editable, e.viewId)
    }

    @Test fun aCodeOrPasswordFieldNeverSaysWhatItHolds() {
        for (target in listOf(field(hint = "Verification code"), field(hint = "Please enter the SMS verification code"), field(viewId = "app:id/et_pwd"), field(hint = "Password", password = true))) {
            val message = MainScreenDriver.readBackMismatch("13579", target)
            assertFalse(message, message.any(Char::isDigit))
            assertTrue(message, message.startsWith("Entered, but readback does not match"))
            assertTrue(message, message.contains("No retry and no submission"))
        }
    }

    @Test fun anOrdinaryFieldStillSaysWhatItHolds() {
        val nickname = field(hint = "Nickname")
        assertEquals(
            "Entered, but the read-back does not match: the field now contains "Xiaoming 123456". Nothing was retried or submitted; look at the new screen to decide the next step.",
            MainScreenDriver.readBackMismatch("Xiaoming 123456", nickname),
        )
        assertTrue(MainScreenDriver.readBackMismatch("", nickname).contains("The box is now empty"))
        assertTrue(MainScreenDriver.readBackMismatch("4111 1111 1111 1111", nickname).contains("«Bank card ****1111»"))
    }

    @Test fun anUnknownReadBackDoesNotClaimAnyCurrentContent() {
        val message = MainScreenDriver.readBackMismatch(null, field(hint = "Nickname"))
        assertTrue(message, message.contains("Entered"))
        assertTrue(message, message.contains("No retry and no submission"))
        assertFalse(message, message.contains("The box now contains"))
        assertFalse(message, message.contains("empty"))
        assertFalse(message, message.contains("Readback matches"))
        assertTrue(message, message.contains("Unable to confirm") || message.contains("Could not confirm"))
    }

    @Test fun aKnownEmptyReadBackStillReportsEmptyContent() {
        val message = MainScreenDriver.readBackMismatch("", field(hint = "Nickname"))
        assertTrue(message, message.contains("Entered"))
        assertTrue(message, message.contains("The box is now empty"))
        assertTrue(message, message.contains("No retry and no submission"))
    }

    /** vivo's calculator display reads "" while it shows what was typed: empty is "cannot see". */
    @Test fun anEmptyReadBackIsUnconfirmedNotAMismatch() {
        val note = typedNote("formula", ReadBackMatch.EMPTY)
        assertTrue(note, note.contains("Entered in "formula""))
        assertTrue(note, note.contains("Unable to confirm"))
        assertTrue(note, note.contains("Do not enter again"))
        assertFalse(note, note.contains("Readback matches"))
        assertFalse(note, note.contains("Mismatch"))
        // The note comes before any submit, so it never claims one either way.
        assertFalse(note, note.contains("Submit"))
        assertEquals("Entered in "formula"; read-back matches.", typedNote("formula", ReadBackMatch.SAME))
    }

    @Test fun textThatWillBeSubmittedKeepsWordAndLineBoundaries() {
        assertEquals(ReadBackMatch.DIFFERENT, readBackMatch("newyork", "new york", ignoreSpaces = false))
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("newyork", "new york", ignoreSpaces = true))
        // Display formatting and invisible marks still match when submitting.
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("１２×３", "12*3", ignoreSpaces = false))
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("\u200Enew york", "new york", ignoreSpaces = false))
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("new\u00A0york", "new york", ignoreSpaces = false))
        assertEquals(ReadBackMatch.EMPTY, readBackMatch("", "new york", ignoreSpaces = false))
        // A line break flattened into a space, or a dropped emoji joiner, is a different message.
        assertEquals(ReadBackMatch.DIFFERENT, readBackMatch("new york", "new\nyork", ignoreSpaces = false))
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("new\r\nyork", "new\nyork", ignoreSpaces = false))
        assertEquals(ReadBackMatch.DIFFERENT, readBackMatch("👩💻", "👩‍💻", ignoreSpaces = false))
    }

    @Test fun submittedTextToleratesPaddingAndRepeatedHorizontalWhitespace() {
        for (value in listOf("  new york  ", "new  york", "new\t\tyork", "\u00A0new\u00A0\u00A0york\u00A0")) {
            assertEquals(value, ReadBackMatch.FORMATTED, readBackMatch(value, "new york", ignoreSpaces = false))
        }
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch(" １２×３ ", "12*3", ignoreSpaces = false))
        assertEquals(ReadBackMatch.DIFFERENT, readBackMatch(" 12*4 ", "12*3", ignoreSpaces = false))
    }

    @Test fun submittedTextPreservesEveryLineBreak() {
        for ((actual, requested) in listOf("a\nb" to "a\n\nb", "text" to "\ntext", "text" to "text\n",
            "\n" to "\n\n", "a b" to "a\nb")) {
            assertEquals(ReadBackMatch.DIFFERENT, readBackMatch(actual, requested, ignoreSpaces = false))
        }
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch(" \r\na\r\n\r\nb\r ", "\na\n\nb\n", ignoreSpaces = false))
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("a\u2028\u2029b", "a\n\nb", ignoreSpaces = false))
        for (lineBreak in listOf('\u000B', '\u000C', '\u0085')) {
            assertEquals(ReadBackMatch.DIFFERENT, readBackMatch("a b", "a${lineBreak}b", ignoreSpaces = false))
            assertEquals(ReadBackMatch.FORMATTED, readBackMatch("a\nb", "a${lineBreak}b", ignoreSpaces = false))
        }
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("a\nb", "a\n\nb"))
    }

    @Test fun readBackMatchToleratesFormattingOnly() {
        assertEquals(ReadBackMatch.SAME, readBackMatch("12+30", "12+30"))
        assertEquals(ReadBackMatch.UNKNOWN, readBackMatch(null, "12+30"))
        assertEquals(ReadBackMatch.EMPTY, readBackMatch("", "12+30"))
        assertEquals(ReadBackMatch.SAME, readBackMatch("", ""))
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("138 0013 8000", "13800138000"))
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("12×3−4÷2", "12*3-4/2"))
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("１２＋３０", "12+30"))
        assertEquals(ReadBackMatch.FORMATTED, readBackMatch("\u200E12 + 30\u200E", "12+30"))
        assertEquals(ReadBackMatch.DIFFERENT, readBackMatch("12+3", "12+30"))
        assertEquals(ReadBackMatch.DIFFERENT, readBackMatch("Xiao Ming", "Xiao Hong"))
    }

    @Test fun anUnknownSecretReadBackDoesNotInventAnEmptyValue() {
        for (target in listOf(field(hint = "Verification code"), field(hint = "Password", password = true))) {
            val message = MainScreenDriver.readBackMismatch(null, target)
            assertTrue(message, message.contains("Entered"))
            assertTrue(message, message.contains("No retry and no submission"))
            assertFalse(message, message.contains("The box now contains"))
            assertFalse(message, message.contains("empty"))
            assertFalse(message, message.contains("Readback matches"))
            assertTrue(message, message.contains("Unable to confirm") || message.contains("Could not confirm"))
        }
    }

    @Test fun freshSecretMetadataOverridesAnOrdinaryObservedTargetForOutput() {
        val ordinary = field(hint = "Nickname")
        val value = "sample-value"
        val message = MainScreenDriver.readBackMismatch(value, ordinary, currentSecret = true)
        assertFalse(message, message.contains(value))
        assertFalse(message, message.contains("The box now contains"))
        assertTrue(message, message.contains("Content is not sent back"))
        assertTrue(message, message.contains("Entered, but readback does not match"))
        assertTrue(message, message.contains("No retry and no submission"))
        val unknown = MainScreenDriver.readBackMismatch(null, ordinary, currentSecret = true)
        assertTrue(unknown, unknown.contains("Could not confirm"))
        assertFalse(unknown, unknown.contains("empty"))
    }

}
