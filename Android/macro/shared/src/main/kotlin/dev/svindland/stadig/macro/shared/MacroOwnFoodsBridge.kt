package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** A food's own numbers and its star: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroOwnFoodsBridge {
    /** A food's name and numbers for the amount on screen, as its fields open or with what's typed. Saves nothing. */
    suspend fun foodEditor(
        request: MacroFoodEditorRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFoodEditorScreen>

    /** Saves a food's numbers, or has it go by the catalog's again, once however often the action is sent. */
    suspend fun saveFood(
        save: MacroFoodSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFoodSaved>

    /** Stars a food, or takes its star off. */
    suspend fun favorite(
        change: MacroFavoriteChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFavorite>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroOwnFoodsBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroOwnFoodsBridge {
    override suspend fun foodEditor(
        request: MacroFoodEditorRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFoodEditorScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroFoodEditorScreen>(app.use { it.foodEditorJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun saveFood(
        save: MacroFoodSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFoodSaved> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(save)
            bridgeJson<MacroFoodSaved>(app.use { it.saveFoodJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun favorite(
        change: MacroFavoriteChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFavorite> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(change)
            bridgeJson<MacroFavorite>(app.use { it.favoriteJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroOwnFoodsBridge"
    }
}
