package io.github.ccch1mneyyy.dsh_app.pet

/**
 * When the floating pet sits half past the edge, peeking round it: nothing going on for long enough
 * (no touch, no bubble), or put away by hand (a fling). Put away by hand, the bubble up then goes
 * with it and the rest of that reply stays tucked; a new reply brings it out. Pure, for the JVM tests.
 */
internal class PetTuck(private val idleMs: Long) {
    /** Half past the edge now, or sliding there. */
    var tucked = false
    private var byHand = false
    private var heldAt = 0L
    private var putAwayBubble: String? = null

    /**
     * Whether the pet should be tucked at [now]. [bubble]: one is up; [held]: something keeps it out
     * (a bubble's time, the bar, an answer on its way); [blocked]: a drag, the bar or the menu;
     * [calm]: nothing runs or waits; [lastCallAt]: the last touch or call for attention.
     */
    fun wanted(bubble: Boolean, held: Boolean, blocked: Boolean, calm: Boolean, lastCallAt: Long, now: Long): Boolean {
        if (held || bubble) heldAt = now
        val idle = calm && now - maxOf(lastCallAt, heldAt) >= idleMs
        val want = !bubble && !blocked && (byHand || idle)
        if (!want) byHand = false
        return want
    }

    /** Flung at the side: the bubble up now ([bubbleId]) goes with it. */
    fun putAway(bubbleId: String?) {
        byHand = true
        putAwayBubble = bubbleId
    }

    /** More of the reply it was put away during stays tucked with it. */
    fun keeps(bubbleId: String) = tucked && bubbleId == putAwayBubble

    /** A touch, a drag, the menu or the bar: putting it away by hand is over. */
    fun letGo() {
        byHand = false
    }

    fun reset() {
        tucked = false
        byHand = false
        heldAt = 0L
        putAwayBubble = null
    }
}
