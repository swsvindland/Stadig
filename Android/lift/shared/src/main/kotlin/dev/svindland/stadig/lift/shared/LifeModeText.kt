package dev.svindland.stadig.lift.shared

import androidx.annotation.StringRes
import dev.svindland.stadig.design.Strings

/**
 * The life mode sheet's words that depend on what Swift sent, iOS's (LifeModeViews.swift's LifeModeEditor). A period's kind is
 * "vacation", "crunch", "injury" or "illness".
 */
object LifeModeText {
    /** Over the title: "Life mode · new", and "Life mode" for one that's saved. */
    fun eyebrow(
        screen: LifeModeScreen,
        strings: Strings,
    ): String = strings.get(if (screen.isNew) R.string.life_mode_eyebrow_new else R.string.life_mode_eyebrow)

    /** Under the title: what the kind does to the plan. */
    fun purpose(
        kind: String,
        strings: Strings,
    ): String = strings.get(purposeRes(kind))

    /** A choice of "Free per session": "30 min", or "None". */
    fun minutes(
        minutes: Int,
        strings: Strings,
    ): String =
        if (minutes == 0) {
            strings.get(R.string.life_mode_minutes_none)
        } else {
            strings.get(R.string.life_mode_minutes_some, minutes)
        }

    /** What a joint's left and right are to a screen reader: "Knee side". */
    fun side(
        joint: JointOption,
        strings: Strings,
    ): String = strings.get(R.string.life_mode_side_spoken, joint.label)

    /** "12 exercises set aside". */
    fun setAside(
        count: Int,
        strings: Strings,
    ): String = strings.plural(R.plurals.life_mode_set_aside, count, count)

    /** Under an exercise in the injury's list: "Knee: high, Hip: low". Null for one set aside by hand that loads nothing that hurts. */
    fun loads(
        row: InjuryExerciseView,
        strings: Strings,
    ): String? =
        row.loads
            .joinToString(", ") { strings.get(R.string.injury_list_load, it.joint, it.stressLabel) }
            .ifEmpty { null }

    /** Beside it, where it stands: "Set aside" or "Allowed". */
    fun standing(
        row: InjuryExerciseView,
        strings: Strings,
    ): String = strings.get(if (row.out) R.string.injury_list_out else R.string.injury_list_allowed)

    /** The button that ends it today, in what that means for the kind. */
    fun end(
        kind: String,
        strings: Strings,
    ): String =
        strings.get(
            when (kind) {
                "injury" -> R.string.life_mode_end_injury
                "illness" -> R.string.life_mode_end_illness
                else -> R.string.life_mode_end
            },
        )

    @StringRes
    private fun purposeRes(kind: String): Int =
        when (kind) {
            "vacation" -> R.string.life_mode_purpose_vacation
            "crunch" -> R.string.life_mode_purpose_crunch
            "injury" -> R.string.life_mode_purpose_injury
            else -> R.string.life_mode_purpose_illness
        }
}
