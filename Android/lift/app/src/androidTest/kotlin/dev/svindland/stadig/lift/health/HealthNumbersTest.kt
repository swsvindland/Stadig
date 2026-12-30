package dev.svindland.stadig.lift.health

import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import dev.svindland.stadig.health.HealthAvailability
import dev.svindland.stadig.health.HealthKind
import dev.svindland.stadig.health.HealthPlan
import dev.svindland.stadig.health.HealthReading
import dev.svindland.stadig.health.HealthSample
import dev.svindland.stadig.health.HealthSteps
import dev.svindland.stadig.health.HealthWorkout
import dev.svindland.stadig.lift.SheetHost
import dev.svindland.stadig.lift.assertTextsUncut
import dev.svindland.stadig.lift.drawn
import dev.svindland.stadig.lift.letADoubleTapPass
import kotlinx.coroutines.CompletableDeferred
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.time.LocalDate

/** Health Connect's numbers on Today, Progress, History and Body, over the real Swift, on Wednesday 16 December 2026 in Oslo. */
class HealthNumbersTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)
    private val health = ToldHealth()

    @After
    fun close() = host.close()

    private fun connected(vararg but: HealthKind) {
        health.fake.allowed = HealthKind.entries.toSet() - but.toSet()
    }

    private fun waitForWords(
        tag: String,
        words: String,
    ) = host.waitUntil("$tag says $words") { host.exists(tag) && words in rule.drawn(tag) }

    /** Three weeks of six thousand a day, and two so far today. */
    private fun steps(plan: HealthPlan): List<HealthSteps> {
        if (plan.stepsFrom == null) return emptyList()
        return (1L..21L).map { HealthSteps(TODAY.minusDays(it), 6_000) } + HealthSteps(TODAY, 2_000)
    }

    private fun today(vararg args: String) = host.tabs(*args, first = "today.screen", health = health)

    @Test
    fun theRowOpensSteps() {
        connected()
        health.fake.reading = { HealthReading(steps = steps(it)) }
        today()
        host.waitFor("today.steps")
        val row = rule.drawn("today.steps")
        assertTrue(row, "Steps" in row && "2,000 of " in row)
        host.tap("today.steps")
        host.waitFor("today.stepsPage")
        waitForWords("today.stepsCard", " to go")
        val card = rule.drawn("today.stepsCard")
        assertTrue(card, "a day over the last week" in card && "Aim " in card)
        assertTrue("Its studies", host.exists("today.steps.sources"))
        host.tap("today.stepsBack")
        host.waitFor("today.steps")
        assertFalse(host.exists("today.stepsPage"))
    }

    /** They were taken back in Health Connect while the page was open. */
    @Test
    fun withoutAnAimThePageGoesBack() {
        connected()
        health.fake.reading = { HealthReading(steps = steps(it)) }
        today()
        host.tap("today.steps")
        host.waitFor("today.stepsCard")
        connected(HealthKind.STEPS)
        host.looks()
        host.waitFor("today.stepsPage", shown = false)
        waitForWords("today.stepsWaiting", "Steps aren't allowed for Stadig Lift there.")
    }

    /** Health Connect is being updated, say, as they come back: there are no steps any more, and no reason to give either. */
    @Test
    fun withNothingToSayThePageGoesBack() {
        connected()
        health.fake.reading = { HealthReading(steps = steps(it)) }
        today()
        host.tap("today.steps")
        host.waitFor("today.stepsCard")
        health.fake.available = HealthAvailability.MISSING
        host.looks()
        host.waitFor("today.stepsPage", shown = false)
        assertFalse(host.exists("today.steps") || host.exists("today.stepsWaiting"))
    }

    /** The page is there again after the app's end, before anything has been read. It waits for the first reading, and not once that failed. */
    @Test
    fun thePageWaitsForAReadingAndNoLonger() {
        connected()
        val comes = CompletableDeferred<Unit>()
        health.fake.reading = {
            comes.await()
            HealthReading(failed = setOf(HealthKind.STEPS))
        }
        host.tabs("-todayPage", "steps", first = "today.stepsPage", health = health)
        host.waitUntil("It's being read") { health.fake.plans.isNotEmpty() }
        rule.waitForIdle()
        assertTrue(host.exists("today.stepsPage"))
        assertFalse(host.exists("today.stepsCard"))
        comes.complete(Unit)
        host.waitFor("today.stepsPage", shown = false)
    }

    /** The first reading lands a moment after the app is opened, with a row far below: nothing moved under the finger that taps Start. */
    @Test
    fun startCountsAsTheFirstReadingLands() {
        connected()
        val comes = CompletableDeferred<Unit>()
        health.fake.reading = {
            comes.await()
            HealthReading(steps = steps(it))
        }
        today()
        host.waitUntil("It's being read") { health.fake.plans.isNotEmpty() }
        rule.letADoubleTapPass()
        comes.complete(Unit)
        host.waitFor("today.steps")
        rule.onNodeWithTag("today.startSession").performClick()
        host.waitFor("session.screen")
    }

    /** What's allowed is read, and the row that opens Steps takes the place of the one with the button. */
    @Test
    fun aSecondTapOnConnectOpensNothing() {
        health.allows = HealthKind.entries.toSet()
        health.fake.reading = { HealthReading(steps = steps(it)) }
        today()
        host.tap("today.stepsWay")
        host.waitFor("today.steps")
        rule.onNodeWithTag("today.steps").performClick()
        rule.waitForIdle()
        assertFalse(host.exists("today.stepsPage"))
    }

    /** By how things stand: connect it, allow steps there, or only wait. */
    @Test
    fun eachWaitingCard() {
        today()
        waitForWords("today.stepsWaiting", "from your usual count, read from Health Connect.")
        assertEquals("Connect to Health Connect", rule.drawn("today.stepsWay"))

        health.allows = HealthKind.entries.toSet() - HealthKind.STEPS
        host.tap("today.stepsWay")
        waitForWords("today.stepsWaiting", "Steps aren't allowed for Stadig Lift there.")
        assertEquals("Choose what's shared", rule.drawn("today.stepsWay"))
        assertEquals("One sheet for the first", 1, health.sheets.get())
        // Its pages are made-up ones, which no phone has.
        host.tap("today.stepsWay")
        waitForWords("today.stepsShut", "This phone couldn't open Health Connect.")
        assertEquals("And none for the second", 1, health.sheets.get())
    }

    /** It's read, and there's nothing of them yet. */
    @Test
    fun aWeekToWaitForHasNoButton() {
        connected()
        today()
        waitForWords("today.stepsWaiting", "A daily aim comes once Health Connect has a week of steps")
        assertFalse(host.exists("today.stepsWay"))
    }

    @Test
    fun whereItCantBeNothingIsSaidOfSteps() {
        today()
        host.waitFor("today.stepsWaiting")
        health.fake.available = HealthAvailability.UNAVAILABLE
        host.looks()
        host.waitFor("today.stepsWaiting", shown = false)
        assertFalse(host.exists("today.steps"))
    }

    /** Health Connect's weight is spoken of where it comes from there, and not where it's connected without that. */
    @Test
    fun theFooterFollowsTheLink() {
        connected()
        tape("connected", "Weight usually comes from Health Connect or Stadig Macro.")
        connected(HealthKind.WEIGHT)
        tape("connected", "the last weight you enter here.")
        health.fake.allowed = emptySet()
        tape("notAsked", "the last weight you enter here.")
    }

    /** The tape says [words], once Swift has said that things stand so. Before that it says what it does where there's no Health Connect. */
    private fun tape(
        stands: String,
        words: String,
    ) {
        val on = SheetHost(rule)
        try {
            on.tabs("-seedSampleData", "-tab", "body", first = "body.addMeasurements", health = health)
            on.waitUntil("It's $stands") { on.healthStands() == stands }
            on.tap("body.addMeasurements")
            on.waitUntil(words) { on.exists(TAPE) && words in rule.drawn(TAPE) }
        } finally {
            on.close()
        }
    }

    /** An app that has been taken off the phone has no name there any more. */
    @Test
    fun aSourceWithoutAName() {
        connected()
        health.fake.reading = {
            val runs = listOf(run(15, app = null), run(14, "Sample Runner"))
            HealthReading(workouts = if (it.workoutsFromMillis == null) emptyList() else runs)
        }
        host.tabs("-tab", "progress", "-history", first = "history.activity", health = health)
        host.waitUntil("Both") { host.count("history.activity") == 2 }
        val rows = (0..1).map { rule.drawn("history.activity", it) }
        assertTrue("$rows", "Health Connect" in rows[0])
        assertTrue("$rows", "Sample Runner" in rows[1] && "Health Connect" !in rows[1])
    }

    private fun run(
        day: Int,
        app: String?,
    ) = Instant.parse("2026-12-${day}T17:00:00Z").toEpochMilli().let { from ->
        HealthWorkout(
            id = "00000000-0000-4000-8000-0000000000$day",
            type = "running",
            fromMillis = from,
            toMillis = from + 30 * 60_000,
            pauses = emptyList(),
            averageHeartRate = null,
            meters = null,
            source = "com.example.samplerunner",
            app = app,
        )
    }

    @Test
    fun enduranceHasTheHeartsNumbers() {
        connected()
        health.fake.reading = {
            val morning = Instant.parse("2026-12-15T06:00:00Z").toEpochMilli()
            HealthReading(vo2Max = HealthSample(morning, 44.25), restingHeartRate = HealthSample(morning, 54.0))
        }
        host.tabs(
            "-seedSampleData",
            "-tab",
            "progress",
            "-yourShape",
            first = "progress.scoreEndurance",
            health = health,
        )
        host.tap("progress.scoreEndurance")
        waitForWords("progress.endurance", "44.2")
        assertTrue("54 bpm" in rule.drawn("progress.endurance"))
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-todayPage", "steps", twiceTheText = true, first = "today.stepsCard")
        rule.assertTextsUncut("today.stepsPage")
        for (state in listOf("notAsked", "noSteps", "savingOff")) {
            host.launch(
                "-skipOnboarding",
                "-health",
                state,
                twiceTheText = true,
                seeded = false,
                first = "today.stepsWaiting",
            )
            rule.onNodeWithTag("today.stepsWaiting").performScrollTo()
            rule.assertTextsUncut("today.screen")
        }
        // The last of them: steps aren't allowed there, and the made-up one has no page that opens.
        host.tap("today.stepsWay")
        host.waitFor("today.stepsShut")
        rule.assertTextsUncut("today.screen")
    }

    private companion object {
        val TODAY: LocalDate = LocalDate.of(2026, 12, 16)
        const val TAPE = "measurements.sheet"
    }
}
