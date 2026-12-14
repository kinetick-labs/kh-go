package io.github.ccch1mneyyy.dsh_app.phone.a11y

import org.junit.Assert.*
import org.junit.Test

class CoordinateGestureResultTest {
    @Test fun refusedAdmissionReportsNoGestureAndDoesNotCallSend() {
        var sends = 0
        val ticket = CoordinateDispatch(Thread.currentThread(), { true }, { false }) { sends++; true }
        ticket.run()
        assertFalse(ticket.awaitStart(0))
        assertEquals(0, sends)
        assertEquals("No gesture was sent; read the screen again (with a screenshot) and try again.", coordinateFailureMessage(sends != 0))
    }

    @Test fun failedRevalidationReportsNoGestureAndDoesNotCallSend() {
        var sends = 0
        val ticket = CoordinateDispatch(Thread.currentThread(), { true }, { it() }, revalidate = { false }) { sends++; true }
        ticket.run()
        assertFalse(ticket.awaitStart(0))
        assertEquals(0, sends)
        assertFalse(coordinateFailureMessage(sends != 0).contains("Partial effect"))
    }

    @Test fun anActualSendWithNoConfirmedResultRetainsThePossibleEffectMessage() {
        var sends = 0
        val ticket = CoordinateDispatch(Thread.currentThread(), { true }, { it() }) { sends++; false }
        ticket.run()
        assertFalse(ticket.awaitStart(0))
        assertEquals(1, sends)
        val message = coordinateFailureMessage(sends != 0)
        assertTrue(message.contains("Some effects may already have occurred"))
        assertFalse(message.contains("Can retry"))
    }
}
