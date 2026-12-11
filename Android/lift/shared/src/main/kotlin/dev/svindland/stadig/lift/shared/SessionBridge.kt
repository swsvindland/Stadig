package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.lift.core.SampleSession
import dev.svindland.stadig.lift.core.SetPrompt
import org.swift.swiftkit.core.ClosableSwiftArena
import org.swift.swiftkit.core.SwiftArena
import java.time.ZoneId
import java.util.Optional

/**
 * One set as the person sees it before doing it: the fields of the Swift bridge's `SetPrompt`, copied out as plain
 * Kotlin so no object Swift owns leaves [RealSessionBridge] (and so the ViewModel's tests need no native library).
 */
data class Prompt(
    val exerciseName: String,
    /** 1-based, counted apart for warm-ups and work: "Warm-up 1 of 2", "Set 2 of 3". */
    val setNumber: Int,
    val setCount: Int,
    val targetReps: Int,
    /** Null when the set has no load to show: a bodyweight set, or a weight still to be found. */
    val loadKg: Double?,
    val isWarmup: Boolean,
)

/**
 * The session as the ViewModel sees it. Swift's session isn't safe to share between threads, so every call comes
 * from one thread at a time (the ViewModel's single-threaded dispatcher), and so does [close].
 */
interface SessionBridge {
    fun current(): Prompt?

    /** Logs the current set with a rating ("green", "orange" or "red") and returns the next prompt. */
    fun log(
        rating: String,
        nowMillis: Long,
    ): Prompt?

    /** Sets done and sets in the whole session. */
    val progress: Pair<Int, Int>

    /** Whether every set has been logged: Swift's answer, which the screen shows as it is. */
    val isComplete: Boolean

    /** Frees what Swift holds for the session. The bridge is not used afterwards; a second call does nothing. */
    fun close() {}
}

/**
 * The bridge over LiftEngine's live session. It maps field by field and does nothing else: every rule and number
 * is Swift's. [open] builds the session from an arena; it runs on first use, so on the caller's thread rather than
 * the main one that built the ViewModel.
 *
 * The session lives in one confined arena, closed by [close]. Each prompt Swift returns is read and freed in an
 * arena of its own, so nothing accumulates however long the session runs. (A confined arena in swiftkit-core 0.7.0
 * doesn't check the thread; it only closes. The one-thread rule is the ViewModel's dispatcher's.)
 */
class RealSessionBridge(
    private val open: (SwiftArena) -> SampleSession,
) : SessionBridge {
    // Made with the session, on the first call, so on the dispatcher's thread like every use and the close, not on
    // the main thread that built the ViewModel: a confined arena belongs to one thread, should swift-java start
    // checking. Kept if open fails, so a second try doesn't leave the first arena behind.
    private var arena: ClosableSwiftArena? = null
    private val session by lazy { open(arena ?: SwiftArena.ofConfined().also { arena = it }) }

    override fun current(): Prompt? = read { scratch -> session.current(scratch) }

    override fun log(
        rating: String,
        nowMillis: Long,
    ): Prompt? = read { scratch -> session.log(rating, nowMillis, scratch) }

    /** Runs a call that returns Swift's prompt in an arena of its own, and copies it out before the arena frees it. */
    private fun read(call: (SwiftArena) -> Optional<SetPrompt>): Prompt? =
        SwiftArena.ofConfined().use { scratch ->
            call(scratch).map { it.toPrompt() }.orElse(null)
        }

    override val progress: Pair<Int, Int>
        get() = session.setsDone to session.setsTotal

    override val isComplete: Boolean
        get() = session.isComplete

    override fun close() {
        // Closing a confined arena twice throws, and before the first call there is none to close.
        arena?.close()
        arena = null
    }
}

private fun SetPrompt.toPrompt(): Prompt =
    Prompt(
        exerciseName = exerciseName,
        setNumber = setNumber,
        setCount = setCount,
        targetReps = targetReps,
        loadKg = loadKg.let { if (it.isPresent) it.asDouble else null },
        isWarmup = isWarmup,
    )

/**
 * The sample session over the live Swift engine, starting now in the device's time zone: what each app's activity
 * hands its ViewModel store, so a phone and a watch build it the same way.
 */
fun newSampleSessionViewModel(): SampleSessionViewModel {
    val clock = { System.currentTimeMillis() }
    val startMillis = clock()
    val timeZoneID = ZoneId.systemDefault().id
    return SampleSessionViewModel(
        bridge = RealSessionBridge { arena -> SampleSession.init(startMillis, timeZoneID, arena) },
        clock = clock,
    )
}
