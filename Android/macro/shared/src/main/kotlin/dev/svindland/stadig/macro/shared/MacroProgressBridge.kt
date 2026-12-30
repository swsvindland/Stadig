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

    /** Every nutrient followed. */
    suspend fun nutrients(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroNutrientsScreen>

    /** This week's food on Today. With the request's `search` it may read the catalog. */
    suspend fun weekFood(
        request: MacroWeekFoodRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroWeekFood>

    /** Logs the food a fix offered, once however often the action is sent. One it doesn't have on offer any more is refused. */
    suspend fun logFix(
        request: MacroFixRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Until when what's in the request is put away, with all that still is. Nothing is saved: the list is the phone's ([PutAwayStore]). */
    suspend fun putAway(
        request: MacroPutAwayRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPutAwayList>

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

    override suspend fun nutrients(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroNutrientsScreen> =
        swiftCall(TAG) { bridgeJson<MacroNutrientsScreen>(app.use { it.nutrientsJSON(nowMillis, zoneId) }) }

    override suspend fun weekFood(
        request: MacroWeekFoodRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroWeekFood> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroWeekFood>(app.use { it.weekFoodJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun logFix(
        request: MacroFixRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.logFixJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun putAway(
        request: MacroPutAwayRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPutAwayList> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroPutAwayList>(app.use { it.putAwayJSON(sent, nowMillis, zoneId) })
        }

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

/** Every nutrient, with the clock and zone of now. */
suspend fun MacroAppModel.nutrients(): BridgeResult<MacroNutrientsScreen> =
    ask {
        nowMillis,
        zoneId,
        ->
        nutrients(nowMillis, zoneId)
    }

/** This week's food, without what's been put away. With [search] its fix's food is looked for if it hasn't been. */
suspend fun MacroAppModel.weekFood(search: Boolean): BridgeResult<MacroWeekFood> =
    ask { nowMillis, zoneId -> weekFood(MacroWeekFoodRequest(putAway.value, search), nowMillis, zoneId) }

/**
 * Logs the [food] of a fix at the portion it's offered at. As with What fits, taps on the same one are one [action] until Swift has answered
 * it.
 */
suspend fun MacroAppModel.logFix(
    action: String,
    food: MacroFixFood,
): BridgeResult<MacroReceipt> {
    val request = MacroFixRequest(action, food.id)
    return receipt(
        action,
        MacroTap(MacroDoing.SAVE, food.name),
        action,
    ) { nowMillis, zoneId -> logFix(request, nowMillis, zoneId) }
}

/** The studies behind the numbers of the page iOS calls [screen]. */
suspend fun MacroAppModel.sources(screen: String): BridgeResult<SourcesView> =
    ask { nowMillis, zoneId -> sources(screen, nowMillis, zoneId) }
