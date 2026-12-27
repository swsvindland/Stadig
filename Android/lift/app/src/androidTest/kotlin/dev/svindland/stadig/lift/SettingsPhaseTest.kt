package dev.svindland.stadig.lift

import androidx.compose.ui.test.assertHasNoClickAction
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import java.time.Instant

/** The phase in Settings, over the real Swift: Stadig Macro's to say for as long as its plan counts, and the person's after that. */
class SettingsPhaseTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    private fun settings() =
        host.tabs("-seedSampleData", "-macro", "cut", "-openSettings", first = "settings.macroPhase")

    @Test
    fun thePhaseIsMacrosWhileItsPlanCounts() {
        settings()
        assertEquals("Phase from Stadig Macro Cut", rule.drawn("settings.macroPhase"))
        assertFalse("It's asked too", host.exists("settings.phase"))
        rule.onNodeWithTag("settings.macroPhase").assertHasNoClickAction()
    }

    @Test
    fun andAskedAgainOnceItDoesnt() {
        settings()
        // Its plan was last touched on the 16th, and counts for four weeks.
        host.goOnTo(Instant.parse("2027-01-14T11:00:00Z").toEpochMilli())
        host.waitFor("settings.phase")
        assertFalse(host.exists("settings.macroPhase"))
    }
}
