package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/**
 * A fast's sheet, and the taps on it: a part of [MacroAppBridge], which says what every call has in common. Whether a fast runs is worked
 * out from the food log each time, so logging a meal ends one and its Undo sets it running again.
 */
interface MacroFastBridge {
    /** The fast that runs, or one to start as it's been set up so far. */
    suspend fun fast(
        request: MacroFastRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFastScreen>

    /** Starts a fast, once however often it's sent and whatever becomes of the answer. The receipt has the goal it got. */
    suspend fun startFast(
        start: MacroFastStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Ends the fast that runs, at the moment End was tapped. */
    suspend fun endFast(
        end: MacroFastEnd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Gives the fast that runs another goal or another start, or says that the notes for a long one have been read. */
    suspend fun changeFast(
        edit: MacroFastEdit,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Takes a fast that's over off the record. There's no Undo, as on iOS. */
    suspend fun deleteFast(
        request: MacroFastDelete,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroFastBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroFastBridge {
    override suspend fun fast(
        request: MacroFastRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFastScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroFastScreen>(app.use { it.fastJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun startFast(
        start: MacroFastStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(start)
            bridgeJson<MacroReceipt>(app.use { it.startFastJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun endFast(
        end: MacroFastEnd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(end)
            bridgeJson<MacroReceipt>(app.use { it.endFastJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun changeFast(
        edit: MacroFastEdit,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(edit)
            bridgeJson<MacroReceipt>(app.use { it.changeFastJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun deleteFast(
        request: MacroFastDelete,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.deleteFastJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroFastBridge"
    }
}
