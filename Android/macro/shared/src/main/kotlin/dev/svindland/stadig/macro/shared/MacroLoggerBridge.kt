package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** The logger: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroLoggerBridge {
    /** What the logger lists. Without [MacroLoggerRequest.search] it's at once; a search can take a moment of the one thread. */
    suspend fun logger(
        request: MacroLoggerRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLoggerScreen>

    /** Logs from the logger, once however often the action is sent. */
    suspend fun loggerAdd(
        add: MacroLoggerAdd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** The time that's picked. */
    suspend fun loggerTime(
        time: MacroPickedTime,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLoggerTime>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroLoggerBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroLoggerBridge {
    override suspend fun logger(
        request: MacroLoggerRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLoggerScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroLoggerScreen>(app.use { it.loggerJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun loggerAdd(
        add: MacroLoggerAdd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(add)
            bridgeJson<MacroReceipt>(app.use { it.loggerAddJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun loggerTime(
        time: MacroPickedTime,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLoggerTime> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(time)
            bridgeJson<MacroLoggerTime>(app.use { it.loggerTimeJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroLoggerBridge"
    }
}

/** What the logger lists, with the clock and zone of now. */
suspend fun MacroAppModel.logger(request: MacroLoggerRequest): BridgeResult<MacroLoggerScreen> =
    ask { nowMillis, zoneId -> logger(request, nowMillis, zoneId) }

/** The time that's picked, with the clock and zone of now. */
suspend fun MacroAppModel.loggerTime(time: MacroPickedTime): BridgeResult<MacroLoggerTime> =
    ask { nowMillis, zoneId -> loggerTime(time, nowMillis, zoneId) }

/**
 * Logs from the logger. A failure is about [about] and is said by the food's or the meal's [name], where there's one; trying it again
 * sends the same [add], and [answered] hears of the answer either way. One that found nothing to log says nothing, and leaves a failure
 * there was.
 */
internal suspend fun MacroAppModel.loggerAdd(
    add: MacroLoggerAdd,
    about: Any,
    name: String?,
    answered: (MacroReceipt) -> Unit,
): BridgeResult<MacroReceipt> =
    write(
        about,
        MacroTap(MacroDoing.SAVE, name),
        status = MacroReceipt::status,
        receipt = { it },
        call = { nowMillis, zoneId ->
            loggerAdd(add, nowMillis, zoneId).also { if (it is BridgeResult.Ok) answered(it.value) }
        },
        action = add.action,
        putsRight = { it.kind != MacroReceipts.NOTHING },
    )
