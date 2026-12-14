package io.github.ccch1mneyyy.dsh_app.phone.a11y

import io.github.ccch1mneyyy.dsh_app.phone.runtime.PlanCandidate

/** Native target identity; labels are the original masked names, before display clipping. */
object DispatchTargetMatch {
    data class Identity(
        val windowId: Int,
        val kind: ElementKind,
        val role: String,
        val viewId: String?,
        val label: String,
        val checked: Boolean?,
        val labelHash: String? = null,
        /** Only list containers retain their raw native class; empty means it was unknown. */
        val listClassName: String? = null,
    )

    sealed interface Result<out T> {
        data class Found<T>(val target: T) : Result<T>
        data object Missing : Result<Nothing>
        data class Ambiguous(val count: Int, val candidates: List<PlanCandidate> = emptyList(),
                             val previousCount: Int? = null, val incomplete: Boolean = false) : Result<Nothing>
        data class Replaced(val label: String) : Result<Nothing>
    }

    /** Exact identity and position wins; only a unique unchanged identity may move. */
    fun <T> resolve(
        expected: Identity?,
        previousBounds: Box,
        candidates: List<T>,
        previousMatchCount: Int,
        previousComplete: Boolean,
        currentComplete: Boolean,
        identity: (T) -> Identity?,
        bounds: (T) -> Box,
        exact: (T) -> Boolean,
    ): Result<T> {
        val exactMatches = candidates.filter(exact)
        if (exactMatches.size == 1) return Result.Found(exactMatches.single())
        if (exactMatches.size > 1) return Result.Ambiguous(exactMatches.size)
        if (!previousComplete || !currentComplete)
            return Result.Ambiguous(candidates.count { expected != null && identity(it) == expected }, incomplete = true)
        // Older captures without native identity retain their exact-match behavior.
        if (expected == null) return Result.Missing
        candidates.firstOrNull { candidate ->
            val current = identity(candidate)
            current != null && current.windowId == expected.windowId &&
                bounds(candidate) == previousBounds && (current.label != expected.label || current.labelHash != expected.labelHash)
        }?.let { return Result.Replaced(checkNotNull(identity(it)).label) }
        val matches = candidates.filter { identity(it) == expected }
        if (matches.isNotEmpty() && previousMatchCount > 1)
            return Result.Ambiguous(matches.size, previousCount = previousMatchCount)
        return when (matches.size) {
            0 -> Result.Missing
            1 -> if (previousMatchCount == 1) Result.Found(matches.single()) else Result.Missing
            else -> Result.Ambiguous(matches.size)
        }
    }

    /** Each failure says what the new capture established; callers attach that capture. */
    fun refusal(result: Result<*>, label: String): String = when (result) {
        Result.Missing -> "Target "${ScreenFormat.clip(label, 30)}"  is no longer on the current screen and was not executed; check the new screen and select again." // l10n:keep
        is Result.Ambiguous -> when {
            result.incomplete -> "The current screen is incomplete, so the target cannot be determined and nothing was executed; look at the new screen and choose again." // l10n:keep
            result.previousCount != null -> "The original screen had ${result.previousCount} identical "${ScreenFormat.clip(label, 30)}"; there is no exact match now, so the original target cannot be determined and it was not executed; look at the new screen and choose again." // l10n:keep
            else -> There are currently ${result.count} identical "${ScreenFormat.clip(label, 30)}"; their positions have changed, so the original target cannot be determined and nothing was executed; look at the new screen and choose again. // l10n:keep
        }
        is Result.Replaced -> "The original position is now "${ScreenFormat.clip(result.label, 30)}"; nothing was executed. Check the new screen and choose again." // l10n:keep
        is Result.Found -> error("A matched target has no refusal")
    }
}
