package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** Finding food and logging it by its words: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroFoodBridge {
    /** What's typed in a composer. Without [MacroComposerRequest.search] it's at once; a search can take a moment of the one thread. */
    suspend fun composer(
        request: MacroComposerRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroComposerScreen>

    /** Logs from a composer, once however often the action is sent. */
    suspend fun composerLog(
        request: MacroComposerLog,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroComposerLogged>

    /** Lets go of what search holds only to be quick. The next search finds it again. */
    suspend fun releaseMemory(): BridgeResult<Unit>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroFoodBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroFoodBridge {
    override suspend fun composer(
        request: MacroComposerRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroComposerScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroComposerScreen>(app.use { it.composerJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun composerLog(
        request: MacroComposerLog,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroComposerLogged> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroComposerLogged>(app.use { it.composerLogJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun releaseMemory(): BridgeResult<Unit> = swiftCall(TAG) { app.use { it.releaseMemory() } }

    private companion object {
        const val TAG = "RealMacroFoodBridge"
    }
}

/** What's typed in a composer, with the clock and zone of now. */
suspend fun MacroAppModel.composer(request: MacroComposerRequest): BridgeResult<MacroComposerScreen> =
    ask { nowMillis, zoneId -> composer(request, nowMillis, zoneId) }

/**
 * Logs from a composer. A failure is about [about] and is said by the food's [name], where there's one; trying it again sends the same
 * [request], and [answered] hears of the answer either way. One that found nothing to log says nothing, and leaves a failure there was.
 */
internal suspend fun MacroAppModel.composerLog(
    request: MacroComposerLog,
    about: Any,
    name: String?,
    answered: (MacroComposerLogged) -> Unit,
): BridgeResult<MacroComposerLogged> =
    write(
        about,
        MacroTap(MacroDoing.SAVE, name),
        status = { it.receipt.status },
        receipt = MacroComposerLogged::receipt,
        call = { nowMillis, zoneId ->
            composerLog(request, nowMillis, zoneId).also { if (it is BridgeResult.Ok) answered(it.value) }
        },
        action = request.action,
        putsRight = { it.receipt.kind != MacroReceipts.NOTHING },
    )
