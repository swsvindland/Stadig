package dev.svindland.stadig.lift.shared

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The life mode sheet's words, iOS's (LifeModeViews.swift's LifeModeEditor). */
class LifeModeTextTest {
    private val strings = XmlStrings()
    private val screen = golden<LifeModeScreen>("life-mode-screen.json")

    private fun assertWords(vararg words: Pair<Int, String>) =
        assertEquals(words.map { it.second }, words.map { strings.get(it.first) })

    @Test
    fun theHeading() {
        assertEquals("Life mode · new", LifeModeText.eyebrow(screen.copy(isNew = true), strings))
        assertEquals("Life mode", LifeModeText.eyebrow(screen.copy(isNew = false), strings))
        val purposes =
            mapOf(
                "vacation" to "Time away. Nothing is expected in any app, and the plan works around it.",
                "crunch" to "A busy stretch. Sessions shrink to what keeps you moving forward.",
                "injury" to "Something hurts. What loads it is swapped out; everything else keeps progressing.",
                "illness" to "Under the weather. Light work or rest, and an easier week back.",
            )
        assertEquals(purposes, purposes.mapValues { LifeModeText.purpose(it.key, strings) })
    }

    @Test
    fun theDates() =
        assertWords(
            R.string.life_mode_from to "From",
            R.string.life_mode_open_ended to "Until it's better",
            R.string.life_mode_until to "Until",
        )

    @Test
    fun aVacation() =
        assertWords(
            R.string.life_mode_vacation_footer to
                "Near a planned deload, the trip becomes the deload. Early in a block, the block ends there and a " +
                "fresh one starts after. The first week back eases in.",
            R.string.life_mode_vacation_logging to "No logging expected in any app.",
            R.string.life_mode_vacation_discipline to "Excluded from Discipline entirely.",
        )

    @Test
    fun aCrunch() {
        assertWords(
            R.string.life_mode_minutes to "Free per session",
            R.string.life_mode_equipment to "Equipment",
            R.string.life_mode_food to "Food",
            R.string.life_mode_exempt to "Exempt from Discipline",
            R.string.life_mode_crunch_footer to
                "Sessions become a minimum effective dose: short, far fewer sets, the big lifts kept. Conditioning " +
                "and accessories go first. Crunch periods never count as failure.",
        )
        assertEquals("None", LifeModeText.minutes(0, strings))
        assertEquals("30 min", LifeModeText.minutes(30, strings))
    }

    @Test
    fun anInjury() {
        assertWords(
            R.string.life_mode_parts to "Where it hurts",
            R.string.life_mode_severity to "Severity",
            R.string.life_mode_note to "What happened (optional)",
            R.string.life_mode_injury_footer to
                "Filtering uses the joints each exercise loads. Add any back or take more out by hand. Persistent " +
                "or worsening pain means a physio or doctor, not more training around it.",
            R.string.injury_list_open to "Add any back, or take more out",
        )
        assertEquals("Knee side", LifeModeText.side(JointOption("knee", "Knee", paired = true), strings))
        assertEquals("12 exercises set aside", LifeModeText.setAside(12, strings))
        assertEquals("1 exercise set aside", LifeModeText.setAside(1, strings))
        assertEquals("0 exercises set aside", LifeModeText.setAside(0, strings))
    }

    /** The list of exercises over the injury's sheet (LifeModeViews.swift's InjuryOverrides). */
    @Test
    fun anInjurysExercises() {
        assertWords(
            R.string.injury_list_eyebrow to "Injury",
            R.string.injury_list_title to "Exercises",
            R.string.injury_list_detail to
                "What loads the injured joints is set aside. Tap one to allow it back, or to set it aside too.",
            R.string.injury_list_search to "Search exercises",
            R.string.injury_list_done to "Done",
        )
        val (squat, curl, press) = checkNotNull(screen.exercises)
        assertEquals("Knee: high, Lower back: moderate", LifeModeText.loads(squat, strings))
        assertEquals("Knee: low", LifeModeText.loads(press, strings))
        // Set aside by hand, with nothing that hurts in it.
        assertNull(LifeModeText.loads(curl, strings))
        assertEquals("Set aside", LifeModeText.standing(squat, strings))
        assertEquals("Allowed", LifeModeText.standing(press, strings))
    }

    @Test
    fun anIllness() =
        assertWords(
            R.string.life_mode_illness_footer to
                "Exempt from Discipline. Coming back counts as stress too, so the first week back is lighter.",
        )

    @Test
    fun theButtons() {
        val ends = listOf("injury", "illness", "vacation", "crunch").map { LifeModeText.end(it, strings) }
        assertEquals(listOf("It's better: ramp back in", "I'm better", "End it now", "End it now"), ends)
        assertWords(
            R.string.life_mode_delete to "Delete",
            R.string.sheet_cancel to "Cancel",
            R.string.sheet_save to "Save",
        )
    }
}
