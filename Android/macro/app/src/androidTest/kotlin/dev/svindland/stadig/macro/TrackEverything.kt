package dev.svindland.stadig.macro

import dev.svindland.stadig.macro.shared.MacroReceipts
import dev.svindland.stadig.macro.shared.MacroStackBridge
import dev.svindland.stadig.macro.shared.MacroSupplementEditorRequest
import dev.svindland.stadig.macro.shared.MacroSupplementSave
import dev.svindland.stadig.macro.shared.MacroTrackingChange
import dev.svindland.stadig.macro.shared.MacroTrackingKinds
import dev.svindland.stadig.swift.BridgeResult
import java.util.UUID

/** Turns on what there is to track, by the taps that do: Settings' switches, and the first supplement saved. Fish oil, a softgel each morning. */
suspend fun MacroStackBridge.trackEverything(
    nowMillis: Long,
    zoneId: String,
) {
    for (kind in listOf(MacroTrackingKinds.DRINKS, MacroTrackingKinds.MEAL_TIMING)) {
        val on = MacroTrackingChange(UUID.randomUUID().toString(), kind, on = true, value = null, goal = null)
        check(changeTracking(on, nowMillis, zoneId).answer().kind == MacroReceipts.SAVED)
    }
    val new = MacroSupplementEditorRequest(id = null, start = null, draft = null, edit = null, mark = ".")
    val draft = checkNotNull(supplementEditor(new, nowMillis, zoneId).answer().editor).draft
    val save = MacroSupplementSave(UUID.randomUUID().toString(), draft.copy(name = "Fish oil", unit = "softgel"))
    check(saveSupplement(save, nowMillis, zoneId).answer().status.supplements)
}

private fun <T> BridgeResult<T>.answer(): T =
    when (this) {
        is BridgeResult.Ok -> value
        is BridgeResult.Failed -> error("Swift couldn't: $problem")
    }
