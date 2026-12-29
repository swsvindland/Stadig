package dev.svindland.stadig.lift.widget

import android.Manifest
import android.app.PendingIntent
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetHostView
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Rect
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.core.view.children
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.LiftApplication
import dev.svindland.stadig.lift.SheetHost
import dev.svindland.stadig.lift.rest.RestTestSupport
import dev.svindland.stadig.lift.shared.WidgetCard
import dev.svindland.stadig.lift.shared.WidgetDay
import dev.svindland.stadig.lift.shared.WidgetReading
import dev.svindland.stadig.lift.shared.WidgetScreen
import dev.svindland.stadig.lift.swiftIsLoaded
import dev.svindland.stadig.swift.BridgeJson
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeFalse
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.Locale
import java.util.TimeZone

/**
 * The next session's widget as a home screen has it: this test is one, so that what's drawn goes the whole way, through Glance, WorkManager and
 * Android. The clock is the app's own, and what it says is written by hand.
 */
class NextSessionWidgetTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context: Context = instrumentation.targetContext
    private val app = context.applicationContext as LiftApplication
    private val file = context.noBackupFilesDir.resolve("widgets/next-session.json")

    /** One to come for the phone: an alarm for a day that's over goes off at once. */
    private val monday = LocalDate.of(2040, 10, 1)
    private val phonesZone = TimeZone.getDefault()
    private val home = AppWidgetHost(context, 7)
    private var before: String? = null
    private var id = 0

    @Before
    fun asAHomeScreen() {
        before = file.takeIf { it.exists() }?.readText()
        TimeZone.setDefault(TimeZone.getTimeZone("Europe/Oslo"))
        goTo(monday.atTime(23, 50))
    }

    @After
    fun takeItAway() {
        onMain { home.stopListening() }
        home.deleteHost()
        RestTestSupport.waitUntil("It has heard that it's gone") { alarm() == null || isOnAnotherHomeScreen() }
        app.clock = System::currentTimeMillis
        TimeZone.setDefault(phonesZone)
        val had = before
        if (had == null) file.delete() else file.writeText(had)
    }

    /** Somebody has put it on the emulator's own. */
    private fun isOnAnotherHomeScreen() =
        AppWidgetManager
            .getInstance(
                context,
            ).getAppWidgetIds(ComponentName(context, NextSessionWidgetReceiver::class.java))
            .any {
                it !=
                    id
            }

    private fun goTo(at: LocalDateTime) {
        val millis = at.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        app.clock = { millis }
    }

    /** Upper A on Tuesday, with a new day's words for each day. */
    private val plan =
        BridgeJson.encodeToString(
            WidgetScreen(
                WidgetCard(
                    title = "Upper A",
                    exercises = listOf("Barbell Bench Press", "Barbell Row", "Overhead Press"),
                    planned = 4,
                    readings =
                        listOf(
                            WidgetReading(
                                monday.toString(),
                                WidgetDay.Next,
                                weekday = 2,
                                badge = null,
                                minutes = 57,
                                done = 1,
                            ),
                            WidgetReading(
                                monday.plusDays(1).toString(),
                                WidgetDay.Today,
                                weekday = null,
                                badge = null,
                                minutes = 57,
                                done = 1,
                            ),
                            WidgetReading(
                                monday.plusDays(2).toString(),
                                WidgetDay.Past,
                                weekday = null,
                                badge = null,
                                minutes = null,
                                done = 1,
                            ),
                        ),
                ),
            ),
        )

    /** Puts the widget on the home screen in [width] by [height] dp. What it says is without the marks for which way it's read. */
    private fun put(
        width: Int = 160,
        height: Int = 180,
    ): AppWidgetHostView {
        val ui = instrumentation.uiAutomation
        ui.adoptShellPermissionIdentity(Manifest.permission.BIND_APPWIDGET)
        val manager = AppWidgetManager.getInstance(context)
        id = home.allocateAppWidgetId()
        try {
            val sizes = Bundle()
            sizes.putParcelableArrayList(
                AppWidgetManager.OPTION_APPWIDGET_SIZES,
                arrayListOf(SizeF(width.toFloat(), height.toFloat())),
            )
            val receiver = ComponentName(context, NextSessionWidgetReceiver::class.java)
            assertTrue("It can't be put there", manager.bindAppWidgetIdIfAllowed(id, receiver, sizes))
        } finally {
            ui.dropShellPermissionIdentity()
        }
        val density = context.resources.displayMetrics.density
        return onMain {
            home.startListening()
            home.createView(context, id, manager.getAppWidgetInfo(id)).also { view ->
                // A home screen has its own room around a widget, and gives it the whole of what it says.
                view.setPadding(0, 0, 0, 0)
                view.layOut((width * density).toInt(), (height * density).toInt())
            }
        }
    }

    private fun View.layOut(
        width: Int,
        height: Int,
    ) {
        measure(
            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY),
        )
        layout(0, 0, measuredWidth, measuredHeight)
    }

    private fun View.all(): List<View> =
        listOf(this) + (
            (this as? ViewGroup)
                ?.children
                ?.flatMap { it.all() }
                ?.toList()
                .orEmpty()
        )

    private fun AppWidgetHostView.texts(): List<String> =
        onMain { all().filterIsInstance<TextView>().map { view -> view.text.toString().filter { it != MARK } } }

    private fun AppWidgetHostView.waitFor(text: String) =
        RestTestSupport.waitUntil("\"$text\", but it says ${texts()}", timeoutMillis = 30_000) { text in texts() }

    /** The word of the next day, for the alarm that's set; null when none is. */
    private fun alarm(): PendingIntent? =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, NextSessionRefreshReceiver::class.java).setAction("dev.svindland.stadig.widgets.NEXT_DAY"),
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun <T> onMain(what: () -> T): T {
        var made: Result<T>? = null
        instrumentation.runOnMainSync { made = runCatching(what) }
        return checkNotNull(made).getOrThrow()
    }

    @Test
    fun itSaysWhatWasWrittenDown() {
        runBlocking { app.nextSession.show(plan) }
        val widget = put()
        widget.waitFor("Next: Tuesday · ~57 min")
        assertEquals(
            listOf("NEXT SESSION", "Upper A", "Next: Tuesday · ~57 min", "THIS WEEK", "1 of 4"),
            widget.texts(),
        )
        val spoken = onMain { widget.all().mapNotNull { it.contentDescription?.toString() } }
        assertTrue(
            "$spoken",
            "Next session, Upper A, Next: Tuesday, about 57 minutes, 1 of 4 sessions this week" in spoken,
        )
        // Something new to say is there while it's up.
        runBlocking { app.nextSession.show(plan.replace("Upper A", "Lower A")) }
        widget.waitFor("Lower A")
    }

    /** The app was ended when it had written it down and before it was drawn. The next answer says the same. */
    @Test
    fun whatWasWrittenAndNotDrawnIsDrawnNext() {
        runBlocking { app.nextSession.show(plan) }
        val widget = put()
        widget.waitFor("Upper A")
        val next = plan.replace("Upper A", "Lower A")
        file.writeText(next)
        runBlocking { app.nextSession.show(next) }
        widget.waitFor("Lower A")
    }

    @Test
    fun wideItHasTheLifts() {
        runBlocking { app.nextSession.show(plan) }
        val widget = put(width = 330, height = 210)
        widget.waitFor("Barbell Row")
        assertEquals(
            listOf("IN IT", "1", "Barbell Bench Press", "2", "Barbell Row", "3", "Overhead Press"),
            widget.texts().takeLast(7),
        )
    }

    /** While the last drawing is still up, which doesn't hear of it by itself. */
    @Test
    fun aLargerTextIsFittedAtOnce() {
        val phones = RestTestSupport.shell("settings get system font_scale").trim().toFloatOrNull() ?: 1f
        try {
            RestTestSupport.shell("settings put system font_scale 1.0")
            runBlocking { app.nextSession.show(plan) }
            val widget = put()
            widget.waitFor("THIS WEEK")
            RestTestSupport.shell("settings put system font_scale 2.0")
            RestTestSupport.waitUntil("The week goes, but it says ${widget.texts()}", timeoutMillis = 30_000) {
                widget.texts().let { "THIS WEEK" !in it && "Upper A" in it }
            }
            RestTestSupport.shell("settings put system font_scale 1.0")
            widget.waitFor("THIS WEEK")
        } finally {
            RestTestSupport.shell("settings put system font_scale $phones")
        }
    }

    /** Its home screen turns every widget round, and this one is in English. */
    @Test
    fun anArabicPhoneShowsItLeftToRight() {
        val phones = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("ar-EG"))
            runBlocking { app.nextSession.show(plan) }
            val widget = put(width = 330, height = 210)
            widget.waitFor("Barbell Row")
            val left =
                onMain {
                    widget.layOut(widget.width, widget.height)
                    widget.all().filterIsInstance<TextView>().associate { view ->
                        val at = Rect(0, 0, view.width, view.height)
                        widget.offsetDescendantRectToMyCoords(view, at)
                        // Where its letters begin, and not only the view.
                        view.text.toString().filter { it != MARK } to
                            at.left + (view.layout?.getLineLeft(0)?.toInt() ?: 0)
                    }
                }
            val inOrder = { first: String, then: String ->
                assertTrue("$first, $then: $left", left.getValue(first) < left.getValue(then))
            }
            inOrder("THIS WEEK", "1 of 4")
            inOrder("1 of 4", "IN IT")
            inOrder("1", "Barbell Bench Press")
            assertEquals("$left", left["NEXT SESSION"], left["Upper A"])
            assertEquals("$left", left["NEXT SESSION"], left["THIS WEEK"])
        } finally {
            Locale.setDefault(phones)
        }
    }

    /** The alarm's word, a minute into Tuesday. */
    @Test
    fun midnightDrawsItAgain() {
        runBlocking { app.nextSession.show(plan) }
        val widget = put()
        widget.waitFor("Next: Tuesday · ~57 min")
        RestTestSupport.waitUntil("The next day is waited for") { alarm() != null }
        goTo(monday.plusDays(1).atTime(0, 1))
        checkNotNull(alarm()).send()
        widget.waitFor("Today · ~57 min")
        goTo(monday.plusDays(2).atTime(0, 1))
        checkNotNull(alarm()).send()
        widget.waitFor("Open Stadig Lift for today's plan")
    }

    /** Ten to midnight in Oslo is Tuesday morning in Tokyo. */
    @Test
    fun aChangedZoneDrawsItAgain() {
        runBlocking { app.nextSession.show(plan) }
        val widget = put()
        widget.waitFor("Next: Tuesday · ~57 min")
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Tokyo"))
        onMain { NextSessionRefreshReceiver().onReceive(context, Intent(Intent.ACTION_TIMEZONE_CHANGED)) }
        widget.waitFor("Today · ~57 min")
    }

    /** With the app open on another tab. Closed, it's the same intent, which [dev.svindland.stadig.lift.LinksTest] opens it with. */
    @Test
    fun aTapStartsToday() {
        val app = SheetHost(rule)
        app.launch("-tab", "plan", first = "plan.screen")
        runBlocking { this@NextSessionWidgetTest.app.nextSession.show(plan) }
        val widget = put()
        widget.waitFor("Upper A")
        assertTrue(onMain { widget.all().single { it.hasOnClickListeners() }.performClick() })
        app.waitFor("session.screen")
        app.close()
    }

    /** Nobody's widget has nothing to be woken for. */
    @Test
    fun withNoWidgetNothingIsWaitedFor() {
        assumeFalse("The emulator's own home screen has one", isOnAnotherHomeScreen())
        runBlocking { app.nextSession.show(plan) }
        assertNull(alarm())
        put()
        RestTestSupport.waitUntil("The next day is waited for") { alarm() != null }
        assertEquals(1, RestTestSupport.alarmsTagged("*alarm*:dev.svindland.stadig.widgets.NEXT_DAY"))
        home.deleteAppWidgetId(id)
        RestTestSupport.waitUntil("It isn't any more") { alarm() == null }
    }

    /** It only tells in a process that had none before: run by itself. */
    @Test
    fun swiftIsNotLoaded() {
        assumeFalse("Another test has loaded it", swiftIsLoaded())
        file.parentFile?.mkdirs()
        file.writeText(plan)
        val widget = put()
        widget.waitFor("Next: Tuesday · ~57 min")
        goTo(monday.plusDays(1).atTime(0, 1))
        checkNotNull(alarm()).send()
        widget.waitFor("Today · ~57 min")
        assertFalse("Swift was loaded to draw the widget", swiftIsLoaded())
    }

    private companion object {
        /** What the widget's texts have on both sides. */
        const val MARK = '\u200E'
    }
}
