package dev.svindland.stadig.lift.shared

import kotlin.test.Test
import kotlin.test.assertEquals

/** The activity sheet's words, iOS's (ActivityViews.swift's ActivityLogSheet). */
class ActivityTextTest {
    private val strings = XmlStrings()

    private fun assertWords(vararg words: Pair<Int, String>) =
        assertEquals(words.map { it.second }, words.map { strings.get(it.first) })

    /** BJJ, climbing and yoga, by what each counts toward. */
    @Test
    fun whatItCountsToward() {
        val bjj = "Counts against the same recovery budget as lifting, and toward Endurance."
        val climbing = "Counts against the same recovery budget as lifting, and toward Endurance and Strength."
        assertEquals(bjj, ActivityText.counts(listOf("Endurance"), strings))
        assertEquals(climbing, ActivityText.counts(listOf("Endurance", "Strength"), strings))
        assertEquals(
            "Counts against the same recovery budget as lifting.",
            ActivityText.counts(emptyList(), strings),
        )
    }

    @Test
    fun theFields() {
        assertWords(
            R.string.activity_eyebrow to "Outside the gym",
            R.string.activity_title to "Log an activity",
            R.string.activity_type to "Activity",
            R.string.activity_when to "When",
            R.string.activity_effort to "Effort",
            R.string.activity_effort_of to "of 10",
            R.string.activity_class to "Class",
            R.string.activity_class_type to "Type",
            R.string.activity_gassed to "Gassed after",
            R.string.activity_note to "Note",
        )
        assertEquals("60 minutes", ActivityText.minutes(60, strings))
        assertEquals("5 sparring rounds", ActivityText.rounds(5, strings))
        assertEquals("1 sparring round", ActivityText.rounds(1, strings))
        assertEquals("0 sparring rounds", ActivityText.rounds(0, strings))
        assertEquals("Never", ActivityText.gassed(null, strings))
        assertEquals("Round 3", ActivityText.gassed(3, strings))
    }

    @Test
    fun theEffort() {
        val words = listOf("easy", "moderate", "hard", "allOut").map { ActivityText.effort(it, strings) }
        assertEquals(listOf("Easy", "Moderate", "Hard", "All out"), words)
        assertEquals("8 of 10", ActivityText.effortSpoken(8, strings))
    }
}
