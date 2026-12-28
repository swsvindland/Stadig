package dev.svindland.stadig.lift

import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutManager
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.shared.LiftLink
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.xmlpull.v1.XmlPullParser

/** The ways into the app from outside its window, over the app itself: what the widget's tap, the icon's shortcut and the notification's ask. */
class LinksTest {
    @get:Rule(order = 0)
    val keyboard = KeyboardRule()

    @get:Rule(order = 1)
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext

    @After
    fun close() = host.close()

    /** A tap on the widget, or on the notification for [LiftLink.SESSION], with the app open. */
    private fun follow(link: LiftLink) = context.startActivity(linkIntent(context, link))

    /** A tap on the icon's shortcut, with the flags Android gives it. */
    private fun tapTheShortcut() =
        context.startActivity(
            Intent(context, ShortcutActivity::class.java)
                .setAction(LiftLink.START.action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        )

    /** Nothing opens in the time a link takes. */
    private fun assertNoSessionOpens() {
        Thread.sleep(2_000)
        rule.waitForIdle()
        assertFalse("A session opened", host.exists("session.screen"))
    }

    private fun discard() {
        host.tap("session.options")
        host.tap("session.discard")
        host.tap("session.confirmDiscard")
        host.waitFor("session.screen", shown = false)
        host.waitFor("today.startSession")
    }

    @Test
    fun startLinkStartsToday() {
        host.launch(action = LiftLink.START.action, first = "session.screen")
        Espresso.pressBack()
        host.waitFor("session.screen", shown = false)
        host.waitFor("today.resumeSession")
    }

    /** From another tab, whose page is there again under it. The rest that ran is the same session's. */
    @Test
    fun startLinkBringsBackTheOneRunning() {
        host.launch("-startSession", "-sessionAt", "rest", first = "rest.clock")
        Espresso.pressBack()
        host.tap("tab.plan")
        host.waitFor("plan.screen")
        for (link in LiftLink.entries) {
            follow(link)
            host.waitFor("rest.clock")
            Espresso.pressBack()
            host.waitFor("session.screen", shown = false)
            assertTrue("$link took Plan's place", host.exists("plan.screen"))
        }
    }

    @Test
    fun sessionLinkWithNoneShowsToday() {
        host.launch("-tab", "plan", first = "plan.screen")
        follow(LiftLink.SESSION)
        host.waitFor("today.scores")
        assertNoSessionOpens()
    }

    /** Neither the one that opened the app nor one while setup is up starts anything when that has ended. */
    @Test
    fun aLinkBeforeSetupDoesNothing() {
        host.launch(seeded = false, action = LiftLink.START.action, first = "onboarding.next")
        follow(LiftLink.START)
        assertNoSessionOpens()
        assertTrue("Setup is still there", host.exists("onboarding.next"))
        val app = context.applicationContext as LiftApplication
        runBlocking { app.model(LiftStoreChoice.InMemory, freshLaunch = false, uiTesting = true).skipOnboarding() }
        host.waitFor("today.startSession")
        assertNoSessionOpens()
    }

    /** One session, whose page is there once: Back from it is Today, and with it thrown away there's none under it. */
    @Test
    fun twoTapsStartOneSession() {
        host.launch()
        repeat(2) { follow(LiftLink.START) }
        host.waitFor("session.screen")
        follow(LiftLink.START)
        rule.waitForIdle()
        Espresso.pressBack()
        host.waitFor("session.screen", shown = false)
        host.tap("today.resumeSession")
        host.waitFor("session.screen")
        discard()
        assertNoSessionOpens()
    }

    /** The activity made again has the launch's intent still. */
    @Test
    fun aTurnedPhoneDoesntStartAgain() {
        host.launch(action = LiftLink.START.action, first = "session.screen")
        discard()
        host.recreate()
        assertNoSessionOpens()
        // Nor does one that came while the app was open.
        follow(LiftLink.START)
        host.waitFor("session.screen")
        discard()
        host.recreate()
        assertNoSessionOpens()
    }

    /** Left with Back, the app is opened from the list of recent ones by the intent that first opened it. */
    @Test
    fun theListOfRecentAppsStartsNothing() {
        host.launch(action = LiftLink.START.action, flags = Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY)
        assertNoSessionOpens()
    }

    /** The session opens over Today and its sheet, which is there again as it was when the session is minimized. */
    @Test
    fun aLinkWhileAppIsOpenOnASheet() {
        host.launch("-sheet", "checkIn", first = "checkIn.toeTouch")
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.2")
        val picked = rule.rowWords("checkIn.toeTouch").words
        follow(LiftLink.START)
        host.waitFor("session.screen")
        host.waitFor("checkIn.sheet", shown = false)
        Espresso.pressBack()
        host.waitFor("checkIn.sheet")
        host.waitFor("session.screen", shown = false)
        assertEquals(picked, rule.rowWords("checkIn.toeTouch").words)
    }

    /** By the shortcut, whose flags would close the app if they reached it. */
    @Test
    fun aLinkWhileTypingKeepsWhatWasTyped() {
        host.launch("-tab", "body", "-sheet", "measurements", first = "measurements.waist")
        host.type("measurements.waist", "82.5", save = "measurements.save")
        tapTheShortcut()
        host.waitFor("session.screen")
        host.waitFor("measurements.sheet", shown = false)
        Espresso.pressBack()
        host.waitFor("measurements.waist")
        assertEquals("82.5", host.typed("measurements.waist"))
        host.waitFor("session.screen", shown = false)
    }

    @Test
    fun anUnknownActionDoesNothing() {
        host.launch("-tab", "plan", first = "plan.screen", action = "dev.svindland.stadig.lift.OTHER")
        context.startActivity(linkIntent(context, LiftLink.START).setAction("dev.svindland.stadig.lift.OTHER"))
        assertNoSessionOpens()
        assertTrue("Plan went", host.exists("plan.screen"))
    }

    /** Its file has the package, the class and the action by hand. */
    @Test
    fun theShortcutNamesThisApp() {
        val file = context.resources.getXml(R.xml.shortcuts)
        val intents = mutableListOf<Triple<String?, String?, String?>>()
        while (file.next() != XmlPullParser.END_DOCUMENT) {
            if (file.eventType != XmlPullParser.START_TAG || file.name != "intent") continue
            val named = { name: String -> file.getAttributeValue("http://schemas.android.com/apk/res/android", name) }
            intents += Triple(named("action"), named("targetPackage"), named("targetClass"))
        }
        val start = Triple(LiftLink.START.action, context.packageName, ShortcutActivity::class.java.name)
        assertEquals(listOf(start), intents)
        // And Android has read it.
        val shortcut = checkNotNull(context.getSystemService(ShortcutManager::class.java)).manifestShortcuts.single()
        assertTrue(shortcut.isEnabled)
        assertEquals("start", shortcut.id)
        assertEquals(listOf("Start", "Start today's session"), listOf(shortcut.shortLabel, shortcut.longLabel))
    }
}
