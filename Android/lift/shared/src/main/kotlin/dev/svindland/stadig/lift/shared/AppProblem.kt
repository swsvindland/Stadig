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
    /** What Try again does: sends the same answer again, or reads again. */
    val again: () -> Unit,
)
