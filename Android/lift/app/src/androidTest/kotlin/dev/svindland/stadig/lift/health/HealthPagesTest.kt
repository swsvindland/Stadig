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
        val sheets = AtomicInteger()

        override fun sheet() =
            object : ActivityResultContract<Set<String>, Set<String>>() {
                override fun createIntent(
                    context: Context,
                    input: Set<String>,
                ) = Intent(context, ComponentActivity::class.java).also { sheets.incrementAndGet() }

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
        host.tap("onboarding.connectHealth")
        waitForWords("onboarding.connectHealth", "Connected")
        assertTrue(host.isOn("onboarding.saveToHealth"))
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

    private fun closeTheSheet() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        instrumentation.waitForIdleSync()
        instrumentation.runOnMainSync {
            val up = ActivityLifecycleMonitorRegistry.getInstance().getActivitiesInStage(Stage.RESUMED)
            up.single().finish()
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
        host.close()

        val other = SheetHost(rule)
        try {
            health.fake.available = HealthAvailability.UNAVAILABLE
            other.tabs("-onboardingStep", "outside", first = "onboarding.next", health = health)
            other.waitUntil("It's known") { "Health Connect" !in rule.drawn("onboarding.screen") }
            assertTrue("None? That's fine." in rule.drawn("onboarding.screen"))
        } finally {
            other.close()
        }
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
        for (kind in LiftHealth.KINDS) {
            val row = "healthReasons.${kind.key}"
            assertTrue(row, rule.drawn(row).contains(' '))
        }
        assertTrue("Stadig Lift has no account and no server." in rule.drawn("healthReasons.screen"))
        rule.assertTextsUncut("healthReasons.screen")
        Espresso.pressBackUnconditionally()
        host.waitUntil("Back leaves it") { opened.state == Lifecycle.State.DESTROYED }
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        for (state in listOf("missing", "refused", "connected", "off", "savingOff")) {
            host.launch("-openSettings", "-health", state, twiceTheText = true, first = "settings.focus")
            host.waitUntil("$state is known") { host.exists(CONNECT) || host.exists(DISCONNECT) }
            rule.assertTextsUncut("settings.screen")
        }
        host.launch(
            "-onboardingStep",
            "health",
            "-health",
            "savingOff",
            twiceTheText = true,
            seeded = false,
            first = "onboarding.manageHealth",
        )
        rule.assertTextsUncut("onboarding.screen")
    }

    private companion object {
        const val CONNECT = "settings.connectHealth"
        const val SAVE = "settings.saveToHealth"
        const val MANAGE = "settings.manageHealth"
        const val DISCONNECT = "settings.disconnectHealth"
        val COUNT = Regex("""\d+ of (\d+)""")
        val CONTROLS = listOf(CONNECT, SAVE, MANAGE, DISCONNECT, "settings.askHealth")
    }
}
