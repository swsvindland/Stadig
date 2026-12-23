package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

/**
 * One mobility test while it's taken: the mirror of LiftCore's `MobilityTestView` (mobility-tests.json holds the two to one shape).
 * It's the session's, and shaped so a page of several can show each. Swift starts and stops a hold; Kotlin only shows the time
 * going by, and asks for the stop when [holdEndsAtMillis] comes.
 */
@Serializable
data class MobilityTestView(
    /** The engine's name for the test, which nothing here reads: it tells one from another. */
    val test: String,
    val label: String,
    /** How it's done. */
    val instructions: String,
    /** A hold against the clock; else it's rated. */
    val timed: Boolean,
    /** What a rated test is rated as, worst first; none for a hold. */
    val ratings: List<String>,
    /** The place in [ratings] picked, from 0. */
    val rating: Int?,
    /** When the hold was last started. */
    val holdStartedMillis: Long?,
    /** While it runs, when it stops by itself: the longest hold that counts. */
    val holdEndsAtMillis: Long?,
    /** The whole seconds held, once it's stopped. */
    val heldSeconds: Int?,
    val painful: Boolean,
    /** It hurt and there's no result yet, which the pain is kept with. */
    val needsResult: Boolean,
    /** There's a result to save: a hold that's stopped, or a rating picked. */
    val hasResult: Boolean,
)
