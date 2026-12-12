package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.lift.core.SampleSession
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall
import org.swift.swiftkit.core.SwiftArena
import java.time.ZoneId

/**
 * The session as the ViewModel sees it: each call returns the screen after it, or the problem Swift or the JSON had,
 * and never throws. Swift's session isn't safe to share between threads, so each call hops to SwiftThread inside the
 * bridge, whatever dispatcher it is made from; [close] is plain and runs on SwiftThread.
 */
interface SessionBridge {
    /** The screen as it stands. */
    suspend fun screen(): BridgeResult<SessionScreen>

    /** Logs the current set with [rating] at [nowMillis], and returns the screen after it. */
    suspend fun log(
        rating: Rating,
        nowMillis: Long,
    ): BridgeResult<SessionScreen>

    /** Frees what Swift holds for the session. Call it on SwiftThread; the bridge is not used afterwards, and a second call does nothing. */
    fun close() {}
}

/**
 * The bridge over LiftEngine's live session. Swift sends each screen as JSON (BridgeJSON.swift), which this decodes
 * strictly into [SessionScreen]; every rule and number is Swift's. [open] builds the session from an arena; it runs on
 * first use, so on SwiftThread rather than the main thread that built the ViewModel.
 *
 * The session lives in a [SwiftHandle]: one confined arena, closed by [close], and used only on SwiftThread, which the
 * handle checks. A screen crosses as a string, so no Swift object reaches Kotlin past the call. A finished session is
 * saved through [RealStoreBridge.finish], which says how the session's arena and the store's relate.
 */
class RealSessionBridge(
    open: (SwiftArena) -> SampleSession,
) : SessionBridge {
    private val session = SwiftHandle(open)

    override suspend fun screen(): BridgeResult<SessionScreen> = decoded { it.screen() }

    override suspend fun log(
        rating: Rating,
        nowMillis: Long,
    ): BridgeResult<SessionScreen> = decoded { it.log(rating.raw, nowMillis) }

    /**
     * Swift's answer, decoded. A LiftCoreError (an unknown zone while opening, a rating Swift doesn't know), JSON that
     * breaks the contract, a call after [close], or anything else becomes a [BridgeResult.Failed], logged.
     */
    private suspend fun decoded(call: (SampleSession) -> String): BridgeResult<SessionScreen> =
        swiftCall(TAG) { bridgeJson<SessionScreen>(session.use(call)) }

    /**
     * [call] with Swift's session, opened if this is its first use: how [RealStoreBridge.finish] reaches it, so the
     * handle's checks apply. Throws after [close] and off SwiftThread; call it inside a `bridgeCall`.
     */
    internal fun <T> withSession(call: (SampleSession) -> T): T = session.use(call)

    override fun close() = session.close()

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
