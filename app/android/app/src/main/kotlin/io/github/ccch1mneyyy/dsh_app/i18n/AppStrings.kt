package io.github.ccch1mneyyy.dsh_app.i18n

import android.content.Context
import androidx.annotation.PluralsRes
import androidx.annotation.StringRes

/**
 * Native text in English, from `values/` (`values-zh/` is gone with the
 * Chinese locale). Kept as one accessor so notifications, dialogs and the
 * runtime's messages all resolve strings the same way.
 */
object AppStrings {
    /** The app's name as the phone shows it (`android:label` in AndroidManifest.xml),
     *  for notification titles and their fallbacks. */
    const val APP_NAME = "KH Go"

    /** True when native text comes out in English; the app ships one language. */
    fun isEnglish(ctx: Context): Boolean = true

    /** A context whose resources are the app's own. */
    fun context(ctx: Context): Context = ctx.applicationContext ?: ctx

    fun get(ctx: Context, @StringRes id: Int): String = context(ctx).getString(id)

    fun get(ctx: Context, @StringRes id: Int, vararg args: Any): String = context(ctx).getString(id, *args)

    fun plural(ctx: Context, @PluralsRes id: Int, count: Int, vararg args: Any): String =
        context(ctx).resources.getQuantityString(id, count, *args)
}
