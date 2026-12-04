package io.github.ccch1mneyyy.dsh_app.phone.a11y

import android.graphics.Bitmap

/** Borrows the existing screenshot synchronously. Never retain/recycle it or publish a late callback.
 * The engine may use its own worker, but the ownership and deadline contract stays here. */
internal interface LocalOcr {
    val unavailableReason: LocalOcrResult.Reason?
    fun recognize(bitmap: Bitmap, deadlineUptimeMs: Long, cancelled: () -> Boolean): LocalOcrResult
}

/** Explicit absent-backend fallback. This is not a successful empty recognition. */
internal object NoLocalOcr : LocalOcr {
    override val unavailableReason = LocalOcrResult.Reason.NOT_INSTALLED
    override fun recognize(bitmap: Bitmap, deadlineUptimeMs: Long, cancelled: () -> Boolean) =
        LocalOcrResult.Unavailable(unavailableReason)
}
