package io.github.ccch1mneyyy.kh_app.phone.skydive

/** Only finalized captions are evidence. A preview can still be edited or cancelled. */
internal class SkydiveTaskReport {
    @Volatile private var caption: String? = null
    @Volatile private var taskTitle: String? = null

    val text: String? get() = caption ?: taskTitle

    fun record(text: String) {
        if (text.isNotBlank()) caption = text.trim()
    }

    fun finish(title: String) {
        if (title.isNotBlank()) taskTitle = title.trim()
    }

    companion object {
        fun prompt(goal: String): String =
            "$goal\n\nYou are operating an Android phone. Before finishing, check the latest screen and briefly answer the original task " +
                "with a text label, including any findings or unfinished reasons. Do not resubmit just to verify, and do not repeat passwords or verification codes."
    }
}
