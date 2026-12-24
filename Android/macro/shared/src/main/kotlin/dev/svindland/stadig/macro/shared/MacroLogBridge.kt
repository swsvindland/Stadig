package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/**
 * The log's calls: a part of [MacroAppBridge], which says what every call has in common.
 *
 * A write answers as soon as the store has it, from the records Swift holds, and [settle] analyses after a run of them.
 * [MacroAppModel.write] sends the one and sees to the other, so a ViewModel goes through the functions on [MacroAppModel] below.
 */
interface MacroLogBridge {
    /** Analyses what was written since the last analysis, and saves what that has due; returns the status after. */
    suspend fun settle(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus>

    /** A day of the Log tab. */
    suspend fun logDay(
        request: MacroLogRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLogDay>

    /** Logs something again, once however often the action is sent. */
    suspend fun logAgain(
        request: MacroAgainRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Deletes foods, once however often the action is sent. */
    suspend fun deleteFoods(
        request: MacroFoodsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Takes back the action whose receipt had [token], while it's the last one; after that it does nothing, and says so. */
    suspend fun undo(
        token: Int,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>
}

/** The log's calls over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroLogBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroLogBridge {
    override suspend fun settle(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> =
        swiftCall(TAG) { bridgeJson<MacroAppStatus>(app.use { it.settleJSON(nowMillis, zoneId) }) }

    override suspend fun logDay(
        request: MacroLogRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLogDay> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroLogDay>(app.use { it.logDayJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun logAgain(
        request: MacroAgainRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.logAgainJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun deleteFoods(
        request: MacroFoodsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.deleteFoodsJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun undo(
        token: Int,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) { bridgeJson<MacroReceipt>(app.use { it.undoJSON(token, nowMillis, zoneId) }) }

    private companion object {
        const val TAG = "RealMacroLogBridge"
    }
}

/** A day of the Log tab, with the clock and zone of now. */
suspend fun MacroAppModel.logDay(request: MacroLogRequest): BridgeResult<MacroLogDay> =
    ask { nowMillis, zoneId -> logDay(request, nowMillis, zoneId) }

suspend fun MacroAppModel.logAgain(request: MacroAgainRequest): BridgeResult<MacroReceipt> =
    write(MacroReceipt::status) { nowMillis, zoneId -> logAgain(request, nowMillis, zoneId) }

suspend fun MacroAppModel.deleteFoods(request: MacroFoodsRequest): BridgeResult<MacroReceipt> =
    write(MacroReceipt::status) { nowMillis, zoneId -> deleteFoods(request, nowMillis, zoneId) }

/** Takes back the action whose receipt had [token]. */
suspend fun MacroAppModel.undo(token: Int): BridgeResult<MacroReceipt> =
    write(MacroReceipt::status) { nowMillis, zoneId -> undo(token, nowMillis, zoneId) }
