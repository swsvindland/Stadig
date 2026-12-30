package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import java.util.UUID

/**
 * The ids of the meals that foods in the log are being saved as. Each is kept until a Save with it is in: after one that failed, or whose
 * answer was lost, the same foods are still that meal and not a second one. Other foods are another meal, and so is what's saved of these
 * once that's in. They're in [saved], since the system may end the activity between the two.
 */
internal class NewMealRecords(
    private val saved: SavedStateHandle,
) {
    /** The id of the meal that [foods] make. */
    fun of(foods: Collection<String>): String {
        val made = foods.sorted().joinToString(" ")
        return kept[made] ?: UUID.randomUUID().toString().also { kept = kept + (made to it) }
    }

    /** The meal with this id is in. Swift writes its ids in capitals, and Kotlin doesn't. */
    fun isIn(record: String) {
        kept = kept.filterValues { !it.equals(record, ignoreCase = true) }
    }

    /** By their foods. */
    private var kept: Map<String, String>
        get() = saved.get<HashMap<String, String>>(KEPT).orEmpty()
        set(records) {
            saved[KEPT] = HashMap(records)
        }

    private companion object {
        const val KEPT = "meals.records"
    }
}
