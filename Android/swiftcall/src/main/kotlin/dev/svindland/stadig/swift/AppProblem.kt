package dev.svindland.stadig.swift

/**
 * Something that failed while the app was open, for the screen that is showing to say with a button to try again (P77). Whoever
 * made the call says it, in the app's [ProblemPlace]: only they know what it was for and how to make it again.
 */
class AppProblem(
    /** What went wrong, for the few kinds a screen tells apart. */
    val problem: BridgeProblem,
    /** Something the person did wasn't saved. Else it was only a read that failed. */
    val write: Boolean,
    /** The person dismissed it: whatever of it still waits to be sent is let go. What is out already can't be called back. */
    val letGo: () -> Unit = {},
    /**
     * It can't be sent again as it was, and what's left is for the person to do in the session: put a number right, say how many it was,
     * or see that the set isn't there any more. Nothing offers to try it again.
     */
    val inTheSession: Boolean = false,
    /** What trying again does with this one: sends the same answer again, or reads again. */
    val again: () -> Unit,
) {
    /**
     * Whether trying again can come to anything. What Swift has no meaning for it refuses every time: an injury that has ended, a slot that
     * has gone. And what a newer app has written stays so until this one is updated. There's only to let go of those.
     */
    val canTryAgain: Boolean
        get() = !inTheSession && problem != BridgeProblem.InvalidInput && problem != BridgeProblem.NewerData
}

/** Where an app keeps what failed until it's put right, for whichever screen is showing to say. It's the app's own model. */
interface ProblemPlace {
    /** Keeps [problem] until [settle] is called with the same [about], or the person lets go of it. A newer one about the same takes its place. */
    fun say(
        about: Any,
        problem: AppProblem,
    )

    /** What was said about [about] is over. With [only], it's over if that's what is said, and not if a newer one has taken its place. */
    fun settle(
        about: Any,
        only: AppProblem? = null,
    )
}

/**
 * What one ViewModel has said in the app's [place]. That outlives the ViewModel, and a problem that only the ViewModel could have tried
 * again is over when it goes: its button would do nothing, for good.
 *
 * Two can say something about the same: Plan and Today each have the life modes' sheet. The newest is the one that's said, and once the
 * same is saved from either, what's left of it is over, whoever said it: tried again, it would be made twice, or put back as it was. One
 * that goes takes only what it said itself.
 */
class OwnProblems(
    private val place: ProblemPlace,
) {
    private val own = mutableMapOf<Any, AppProblem>()

    fun say(
        about: Any,
        problem: AppProblem,
    ) {
        own[about] = problem
        place.say(about, problem)
    }

    /** What was said about [about] is over, by this one or another. */
    fun settle(about: Any) {
        own -= about
        place.settle(about)
    }

    /** The ViewModel is cleared. */
    fun letGo() {
        own.forEach { (about, problem) -> place.settle(about, only = problem) }
        own.clear()
    }
}
