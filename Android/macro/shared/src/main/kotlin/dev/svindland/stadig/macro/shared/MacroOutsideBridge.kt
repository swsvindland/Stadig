package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/**
 * What shows outside the window, and which reminders there are: a part of [MacroAppBridge], which says what every call has in common. A
 * reminder's "Taken" is [MacroTrackersBridge.markDoses], with the reminder's doses, its day and its time of day.
 */
interface MacroOutsideBridge {
    /**
     * The reminders to come, the fast that runs and what the widgets say, from now on. From the records as they are, so a write is in it at
     * once, and it's asked again when the status has moved: nothing in it changes by the hour.
     */
    suspend fun outside(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroOutside>

    /** Which reminders there are. */
    suspend fun reminders(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReminderSettings>

    /** Changes one of them, once however often it's sent, and answers with how they are then. One that isn't saved is a problem. */
    suspend fun changeReminder(
        change: MacroReminderChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReminderSettings>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroOutsideBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroOutsideBridge {
    override suspend fun outside(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroOutside> =
        swiftCall(TAG) { bridgeJson<MacroOutside>(app.use { it.outsideJSON(nowMillis, zoneId) }) }

    override suspend fun reminders(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReminderSettings> =
        swiftCall(TAG) { bridgeJson<MacroReminderSettings>(app.use { it.remindersJSON(nowMillis, zoneId) }) }

    override suspend fun changeReminder(
        change: MacroReminderChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReminderSettings> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(change)
            bridgeJson<MacroReminderSettings>(app.use { it.changeReminderJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroOutsideBridge"
    }
}
