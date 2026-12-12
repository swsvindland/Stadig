package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.lift.core.LiftStore
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.bridgeCall
import org.swift.swiftkit.core.ClosableSwiftArena
import org.swift.swiftkit.core.SwiftArena

/**
 * Stadig Lift's records as a screen sees them: each call returns the history after it, or the problem Swift or the
 * JSON had (a file a newer app wrote is [dev.svindland.stadig.swift.BridgeProblem.NewerData], one that can't be opened,
 * read or written [dev.svindland.stadig.swift.BridgeProblem.Storage]), and never throws. Swift's store isn't safe to
 * share between threads, so every call comes from SwiftThread, and so does [close].
 */
interface StoreBridge {
    /** Every finished session, newest first. */
    fun history(): BridgeResult<HistoryScreen>

    /**
     * Saves [session] as finished at [nowMillis], in the zone it was started in, and returns the history after it.
     * Finishing again saves over the same record.
     */
    fun finish(
        session: RealSessionBridge,
        nowMillis: Long,
    ): BridgeResult<HistoryScreen>

    /** Frees what Swift holds for the store. It is not used afterwards; a second call does nothing. */
    fun close() {}
}

/**
 * The bridge over Swift's `LiftStore`: SystemRecords' RecordDatabase in the file at the path it is opened with
 * ([dev.svindland.stadig.swift.liftStorePath] in the app). Swift sends the history as JSON (BridgeJSON.swift), which
 * this decodes strictly into [HistoryScreen]; every record, day and count is Swift's. [open] opens the store from an
 * arena; it runs on first use, so on SwiftThread, and a failed open (a newer file) is tried again on the next call.
 *
 * The arenas, with a session: each bridge has a confined arena of its own, made on its first call and closed by its
 * own close, on SwiftThread. This one's holds the store and nothing else; a [RealSessionBridge]'s holds its session.
 * [finish] lends both to Swift for the one call, through the session bridge, so a closed session or a closed store
 * fails the call before Swift is reached, never on freed memory. Swift's `finish` keeps neither, and returns a string,
 * so neither arena holds anything of the other's and either may close first. In the app a session closes with its
 * ViewModel, and the store, one per process, outlives every session: sessions close first, the store last.
 */
class RealStoreBridge(
    private val open: (SwiftArena) -> LiftStore,
) : StoreBridge {
    /** The store in the SQLite file at [path], created with its folder if it isn't there. */
    constructor(path: String) : this({ arena -> LiftStore.init(path, arena) })

    // Kept if open fails, so a second try doesn't leave the first arena behind (as RealSessionBridge does).
    private var arena: ClosableSwiftArena? = null
    private var closed = false
    private val store by lazy { open(arena ?: SwiftArena.ofConfined().also { arena = it }) }

    override fun history(): BridgeResult<HistoryScreen> = decoded { store.historyJSON() }

    override fun finish(
        session: RealSessionBridge,
        nowMillis: Long,
    ): BridgeResult<HistoryScreen> =
        // The session's check comes first, so a closed session doesn't open the store.
        decoded { session.withSession { it.finish(store, nowMillis) } }

    /**
     * Swift's answer, decoded. A LiftCoreError (a newer file, a store that failed), JSON that breaks the contract, a
     * call after [close], or anything else becomes a [BridgeResult.Failed], logged.
     */
    private fun decoded(call: () -> String): BridgeResult<HistoryScreen> =
        bridgeCall(TAG) {
            // After close() the store's memory is freed: a call must fail here, not reach it.
            check(!closed) { "The store was closed" }
            BridgeJson.decodeFromString<HistoryScreen>(call())
        }

    override fun close() {
        // Closing a confined arena twice throws, and before the first call there is none to close.
        closed = true
        arena?.close()
        arena = null
    }

    private companion object {
        const val TAG = "RealStoreBridge"
    }
}
