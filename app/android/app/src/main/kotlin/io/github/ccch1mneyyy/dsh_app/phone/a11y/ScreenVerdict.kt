package io.github.ccch1mneyyy.dsh_app.phone.a11y

/**
 * What an action may honestly say about the screen after it.
 *
 * The one rule: **lack of observable evidence does not mean the UI did not change**. Empty fingerprints on both sides, or a screen
 * whose content is filtered (see [TreeCapture] `unreadableWindowTitle`), mean "cannot verify" —
 * saying "no obvious change" there makes the model retry an action that already worked, and saying
 * "it may already be at the end" after a scroll makes it give up on a list it never reached the end of.
 */
internal object ScreenVerdict {
    const val UNCHANGED = "The interface has no obvious change."
    const val SCROLL_END = "Content hasn't changed; you may have reached the end."
    // l10n:keep agent screen result
    const val UNVERIFIABLE = "(Action submitted, but the result could not be verified: not enough readable content, possibly restricted by the sensitive view policy.)"
    // vivo's calculator: its display EditText always reads "" while the digits change on screen.
    // l10n:keep agent screen result
    const val UNSEEN_CHANGE = "(The text read has not changed, but this app just reported a UI update: some displays (such as the calculator's numeric screen) cannot be read by the screen reader," +
        "Do not conclude from this that it did not take effect. If you can take a screenshot, take one to verify; if not, continue as planned and have the user verify at the end. Do not directly repeat this step.)"
    const val KEYBOARD_HIDDEN = "Keyboard collapsed."
    const val KEYBOARD_SHOWN = "Keyboard shown."

    /**
     * The sentence to append after "Tapped..."/"Returned...". Empty when the tree changed (or the
     * window insets did) and both screens are readable: the new screen speaks for itself.
     *
     * @param comparable both before and after had readable elements to compare
     * @param changed observed content, app/window identity, bounds or keyboard state differ
     * @param keyboard what happened to the IME, when that is what changed
     * @param scrolled the action was a scroll, so "unchanged" would read as "end of list"
     * @param appReported the front app sent content/text-change events after the action
     */
    fun note(comparable: Boolean, changed: Boolean, keyboard: String?, scrolled: Boolean, appReported: Boolean = false): String = when {
        !comparable -> listOfNotNull(keyboard, UNVERIFIABLE).joinToString("")
        keyboard != null -> keyboard
        changed -> ""
        // A list's rows are in the tree, so a scroll with the same tree did not move it, whatever
        // else (a playing video, a clock) the app redrew meanwhile.
        scrolled -> SCROLL_END
        appReported -> UNSEEN_CHANGE
        else -> UNCHANGED
    }

    data class Effect(val note: String, val screenChanged: Boolean?)

    fun effect(observations: ActionObservations, current: ScreenObservation, numberedTap: Boolean,
               ok: Boolean, scrolled: Boolean, appReported: Boolean,
               admittedTap: ScreenObservation? = observations.beforeDispatch): Effect {
        // A retained number binds the target; its page may have changed before the tap.
        val before = if (numberedTap) admittedTap else observations.published
        val comparable = before != null && current.comparableTo(before)
        val changed = before != null && current.changedFrom(before)
        val keyboard = before?.let(current::keyboardChange)
        val note = if (ok) note(comparable, changed, keyboard, scrolled, appReported)
            else unconfirmedActionNote(comparable, changed, keyboard)
        return Effect(note, screenChanged(comparable, changed, appReported))
    }

    /** What the step trace may record: an unseen change is neither "changed" nor "unchanged". */
    fun screenChanged(comparable: Boolean, changed: Boolean, appReported: Boolean): Boolean? = when {
        !comparable -> null
        changed -> true
        appReported -> null
        else -> false
    }
}

/** No completed-request receipt: unchanged content is not evidence that scrolling reached its end. */
internal fun unconfirmedActionNote(comparable: Boolean, changed: Boolean, keyboard: String?): String =
    keyboard ?: if (comparable && changed) "" else
        "(This run's result is still unconfirmed; check the screen first and do not retry automatically.)" // l10n:keep agent result
