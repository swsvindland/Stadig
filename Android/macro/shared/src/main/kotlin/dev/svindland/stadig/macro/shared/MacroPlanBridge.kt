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

    /**
     * Starts what's on offer, or a phase chosen over it, once however often the action is sent. It's several writes, so one that
     * failed may have stopped half way, with the plan in force and the rest to save. The same request sent again saves the rest.
     */
    suspend fun startPlan(
        request: MacroPlanStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult>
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

    override suspend fun startPlan(
        request: MacroPlanStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroPlanResult>(app.use { it.startPlanJSON(sent, nowMillis, zoneId) })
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

/**
 * What a change to the plan that failed is about ([MacroProblem.about]), for a sheet that says its own. There's one of it, for every
 * change: Swift lets go of what one had left to save once another is in.
 *
 * A second start that fails at its first write takes the first one's place here too, though Swift still holds what the first had
 * left: trying again is for the second, and once that's in, the first's rest is let go.
 */
data object MacroPlanChange

/**
 * Starts what's on offer, or a phase chosen over it. The answer is for whoever asked, to say what [MacroPlanResults] has: only a
 * failure is said by the model.
 *
 * It may have failed with the plan in force, so the status is read again, and the page isn't left offering what's running. What it
 * had left is saved by trying again, and by nothing else: until then another tap finds nothing to do, which doesn't put it right.
 * Nor does an answer that what was tapped is gone.
 */
suspend fun MacroAppModel.startPlan(request: MacroPlanStart): BridgeResult<MacroPlanResult> =
    write(
        about = MacroPlanChange,
        tap = MacroTap(MacroDoing.START, null),
        status = MacroPlanResult::status,
        receipt = { null },
        call = { nowMillis, zoneId -> startPlan(request, nowMillis, zoneId) },
        putsRight = { answer, again ->
            answer.result == MacroPlanResults.SAVED || (again && answer.result == MacroPlanResults.NOTHING)
        },
        halfWay = true,
    )
