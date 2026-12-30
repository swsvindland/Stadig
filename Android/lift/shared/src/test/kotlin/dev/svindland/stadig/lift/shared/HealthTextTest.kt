package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** What's said of Health Connect, for each of Swift's states (HealthStanding). */
class HealthTextTest {
    private val strings = XmlStrings()
    private val thirtyDays = "From before you connected, Health Connect shares only the last 30 days."
    private val everythingRead =
        listOf(
            "weight",
            "bodyFat",
            "sleep",
            "hrv",
            "restingHeartRate",
            "vo2Max",
            "steps",
            "workouts",
            "heartRate",
            "distance",
        )

    private fun notes(
        state: String,
        saves: Boolean = true,
        vararg notAllowed: String,
    ) = HealthText.notes(state, saves, notAllowed.toList(), strings)

    @Test
    fun eachStateBesideTheName() {
        val states = listOf("unavailable", "missing", "disconnected", "notAsked", "refused", "connected", "savingOff")
        assertEquals(
            listOf(
                "Not on this phone",
                "Not set up",
                "Disconnected",
                "Not connected",
                "Nothing allowed",
                "Connected",
                "Saving not allowed",
            ),
            states.map { HealthText.status(it, strings) },
        )
    }

    /** One each, but for the phone that can't have it, where there's nothing to add. */
    @Test
    fun eachStatesNote() {
        assertEquals(emptyList(), notes("unavailable"))
        val beginnings =
            mapOf(
                "missing" to "Stadig Lift reads sleep, steps, weight and outside workouts from Health Connect",
                "disconnected" to "Stadig Lift doesn't read from Health Connect or save to it on this phone, so sleep",
                "notAsked" to "Connect it to use your sleep, steps, weight and outside workouts, and to save your",
                "refused" to "Stadig Lift isn't allowed to read or save anything. Choose what it may use in Health",
            )
        for ((state, words) in beginnings) assertEquals(words, notes(state).single().take(words.length), state)
    }

    @Test
    fun connectedSaysWhatIsSavedAndHowFarBackItGoes() {
        assertEquals(
            listOf("Sessions finished on this phone are saved to Health Connect.", thirtyDays),
            notes("connected"),
        )
        assertEquals(
            listOf(
                "Sessions finished on this phone aren't saved to Health Connect. " +
                    "What you've allowed still comes in.",
                thirtyDays,
            ),
            notes("connected", saves = false),
        )
    }

    @Test
    fun whatIsntAllowedIsNamed() {
        assertEquals("Not allowed: sleep, steps.", notes("connected", true, "sleep", "steps")[1])
        assertEquals(
            listOf(
                "Sessions aren't saved to Health Connect from this phone. " +
                    "To save them, choose what's shared and allow exercise.",
                "Not allowed: heart rate variability, resting heart rate, VO₂ max.",
                thirtyDays,
            ),
            notes("savingOff", true, "hrv", "restingHeartRate", "vo2Max"),
        )
        assertEquals(null, HealthText.notAllowed(emptyList(), strings))
    }

    /** "Connected" beside the name is about sessions, and a body fat typed on the tape wouldn't get there. */
    @Test
    fun aBodyFatThatMayNotBeSavedIsNamed() {
        assertEquals("Not allowed: saving body fat.", notes("connected", true, "saveBodyFat")[1])
        assertEquals("Not allowed: body fat, saving body fat.", notes("connected", true, "bodyFat", "saveBodyFat")[1])
    }

    /** With saving alone allowed nothing comes in, from any day. */
    @Test
    fun withNothingReadThereAreNoDaysToSpeakOf() {
        val notes = notes("connected", true, *everythingRead.toTypedArray())
        assertEquals(2, notes.size)
        assertEquals(
            "Not allowed: weight, body fat, sleep, heart rate variability, resting heart rate, VO₂ max, steps, " +
                "exercise, heart rate, distance.",
            notes.last(),
        )
        val nothing = everythingRead + "saveBodyFat"
        assertEquals(2, notes("connected", true, *nothing.toTypedArray()).size)
    }

    /** Where Health Connect can't be had it brings nothing in, and nothing says it does. */
    @Test
    fun whatBringsInOutsideTraining() {
        val nobody = ProfileFactsView(goals = emptyList(), daysPerWeek = 3, minutes = 60, outside = emptyList())
        assertEquals("None yet.", SettingsText.outside(nobody, strings, Locale.UK, canHaveHealth = false))
        assertEquals(
            "None yet. Health Connect brings in what your watch records.",
            SettingsText.outside(nobody, strings, Locale.UK, canHaveHealth = true),
        )
    }
}
