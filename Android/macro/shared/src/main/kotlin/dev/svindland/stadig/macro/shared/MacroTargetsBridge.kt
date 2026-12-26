package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** The person's own targets: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroTargetsBridge {
    /** The targets sheet as it opens and after each change to it. Saves nothing. */
    suspend fun targets(
        request: MacroTargetsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTargetsScreen>

    /** Puts the person's own targets in force from today, or goes back to the plan's. The same action sent again finishes one that failed. */
    suspend fun saveTargets(
        save: MacroTargetsSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroTargetsBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroTargetsBridge {
    override suspend fun targets(
        request: MacroTargetsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTargetsScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroTargetsScreen>(app.use { it.targetsJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun saveTargets(
        save: MacroTargetsSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(save)
            bridgeJson<MacroPlanResult>(app.use { it.saveTargetsJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroTargetsBridge"
    }
}

/** The targets sheet, with the clock and zone of now. */
suspend fun MacroAppModel.targets(request: MacroTargetsRequest): BridgeResult<MacroTargetsScreen> =
    ask { nowMillis, zoneId -> targets(request, nowMillis, zoneId) }

/** What setting the person's own targets, or going back to the plan's, is about: one is instead of the other. */
data object MacroSettingTargets

/**
 * Sets the person's own targets, or goes back to the plan's. The answer is for whoever asked, to close a sheet by. Without a [tap] nothing
 * is said of what goes wrong: the sheet does that itself.
 *
 * It can fail with the targets in and the week's check-in still up, so the status is read again. Trying again puts that away, and so does
 * whatever else would, Got it for one. No later change to the plan does it for this one, as it does for a start.
 */
suspend fun MacroAppModel.saveTargets(
    save: MacroTargetsSave,
    tap: MacroTap?,
): BridgeResult<MacroPlanResult> =
    write(
        about = MacroSettingTargets,
        tap = tap,
        status = MacroPlanResult::status,
        receipt = { null },
        call = { nowMillis, zoneId -> saveTargets(save, nowMillis, zoneId) },
        refusal = { it.refusal() },
        action = save.action,
        finished = MacroPlanResult::finished,
        // Going back when they aren't on any more is what was asked for too.
        putsRight = { it.refusal() == null },
        halfWay = true,
    )
