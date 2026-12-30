package dev.svindland.stadig.macro

import android.app.Activity
import android.content.Context
import android.content.Intent
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.shared.MacroStoreChoice
import dev.svindland.stadig.macro.shared.MacroWayIn
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test

/** The ways into the app from outside its window, over the app itself: what a tap on a reminder asks. */
class WaysInTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext
    private var scenario: ActivityScenario<Activity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = rule.waitUntil(READY_MILLIS) { exists(tag) }

    private fun launch(
        vararg arguments: String,
        wayIn: MacroWayIn? = null,
        first: String,
    ) {
        val intent = if (wayIn == null) Intent(context, MainActivity::class.java) else wayInIntent(context, wayIn)
        scenario = ActivityScenario.launch(intent.putExtra("args", arrayOf("-inMemoryStore", *arguments)))
        waitFor(first)
    }

    /** What the notification sends. */
    private fun tap(wayIn: MacroWayIn) = openTheApp(context, wayIn).send()

    private fun show(tab: String) {
        rule.letADoubleTapPass()
        rule.onNodeWithTag("tab.$tab").performClick()
        waitFor("$tab.screen")
    }

    @Test
    fun aReminderOpensToday() {
        launch("-seedSampleData", "-tab", "plan", wayIn = MacroWayIn.SUPPLEMENTS, first = "today.screen")
        assertFalse(exists("plan.screen"))
    }

    /** From another tab, whose own pages are left as they were. */
    @Test
    fun withTheAppOpenItGoesToToday() {
        launch("-seedSampleData", first = "today.screen")
        var opened: Activity? = null
        scenario?.onActivity { opened = it }
        for (wayIn in MacroWayIn.entries) {
            show("plan")
            tap(wayIn)
            waitFor("today.screen")
            rule.waitUntil(READY_MILLIS) { !exists("plan.screen") }
        }
        scenario?.onActivity { assertEquals("The app that was open", opened, it) }
    }

    /** The activity made again has the launch's intent still. */
    @Test
    fun anAppMadeAgainStaysWhereItIs() {
        launch("-seedSampleData", wayIn = MacroWayIn.TODAY, first = "today.screen")
        show("plan")
        scenario?.recreate()
        waitFor("plan.screen")
        Thread.sleep(1_000)
        rule.waitForIdle()
        assertFalse(exists("today.screen"))
    }

    /** Nobody is taken anywhere once setup has ended: neither by what opened the app nor by a tap meanwhile. */
    @Test
    fun oneBeforeSetupIsLetGoOf() {
        // The app opens on Plan then, so being taken to Today shows.
        launch("-tab", "plan", wayIn = MacroWayIn.SUPPLEMENTS, first = "onboarding.getStarted")
        tap(MacroWayIn.TODAY)
        rule.waitForIdle()
        val app = context.applicationContext as MacroApplication
        val model = app.model(MacroStoreChoice.InMemory, freshLaunch = false)
        runBlocking { model.skipOnboarding() }
        waitFor("plan.screen")
        Thread.sleep(1_000)
        rule.waitForIdle()
        assertFalse(exists("today.screen"))
    }
}
