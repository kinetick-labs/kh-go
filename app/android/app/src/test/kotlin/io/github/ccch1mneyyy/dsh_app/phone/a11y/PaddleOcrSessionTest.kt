package io.github.ccch1mneyyy.dsh_app.phone.a11y

import org.junit.Assert.assertEquals
import org.junit.Test

class PaddleOcrSessionTest {
    private val keys = listOf("#", "a", "b", " ")

    @Test
    fun ctcDecodeSkipsBlanksAndCollapsesRepeats() {
        // Four frames, four classes: a, blank, a, b.
        val data = floatArrayOf(
            0.1f, 0.8f, 0.05f, 0.05f,
            0.9f, 0.02f, 0.04f, 0.04f,
            0.1f, 0.7f, 0.1f, 0.1f,
            0.05f, 0.05f, 0.85f, 0.05f,
        )
        val (text, confidence) = PaddleOcrSession.decodeCtc(data, 4, 4, keys)
        assertEquals("aab", text)
        assertEquals((0.8f + 0.7f + 0.85f) / 3f, confidence, 0.0001f)
    }

    @Test
    fun ctcDecodeReturnsNoTextAndZeroConfidenceForOnlyBlanks() {
        val data = floatArrayOf(1f, 0f, 0f, 0f, 1f, 0f, 0f, 0f)
        val (text, confidence) = PaddleOcrSession.decodeCtc(data, 2, 4, keys)
        assertEquals("", text)
        assertEquals(0f, confidence, 0f)
    }

    @Test
    fun ctcDecodeIgnoresClassesWithoutADictionaryEntry() {
        val data = floatArrayOf(0f, 0f, 0f, 0f, 0f, 0f, 0f, 1f)
        val (text, _) = PaddleOcrSession.decodeCtc(data, 1, 8, keys)
        assertEquals("", text)
    }
}
