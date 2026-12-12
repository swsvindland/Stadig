package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.lift.core.SampleSession
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.bridgeCall
import org.swift.swiftkit.core.ClosableSwiftArena
import org.swift.swiftkit.core.SwiftArena
import java.time.ZoneId

/**
 * The session as the ViewModel sees it: each call returns the screen after it, or the problem Swift or the JSON had,
 * and never throws. Swift's session isn't safe to share between threads, so every call comes from SwiftThread, and so
 * does [close].
 */
interface SessionBridge {
    /** The screen as it stands. */
    fun screen(): BridgeResult<SessionScreen>

    /** Logs the current set with [rating] at [nowMillis], and returns the screen after it. */
    fun log(
        rating: Rating,
        nowMillis: Long,
    ): BridgeResult<SessionScreen>

    /** Frees what Swift holds for the session. The bridge is not used afterwards; a second call does nothing. */
    fun close() {}
}

/**
 * The bridge over LiftEngine's live session. Swift sends each screen as JSON (BridgeJSON.swift), which this decodes
 * strictly into [SessionScreen]; every rule and number is Swift's. [open] builds the session from an arena; it runs on
 * first use, so on SwiftThread rather than the main thread that built the ViewModel.
 *
 * The session lives in one confined arena, closed by [close]. A screen crosses as a string, so no Swift object reaches
 * Kotlin past the call. A finished session is saved through [RealStoreBridge.finish], which says how the session's
 * arena and the store's relate. (A confined arena in swiftkit-core 0.7.0 doesn't check the thread; it only closes. The
 * one-thread rule is SwiftThread's.)
 */
class RealSessionBridge(
    private val open: (SwiftArena) -> SampleSession,
) : SessionBridge {
    // Made with the session, on the first call, so on SwiftThread like every use and the close, not on the main thread
    // that built the ViewModel: a confined arena belongs to one thread, should swift-java start checking. Kept if open
    // fails, so a second try doesn't leave the first arena behind.
    private var arena: ClosableSwiftArena? = null
    private var closed = false
    private val session by lazy { open(arena ?: SwiftArena.ofConfined().also { arena = it }) }

    override fun screen(): BridgeResult<SessionScreen> = decoded { session.screen() }

    override fun log(
        rating: Rating,
        nowMillis: Long,
    ): BridgeResult<SessionScreen> = decoded { session.log(rating.raw, nowMillis) }

    /**
     * Swift's answer, decoded. A LiftCoreError (an unknown zone while opening, a rating Swift doesn't know), JSON that
     * breaks the contract, a call after [close], or anything else becomes a [BridgeResult.Failed], logged.
     */
    private fun decoded(call: () -> String): BridgeResult<SessionScreen> =
        bridgeCall(TAG) {
            // After close() the session's memory is freed: a call must fail here, not reach it.
            check(!closed) { "The session was closed" }
            BridgeJson.decodeFromString<SessionScreen>(call())
        }

    /**
     * [call] with Swift's session, opened if this is its first use: how [RealStoreBridge.finish] reaches it, so the
     * session's own check applies. Throws after [close]; call it inside a `bridgeCall`, on SwiftThread.
     */
    internal fun <T> withSession(call: (SampleSession) -> T): T {
        check(!closed) { "The session was closed" }
        return call(session)
    }

    override fun close() {
        // Closing a confined arena twice throws, and before the first call there is none to close.
        closed = true
        arena?.close()
        arena = null
    }

    private companion object {
        const val TAG = "RealSessionBridge"
    }
}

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
