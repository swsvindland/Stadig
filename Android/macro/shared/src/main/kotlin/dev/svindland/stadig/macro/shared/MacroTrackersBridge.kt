package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/**
 * What's tracked beside the food, and the taps on it: a part of [MacroAppBridge], which says what every call has in common. A tap is done
 * once however often its action is sent. No page has a day ahead to mark, and Swift refuses one.
 */
interface MacroTrackersBridge {
    /** A day's water, caffeine, doses and meal times. What was tapped is in it before anything has settled. */
    suspend fun trackers(
        request: MacroTrackersRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTrackers>

    /** Marks doses taken or skipped, or takes their marks off. "Take all" has an Undo. */
    suspend fun markDoses(
        mark: MacroDoseMark,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Takes one dose more than the plan has. */
    suspend fun takeExtra(
        request: MacroExtraRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Deletes doses taken outside the plan. */
    suspend fun deleteDoses(
        request: MacroDosesRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Adds a glass of water. */
    suspend fun addWater(
        request: MacroWaterRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Logs a drink that was offered. */
    suspend fun logDrink(
        request: MacroDrinkRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroTrackersBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroTrackersBridge {
    override suspend fun trackers(
        request: MacroTrackersRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTrackers> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroTrackers>(app.use { it.trackersJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun markDoses(
        mark: MacroDoseMark,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(mark)
            bridgeJson<MacroReceipt>(app.use { it.markDosesJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun takeExtra(
        request: MacroExtraRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.takeExtraJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun deleteDoses(
        request: MacroDosesRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.deleteDosesJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun addWater(
        request: MacroWaterRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.addWaterJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun logDrink(
        request: MacroDrinkRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.logDrinkJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroTrackersBridge"
    }
}
