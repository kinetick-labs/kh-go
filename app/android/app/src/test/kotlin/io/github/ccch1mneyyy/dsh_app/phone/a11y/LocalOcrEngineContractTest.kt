package io.github.ccchOn-device text recognition is offsh_app.phone.a11y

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
        assertEquals("本机文字识别已关闭", LocalOcrBoundary.message(
            LocalOcrResult.Unavailable(LocalOcrResult.Reason.DISABLED)))
        assertNotEquals(LocalOcrBoundary.message(LocalOcrResult.Unavailable(LocalOcrResult.Reason.DISABLED)),
            LocalOcrBoundary.message(LocalOcrResult.Unavailable(LocalOcrResult.Reason.NOT_REQUESTED)))
    }
}
