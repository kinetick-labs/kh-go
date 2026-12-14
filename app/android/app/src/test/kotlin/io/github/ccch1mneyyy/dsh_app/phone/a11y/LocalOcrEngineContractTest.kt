package io.github.ccch1mneyyy.dsh_app.phone.a11y

import org.junit.Assert.*
import org.junit.Test

/** Pure input/status checks, not a substitute for worker/Bitmap lifecycle device tests. */
class LocalOcrEngineContractTest {
    @Test fun copyBudgetCoversApprovedGeometryWithoutOverflowOrScaling() {
        assertTrue(LocalOcrEngine.acceptsCopyDimensions(1440, 3200))
        assertTrue(LocalOcrEngine.acceptsCopyDimensions(1080, 3240))
        assertTrue(LocalOcrEngine.acceptsCopyDimensions(4096, 2048))
        assertFalse(LocalOcrEngine.acceptsCopyDimensions(4096, 2049))
        assertFalse(LocalOcrEngine.acceptsCopyDimensions(Int.MAX_VALUE, Int.MAX_VALUE))
        assertFalse(LocalOcrEngine.acceptsCopyDimensions(0, 1600))
        assertFalse(LocalOcrEngine.acceptsCopyDimensions(720, -1))
    }

    @Test fun disabledHasTheAgreedExplicitMessageAndIsNotNotRequested() {
        assertEquals("On-device text recognition is disabled", LocalOcrBoundary.message(
            LocalOcrResult.Unavailable(LocalOcrResult.Reason.DISABLED)))
        assertNotEquals(LocalOcrBoundary.message(LocalOcrResult.Unavailable(LocalOcrResult.Reason.DISABLED)),
            LocalOcrBoundary.message(LocalOcrResult.Unavailable(LocalOcrResult.Reason.NOT_REQUESTED)))
    }
}
