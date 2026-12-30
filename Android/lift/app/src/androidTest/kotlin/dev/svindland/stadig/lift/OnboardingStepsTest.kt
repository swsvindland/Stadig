package dev.svindland.stadig.lift

import android.content.Intent
import androidx.compose.runtime.remember
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher.Companion.keyIsDefined
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.onboarding.OnboardingFlow
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale

/**
 * The first six onboarding steps on a device, over the real Swift app model in memory: what each step shows and does,
 * and that system back and a recreate keep the person's place.
 */
class OnboardingStepsTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null
    private val canHaveHealth = MutableStateFlow(false)
    private lateinit var setup: OnboardingViewModel

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    private fun host(firstStep: String) {
        val built =
            LiftAppModel(
                RealLiftAppBridge("", "", inMemory = true),
                System::currentTimeMillis,
                DeviceZone.zone,
                { DeviceZone.check().join() },
                scope,
                RestAlarm.None,
                { true },
            )
        model = built
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                OnboardingFlow(
                    remember {
                        OnboardingViewModel(
                            built,
                            firstStep,
                            { Locale.getDefault().toLanguageTag() },
                            canHaveHealth,
                        ).also { setup = it }
                    },
                )
            }
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        rule.waitUntil(
            timeoutMillis = 30_000,
        ) { rule.onAllNodesWithTag("onboarding.next").fetchSemanticsNodes().isNotEmpty() }
    }

    private fun tag(name: String): SemanticsNodeInteraction = rule.onNodeWithTag(name)

    /** Scrolls to a control, which may be below the fold, and taps it. */
    private fun tap(name: String) {
        tag(name).performScrollTo().performClick()
    }

    private fun waitUntilChecked(name: String) {
        var last: Throwable? = null
        runCatching {
            rule.waitUntil(timeoutMillis = 10_000) {
                runCatching { tag(name).assertIsOn() }.onFailure { last = it }.isSuccess
            }
        }.onFailure { throw AssertionError("never on: ${last?.message}") }
    }

    private fun waitUntilSelected(name: String) =
        rule.waitUntil(timeoutMillis = 10_000) { runCatching { tag(name).assertIsSelected() }.isSuccess }

    private fun waitFor(name: String) =
        rule.waitUntil(timeoutMillis = 10_000) { rule.onAllNodesWithTag(name).fetchSemanticsNodes().isNotEmpty() }

    @Test
    fun continueWaitsForAGoal() {
        host("goals")
        waitFor("onboarding.goalStronger")
        tag("onboarding.next").assertIsNotEnabled()
        tap("onboarding.goalStronger")
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodes(hasTestTag("onboarding.next") and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }
        tag("onboarding.next").assertIsEnabled()
        waitUntilChecked("onboarding.goalStronger")
        // The summary says what was picked, in iOS's words.
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("onboarding.goalsSummary").fetchSemanticsNodes().isNotEmpty()
        }
    }

    @Test
    fun aThirdFocusCantBePicked() {
        host("focus")
        waitFor("onboarding.focusGlutes")
        tap("onboarding.focusGlutes")
        tap("onboarding.focusArms")
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodes(hasTestTag("onboarding.focusCalves") and !isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }
        tag("onboarding.focusCalves").assertIsNotEnabled()
        // The two picked can still be put down.
        tag("onboarding.focusGlutes").assertIsEnabled()
        waitUntilChecked("onboarding.focusGlutes")
    }

    @Test
    fun systemBackGoesBackAStep() {
        host("focus")
        waitFor("onboarding.focusChest")
        Espresso.pressBack()
        waitFor("onboarding.goalStronger")
    }

    /** A moment after the welcome is up the app knows whether the phone has Health Connect, which adds a step: nothing there moves for it. */
    @Test
    fun theWelcomeStandsStillAsHealthConnectIsFound() = standsStillAsHealthConnectIsFound("welcome")

    /** Somebody quick is a step on by then. Only the count beside the bar changes. */
    @Test
    fun soDoesTheStepAfterIt() = standsStillAsHealthConnectIsFound("goals")

    private fun standsStillAsHealthConnectIsFound(step: String) {
        host(step)
        rule.waitForIdle()
        val steps = checkNotNull(setup.state.value.screen).count
        val before = whatIsDrawn()
        assertTrue("$before", before.size > 5)
        canHaveHealth.value = true
        rule.waitUntil(timeoutMillis = 10_000) {
            val now = setup.state.value
            now.screen?.count == steps + 1 && !now.busy
        }
        rule.waitForIdle()
        assertEquals(before, whatIsDrawn())
    }

    /** Everything with words or a name, but the count of the steps: what it says, where it is and whether it can be pressed. */
    private fun whatIsDrawn(): List<String> =
        rule
            .onAllNodes(
                keyIsDefined(SemanticsProperties.Text) or keyIsDefined(SemanticsProperties.TestTag),
                useUnmergedTree = true,
            ).fetchSemanticsNodes()
            .filterNot { SemanticsProperties.Text in it.config && SemanticsProperties.ContentDescription in it.config }
            .map {
                val tag = it.config.getOrNull(SemanticsProperties.TestTag)
                val says = it.config.getOrNull(SemanticsProperties.Text) ?: tag
                "$says at ${it.boundsInWindow}${if (SemanticsProperties.Disabled in it.config) ", off" else ""}"
            }

    @Test
    fun theStepsWalkFromTheWelcomeToTheExperience() {
        host("welcome")
        rule.letADoubleTapPass()
        tag("onboarding.next").performClick()
        waitFor("onboarding.goalStronger")
        tap("onboarding.goalStronger")
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodes(hasTestTag("onboarding.next") and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }
        for (next in listOf(
            "onboarding.focusChest",
            "onboarding.days3",
            "onboarding.equipmentFullGym",
            "onboarding.experienceNovice",
        )) {
            rule.letADoubleTapPass()
            tag("onboarding.next").performClick()
            waitFor(next)
        }
    }

    @Test
    fun theScheduleAndEquipmentTakeTheirPicks() {
        host("schedule")
        waitFor("onboarding.days4")
        tap("onboarding.days4")
        tap("onboarding.minutes60")
        tap("onboarding.weekday2")
        // Each pick is Swift's answer, so the screen shows it a moment later.
        for (picked in listOf(
            "onboarding.days4",
            "onboarding.minutes60",
            "onboarding.weekday2",
        )) {
            waitUntilSelected(picked)
        }
        rule.letADoubleTapPass()
        tag("onboarding.next").performClick()
        waitFor("onboarding.equipmentHomeGym")
        tap("onboarding.equipmentHomeGym")
        tap("onboarding.weightUnitLb")
        tap("onboarding.roomSauna")
        rule.waitUntil(timeoutMillis = 10_000) { runCatching { tag("onboarding.roomSauna").assertIsOn() }.isSuccess }
        waitUntilSelected("onboarding.equipmentHomeGym")
        waitUntilSelected("onboarding.weightUnitLb")
    }

    /** What the first weeks do rests on Strength's topic and the block's five, in iOS's order (`OnboardingView.ready`). */
    @Test
    fun theLastStepHasTheSourcesBehindTheWeeks() {
        host("ready")
        waitFor("onboarding.sources")
        tap("onboarding.sources")
        waitFor("sources.sheet")
        val topics =
            rule.onAllNodesWithTag("sources.topic").fetchSemanticsNodes().map { node ->
                node.config[SemanticsProperties.Text].joinToString { it.text }
            }
        assertEquals(
            listOf(
                "ESTIMATED MAX AND STRENGTH",
                "SETS, REPS AND BLOCKS",
                "HOW HARD EACH SET SHOULD BE",
                "REST BETWEEN SETS",
                "RECOVERY, SLEEP AND DELOAD WEEKS",
                "TRAINING WHILE YOU LOSE WEIGHT",
            ),
            topics,
        )
    }
}

/**
 * A recreate in the real activity (`-inMemoryStore -onboardingStep goals`): the step and the answers survive it. The
 * compose rule's own content isn't set again after a recreate, so this launches MainActivity and uses the empty rule.
 */
class OnboardingRecreateTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    @Test
    fun recreateKeepsTheStepAndAnswers() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-inMemoryStore", "-onboardingStep", "goals"))
        val launched = ActivityScenario.launch<MainActivity>(intent)
        scenario = launched
        waitFor("onboarding.goalStronger")
        rule.onNodeWithTag("onboarding.goalStronger").performClick()
        waitUntilEnabled("onboarding.next")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.next").performClick()
        waitFor("onboarding.focusChest")
        rule.onNodeWithTag("onboarding.focusChest").performClick()
        waitUntilOn("onboarding.focusChest")

        launched.recreate()

        // Still on focus, not back at the goals the intent named, with its pick.
        waitFor("onboarding.focusChest")
        waitUntilOn("onboarding.focusChest")
        // And the goal picked before is still in the answers: back one step shows it.
        rule.onNodeWithTag("onboarding.back").performClick()
        waitFor("onboarding.goalStronger")
        waitUntilOn("onboarding.goalStronger")
    }

    private fun waitUntilEnabled(name: String) =
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodes(hasTestTag(name) and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }

    private fun waitUntilOn(name: String) =
        rule.waitUntil(timeoutMillis = 10_000) { runCatching { rule.onNodeWithTag(name).assertIsOn() }.isSuccess }

    private fun waitFor(name: String) =
        rule.waitUntil(timeoutMillis = 30_000) { rule.onAllNodesWithTag(name).fetchSemanticsNodes().isNotEmpty() }
}
