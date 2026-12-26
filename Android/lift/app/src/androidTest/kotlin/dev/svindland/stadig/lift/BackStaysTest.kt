package dev.svindland.stadig.lift

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.Density
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.settings.GymKey
import dev.svindland.stadig.lift.settings.ProfileKey
import dev.svindland.stadig.lift.settings.SettingsKey
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.util.concurrent.atomic.AtomicLong

/**
 * Every page over another keeps its way back in place as it's read to its end, as iOS's bar does: at 200% text each is longer than the
 * phone. The sample lifter's on Wednesday 16 December 2026, from the real Swift.
 */
class BackStaysTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val clock = AtomicLong(Instant.parse("2026-12-16T11:00:00Z").toEpochMilli())
    private val model =
        LiftAppModel(
            RealLiftAppBridge("", "", inMemory = true),
            { clock.addAndGet(1_000) },
            MutableStateFlow("Europe/Oslo"),
            {},
            scope,
            RestAlarm.None,
            { true },
        )

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    /**
     * The last of [pages], tagged [page], is read to its end; Back is still there, and goes to the one under it. [last] is over them, for a
     * page that has to be found among the sample's.
     */
    private fun staysOn(
        page: String,
        back: String,
        vararg pages: NavKey,
        last: (() -> NavKey)? = null,
    ) {
        val arguments = LaunchArguments.parse(listOf("-seedSampleData"), debug = true)
        runBlocking { model.debugSession(checkNotNull(arguments.debugSession)) }
        val open = pages.toList() + listOfNotNull(last?.invoke())
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                StadigTheme(accent = Ink.lift) {
                    MainScreen(
                        model,
                        LaunchArguments.NONE.copy(uiTesting = true),
                        initial = open,
                        clock = clock::get,
                    )
                }
            }
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        rule.waitUntil("$page is there", 30_000) { exists(page) && rule.drawn(page).length > A_PAGE }
        val top = rule.onNodeWithTag(back).fetchSemanticsNode().positionInRoot
        repeat(12) {
            rule.onNodeWithTag(page).performTouchInput { swipeUp(startY = height * 0.8f, endY = height * 0.3f) }
        }
        rule.waitForIdle()
        assertTrue("$page isn't longer than the phone", scrolled(page) > 0f)
        rule.onNodeWithTag(back).assertIsDisplayed()
        assertEquals("Where Back is", top, rule.onNodeWithTag(back).fetchSemanticsNode().positionInRoot)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(back).performClick()
        rule.waitUntil("$page has gone", 10_000) { !exists(page) }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** How far down [page] it is. */
    private fun scrolled(page: String): Float {
        fun walk(node: SemanticsNode): Float {
            val here =
                node.config
                    .getOrNull(SemanticsProperties.VerticalScrollAxisRange)
                    ?.value
                    ?.invoke() ?: 0f
            return maxOf(here, node.children.maxOfOrNull(::walk) ?: 0f)
        }
        return walk(rule.onNodeWithTag(page, useUnmergedTree = true).fetchSemanticsNode())
    }

    @Test
    fun onWhyThisPlan() = staysOn("plan.whyPage", "plan.back", PlanKey, PlanWhyKey)

    @Test
    fun onTheBlocksDays() = staysOn("plan.daysPage", "plan.back", PlanKey, PlanDaysKey)

    @Test
    fun onTheAssessment() = staysOn("today.assessmentPage", "today.assessmentBack", TodayKey, AssessmentKey)

    @Test
    fun onYourShape() = staysOn("progress.shapePage", "progress.back", ProgressKey, ShapeKey)

    @Test
    fun onAScore() = staysOn("progress.scorePage", "progress.back", ProgressKey, ShapeKey, ScoreKey("agility"))

    @Test
    fun onTheRatings() = staysOn("progress.ratingsPage", "progress.back", ProgressKey, RatingsKey)

    @Test
    fun onHistory() = staysOn("history.screen", "history.back", ProgressKey, HistoryKey)

    @Test
    fun onASession() =
        staysOn("sessionDetail.screen", "sessionDetail.back", ProgressKey, HistoryKey) {
            val history = (runBlocking { model.history(60) } as BridgeResult.Ok).value
            val session = history.months.flatMap { it.rows }.first { it.kind == "session" }
            SessionDetailKey(session.id, DetailFrom.HISTORY)
        }

    @Test
    fun onTheProportions() = staysOn("body.proportionsPage", "body.back", BodyKey, ProportionsKey)

    @Test
    fun onThePhotos() = staysOn("body.photosPage", "body.back", BodyKey, PhotosKey)

    @Test
    fun onAnExercise() = staysOn("library.detail", "library.back", PlanKey, ExerciseKey("barbell-bench-press"))

    @Test
    fun onSettings() = staysOn("settings.screen", "settings.back", TodayKey, SettingsKey)

    @Test
    fun onAboutYou() = staysOn("settings.profilePage", "settings.back", TodayKey, SettingsKey, ProfileKey)

    @Test
    fun onTheGym() = staysOn("settings.gymPage", "settings.back", TodayKey, SettingsKey, GymKey)

    private companion object {
        /** More words than a heading has: the page's own are there. */
        const val A_PAGE = 80
    }
}
