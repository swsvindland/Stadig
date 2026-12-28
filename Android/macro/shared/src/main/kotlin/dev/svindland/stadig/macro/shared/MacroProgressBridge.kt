package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/**
 * Progress's calls: a part of [MacroAppBridge], which says what every call has in common. Reading them keeps the day's scores, as every page does,
 * which is no write that a page hears of: the status stays where it was.
 */
interface MacroProgressBridge {
    /** The Progress tab over the request's range. Another range is answered from the analysis there is. */
    suspend fun progress(
        request: MacroProgressRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroProgressScreen>

    /** Your shape, with how each score has moved this month. */
    suspend fun shape(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroShapeScreen>

    /**
     * The studies behind the numbers of the page iOS calls [screen], "progress.weight", as Swift lists them; "settings" has every one. Only
     * Today's depend on what the person tracks. A page Swift has none for is a failure.
     */
    suspend fun sources(
        screen: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SourcesView>
}

/** Progress's calls over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroProgressBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroProgressBridge {
    override suspend fun progress(
        request: MacroProgressRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroProgressScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroProgressScreen>(app.use { it.progressJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun shape(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroShapeScreen> =
        swiftCall(TAG) { bridgeJson<MacroShapeScreen>(app.use { it.shapeJSON(nowMillis, zoneId) }) }

    override suspend fun sources(
        screen: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SourcesView> =
        swiftCall(TAG) { bridgeJson<SourcesView>(app.use { it.sourcesJSON(screen, nowMillis, zoneId) }) }

    private companion object {
        const val TAG = "RealMacroProgressBridge"
    }
}

/** The Progress tab over [range], with the clock and zone of now. */
suspend fun MacroAppModel.progress(range: MacroRange): BridgeResult<MacroProgressScreen> =
    ask { nowMillis, zoneId -> progress(MacroProgressRequest(range.days), nowMillis, zoneId) }

/** Your shape, with the clock and zone of now. */
suspend fun MacroAppModel.shape(): BridgeResult<MacroShapeScreen> =
    ask {
        nowMillis,
        zoneId,
        ->
        shape(nowMillis, zoneId)
    }

/** The studies behind the numbers of the page iOS calls [screen]. */
suspend fun MacroAppModel.sources(screen: String): BridgeResult<SourcesView> =
    ask { nowMillis, zoneId -> sources(screen, nowMillis, zoneId) }
