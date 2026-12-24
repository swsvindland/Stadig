package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/**
 * Plan's calls: a part of [MacroAppBridge], which says what every call has in common.
 *
 * Swift holds each plan it has offered under the offer's own id. An offer stays, id and all, while it says the same: food logged with
 * a card on screen doesn't change what its button starts. A new day or another zone always makes another.
 */
interface MacroPlanBridge {
    /**
     * The Plan tab. The first one after an analysis works out what's on offer, which takes longer than the rest of it. Reading may
     * save what [MacroAppBridge.status] may.
     */
    suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanScreen>

    /** Replan: the plan from today for the goals as they are, or the one the sheet holds for as long as it can be started. */
    suspend fun replan(
        request: MacroReplanRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReplanScreen>

    /** The phases that can be chosen over an offer; over one that's gone, they're for the one there is now, whose id it has. */
    suspend fun phaseChooser(
        request: MacroChooserRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroChooserScreen>
}

/** Plan's calls over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroPlanBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroPlanBridge {
    override suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanScreen> =
        swiftCall(TAG) { bridgeJson<MacroPlanScreen>(app.use { it.planJSON(nowMillis, zoneId) }) }

    override suspend fun replan(
        request: MacroReplanRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReplanScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReplanScreen>(app.use { it.replanJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun phaseChooser(
        request: MacroChooserRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroChooserScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroChooserScreen>(app.use { it.phaseChooserJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroPlanBridge"
    }
}

/** The Plan tab, with the clock and zone of now. */
suspend fun MacroAppModel.plan(): BridgeResult<MacroPlanScreen> = ask { nowMillis, zoneId -> plan(nowMillis, zoneId) }

/** Replan. [held] is the id of the offer the sheet has, null as it opens. */
suspend fun MacroAppModel.replan(held: String?): BridgeResult<MacroReplanScreen> =
    ask { nowMillis, zoneId -> replan(MacroReplanRequest(held), nowMillis, zoneId) }

/** The phases that can be chosen over the offer with the id [over]. */
suspend fun MacroAppModel.phaseChooser(over: String): BridgeResult<MacroChooserScreen> =
    ask { nowMillis, zoneId -> phaseChooser(MacroChooserRequest(over), nowMillis, zoneId) }
