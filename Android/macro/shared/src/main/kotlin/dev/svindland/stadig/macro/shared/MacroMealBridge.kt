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

/**
 * Moves or copies foods. [name] is the food's when there's one. A move is about where those foods are, so moving them again settles one that
 * failed, wherever they went. Another copy is another, as with a chip ([logAgain]), so each is about itself. [answered] hears what it came
 * to, also when it's tried again.
 */
suspend fun MacroAppModel.placeFoods(
    request: MacroPlaceRequest,
    name: String?,
    answered: (MacroReceipt) -> Unit = {},
): BridgeResult<MacroReceipt> {
    val about = if (request.intent == MacroPlaceIntents.MOVE) MovedFoods(request.ids.toSet()) else request.action
    val tap = MacroTap(MacroDoing.SAVE, name)
    return receipt(about, tap, request.action) { nowMillis, zoneId ->
        placeFoods(request, nowMillis, zoneId).also { if (it is BridgeResult.Ok) answered(it.value) }
    }
}

/**
 * Makes, changes, deletes or logs a saved meal. [name] is what it's said by when it fails: the meal's, or the food's in it. The same change
 * made again settles one that failed, and one to another food of the meal doesn't. A meal logged is another each time, as with a chip
 * ([logAgain]). A food's new amount is its sheet's to save ([replaceInMeal]). [answered] hears what it came to, also when it's tried again.
 */
suspend fun MacroAppModel.changeMeal(
    change: MacroMealChange,
    name: String?,
    answered: (MacroReceipt) -> Unit = {},
): BridgeResult<MacroReceipt> {
    val doing = if (change.kind == MacroMealChanges.DELETE) MacroDoing.DELETE else MacroDoing.SAVE
    val about =
        when (change.kind) {
            MacroMealChanges.LOG -> change.action
            MacroMealChanges.REMOVE -> MealOf(change.meal, change.kind, change.foods.singleOrNull())
            else -> MealOf(change.meal ?: change.record, change.kind, food = null)
        }
    return receipt(about, MacroTap(doing, name), change.action) { nowMillis, zoneId ->
        changeMeal(change, nowMillis, zoneId).also { if (it is BridgeResult.Ok) answered(it.value) }
    }
}

/**
 * Has the saved [meal] take a food's [amount] from now on. The sheet it's from says what goes wrong, and [about] is its own, as with
 * [saveAmount].
 */
internal suspend fun MacroAppModel.replaceInMeal(
    action: String,
    meal: String,
    amount: MacroAmountRequest,
    about: Any,
): BridgeResult<MacroReceipt> {
    val change =
        MacroMealChange(
            action,
            MacroMealChanges.REPLACE,
            meal,
            record = null,
            foods = emptyList(),
            name = null,
            day = null,
            pickedMillis = null,
            amount,
        )
    return receipt(about, tap = null) { nowMillis, zoneId -> changeMeal(change, nowMillis, zoneId) }
}

/** What moving these [foods] is about. */
private data class MovedFoods(
    val foods: Set<String>,
)

/** What a change of this [kind] to the [meal] with this id is about, or to one [food] of it. */
private data class MealOf(
    val meal: String?,
    val kind: String,
    val food: String?,
)
