package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/** What the gym's page says of its loads, and the dialog of a machine's own steps. Every number is Swift's. */
object GymText {
    /** "20 kg". */
    fun bar(
        gym: GymDraft,
        locale: Locale,
    ): String = amount(gym.bar, gym.unit, locale)

    /** "25, 20, 15, 10, 5, 2.5, 1.25". */
    fun plates(
        gym: GymDraft,
        locale: Locale,
    ): String = gym.plates.joinToString(", ") { numberFormat(locale, LOAD_DIGITS).format(it) }

    /** "Dumbbells up to 50 kg". */
    fun dumbbellMax(
        gym: GymDraft,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.gym_dumbbell_max, amount(gym.dumbbellMax, gym.unit, locale))

    /** "Dumbbell steps of 2 kg". */
    fun dumbbellStep(
        gym: GymDraft,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.gym_dumbbell_step, amount(gym.dumbbellStep, gym.unit, locale))

    /** "Stack steps of 5 kg". */
    fun machineStep(
        gym: GymDraft,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.gym_machine_step, amount(gym.machineStep, gym.unit, locale))

    /** "Leg Press steps of 20 kg". */
    fun ownStep(
        step: OwnStepView,
        unit: String,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.gym_own_step, step.name, amount(step.step, unit, locale, LOAD_DIGITS))

    /** What the steps' field starts with: the machine's own, or the gym's for such equipment. */
    fun stepToTypeOver(
        steps: WeightStepScreen,
        locale: Locale,
    ): String = (steps.own ?: steps.usual)?.let { loadToTypeOver(it, locale) }.orEmpty()

    /** "Use the gym's 5 kg", for a machine with steps of its own where the gym has some to go back to. Null for any other. */
    fun useTheGyms(
        steps: WeightStepScreen,
        strings: Strings,
        locale: Locale,
    ): String? =
        steps.usual
            ?.takeIf { steps.own != null }
            ?.let { strings.get(R.string.steps_reset, amount(it, steps.unit, locale, LOAD_DIGITS)) }

    /** In one piece, or a narrow row leaves the unit alone on the next line. */
    private fun amount(
        value: Double,
        unit: String,
        locale: Locale,
        digits: Int = 1,
    ) = "${numberFormat(locale, digits).format(value)}\u00A0$unit"
}
