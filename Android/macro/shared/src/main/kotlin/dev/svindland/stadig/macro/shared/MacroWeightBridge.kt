package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** What waits on Today, its marks, and the weigh-in: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroWeightBridge {
    /** What's waiting on Today, its Weight tile and the day's mark. */
    suspend fun todayMore(
        request: MacroTodayMoreRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTodayMore>

    /** Logs the foods a What fits row offered, once however often the action is sent. */
    suspend fun logFits(
        request: MacroFitsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** Marks a day, or takes its mark back. The same sent twice comes to the same. */
    suspend fun markDay(
        request: MacroDayStateRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** The weigh-in's sheet. Saves nothing. */
    suspend fun weighIn(
        request: MacroWeighInRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroWeighInScreen>

    /** Saves a weigh-in, or ignores, uses again or deletes one, once however often the action is sent. */
    suspend fun saveWeighIn(
        save: MacroWeighInSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroWeightBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroWeightBridge {
    override suspend fun todayMore(
        request: MacroTodayMoreRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTodayMore> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroTodayMore>(app.use { it.todayMoreJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun logFits(
        request: MacroFitsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.logFitsJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun markDay(
        request: MacroDayStateRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.markDayJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun weighIn(
        request: MacroWeighInRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroWeighInScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroWeighInScreen>(app.use { it.weighInJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun saveWeighIn(
        save: MacroWeighInSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(save)
            bridgeJson<MacroReceipt>(app.use { it.saveWeighInJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroWeightBridge"
    }
}

/** What's waiting on Today and what's under it, with the clock and zone of now, but for what's been put away on this phone. */
suspend fun MacroAppModel.todayMore(): BridgeResult<MacroTodayMore> =
    ask { nowMillis, zoneId -> todayMore(MacroTodayMoreRequest(hidden = putAway.value), nowMillis, zoneId) }

/**
 * Logs what a What fits [row] offered. It's the evening's one dinner, so unlike a chip's, taps on the same row are one [action] until
 * Swift has answered it: with another it would be logged twice, and Undo would take back only the last. From then on the row is to take
 * no tap until the page has been read again ([MacroTodayMore.revision]), and one after that is another action. The same foods have the
 * same id when they're offered again, after an Undo or the next evening, and under the old action they'd be said to be logged and not be.
 */
suspend fun MacroAppModel.logFits(
    action: String,
    row: MacroUpNextItem,
): BridgeResult<MacroReceipt> {
    val request = MacroFitsRequest(action, row.id)
    val one = row.foods.singleOrNull()
    val tap = MacroTap(MacroDoing.SAVE, one?.fullName, foods = row.foods.size.takeIf { one == null })
    return receipt(action, tap, action) { nowMillis, zoneId -> logFits(request, nowMillis, zoneId) }
}

/**
 * Marks a day, or takes its mark back when [state] is null. It's about that day, so whatever the day is marked next settles one that failed.
 * It's two writes, and the mark can be in when it fails.
 */
suspend fun MacroAppModel.markDay(
    day: String,
    state: String?,
): BridgeResult<MacroReceipt> {
    val request = MacroDayStateRequest(day, state)
    return receipt(MarkOf(day), MacroTap(MacroDoing.MARK, null), halfWay = true) { nowMillis, zoneId ->
        markDay(request, nowMillis, zoneId)
    }
}

/** Marks [day] with this one of its choices, or takes the mark back when that's the one it has. */
suspend fun MacroAppModel.mark(
    day: MacroDayState,
    choice: MacroChoice,
): BridgeResult<MacroReceipt> = markDay(day.day, choice.id.takeIf { it != day.chosen })

/** What marking this [day] is about. */
private data class MarkOf(
    val day: String,
)

/** The weigh-in's sheet, with the clock and zone of now. */
suspend fun MacroAppModel.weighIn(request: MacroWeighInRequest): BridgeResult<MacroWeighInScreen> =
    ask { nowMillis, zoneId -> weighIn(request, nowMillis, zoneId) }

/**
 * Saves the sheet's weigh-in, or does something to one that's kept, which is what it's [about]: the same done again is the end of what
 * failed before. Without a [tap] nothing is said of what goes wrong: the sheet does that itself, for what it's open to save.
 */
internal suspend fun MacroAppModel.saveWeighIn(
    save: MacroWeighInSave,
    about: Any,
    tap: MacroTap? = null,
): BridgeResult<MacroReceipt> = receipt(about, tap) { nowMillis, zoneId -> saveWeighIn(save, nowMillis, zoneId) }
