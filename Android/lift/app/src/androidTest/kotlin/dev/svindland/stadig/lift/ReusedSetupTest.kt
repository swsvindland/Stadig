package dev.svindland.stadig.lift

import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Rule
import org.junit.Test

/** Setting up Stadig Lift where Stadig Macro is set up already, over the real app and Swift: what's known isn't asked again. */
class ReusedSetupTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    /** The welcome says so, and the goals, the days, the experience, the sports and the person's numbers are left out. */
    @Test
    fun whatMacroKnowsIsntAskedAgain() {
        host.launch("-sharedProfile", seeded = false, first = "onboarding.next")
        val words =
            InstrumentationRegistry.getInstrumentation().targetContext.getString(R.string.onboarding_welcome_reused)
        rule.onNodeWithText(words).assertExists()
        for (step in STEPS) {
            host.waitForEnabled("onboarding.next")
            rule.letADoubleTapPass()
            rule.onNodeWithTag("onboarding.next").performClick()
            host.waitFor(step)
        }
    }

    private companion object {
        /** Something on each page after the welcome, in order. */
        val STEPS =
            listOf(
                "onboarding.focusChest",
                "onboarding.equipmentFullGym",
                "onboarding.phaseCutting",
                "onboarding.stage1",
                "today.screen",
            )
    }
}
