package dev.svindland.stadig.macro

import androidx.compose.runtime.remember
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import dev.svindland.stadig.macro.onboarding.OnboardingFlow
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroOnboardingRequest
import dev.svindland.stadig.macro.shared.MacroOnboardingScreen
import dev.svindland.stadig.macro.shared.MacroOnboardingViewModel
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Rule
import org.junit.Test

/** The real Swift bridge, except that setup's calls whose place in line (from 0) is in [failing] fail. */
private class SomeCallsFail(
    private val real: MacroAppBridge,
    private val failing: Set<Int>,
) : MacroAppBridge by real {
    private var calls = 0

    override suspend fun onboarding(
        request: MacroOnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroOnboardingScreen> =
        if (calls++ in failing) {
            BridgeResult.Failed(BridgeProblem.Unexpected)
        } else {
            real.onboarding(request, nowMillis, zoneId)
        }
}

/** Setup when a call into Swift fails: it says so with Try again, over the step there is or as the page when there's none. */
class OnboardingProblemTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: MacroAppModel? = null

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    private fun host(failing: Set<Int>) {
        val built =
            MacroAppModel(
                SomeCallsFail(
                    RealMacroAppBridge("", catalogPath = { null }, region = { "US" }, inMemory = true),
                    failing,
                ),
                System::currentTimeMillis,
                DeviceZone.zone,
                { DeviceZone.check().join() },
                scope,
            )
        model = built
        rule.setContent {
            MacroTheme {
                OnboardingFlow(
                    remember { MacroOnboardingViewModel(built, null) { "en-US" } },
                    onSetTargets = {},
                )
            }
        }
    }

    /** The first call loads the Swift libraries: a slow emulator takes a while. */
    private fun waitFor(tag: String) =
        rule.waitUntil(timeoutMillis = 30_000) { rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() }

    @Test
    fun aFailedFirstCallIsThePageAndRetryShowsTheWelcome() {
        host(failing = setOf(0))
        waitFor("onboarding.problem")
        rule.onNodeWithTag("onboarding.problem").assertIsDisplayed()
        rule.onAllNodesWithTag("onboarding.getStarted").assertCountEquals(0)
        rule.onNodeWithTag("onboarding.retry").assertIsDisplayed().performClick()
        waitFor("onboarding.getStarted")
        rule.onAllNodesWithTag("onboarding.problem").assertCountEquals(0)
    }

    @Test
    fun aFailedMoveKeepsTheStepAndRetryMakesIt() {
        host(failing = setOf(1))
        waitFor("onboarding.getStarted")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.getStarted").performClick()
        waitFor("onboarding.problem")
        rule.onNodeWithTag("onboarding.getStarted").assertIsDisplayed()
        rule.onNodeWithTag("onboarding.retry").assertIsDisplayed().performClick()
        waitFor("onboarding.goal.leaner")
        rule.onAllNodesWithTag("onboarding.problem").assertCountEquals(0)
    }
}
