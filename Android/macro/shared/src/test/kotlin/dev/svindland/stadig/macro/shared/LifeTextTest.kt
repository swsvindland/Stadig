package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** The finish line's sentences and the life modes', word for word as iOS has them (FinishLineSheet.swift, SettingsView.swift). */
class LifeTextTest {
    private val strings = XmlStrings()
    private val us = Locale.US
    private val norwegian = Locale.forLanguageTag("nb-NO")
    private val american = DayPatterns(dayAndMonth = "MMM d", weekdayAndDay = "EEE, MMM d")
    private val inches =
        MacroFinishLine(waist = "33.25", unit = MacroLengths.INCHES, isDefault = false, standard = "32.75")

    @Test
    fun theFinishLinesRow() {
        assertEquals("Finish line · 83 cm · Default", LifeText.finishLine(LifeFixtures.DEFAULT, strings, us))
        assertEquals("0.46 of your height: where cutting stops", LifeText.whose(LifeFixtures.DEFAULT, strings))
        assertEquals("Finish line · 33.25 in", LifeText.finishLine(inches, strings, us))
        assertEquals("Finish line · 33,25 in", LifeText.finishLine(inches, strings, norwegian))
        assertEquals("Your own: where cutting stops", LifeText.whose(inches, strings))
    }

    @Test
    fun theFinishLinesSheet() {
        assertEquals(
            "To the half centimetre. This is the default, 0.46 of your height.",
            LifeText.note(LifeFixtures.DEFAULT, strings, us),
        )
        assertEquals(
            "To the quarter inch. The default, 0.46 of your height, is 32.75 in.",
            LifeText.note(inches, strings, us),
        )
        assertEquals("Use the default, 32.75 in", LifeText.useDefault(inches, strings, us))
        assertEquals("Waist, in centimetres", LifeText.field(LifeFixtures.DEFAULT, strings))
        assertEquals("Waist, in inches", LifeText.field(inches, strings))
    }

    @Test
    fun howLongAPeriodRuns() {
        val away = MacroLifeRow("id", MacroLifeKinds.VACATION, "Vacation", end = "2027-01-03")
        assertEquals("until Sun, Jan 3", LifeText.until(away, strings, american, us))
        assertEquals("ongoing", LifeText.until(away.copy(end = null), strings, american, us))
    }

    @Test
    fun whatCanBeStarted() {
        val choices = listOf(MacroLifeChoices.VACATION, MacroLifeChoices.ILL, MacroLifeChoices.CRUNCH)
        assertEquals(listOf("Vacation", "Ill", "Crunch"), choices.map { LifeText.choice(it, strings) })
    }

    @Test
    fun whatEachIsFor() {
        assertEquals("Life mode · new", LifeText.eyebrow(LifeFixtures.VACATION, strings))
        assertEquals("Life mode", LifeText.eyebrow(LifeFixtures.ILL, strings))
        val lasting = "No logging expected while it lasts, and the days don't count against you."
        val purposes =
            mapOf(
                MacroLifeKinds.VACATION to
                    "No logging expected, and the days don't count against you. The first days back aren't read as fat gain.",
                MacroLifeKinds.ILLNESS to lasting,
                MacroLifeKinds.INJURY to lasting,
                MacroLifeKinds.CRUNCH to "Only protein and maintenance calories are asked of you until it ends.",
            )
        assertEquals(purposes, purposes.mapValues { LifeText.purpose(it.key, strings) })
    }
}
