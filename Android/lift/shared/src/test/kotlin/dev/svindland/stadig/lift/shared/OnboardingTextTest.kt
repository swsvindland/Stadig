package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** iOS's goals summary, word for word, from the labels Swift sends. */
class OnboardingTextTest {
    private val strings = XmlStrings()

    private fun summary(vararg labels: String) = OnboardingText.goalsSummary(labels.toList(), strings, Locale.UK)

    @Test
    fun noneGivesNothing() = assertNull(summary())

    @Test
    fun oneGoalIsBuiltAround() = assertEquals("Stronger." to " Your plan is built around it.", summary("Stronger"))

    @Test
    fun twoBalanceBoth() =
        assertEquals("Stronger and leaner." to " Your plan will balance both.", summary("Stronger", "Leaner"))

    @Test
    fun threeBalanceThem() =
        assertEquals(
            "Stronger, leaner and fitter." to " Your plan will balance them.",
            summary("Stronger", "Leaner", "Fitter"),
        )

    @Test
    fun theRestAreLowerCaseAndTheFirstIsAsSwiftSentIt() =
        assertEquals(
            "Bigger and stronger, healthier overall and more mobile." to " Your plan will balance them.",
            summary("Bigger and stronger", "Healthier overall", "More mobile"),
        )

    @Test
    fun aTestTagSuffixCapitalisesTheFirstLetter() {
        assertEquals("FullGym", OnboardingText.identifierSuffix("fullGym"))
        assertEquals("BiggerAndStronger", OnboardingText.identifierSuffix("biggerAndStronger"))
    }

    @Test
    fun theBirthYearRangeIsIosWords() =
        assertEquals(
            "Enter the full year, 1926 to 2016.",
            OnboardingText.birthYearRange(Bounds(1926, 2016, 1), strings),
        )

    @Test
    fun theHeightRangeIsIosWords() {
        assertEquals(
            "Enter your height in centimetres, 50 to 300.",
            OnboardingText.heightRange(Bounds(50, 300, 1), "cm", strings),
        )
        assertEquals(
            "Enter your height in inches, 20 to 118.",
            OnboardingText.heightRange(Bounds(20, 118, 1), "inch", strings),
        )
    }

    @Test
    fun aMeasurementShowsToOneDecimalInTheLocalesMark() {
        assertEquals("80.5", OnboardingText.measurement(80.5, Locale.UK))
        assertEquals("80,5", OnboardingText.measurement(80.5, Locale.forLanguageTag("nb-NO")))
        assertEquals("180", OnboardingText.measurement(180.0, Locale.UK))
        assertEquals("1234.5", OnboardingText.measurement(1234.5, Locale.UK))
        assertEquals("", OnboardingText.measurement(null, Locale.UK))
    }

    @Test
    fun aRecurringLineIsIosWords() =
        assertEquals(
            "Mon, Wed · 60 min · evening",
            OnboardingText.recurringCaption(listOf(1, 3), 60, "Evening", strings, Locale.UK),
        )
}
