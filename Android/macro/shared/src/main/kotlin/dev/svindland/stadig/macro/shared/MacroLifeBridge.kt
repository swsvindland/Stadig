package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** The finish line and the life modes: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroLifeBridge {
    /** The finish line's sheet as it opens and after each key. Saves nothing. */
    suspend fun finishLine(
        request: MacroFinishLineRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFinishLineScreen>

    /** Sets the finish line, or goes back to the default. */
    suspend fun saveFinishLine(
        save: MacroFinishLineSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult>

    /** A life mode's sheet as it opens and after each change to it. Saves nothing. */
    suspend fun lifeMode(
        request: MacroLifeRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLifeAnswer>

    /** Saves, ends or deletes a life mode. */
    suspend fun saveLifeMode(
        save: MacroLifeSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroLifeBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroLifeBridge {
    override suspend fun finishLine(
        request: MacroFinishLineRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFinishLineScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroFinishLineScreen>(app.use { it.finishLineJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun saveFinishLine(
        save: MacroFinishLineSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(save)
            bridgeJson<MacroPlanResult>(app.use { it.saveFinishLineJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun lifeMode(
        request: MacroLifeRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLifeAnswer> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroLifeAnswer>(app.use { it.lifeModeJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun saveLifeMode(
        save: MacroLifeSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(save)
            bridgeJson<MacroPlanResult>(app.use { it.saveLifeModeJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroLifeBridge"
    }
}

/** The finish line's sheet, with the clock and zone of now. */
suspend fun MacroAppModel.finishLine(request: MacroFinishLineRequest): BridgeResult<MacroFinishLineScreen> =
    ask { nowMillis, zoneId -> finishLine(request, nowMillis, zoneId) }

/** A life mode's sheet, the same. */
suspend fun MacroAppModel.lifeMode(request: MacroLifeRequest): BridgeResult<MacroLifeAnswer> =
    ask { nowMillis, zoneId -> lifeMode(request, nowMillis, zoneId) }

/** What setting the finish line, or going back to the default, is about: one is instead of the other. */
data object MacroSettingFinishLine

/** Sets the finish line, for the sheet that says what goes wrong. The line that's set already is what was asked for too. */
suspend fun MacroAppModel.saveFinishLine(save: MacroFinishLineSave): BridgeResult<MacroPlanResult> =
    changeOfPlan(MacroSettingFinishLine, save.action) { nowMillis, zoneId -> saveFinishLine(save, nowMillis, zoneId) }

/**
 * Saves, ends or deletes a life mode, the same way, [about] the one its sheet is for. One that was deleted elsewhere stays so, and the
 * sheet has nothing more to do.
 */
suspend fun MacroAppModel.saveLifeMode(
    save: MacroLifeSave,
    about: Any,
): BridgeResult<MacroPlanResult> =
    changeOfPlan(about, save.action) { nowMillis, zoneId -> saveLifeMode(save, nowMillis, zoneId) }

private suspend fun MacroAppModel.changeOfPlan(
    about: Any,
    action: String,
    call: suspend MacroAppBridge.(nowMillis: Long, zoneId: String) -> BridgeResult<MacroPlanResult>,
): BridgeResult<MacroPlanResult> =
    write(
        about = about,
        tap = null,
        status = MacroPlanResult::status,
        receipt = { null },
        call = call,
        refusal = { it.refusal() },
        action = action,
        finished = MacroPlanResult::finished,
        putsRight = { it.refusal() == null },
        // An earlier start's first targets go in before it, and can be what failed.
        halfWay = true,
    )
