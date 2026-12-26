package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class GymTextTest {
    private val strings = XmlStrings()

    @Test
    fun theLoadsAreInTheGymsUnit() {
        assertEquals("20\u00A0kg", GymText.bar(GYM, Locale.US))
        assertEquals("20, 2.5, 1.25", GymText.plates(GYM, Locale.US))
        assertEquals("Dumbbells up to 40\u00A0kg", GymText.dumbbellMax(GYM, strings, Locale.US))
        assertEquals("Dumbbell steps of 2.5\u00A0kg", GymText.dumbbellStep(GYM, strings, Locale.US))
        assertEquals("Stack steps of 5\u00A0lb", GymText.machineStep(GYM.copy(unit = "lb"), strings, Locale.US))
        val own = OwnStepView("leg-press", "Leg Press", 11.34)
        assertEquals("Leg Press steps of 11.34\u00A0kg", GymText.ownStep(own, "kg", strings, Locale.US))
        assertEquals("20, 2,5, 1,25", GymText.plates(GYM, Locale.forLanguageTag("nb-NO")))
    }

    @Test
    fun theFieldStartsWithTheStepThereIs() {
        assertEquals("20", GymText.stepToTypeOver(STEPS.copy(own = 20.0), Locale.US))
        assertEquals("2,5", GymText.stepToTypeOver(STEPS, Locale.forLanguageTag("nb-NO")))
        assertEquals("", GymText.stepToTypeOver(STEPS.copy(usual = null), Locale.US))
    }

    @Test
    fun onlyAMachineWithItsOwnGoesBackToTheGyms() {
        assertEquals("Use the gym's 2.5\u00A0kg", GymText.useTheGyms(STEPS.copy(own = 20.0), strings, Locale.US))
        assertNull(GymText.useTheGyms(STEPS, strings, Locale.US))
        assertNull(GymText.useTheGyms(STEPS.copy(own = 20.0, usual = null), strings, Locale.US))
    }

    private companion object {
        val GYM =
            GymDraft(
                name = "Home",
                kind = "homeGym",
                unit = "kg",
                bar = 20.0,
                plates = listOf(20.0, 2.5, 1.25),
                dumbbellStep = 2.5,
                dumbbellMax = 40.0,
                machineStep = 5.0,
                equipment = emptyList(),
                apparatus = emptyList(),
                ownSteps = emptyList(),
                recoveryAnswered = false,
            )
        val STEPS =
            WeightStepScreen(
                name = "Leg Press",
                gym = "Home",
                unit = "kg",
                own = null,
                usual = 2.5,
                refused = false,
                done = null,
            )
    }
}
