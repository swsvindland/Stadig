package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** A food's amount, and quick add: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroAmountBridge {
    /** A food's amount as its sheet opens, or after a key. */
    suspend fun amount(
        request: MacroAmountRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAmountScreen>

    /** Saves an amount, a time or both, or logs the food, once however often the action is sent. */
    suspend fun saveAmount(
        save: MacroAmountSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** What a quick add comes to as it's typed. */
    suspend fun quickAdd(
        typed: MacroQuickAdd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroQuickAddScreen>

    /** Logs a quick add, once however often the action is sent. */
    suspend fun saveQuickAdd(
        save: MacroQuickAddSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroAmountBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroAmountBridge {
    override suspend fun amount(
        request: MacroAmountRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAmountScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroAmountScreen>(app.use { it.amountJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun saveAmount(
        save: MacroAmountSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(save)
            bridgeJson<MacroReceipt>(app.use { it.saveAmountJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun quickAdd(
        typed: MacroQuickAdd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroQuickAddScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(typed)
            bridgeJson<MacroQuickAddScreen>(app.use { it.quickAddJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun saveQuickAdd(
        save: MacroQuickAddSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(save)
            bridgeJson<MacroReceipt>(app.use { it.saveQuickAddJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroAmountBridge"
    }
}

/** A food's amount, with the clock and zone of now. */
suspend fun MacroAppModel.amount(request: MacroAmountRequest): BridgeResult<MacroAmountScreen> =
    ask { nowMillis, zoneId -> amount(request, nowMillis, zoneId) }

/**
 * Saves an amount or logs the food, which is what it's [about]: Save pressed again on its sheet is the end of what failed before. The
 * sheet says what goes wrong.
 */
internal suspend fun MacroAppModel.saveAmount(
    save: MacroAmountSave,
    about: Any,
): BridgeResult<MacroReceipt> = receipt(about, tap = null) { nowMillis, zoneId -> saveAmount(save, nowMillis, zoneId) }

/** What a quick add comes to, with the clock and zone of now. */
suspend fun MacroAppModel.quickAdd(typed: MacroQuickAdd): BridgeResult<MacroQuickAddScreen> =
    ask { nowMillis, zoneId -> quickAdd(typed, nowMillis, zoneId) }

/** Logs a quick add. It's [about] its sheet's one food, as [saveAmount] is. */
internal suspend fun MacroAppModel.saveQuickAdd(
    save: MacroQuickAddSave,
    about: Any,
): BridgeResult<MacroReceipt> =
    receipt(about, tap = null) { nowMillis, zoneId -> saveQuickAdd(save, nowMillis, zoneId) }
