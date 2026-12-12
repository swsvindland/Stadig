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
}
