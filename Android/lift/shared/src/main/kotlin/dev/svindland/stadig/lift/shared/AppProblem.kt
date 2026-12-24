package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem

/**
 * Something that failed while the app was open, for the screen that is showing to say with a button to try again (P77). Whoever
 * made the call says it, on [LiftAppModel.say]: only they know what it was for and how to make it again.
 */
class AppProblem(
    /** What went wrong, for the few kinds a screen tells apart. */
    val problem: BridgeProblem,
    /** Something the person did wasn't saved. Else it was only a read that failed. */
    val write: Boolean,
    /** The person dismissed it: whatever of it still waits to be sent is let go. What is out already can't be called back. */
    val letGo: () -> Unit = {},
    /** What trying again does with this one: sends the same answer again, or reads again. */
    val again: () -> Unit,
)

/**
 * What one ViewModel has said on [LiftAppModel.say]. The model outlives the ViewModel, and a problem that only the ViewModel could
 * have tried again is over when it goes: its button would do nothing, for good.
 *
 * Two can say something about the same: Plan and Today each have the life modes' sheet. Each says and settles its own, since what the
 * other couldn't save is still the other's to try again.
 */
internal class OwnProblems(
    private val model: LiftAppModel,
) {
    private data class Own(
        val by: OwnProblems,
        val about: Any,
    )

    private val own = mutableSetOf<Own>()

    fun say(
        about: Any,
        problem: AppProblem,
    ) {
        val mine = Own(this, about)
        own += mine
        model.say(mine, problem)
    }

    fun settle(about: Any) {
        val mine = Own(this, about)
        own -= mine
        model.settle(mine)
    }

    /** The ViewModel is cleared. */
    fun letGo() {
        own.forEach(model::settle)
        own.clear()
    }
}
