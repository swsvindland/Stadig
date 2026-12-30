package dev.svindland.stadig.lift.settings

import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.alerts.HeldBack
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.SheetHost
import dev.svindland.stadig.lift.assertTextsUncut
import dev.svindland.stadig.lift.drawn
import dev.svindland.stadig.lift.letADoubleTapPass
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.CopyOnWriteArrayList

/** What Settings says when Android keeps a rest's end from being heard, for each thing that does. */
class RestAlertsTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private var scenario: ActivityScenario<ComponentActivity>? = null
    private val host = SheetHost(rule)

    @Volatile private var held: HeldBack? = null

    /** What Android was asked to show, and whether it has a page for that. */
    private val opened = CopyOnWriteArrayList<HeldBack>()

    @Volatile private var opens = true

    @After
    fun close() {
        scenario?.close()
        host.close()
    }

    /** Left and come back to by the test's word: sent away for real, the activity now and then didn't come back. */
    private class Screen : LifecycleOwner {
        override val lifecycle = LifecycleRegistry(this)

        fun moveTo(state: Lifecycle.State) =
            InstrumentationRegistry.getInstrumentation().runOnMainSync { lifecycle.currentState = state }
    }

    private fun show(screen: Screen = Screen()) {
        scenario?.close()
        screen.moveTo(Lifecycle.State.RESUMED)
        scenario =
            ActivityScenario.launch(ComponentActivity::class.java).onActivity { it.setSection(screen) }
        rule.waitForIdle()
    }

    private fun ComponentActivity.setSection(screen: Screen) =
        setContent {
            CompositionLocalProvider(LocalLifecycleOwner provides screen) {
                StadigTheme(accent = Ink.lift) {
                    Column(Modifier.verticalScroll(rememberScrollState()).testTag(PAGE)) {
                        RestAlertsSection({ held }, open = { opens.also { _ -> opened += it } })
                    }
                }
            }
        }

    private fun isThere(tag: String = "settings.restAlerts") =
        rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun eachSaysWhatItIsAndWhatFollows() {
        val said =
            mapOf(
                HeldBack.NOTIFICATIONS_OFF to
                    "Rest alerts are off Notifications are off for Stadig Lift.",
                HeldBack.CHANNEL_OFF to "Rest alerts are off",
                HeldBack.RESTRICTED to
                    "Rest alerts are off Android limits what Stadig Lift may do in the background, " +
                    "so it can't tell you when a rest is up.",
                HeldBack.LATE to "Rest alerts can come late",
            )
        assertEquals("Each has its words", HeldBack.entries.toSet(), said.keys)
        for ((why, words) in said) {
            held = why
            show()
            val drawn = rule.drawn("settings.restAlerts")
            assertTrue("$why says: $drawn", drawn.startsWith(words) && drawn.trimEnd().endsWith("."))
            assertTrue(rule.onAllNodesWithTag("settings.openAndroid").fetchSemanticsNodes().size == 1)
        }
    }

    /** Somebody comes back from Android's settings, where they've put it right or turned it off. */
    @Test
    fun itsLookedAtAgainOnEachReturn() {
        val screen = Screen()
        show(screen)
        assertEquals("With nothing the matter there's nothing said", false, isThere())
        for (now in listOf(HeldBack.RESTRICTED, null)) {
            screen.moveTo(Lifecycle.State.CREATED)
            held = now
            rule.waitForIdle()
            assertEquals("Not while it's away", now == null, isThere())
            screen.moveTo(Lifecycle.State.RESUMED)
            rule.waitUntil("$now", 10_000) { isThere() == (now != null) }
        }
    }

    /** Android's page takes a moment to come up, and the second tap of two would open another over it. */
    @Test
    fun twoTapsOpenOnePage() {
        held = HeldBack.CHANNEL_OFF
        show()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("settings.openAndroid").performTouchInput { doubleClick() }
        rule.waitForIdle()
        assertEquals(listOf(HeldBack.CHANNEL_OFF), opened.toList())
        assertFalse(isThere("settings.restShut"))
    }

    /** A phone can have no page for it. It's said as Health Connect's is, tried again with the next tap, and forgotten once they've been away. */
    @Test
    fun aPageThatWontOpenIsSaid() {
        held = HeldBack.RESTRICTED
        opens = false
        val screen = Screen()
        show(screen)
        for (tries in 1..2) {
            rule.letADoubleTapPass()
            rule.onNodeWithTag("settings.openAndroid").performClick()
            rule.waitUntil("It's said", 10_000) { isThere("settings.restShut") }
            assertEquals("This phone couldn't open Android's settings.", rule.drawn("settings.restShut"))
            assertEquals(tries, opened.size)
        }
        screen.moveTo(Lifecycle.State.CREATED)
        screen.moveTo(Lifecycle.State.RESUMED)
        rule.waitUntil("It's forgotten", 10_000) { !isThere("settings.restShut") }
        assertTrue(isThere())
    }

    /** On the page itself, at twice the text. */
    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-openSettings", twiceTheText = true, first = "settings.focus")
        opens = false
        for (why in HeldBack.entries) {
            held = why
            show()
            rule.letADoubleTapPass()
            rule.onNodeWithTag("settings.openAndroid").performScrollTo().performClick()
            rule.waitUntil("It's said", 10_000) { isThere("settings.restShut") }
            rule.assertTextsUncut(PAGE)
        }
    }

    private companion object {
        const val PAGE = "restAlerts.page"
    }
}
