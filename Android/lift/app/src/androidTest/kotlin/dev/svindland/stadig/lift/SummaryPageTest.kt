package dev.svindland.stadig.lift

import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasNoClickAction
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.session.SummaryPage
import dev.svindland.stadig.lift.shared.AppState
import dev.svindland.stadig.lift.shared.DebugSession
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.MovedView
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.StrengthMoveView
import dev.svindland.stadig.lift.shared.SummaryScreen
import dev.svindland.stadig.lift.shared.SummaryViewModel
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The real Swift bridge, except that the summary it reads has lifts that moved and Strength: the sample lifter's has neither. */
private class MovedSummary(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    override suspend fun summary(
        sessionId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SummaryScreen> =
        when (val answer = real.summary(sessionId, nowMillis, zoneId)) {
            is BridgeResult.Ok -> {
                BridgeResult.Ok(
                    answer.value.copy(
                        moved =
                            listOf(
                                MovedView(
                                    name = "Barbell Back Squat",
                                    before = 98.4,
                                    after = 100.4,
                                    bestAmount = 70.0,
                                    bestReps = 9,
                                ),
                                MovedView(
                                    name = "Bench press",
                                    before = 71.0,
                                    after = 72.5,
                                    bestAmount = null,
                                    bestReps = 6,
                                ),
                            ),
                        strength =
                            StrengthMoveView(
                                before = 40,
                                after = 44,
                                gain = 4,
                                level = "Intermediate",
                                points = 16,
                                nextLevel = "Advanced",
                                lowerName = "Intermediate",
                                lowerScore = 40,
                                upperName = "Advanced",
                                upperScore = 60,
                                fromFraction = 0.2,
                                toFraction = 0.4,
                            ),
                    ),
                )
            }

            is BridgeResult.Failed -> {
                answer
            }
        }
}

/**
 * A finished session's summary on a device, over the real Swift app model in memory: the sample lifter's session at its end
 * (`-startSession -sessionAt summary`). What it shows is Swift's facts, in iOS's words.
 */
class SummaryPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    /** An onboarded model whose session was finished at its end: the summary waits in the status. */
    private fun built(moved: Boolean = false): LiftAppModel {
        val real = RealLiftAppBridge("", inMemory = true)
        val made =
            LiftAppModel(
                if (moved) MovedSummary(real) else real,
                System::currentTimeMillis,
                DeviceZone.zone,
                { DeviceZone.check().join() },
                scope,
                RestAlarm.None,
                { true },
            )
        model = made
        runBlocking {
            made.skipOnboarding()
            made.debugSession(
                DebugSession(
                    seedSampleData = false,
                    outOfStep = false,
                    strengthBlock = false,
                    forgotClass = false,
                    askRecovery = false,
                    startSession = true,
                    sessionAt = "summary",
                    gymSauna = false,
                ),
            )
        }
        return made
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(
        tag: String,
        timeout: Long = 30_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { exists(tag) }

    private fun words(tag: String): String =
        rule
            .onAllNodesWithTag(tag)[0]
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    /** What Swift says the waiting summary is: asking again gives the same, since a summary doesn't change. */
    private fun waiting(made: LiftAppModel): Pair<String, SummaryScreen> {
        val id =
            checkNotNull(
                (made.state.value as AppState.Ready).status.summary,
            ) { "A finished session leaves its summary waiting" }
        return id to (runBlocking { made.summary(id) } as BridgeResult.Ok).value
    }

    @Test
    fun theSummaryShowsWhatItTaught() {
        val made = built()
        val (id, expected) = waiting(made)
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                SummaryPage(viewModel { SummaryViewModel(made, id) }, onDone = {})
            }
        }
        waitFor("summary.lessons")
        assertTrue("The title says what it is", words("summary.title").isNotBlank())
        rule.assertTitle("summary.title", 32)
        assertTrue(
            "The minutes are the screen's: ${words("summary.minutes")}",
            words("summary.minutes").startsWith("${expected.minutes} "),
        )
        assertEquals("The sets are the screen's", expected.sets.toString(), words("summary.sets"))
        assertTrue(
            "Each number has its line",
            words("summary.minutesLine").isNotBlank() && words("summary.setsLine").isNotBlank(),
        )
        assertEquals(
            "A row for each lesson",
            expected.lessons.size,
            rule.onAllNodesWithTag("summary.lesson").fetchSemanticsNodes().size,
        )
        assertTrue("Done is there", exists("summary.done"))
        // Every set isn't on Android (P57): the sets numeral goes nowhere, and no row says "Every set".
        rule.onNodeWithTag("summary.sets").assert(hasNoClickAction())
        rule.onAllNodesWithText("Every set", substring = true, ignoreCase = true).assertCountEquals(0)
    }

    @Test
    fun whatMovedShowsEachLiftAndStrength() {
        val made = built(moved = true)
        val (id, _) = waiting(made)
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                SummaryPage(viewModel { SummaryViewModel(made, id) }, onDone = {})
            }
        }
        waitFor("summary.moved")
        // A lift: its name, the figure before with an arrow, the estimate now in the gym's unit, and the set behind it.
        val squat =
            rule
                .onAllNodesWithTag(
                    "summary.movedRow",
                )[0]
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Text)
        val said = squat?.joinToString(" ") { it.text }.orEmpty()
        assertTrue(
            "A lift reads name, before, after and its set: $said",
            said.contains("Barbell Back Squat") && said.contains("98.4 →") && said.contains("100.4"),
        )
        assertTrue("The best set is named: $said", said.contains("Est. 1RM · 70") && said.contains("× 9 best set"))
        // Strength: its caption, the gain worked out in Swift, and the levels at the ruler's ends.
        assertTrue("Strength has its ruler", exists("summary.strengthRuler"))
        assertEquals("+4 TODAY", words("summary.strengthGain"))
        assertTrue(
            "Strength says how far to the next level",
            words("summary.strength").contains("Intermediate · 16 points to Advanced"),
        )
    }

    @Test
    fun whatMovedHasItsSources() {
        val made = built(moved = true)
        val (id, _) = waiting(made)
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                SummaryPage(viewModel { SummaryViewModel(made, id) }, onDone = {})
            }
        }
        waitFor("summary.sources")
        rule.onNodeWithTag("summary.sources").performScrollTo().performClick()
        waitFor("sources.sheet")
        assertEquals("ESTIMATED MAX AND STRENGTH", words("sources.topic"))
    }

    @Test
    fun numbersKeepTheDevicesFormatUnderNorwegian() {
        val made = built(moved = true)
        val (id, _) = waiting(made)
        val norwegian =
            android.content.res
                .Configuration(
                    androidx.test.platform.app.InstrumentationRegistry
                        .getInstrumentation()
                        .targetContext.resources.configuration,
                ).apply {
                    setLocale(java.util.Locale.forLanguageTag("nb-NO"))
                }
        rule.setContent {
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.ui.platform.LocalConfiguration provides norwegian,
            ) {
                StadigTheme(accent = Ink.lift) {
                    SummaryPage(viewModel { SummaryViewModel(made, id) }, onDone = {})
                }
            }
        }
        waitFor("summary.moved")
        val said =
            rule
                .onAllNodesWithTag("summary.movedRow")[0]
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Text)
                ?.joinToString(" ") { it.text }
                .orEmpty()
        assertTrue("The estimates use the comma: $said", said.contains("98,4 →") && said.contains("100,4"))
    }

    @Test
    fun doneGoesToToday() {
        val made = built()
        // The summary the status holds opens over Today, as it does at launch, and Done leaves it.
        val shown = mutableStateOf(true)
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                if (shown.value) MainScreen(made, LaunchArguments.NONE, initial = listOf(TodayKey))
            }
        }
        waitFor("summary.done")
        rule.onNodeWithTag("summary.done").performClick()
        waitFor("today.screen")
        assertFalse("The summary went", exists("summary.done"))
    }
}
