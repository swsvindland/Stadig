package dev.svindland.stadig.lift

import androidx.compose.runtime.remember
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.onboarding.OnboardingFlow
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.OnboardingRequest
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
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
import java.util.Locale

/** The real Swift bridge, except that its first onboarding call fails. */
private class FirstCallFails(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    private var failed = false

    override suspend fun onboarding(
        request: OnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<OnboardingScreen> {
        if (!failed) {
            failed = true
            return BridgeResult.Failed(BridgeProblem.Unexpected)
        }
        return real.onboarding(request, nowMillis, zoneId)
    }
}

/** Onboarding when its first request fails: no step to draw, so the problem and Try again are the page. */
class OnboardingProblemTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    @Test
    fun aFailedFirstCallShowsTheProblemAndRetryShowsTheStep() {
        val built =
            LiftAppModel(
                FirstCallFails(RealLiftAppBridge("", "", inMemory = true)),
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
                OnboardingFlow(remember { OnboardingViewModel(built, null, { Locale.getDefault().toLanguageTag() }) })
            }
        }
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodesWithTag("onboarding.problem").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithTag("onboarding.problem").assertIsDisplayed()
        rule.onNodeWithTag("onboarding.retry").assertIsDisplayed().performClick()
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodesWithTag("onboarding.next").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onAllNodesWithTag("onboarding.problem").assertCountEquals(0)
    }
}
