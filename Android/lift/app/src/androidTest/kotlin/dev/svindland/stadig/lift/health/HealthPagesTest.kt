package dev.svindland.stadig.lift.health

import android.app.Activity
import android.content.Context
import android.content.Intent
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContract
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry
import androidx.test.runner.lifecycle.Stage
import dev.svindland.stadig.health.FakeHealthGateway
import dev.svindland.stadig.health.HealthAvailability
import dev.svindland.stadig.health.HealthGateway
import dev.svindland.stadig.health.HealthKind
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
import java.util.concurrent.atomic.AtomicInteger

/** Health Connect in Settings and in setup, and the page of what for, over the real Swift and a Health Connect that's told what to say. */
class HealthPagesTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)
    private val health = ToldHealth()
    private var reasons: ActivityScenario<Activity>? = null

    @After
    fun close() {
        reasons?.close()
        host.close()
    }

    /** One whose sheet allows [allows], at once or as a page that's over the app until it's closed. */
    private class ToldHealth(
        val fake: FakeHealthGateway = FakeHealthGateway(allowed = emptySet()),
    ) : HealthGateway by fake {
        var allows: Set<HealthKind> = emptySet()
        var isAPage = false

        /** Whether its own page opens. The made-up ones are none that a phone has. */
        var hasAPage = false
        val sheets = AtomicInteger()

        override fun manage() = if (hasAPage) listOf(anotherPage()) else fake.manage()

        override fun sheet() =
            object : ActivityResultContract<Set<String>, Set<String>>() {
                override fun createIntent(
                    context: Context,
                    input: Set<String>,
                ) = anotherPage().also { sheets.incrementAndGet() }

                override fun getSynchronousResult(
                    context: Context,
                    input: Set<String>,
                ): SynchronousResult<Set<String>>? {
                    if (isAPage) return null
                    sheets.incrementAndGet()
                    fake.allowed = allows
                    return SynchronousResult(emptySet())
                }

                override fun parseResult(
                    resultCode: Int,
                    intent: Intent?,
                ): Set<String> = emptySet<String>().also { fake.allowed = allows }
            }
    }

    private fun settings() =
        host.tabs("-seedSampleData", "-openSettings", first = "settings.healthStatus", health = health)

    private fun setup(step: String = "health") =
        host.tabs("-onboardingStep", step, first = "onboarding.next", health = health)

    private fun waitForWords(
        tag: String,
        words: String,
    ) = host.waitUntil("$tag says $words") { host.exists(tag) && words in rule.drawn(tag) }

    private fun allowing(vararg but: HealthKind) {
        health.fake.allowed = HealthKind.entries.toSet() - but.toSet()
    }

    /** What the row says, what's under it, and which of its controls are there. */
    private fun assertStands(
        status: String,
        under: String?,
        vararg controls: String,
    ) {
        waitForWords("settings.healthStatus", status)
        rule.onNodeWithTag("settings.healthStatus").performScrollTo()
        if (under != null) waitForWords("settings.screen", under)
        assertEquals(status, controls.toList(), CONTROLS.filter(host::exists))
    }

    @Test
    fun aPhoneThatCantHaveIt() {
        health.fake.available = HealthAvailability.UNAVAILABLE
        settings()
        assertStands("Not on this phone", null)
    }

    @Test
    fun whereItsMissingThereIsTheStore() {
        health.fake.available = HealthAvailability.MISSING
        settings()
        assertStands("Not set up", "This phone needs it, or a newer one.", CONNECT)
        assertEquals("Get Health Connect", rule.drawn(CONNECT))
        // This one's intent is a made-up one, which no phone has a page for.
        host.tap(CONNECT)
        waitForWords("settings.healthShut", "This phone has no Play Store to get it from.")
    }

    @Test
    fun connectingAndDisconnecting() {
        health.allows = HealthKind.entries.toSet()
        settings()
        assertStands("Not connected", "Connect it to use your sleep, steps, weight", CONNECT)
        assertEquals("Connect to Health Connect", rule.drawn(CONNECT))
        host.tap(CONNECT)
        assertStands(
            "Connected",
            "Sessions finished on this phone are saved to Health Connect.",
            SAVE,
            MANAGE,
            DISCONNECT,
        )
        assertTrue("shares only the last 30 days" in rule.drawn("settings.screen"))
        assertTrue(host.isOn(SAVE))
        host.tap(SAVE)
        host.waitUntil("It's off") { !host.isOn(SAVE) }
        waitForWords("settings.screen", "aren't saved to Health Connect. What you've allowed still comes in.")
        host.tap(DISCONNECT)
        assertStands("Disconnected", "What's already in Health Connect stays there.", CONNECT)
        host.tap(CONNECT)
        assertStands("Connected", "are saved to Health Connect.", SAVE, MANAGE, DISCONNECT)
        assertTrue("Connecting turns saving on", host.isOn(SAVE))
        assertEquals(2, health.sheets.get())
    }

    /** Its sheet stops coming after two noes, so the button is the way to its own page from the first. */
    @Test
    fun afterANoItsOwnPageOpens() {
        settings()
        host.tap(CONNECT)
        assertStands("Nothing allowed", "Choose what it may use in Health Connect.", CONNECT)
        assertEquals("Open Health Connect", rule.drawn(CONNECT))
        host.tap(CONNECT)
        waitForWords("settings.healthShut", "This phone couldn't open Health Connect.")
        assertEquals("The sheet came up once", 1, health.sheets.get())
    }

    @Test
    fun whatIsntAllowedIsNamed() {
        allowing(HealthKind.SAVE_WORKOUTS, HealthKind.SLEEP, HealthKind.STEPS)
        settings()
        assertStands("Saving not allowed", "choose what's shared and allow exercise.", MANAGE, DISCONNECT)
        waitForWords("settings.screen", "Not allowed: sleep, steps.")
    }

    /** Health Connect said nothing, as it can while the phone starts. */
    @Test
    fun noAnswerCanBeAskedForAgain() {
        health.fake.available = null
        settings()
        assertStands("No answer", "Health Connect didn't answer.", "settings.askHealth")
        health.fake.available = HealthAvailability.AVAILABLE
        host.tap("settings.askHealth")
        assertStands("Not connected", null, CONNECT)
    }

    @Test
    fun connectingFromSetup() {
        health.allows = HealthKind.entries.toSet()
        setup()
        host.waitFor("onboarding.connectHealth")
        assertEquals("Nothing is asked before the button", 0, health.sheets.get())
        host.waitForEnabled("onboarding.connectHealth")
        assertFalse("Connecting would turn it on again", host.exists("onboarding.saveToHealth"))
        host.tap("onboarding.connectHealth")
        waitForWords("onboarding.connectHealth", "Connected")
        assertTrue(host.isOn("onboarding.saveToHealth"))
        host.tap("onboarding.saveToHealth")
        host.waitUntil("It's off") { !host.isOn("onboarding.saveToHealth") }
        rule.letADoubleTapPass()
        host.tap("onboarding.next")
        host.waitFor("onboarding.sources")
    }

    @Test
    fun refusingInSetupGoesOn() {
        setup()
        host.tap("onboarding.connectHealth")
        waitForWords("onboarding.connectHealth", "Open Health Connect")
        assertFalse("A switch that does nothing", host.exists("onboarding.saveToHealth"))
        rule.letADoubleTapPass()
        host.tap("onboarding.next")
        host.waitFor("onboarding.sources")
    }

    /** The answer comes between the two, and "Connect" is where "Try again" was. */
    @Test
    fun aSecondTapOnTryAgainOpensNoSheet() {
        host.bridge.cantLook = true
        setup()
        waitForWords("onboarding.connectHealth", "Try again")
        host.bridge.cantLook = false
        host.tap("onboarding.connectHealth")
        host.waitUntil("It can be connected") {
            host.isEnabled("onboarding.connectHealth") && "Connect" in rule.drawn("onboarding.connectHealth")
        }
        rule.onNodeWithTag("onboarding.connectHealth").performClick()
        rule.waitForIdle()
        assertEquals(0, health.sheets.get())
        host.tap("onboarding.connectHealth")
        host.waitUntil("One that's meant does") { health.sheets.get() == 1 }
    }

    /** Its own page didn't open, and they can have put that right where they were. */
    @Test
    fun whatCouldntOpenIsForgottenOnAReturn() {
        shutOut()
        host.onActivity { it.startActivity(anotherPage()) }
        closeTheSheet()
        host.waitFor("settings.healthShut", shown = false)
        assertStands("Nothing allowed", null, CONNECT)
    }

    /** Nobody has been away, and it's another button that helps now. */
    @Test
    fun whatCouldntOpenIsForgottenAsThingsChange() {
        shutOut()
        allowing()
        host.looks()
        assertStands("Connected", null, SAVE, MANAGE, DISCONNECT)
        host.waitFor("settings.healthShut", shown = false)
    }

    private fun shutOut() {
        settings()
        host.tap(CONNECT)
        assertStands("Nothing allowed", null, CONNECT)
        host.tap(CONNECT)
        host.waitFor("settings.healthShut")
    }

    /** Allowed in Health Connect itself, with its sheet never answered. What they choose on its own page doesn't answer that either. */
    @Test
    fun choosingWhatsSharedLeavesTheSwitch() {
        allowing()
        health.hasAPage = true
        settings()
        assertStands("Connected", null, SAVE, MANAGE, DISCONNECT)
        assertFalse("Nobody has asked for it", host.isOn(SAVE))
        host.tap(MANAGE)
        allowing(HealthKind.SLEEP)
        closeTheSheet()
        host.looks()
        waitForWords("settings.screen", "Not allowed: sleep.")
        assertFalse(host.isOn(SAVE))
    }

    /** The second tap comes before the sheet has covered the page. */
    @Test
    fun twoTapsOpenOneSheet() {
        health.isAPage = true
        settings()
        host.waitFor(CONNECT)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(CONNECT).performScrollTo().performTouchInput { doubleClick() }
        host.waitUntil("The sheet is up") { health.sheets.get() > 0 }
        Thread.sleep(1_000)
        assertEquals(1, health.sheets.get())
        closeTheSheet()
        assertStands("Nothing allowed", null, CONNECT)
    }

    /** The page under the sheet is made again while it's up, and still hears that it has gone. */
    @Test
    fun aTurnedPhoneDuringTheSheet() {
        health.isAPage = true
        health.allows = HealthKind.entries.toSet()
        settings()
        host.tap(CONNECT)
        host.waitUntil("The sheet is up") { health.sheets.get() > 0 }
        host.recreateUnderneath()
        closeTheSheet()
        assertStands("Connected", null, SAVE, MANAGE, DISCONNECT)
        assertEquals(1, health.sheets.get())
    }

    /** The sheet, or another page that's over the app's. */
    private fun closeTheSheet() {
        var under: Activity? = null
        host.onActivity { under = it }
        host.waitUntil("It's up") {
            rule.runOnUiThread {
                val up = ActivityLifecycleMonitorRegistry.getInstance().getActivitiesInStage(Stage.RESUMED)
                up.singleOrNull { it !== under }?.finish() != null
            }
        }
    }

    /** One step fewer in the count too, and the step before the last leads to it. */
    @Test
    fun theStepIsLeftOutWhereItCantBe() {
        health.fake.available = HealthAvailability.UNAVAILABLE
        setup("phase")
        val without = steps()
        host.tap("onboarding.next")
        host.waitFor("onboarding.sources")
        host.close()

        val other = SheetHost(rule)
        try {
            health.fake.available = HealthAvailability.MISSING
            other.tabs("-onboardingStep", "phase", first = "onboarding.next", health = health)
            other.waitUntil("There's one more") { steps() == without + 1 }
            other.tap("onboarding.next")
            other.waitFor("onboarding.connectHealth")
            assertEquals("Get Health Connect", rule.drawn("onboarding.connectHealth"))
        } finally {
            other.close()
        }
    }

    /** It brings nothing in where it can't be, and then nothing says that it does. */
    @Test
    fun outsideTrainingSpeaksOfItWhereItCanBe() {
        setup("outside")
        waitForWords("onboarding.screen", "picked up from Health Connect anyway.")
        health.fake.available = HealthAvailability.UNAVAILABLE
        host.looks()
        host.waitUntil("Nothing says it") { "Health Connect" !in rule.drawn("onboarding.screen") }
        assertTrue("None? That's fine." in rule.drawn("onboarding.screen"))
    }

    /** How many the bar over the step counts. */
    private fun steps(): Int {
        val spoken = SemanticsMatcher("says how far along") { node -> COUNT.containsMatchIn(node.spoken()) }
        return COUNT
            .find(rule.onNode(spoken).fetchSemanticsNode().spoken())!!
            .groupValues[1]
            .toInt()
    }

    private fun SemanticsNode.spoken() =
        config.getOrNull(SemanticsProperties.ContentDescription).orEmpty().joinToString()

    /** Health Connect opens it from its sheet, which somebody may see before anything is set up. */
    @Test
    fun theReasonsOpenBeforeSetup() {
        val opened = openTheReasons()
        for (kind in LiftHealth.KINDS) {
            val row = "healthReasons.${kind.key}"
            assertTrue(row, rule.drawn(row).contains(' '))
        }
        assertTrue("Stadig Lift has no account and no server." in rule.drawn("healthReasons.screen"))
        rule.assertTextsUncut("healthReasons.screen")
        Espresso.pressBackUnconditionally()
        host.waitUntil("Back leaves it") { opened.state == Lifecycle.State.DESTROYED }
    }

    private fun openTheReasons(): ActivityScenario<Activity> {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent = Intent("androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE").setPackage(context.packageName)
        // As Health Connect does: it looks for the page, and starts that one by its name.
        val page =
            context.packageManager
                .queryIntentActivities(intent, 0)
                .single()
                .activityInfo
        val opened = ActivityScenario.launch<Activity>(intent.setClassName(page.packageName, page.name))
        reasons = opened
        host.waitFor("healthReasons.screen")
        return opened
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        val states =
            mapOf(
                "unavailable" to "Not on this phone",
                "missing" to "Not set up",
                "notAsked" to "Not connected",
                "refused" to "Nothing allowed",
                "connected" to "Connected",
                "off" to "Disconnected",
                "savingOff" to "Saving not allowed",
            )
        for ((state, words) in states) {
            host.launch("-openSettings", "-health", state, twiceTheText = true, first = "settings.focus")
            waitForWords("settings.healthStatus", words)
            opensNothing(state, CONNECT, "settings.healthShut")
            rule.assertTextsUncut("settings.screen")
        }
        for (state in listOf("missing", "notAsked", "refused", "savingOff")) {
            val first = if (state == "savingOff") "onboarding.manageHealth" else "onboarding.connectHealth"
            host.launch(
                "-onboardingStep",
                "health",
                "-health",
                state,
                twiceTheText = true,
                seeded = false,
                first = first,
            )
            host.waitForEnabled(first)
            opensNothing(state, first, "onboarding.healthShut")
            rule.assertTextsUncut("onboarding.screen")
        }
        openTheReasons()
        rule.assertTextsUncut("healthReasons.screen")
    }

    /** Where [state] has a page for what's missing, no phone has the made-up one, and that's said. */
    private fun opensNothing(
        state: String,
        button: String,
        shut: String,
    ) {
        if (state != "missing" && state != "refused") return
        host.tap(button)
        host.waitFor(shut)
    }

    /** As [atTwiceTheFontNothingIsCut], where Health Connect or Swift says nothing. */
    @Test
    fun atTwiceTheFontNoAnswerIsCut() {
        host.twiceTheText()
        health.fake.available = null
        settings()
        assertStands("No answer", "Health Connect didn't answer.", "settings.askHealth")
        rule.assertTextsUncut("settings.screen")

        val other = SheetHost(rule)
        try {
            health.fake.available = HealthAvailability.AVAILABLE
            other.bridge.cantLook = true
            other.tabs("-onboardingStep", "health", first = "onboarding.connectHealth", health = health)
            other.waitForEnabled("onboarding.connectHealth")
            assertEquals("Try again", rule.drawn("onboarding.connectHealth"))
            rule.assertTextsUncut("onboarding.screen")
        } finally {
            other.close()
        }
    }

    private companion object {
        const val CONNECT = "settings.connectHealth"
        const val SAVE = "settings.saveToHealth"
        const val MANAGE = "settings.manageHealth"
        const val DISCONNECT = "settings.disconnectHealth"
        val COUNT = Regex("""\d+ of (\d+)""")
        val CONTROLS = listOf(CONNECT, SAVE, MANAGE, DISCONNECT, "settings.askHealth")

        /** An empty one that comes over the app's, as Health Connect's do. */
        fun anotherPage() =
            Intent(InstrumentationRegistry.getInstrumentation().targetContext, ComponentActivity::class.java)
    }
}
