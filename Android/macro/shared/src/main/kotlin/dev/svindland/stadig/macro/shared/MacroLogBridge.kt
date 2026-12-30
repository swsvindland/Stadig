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

    /**
     * Takes back the action whose receipt had [token], while it's one of the last eight and nothing it changed has been changed since;
     * after that it does nothing, and says so.
     */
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

/** Logs something again. [name] is the food's or the meal's as the page has it; null for a whole day's meals. */
suspend fun MacroAppModel.logAgain(
    request: MacroAgainRequest,
    name: String?,
): BridgeResult<MacroReceipt> {
    val tap = MacroTap(MacroDoing.SAVE, name)
    return receipt(request.about, tap) { nowMillis, zoneId -> logAgain(request, nowMillis, zoneId) }
}

/**
 * Another tap on a food or a chip logs another, so each is about itself. Another on a usual meal is for the same row, and logs nothing
 * while all of it is in, so it's about the row: the day and the time, whatever is offered there by then ([MacroAgainRequest.ids]). A
 * whole day is about the day.
 */
private val MacroAgainRequest.about: Any
    get() =
        if (kind == MacroAgain.USUAL || kind == MacroAgain.ALL_USUAL) {
            copy(action = "", visit = 0, ids = emptyList())
        } else {
            action
        }

/** Deletes foods. [name] is the one food's, or the meal's they are. */
suspend fun MacroAppModel.deleteFoods(
    request: MacroFoodsRequest,
    name: String?,
): BridgeResult<MacroReceipt> {
    val foods = request.copy(action = "")
    val tap = MacroTap(MacroDoing.DELETE, name)
    return receipt(foods, tap, row = request.row) { nowMillis, zoneId -> deleteFoods(request, nowMillis, zoneId) }
}

/** The same for the one food an open sheet is of, which is what it's [about]. The sheet says what goes wrong. */
internal suspend fun MacroAppModel.deleteFood(
    request: MacroFoodsRequest,
    about: Any,
): BridgeResult<MacroReceipt> =
    receipt(about, tap = null, row = request.row) { nowMillis, zoneId -> deleteFoods(request, nowMillis, zoneId) }

/** What stands for all of them ([MacroNews.row]). */
private val MacroFoodsRequest.row: String? get() = ids.firstOrNull()

/**
 * Takes back the action whose receipt had [token], and that receipt has been said. A move's is two writes, its foods put back and then its
 * copies deleted, and the first can be in when it fails.
 */
suspend fun MacroAppModel.undo(token: Int): BridgeResult<MacroReceipt> {
    undoTaken(token)
    val tap = MacroTap(MacroDoing.UNDO, null)
    return receipt(UndoOf(token), tap, halfWay = true) { nowMillis, zoneId -> undo(token, nowMillis, zoneId) }
}

/** What an Undo is about: its own action, which can still be taken back after another has been, or has failed to be. */
private data class UndoOf(
    val token: Int,
)

/** [MacroAppModel.write] for a call whose whole answer is a receipt. */
internal suspend fun MacroAppModel.receipt(
    about: Any,
    tap: MacroTap?,
    action: String? = null,
    halfWay: Boolean = false,
    row: String? = null,
    call: suspend MacroAppBridge.(nowMillis: Long, zoneId: String) -> BridgeResult<MacroReceipt>,
): BridgeResult<MacroReceipt> =
    write(about, tap, MacroReceipt::status, { it }, call, action = action, halfWay = halfWay, row = row)
