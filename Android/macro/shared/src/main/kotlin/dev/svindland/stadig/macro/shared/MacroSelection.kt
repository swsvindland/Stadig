package dev.svindland.stadig.macro.shared

/**
 * The foods picked out on the Log tab ([MacroFoodRow.id]), and what a + or a target does with them. They can be of several days: another day
 * is how a food is taken there.
 */
data class MacroSelection(
    val ids: Set<String> = emptySet(),
    /** One of [MacroPlaceIntents]. */
    val intent: String = MacroPlaceIntents.MOVE,
) {
    val isEmpty: Boolean get() = ids.isEmpty()
    val moves: Boolean get() = intent == MacroPlaceIntents.MOVE

    /** With [foods] picked out too, or let go of if they all were: a meal some of which is picked out has the rest picked. */
    internal fun toggled(foods: Collection<String>): MacroSelection =
        copy(ids = if (ids.containsAll(foods)) ids - foods.toSet() else ids + foods)

    /** Without [foods]. With none left it's as it begins, moving. */
    internal fun without(foods: Collection<String>): MacroSelection {
        val rest = ids - foods.toSet()
        return if (rest.isEmpty()) MacroSelection() else copy(ids = rest)
    }
}
