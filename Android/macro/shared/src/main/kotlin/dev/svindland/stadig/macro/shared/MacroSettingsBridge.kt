package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** The Settings page's calls: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroSettingsBridge {
    /** What's set, and what it can be set to. */
    suspend fun settings(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSettingsScreen>

    /**
     * Sets one of them, and answers with the page as it is after, so it isn't asked for again. Sent twice it comes to the same. What isn't
     * saved is a failure, and the page is as it was.
     */
    suspend fun changeSetting(
        change: MacroSettingChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSettingsScreen>

    /** The food lists that are open, with their licences. They're the catalog's own, which is as it is at any moment. */
    suspend fun foodData(): BridgeResult<MacroFoodData>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroSettingsBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroSettingsBridge {
    override suspend fun settings(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSettingsScreen> =
        swiftCall(TAG) { bridgeJson<MacroSettingsScreen>(app.use { it.settingsJSON(nowMillis, zoneId) }) }

    override suspend fun changeSetting(
        change: MacroSettingChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSettingsScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(change)
            bridgeJson<MacroSettingsScreen>(app.use { it.changeSettingJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun foodData(): BridgeResult<MacroFoodData> =
        swiftCall(TAG) { bridgeJson<MacroFoodData>(app.use { it.foodDataJSON() }) }

    private companion object {
        const val TAG = "RealMacroSettingsBridge"
    }
}
