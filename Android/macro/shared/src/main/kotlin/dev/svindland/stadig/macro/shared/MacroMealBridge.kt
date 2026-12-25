package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** Moving and copying food, and saved meals: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroMealBridge {
    /** Moves or copies foods, once however often the action is sent. */
    suspend fun placeFoods(
        request: MacroPlaceRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>

    /** A saved meal, or the foods logged that others logged at a time would join. */
    suspend fun meal(
        request: MacroMealRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroMealScreen>

    /** Makes, changes, deletes or logs a saved meal, once however often the action is sent. */
    suspend fun changeMeal(
        change: MacroMealChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroMealBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroMealBridge {
    override suspend fun placeFoods(
        request: MacroPlaceRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReceipt>(app.use { it.placeFoodsJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun meal(
        request: MacroMealRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroMealScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroMealScreen>(app.use { it.mealJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun changeMeal(
        change: MacroMealChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(change)
            bridgeJson<MacroReceipt>(app.use { it.changeMealJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroMealBridge"
    }
}

/** A saved meal, or the foods logged around a time, with the clock and zone of now. */
suspend fun MacroAppModel.meal(request: MacroMealRequest): BridgeResult<MacroMealScreen> =
    ask { nowMillis, zoneId -> meal(request, nowMillis, zoneId) }

/** Moves or copies foods. [name] is the food's when there's one. It's about where those foods are, so that moving them again settles it. */
suspend fun MacroAppModel.placeFoods(
    request: MacroPlaceRequest,
    name: String?,
): BridgeResult<MacroReceipt> {
    val tap = MacroTap(MacroDoing.SAVE, name)
    return receipt(
        PlaceOf(request.ids.toSet(), request.intent),
        tap,
    ) { nowMillis, zoneId -> placeFoods(request, nowMillis, zoneId) }
}

/** Makes, changes, deletes or logs a saved meal. [name] is what it's said by when it fails: the meal's, or the food's in it. */
suspend fun MacroAppModel.changeMeal(
    change: MacroMealChange,
    name: String?,
): BridgeResult<MacroReceipt> {
    val doing = if (change.kind == MacroMealChanges.DELETE) MacroDoing.DELETE else MacroDoing.SAVE
    val about = MealOf(change.meal ?: change.record ?: change.action, change.kind)
    return receipt(about, MacroTap(doing, name)) { nowMillis, zoneId -> changeMeal(change, nowMillis, zoneId) }
}

/** What taking these [foods] somewhere is about. */
private data class PlaceOf(
    val foods: Set<String>,
    val intent: String,
)

/** What a change of this [kind] to the [meal] with this id is about. */
private data class MealOf(
    val meal: String,
    val kind: String,
)
