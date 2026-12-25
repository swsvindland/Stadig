package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** Setup's sentences, word for word as iOS's OnboardingView.swift has them, from the numbers Swift sends. */
class MacroOnboardingTextTest {
    private val strings = XmlStrings()

    @Test
    fun trainingDays() {
        assertEquals("4 days a week", MacroOnboardingText.daysAWeek(4, strings))
        assertEquals("0 days a week", MacroOnboardingText.daysAWeek(0, strings))
        assertEquals("1 day a week", MacroOnboardingText.daysAWeek(1, strings))
    }

    @Test
    fun aRefusedHeightSaysWhatIsTaken() {
        assertEquals(
            "That doesn't look like a height in centimetres. Enter 50 to 300, or leave it empty.",
            MacroOnboardingText.heightRefused("cm", 50, 300, strings),
        )
        assertEquals(
            "That doesn't look like a height in inches. Enter 20 to 118, or leave it empty.",
            MacroOnboardingText.heightRefused("in", 20, 118, strings),
        )
    }

    @Test
    fun aRefusedWeightNamesItsUnit() =
        assertEquals(
            "That doesn't look like a weight in kg. Check the number, or leave it empty.",
            MacroOnboardingText.weightRefused("kg", strings),
        )

    @Test
    fun theSplitInOneLine() =
        assertEquals(
            "Calories split: 22% protein, 51% carbs, 27% fat",
            MacroOnboardingText.split(OnboardingFixtures.START, strings, Locale.UK),
        )

    @Test
    fun theEstimateLeadsWithWhatItIs() {
        val (lead, rest) = MacroOnboardingText.estimate(21, strings)
        assertEquals("An early estimate.", lead)
        assertEquals("An early estimate. It sharpens as you log and weigh in over 21 days.", lead + rest)
    }

    @Test
    fun numbersAreTheLocales() {
        assertEquals("2,670", MacroNumbers.whole(2670, Locale.UK))
        assertEquals("2.670", MacroNumbers.whole(2670, Locale.GERMANY))
        assertEquals("150", MacroNumbers.whole(150, Locale.UK))
        assertEquals("22%", MacroOnboardingText.percent(22, Locale.UK))
        // Every whole percent, none lost to a share that isn't exact.
        assertEquals((0..100).map { "$it%" }, (0..100).map { MacroOnboardingText.percent(it, Locale.UK) })
    }

    /** Swift writes an amount with a point, and a phone in Norwegian shows and types a comma. */
    @Test
    fun aCommaIsShownInNorwegian() {
        val norwegian = Locale.forLanguageTag("nb-NO")
        assertEquals("," to ".", MacroNumbers.mark(norwegian) to MacroNumbers.mark(Locale.US))
        val typed = listOf("0.5", "0.", "1½", "½", "15.52", "1200", "")
        assertEquals(
            listOf("0,5", "0,", "1½", "½", "15,52", "1200", ""),
            typed.map { MacroNumbers.marked(it, norwegian) },
        )
        assertEquals(typed, typed.map { MacroNumbers.marked(it, Locale.US) })
        assertEquals("1,200", MacroNumbers.marked("1200", Locale.US, grouped = true))
        assertEquals("1.200,5", MacroNumbers.marked("1200.5", Locale.GERMANY, grouped = true))
    }
}
