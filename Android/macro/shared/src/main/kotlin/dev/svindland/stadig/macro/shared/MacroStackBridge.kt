package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/**
 * The stack of supplements with its editor, the cut-back on caffeine, and the switches of what's tracked: a part of [MacroAppBridge], which
 * says what every call has in common.
 */
interface MacroStackBridge {
    /** What's kept, and what of it is paused. */
    suspend fun supplements(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSupplementsScreen>

    /** The editor on a supplement or a new one, and what's to be said of what has been typed in it. Nothing is saved. */
    suspend fun supplementEditor(
        request: MacroSupplementEditorRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSupplementEditorScreen>

    /** The person's bottles and the label database's that have what's typed. */
    suspend fun supplementMatches(
        search: MacroSupplementSearch,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSupplementMatches>

    /** Saves a supplement, one however often it's sent. A new one turns supplements on. */
    suspend fun saveSupplement(
        save: MacroSupplementSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Pauses one from the list or takes it up again, and changes nothing else of it. */
    suspend fun pauseSupplement(
        pause: MacroSupplementPause,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Takes one out of the stack. What was taken of it goes on counting on its days. */
    suspend fun removeSupplement(
        remove: MacroSupplementRemove,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** The cut-back that runs, or one to start as it's been set up so far. */
    suspend fun caffeine(
        request: MacroCaffeineRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroCaffeineScreen>

    /** Settings' Tracking. */
    suspend fun tracking(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTracking>

    /** Changes one of what's tracked. Meal timing turned off ends the fast that runs. */
    suspend fun changeTracking(
        change: MacroTrackingChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroStackBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroStackBridge {
    override suspend fun supplements(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSupplementsScreen> =
        swiftCall(TAG) { bridgeJson<MacroSupplementsScreen>(app.use { it.supplementsJSON(nowMillis, zoneId) }) }

    override suspend fun supplementEditor(
        request: MacroSupplementEditorRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSupplementEditorScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroSupplementEditorScreen>(app.use { it.supplementEditorJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun supplementMatches(
        search: MacroSupplementSearch,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSupplementMatches> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(search)
            bridgeJson<MacroSupplementMatches>(app.use { it.supplementMatchesJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun saveSupplement(
        save: MacroSupplementSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(save)
            bridgeJson<MacroReceipt>(app.use { it.saveSupplementJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun pauseSupplement(
        pause: MacroSupplementPause,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(pause)
            bridgeJson<MacroReceipt>(app.use { it.pauseSupplementJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun removeSupplement(
        remove: MacroSupplementRemove,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(remove)
            bridgeJson<MacroReceipt>(app.use { it.removeSupplementJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun caffeine(
        request: MacroCaffeineRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroCaffeineScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroCaffeineScreen>(app.use { it.caffeineJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun tracking(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTracking> =
        swiftCall(TAG) { bridgeJson<MacroTracking>(app.use { it.trackingJSON(nowMillis, zoneId) }) }

    override suspend fun changeTracking(
        change: MacroTrackingChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(change)
            bridgeJson<MacroReceipt>(app.use { it.changeTrackingJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroStackBridge"
    }
}
