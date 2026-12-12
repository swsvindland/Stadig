package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.lift.core.LiftStore
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall
import org.swift.swiftkit.core.SwiftArena

/**
 * Stadig Lift's records as a screen sees them: each call returns the history after it, or the problem Swift or the
 * JSON had (a file a newer app wrote is [dev.svindland.stadig.swift.BridgeProblem.NewerData], one that can't be opened,
 * read or written [dev.svindland.stadig.swift.BridgeProblem.Storage]), and never throws. Swift's store isn't safe to
 * share between threads, so each call hops to SwiftThread inside the bridge; [close] is plain and runs on SwiftThread.
 */
interface StoreBridge {
    /** Every finished session, newest first. */
    suspend fun history(): BridgeResult<HistoryScreen>

    /**
     * Saves [session] as finished at [nowMillis], in the zone it was started in, and returns the history after it.
     * Finishing again saves over the same record.
     */
    suspend fun finish(
        session: RealSessionBridge,
        nowMillis: Long,
    ): BridgeResult<HistoryScreen>

    /** Frees what Swift holds for the store. Call it on SwiftThread; it is not used afterwards, and a second call does nothing. */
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
    open: (SwiftArena) -> LiftStore,
) : StoreBridge {
    /** The store in the SQLite file at [path], created with its folder if it isn't there. */
    constructor(path: String) : this({ arena -> LiftStore.init(path, arena) })

    // A failed open keeps its arena for the next try (SwiftHandle's rule), so a retry leaves none behind.
    private val store = SwiftHandle(open)

    override suspend fun history(): BridgeResult<HistoryScreen> =
        swiftCall(TAG) { bridgeJson<HistoryScreen>(store.use { it.historyJSON() }) }

    override suspend fun finish(
        session: RealSessionBridge,
        nowMillis: Long,
    ): BridgeResult<HistoryScreen> =
        swiftCall(TAG) {
            // A closed store fails before the session is opened, and a closed session (its check comes first inside
            // withSession) before the store is, so neither opens for a finish that can't happen.
            check(!store.isClosed) { "The store was closed" }
            bridgeJson<HistoryScreen>(
                session.withSession { live ->
                    store.use { live.finish(it, nowMillis) }
                },
            )
        }

    override fun close() = store.close()

    private companion object {
        const val TAG = "RealStoreBridge"
    }
}
