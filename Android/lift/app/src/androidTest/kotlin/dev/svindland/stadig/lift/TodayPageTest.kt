package dev.svindland.stadig.lift

import androidx.compose.runtime.remember
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.today.TodayPage
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Rule
import org.junit.Test

/** Today on a device, over the real Swift app model in memory: before a block, and after onboarding's assessment. */
class TodayPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    private fun host(onboard: Boolean) {
        val built =
            LiftAppModel(RealLiftAppBridge("", inMemory = true), System::currentTimeMillis, DeviceZone.zone, scope)
        model = built
        // Onboard with the welcome's answers and the one goal "stronger", as `-skipOnboarding` does.
        if (onboard) runBlocking { built.skipOnboarding() }
        rule.setContent {
            StadigTheme(accent = Ink.lift) { TodayPage(remember { TodayViewModel(built) }) }
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        rule.waitUntil(
            timeoutMillis = 30_000,
        ) { rule.onAllNodesWithTag("today.date").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun afterOnboardingTodayIsTheAssessment() {
        host(onboard = true)
        rule.onNodeWithTag("today.screen").assertExists()
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.heroEyebrow").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithTag("today.heroEyebrow").assertTextContains("Assessment", substring = true, ignoreCase = true)
        rule.onNodeWithTag("today.heroTitle").assertExists()
        rule.onNodeWithTag("today.heroContents").assertExists()
        rule.onNodeWithTag("today.week").assertExists()
        // No Start button until M2b can start a session, and no block-less card with a block.
        rule.onAllNodesWithTag("today.noBlock").assertCountEquals(0)
    }

    @Test
    fun withoutABlockTheCardSaysSo() {
        host(onboard = false)
        rule.onNodeWithTag("today.noBlock").assertExists()
        rule.onAllNodesWithTag("today.hero").assertCountEquals(0)
    }
}
