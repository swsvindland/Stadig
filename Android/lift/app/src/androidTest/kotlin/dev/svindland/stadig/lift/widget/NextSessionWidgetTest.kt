package dev.svindland.stadig.lift.widget

import android.Manifest
import android.app.PendingIntent
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetHostView
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import android.database.sqlite.SQLiteFullException
import android.graphics.Rect
import android.os.Bundle
import android.util.SizeF
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.core.content.edit
import androidx.core.view.children
import androidx.test.platform.app.InstrumentationRegistry
import androidx.work.WorkManager
import dev.svindland.stadig.lift.LiftApplication
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.SheetHost
import dev.svindland.stadig.lift.rest.RestTestSupport
import dev.svindland.stadig.lift.shared.WidgetCard
import dev.svindland.stadig.lift.shared.WidgetDay
import dev.svindland.stadig.lift.shared.WidgetReading
import dev.svindland.stadig.lift.shared.WidgetScreen
import dev.svindland.stadig.lift.swiftIsLoaded
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.widgets.PhoneTextRoom
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeFalse
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.io.IOException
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
                // And goes in the direction of the phone's language, which is all that turns a widget round before Android 13.
                view.layoutDirection = View.LAYOUT_DIRECTION_LOCALE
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

    /** The app was ended when it had handed the widget to be drawn, and before it was. Nobody knows, so the next process draws it once. */
    @Test
    fun theFirstAnswerOfAProcessDrawsIt() {
        runBlocking { app.nextSession.show(plan) }
        put().waitFor("Upper A")
        // Now that there's one to draw, that's noted.
        runBlocking { app.nextSession.show(plan) }
        var drawings = 0
        val next = NextSessionWidgets(context, { app.clock() }, drawAll = { drawings += 1 })
        runBlocking { next.show(plan) }
        assertEquals("It's noted, and may not have been drawn", 1, drawings)
        runBlocking { next.show(plan) }
        assertEquals(1, drawings)
    }

    /** Glance and WorkManager both keep files of their own, which a full disk takes nothing more of. */
    @Test
    fun aDrawingThatFailsIsTriedAgain() {
        runBlocking { app.nextSession.show(plan) }
        put().waitFor("Upper A")
        var drawings = 0
        var failure: Throwable? = SQLiteFullException("database or disk is full")
        val widgets =
            NextSessionWidgets(context, { app.clock() }, drawAll = {
                drawings += 1
                failure?.let { throw it }
            })
        val next = plan.replace("Upper A", "Lower A")
        runBlocking {
            widgets.show(next)
            widgets.redraw()
            assertEquals(2, drawings)
            failure = IOException("No space left on device")
            widgets.show(next)
            assertEquals(3, drawings)
            assertNotNull("The next day tries too", alarm())
            failure = null
            widgets.show(next)
            assertEquals("It isn't noted as drawn before it is", 4, drawings)
            widgets.show(next)
            assertEquals(4, drawings)
        }
        // Not everything is the disk's.
        failure = CancellationException()
        assertThrows(CancellationException::class.java) { runBlocking { widgets.redraw() } }
        failure = OutOfMemoryError()
        assertThrows(OutOfMemoryError::class.java) { runBlocking { widgets.redraw() } }
    }

    /** What it does with a disk that's full at its start, where it would end the app: only the kind of failure is said, in the log. */
    @Test
    fun workManagersStartEndsNothing() {
        val work = WorkManager.getInstance(context).configuration
        for (handler in listOf(work.initializationExceptionHandler, work.schedulingExceptionHandler)) {
            assertNotNull("It throws what it can't do", handler)
            handler?.accept(IllegalStateException("The file system is in a bad state", SQLiteFullException()))
        }
    }

    /** As on a device whose Android has none, a car's or a desktop's. */
    @Test
    fun withoutAppWidgetsNothingIsDone() {
        val without =
            object : ContextWrapper(context) {
                override fun getApplicationContext() = this

                override fun getSystemService(name: String): Any? =
                    if (name == Context.APPWIDGET_SERVICE) null else super.getSystemService(name)
            }
        file.delete()
        var drawings = 0
        val widgets = NextSessionWidgets(without, { app.clock() }, drawAll = { drawings += 1 })
        runBlocking {
            widgets.show(plan)
            widgets.redraw()
            widgets.fitAgain()
        }
        assertEquals(0, drawings)
        assertFalse("There's nobody to write it down for", file.exists())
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

    /** The one that's a layout, for Android up to 14 and for an app that hasn't been opened yet. The list of widgets fits nothing. */
    @Test
    fun thePreviewIsWholeAtEveryTextSize() {
        for (scale in listOf(1f, 1.3f, 2f)) {
            val config = Configuration(context.resources.configuration).apply { fontScale = scale }
            val sized = context.createConfigurationContext(config)
            val density = sized.resources.displayMetrics.density
            onMain {
                val preview = LayoutInflater.from(sized).inflate(R.layout.next_session_preview, null)
                preview.layOut((140 * density).toInt(), (133 * density).toInt())
                val texts = preview.all().filterIsInstance<TextView>()
                assertEquals(5, texts.size)
                for (text in texts) {
                    assertTrue(
                        "\"${text.text}\" is cut at $scale",
                        text.height > 0 && text.layout.height <= text.height,
                    )
                }
                val strip = (preview as ViewGroup).children.last()
                assertTrue("The strip is cut at $scale", strip.bottom <= preview.height - preview.paddingBottom)
            }
        }
    }

    /** What fits was measured in the letters it's drawn in: a hair less room than a text took, and it's on two lines. */
    @Test
    fun itsMeasuredInItsOwnLetters() {
        assumeTrue("The sizes are of a text that isn't larger", context.resources.configuration.fontScale == 1f)
        runBlocking { app.nextSession.show(plan) }
        val widget = put(width = 330, height = 210)
        widget.waitFor("Barbell Row")
        val room = PhoneTextRoom(context)
        val density = context.resources.displayMetrics.density
        for ((text, bold) in listOf("Upper A" to true, "NEXT SESSION" to true, "Barbell Row" to false)) {
            val (sp, width) =
                onMain {
                    // What was drawn after it was put there has no lines yet.
                    widget.layOut(widget.width, widget.height)
                    val texts = widget.all().filterIsInstance<TextView>()
                    val view = texts.single { view -> view.text.toString().filter { it != MARK } == text }
                    assertEquals(1, view.lineCount)
                    view.textSize / density to view.layout.getLineMax(0) / density
                }
            assertEquals("$text at $sp in $width", 1, room.of(text, sp, bold, width + 2).lines)
            assertEquals("$text at $sp in less than $width", 2, room.of(text, sp, bold, width - 2).lines)
        }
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

    /** A phone whose text size a test sets. Its notes are its own: the widgets the app draws meanwhile are fitted to the emulator's. */
    private inner class SizedPhone : ContextWrapper(context) {
        private var sized: Context = context

        init {
            getSharedPreferences("next_session_widget", Context.MODE_PRIVATE).edit(commit = true) { clear() }
            textSize(1f)
        }

        fun textSize(scale: Float) {
            val config = Configuration(context.resources.configuration).apply { fontScale = scale }
            sized = context.createConfigurationContext(config)
        }

        override fun getApplicationContext() = this

        override fun getResources() = sized.resources

        override fun getSharedPreferences(
            name: String,
            mode: Int,
        ): SharedPreferences = super.getSharedPreferences("$name-test", mode)
    }

    /**
     * A home screen asks for its widgets when the text size changes, and can be ahead of the app's own word of it. Glance reads the words for the
     * one it draws then, and another one, whose last drawing is over, is still fitted to the size before.
     */
    @Test
    fun askedForTheWidgetsItStillFitsThem() {
        val phone = SizedPhone()
        put()
        var drawings = 0
        val process = { NextSessionWidgets(phone, { app.clock() }, drawAll = { drawings += 1 }) }
        val widgets = process()
        runBlocking {
            widgets.asked()
            widgets.look()
            phone.textSize(1.3f)
            widgets.fitAgain()
            assertEquals("The first one was put on at another size", 1, drawings)
            phone.textSize(2f)
            widgets.asked()
            widgets.look()
            widgets.fitAgain()
            assertEquals("Another one is fitted to the size before", 2, drawings)
            assertEquals(2f, widgets.said.value.textSize)
            widgets.fitAgain()
            assertEquals(2, drawings)
            // The same with the size changed while there was no process.
            phone.textSize(1f)
            val next = process()
            next.asked()
            next.look()
            next.fitAgain()
            assertEquals("Another one is fitted to the size before", 3, drawings)
            // There and back: only the one that was drawn between is fitted to another size than this.
            phone.textSize(2f)
            next.look()
            phone.textSize(1f)
            next.fitAgain()
            assertEquals("One is fitted to the size between", 4, drawings)
            next.fitAgain()
            assertEquals(4, drawings)
        }
    }

    /** Glance keeps it to itself when it can't, so what it was asked for isn't known to be drawn. */
    @Test
    fun askedForTheWidgetsNothingIsTakenForDrawn() {
        val phone = SizedPhone()
        put()
        var drawings = 0
        var failure: Exception? = null
        val process = {
            NextSessionWidgets(phone, { app.clock() }, drawAll = {
                drawings += 1
                failure?.let { throw it }
            })
        }
        runBlocking {
            process().show(plan)
            assertEquals(1, drawings)
            // The phone starts again with a full disk, and the app is opened later in the same process.
            val widgets = process()
            widgets.asked()
            widgets.look()
            widgets.show(plan)
            assertEquals("The first answer draws", 2, drawings)
            failure = SQLiteFullException("database or disk is full")
            phone.textSize(2f)
            widgets.fitAgain()
            widgets.asked()
            widgets.look()
            assertEquals(3, drawings)
            failure = null
            widgets.show(plan)
            assertEquals("It's still fitted to the size before", 4, drawings)
            widgets.show(plan)
            assertEquals(4, drawings)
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
