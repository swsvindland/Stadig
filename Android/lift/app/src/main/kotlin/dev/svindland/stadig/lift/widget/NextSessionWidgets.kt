package dev.svindland.stadig.lift.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.util.Log
import androidx.annotation.RequiresApi
import androidx.core.content.edit
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.updateAll
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.shared.HomeWidget
import dev.svindland.stadig.lift.shared.NextSessionText
import dev.svindland.stadig.lift.shared.NextSessionWords
import dev.svindland.stadig.widgets.WidgetFile
import dev.svindland.stadig.widgets.WidgetRefreshReceiver
import dev.svindland.stadig.widgets.wentThrough
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.IOException
import java.time.Instant
import java.time.ZoneId
import java.util.Locale

/** The words, and what they're fitted for: the person's text size, and the language, by which the home screen lays a widget out. */
internal data class NextSessionSaid(
    val words: NextSessionWords,
    val textSize: Float,
    val language: Locale,
)

/**
 * The next session on the home screen (P279). The app writes down what Swift says of each day to come, and what's shown is read from that:
 * nothing here loads Swift, since midnight or a restart can have started the process for it.
 *
 * There's one in the process ([dev.svindland.stadig.lift.LiftApplication]).
 */
class NextSessionWidgets(
    context: Context,
    private val clock: () -> Long,
    private val zone: () -> ZoneId = ZoneId::systemDefault,
    /** Hands every widget there is to Glance to draw. */
    private val drawAll: suspend (Context) -> Unit = { NextSessionWidget().updateAll(it) },
) : HomeWidget {
    private val context = context.applicationContext

    // Not in a backup: it's made again at the first opening, and a new phone's plan can have moved on.
    private val file = WidgetFile(this.context.noBackupFilesDir.resolve("widgets/next-session.json"))
    private val drawn by lazy { this.context.getSharedPreferences("next_session_widget", Context.MODE_PRIVATE) }

    /** Null on a device whose Android has no widgets: there's nobody to write down, draw or wait for anything for. */
    private val manager: AppWidgetManager? = AppWidgetManager.getInstance(this.context)

    /** Whether the device has widgets at all. */
    val areThere: Boolean get() = manager != null

    /**
     * Whether this process has had the widgets drawn, by [draw] and nothing else. What came of the last one's drawing isn't known: it can have been
     * ended before WorkManager got to it, and a force stop takes the alarm.
     */
    @Volatile private var isDrawn = false

    /** One drawing at a time: a text size that changes in the middle of one is fitted after it, and not taken for what was drawn. */
    private val drawing = Mutex()

    /** One reading at a time, or an older one could be what's said last. Not [drawing], in the middle of which Glance asks for a reading. */
    private val reading = Mutex()
    private val now = MutableStateFlow(saying(null))

    /** What the widget says now. It watches this: Glance doesn't start a drawing over that's still up, so that one has to notice. */
    internal val said: StateFlow<NextSessionSaid> = now.asStateFlow()

    override suspend fun show(text: String) {
        if (!areThere) return
        withContext(Dispatchers.IO) {
            try {
                file.write(text)
            } catch (e: IOException) {
                // What it showed stands, and the next answer tries again.
                Log.w(TAG, "The widget's file couldn't be written: ${e.javaClass.simpleName}")
            }
            // By what was drawn, and not by whether this is new to the file: the app can have been ended between the two.
            drawing.withLock {
                val isNew = drawn.getInt(TEXT, 0) != file.read().hashCode()
                if (isNew || !isDrawn || hasAnotherTextSize()) draw()
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) offerThePreview()
        }
    }

    /** Has every widget there is drawn again, and waits for the next day. */
    suspend fun redraw() = drawing.withLock { draw() }

    private suspend fun draw() {
        if (!isOnTheHomeScreen()) return stop()
        isDrawn = false
        val (text, says) = read()
        if (wentThrough { drawAll(context) }) {
            drawn.edit {
                putInt(TEXT, text.hashCode())
                putFloat(TEXT_SIZE, says.textSize)
            }
            isDrawn = true
        }
        // For one that failed too: the next answer tries again, and with the app closed the next day does.
        waitForTheNextDay()
    }

    /** The home screen draws the texts at the person's size by itself, but what there's room for was worked out at the size before. */
    suspend fun fitAgain() =
        drawing.withLock {
            if (hasAnotherTextSize()) draw()
        }

    /**
     * Has what there is to say today said, for a widget that Glance is about to draw by itself. It draws one at a time, and the others can still be
     * fitted to the text size before: then no size holds for all of them, and the next word of one has them all drawn.
     */
    internal suspend fun look() {
        val size = read().second.textSize
        val noted = drawn.getFloat(TEXT_SIZE, size)
        drawn.edit { putFloat(TEXT_SIZE, if (noted == size) size else SEVERAL) }
    }

    /** The text, and what it says today. The drawings that are up watch that. */
    private suspend fun read(): Pair<String?, NextSessionSaid> =
        withContext(Dispatchers.IO) {
            reading.withLock {
                val text = file.read()
                text to saying(text).also { now.value = it }
            }
        }

    /**
     * Android has asked for the widgets. Glance draws them, and only logs it when it can't, so nothing is noted as drawn or as fitted. With no
     * answer to come, the next day is what changes them.
     */
    internal fun asked() = waitForTheNextDay()

    private fun waitForTheNextDay() =
        WidgetRefreshReceiver.wait(context, NextSessionRefreshReceiver::class.java, clock(), zone())

    /** With no widget there's nothing to wait for. */
    internal fun stop() {
        WidgetRefreshReceiver.stop(context, NextSessionRefreshReceiver::class.java)
        drawn.edit {
            remove(TEXT)
            remove(TEXT_SIZE)
        }
        isDrawn = false
    }

    private fun isOnTheHomeScreen(): Boolean {
        val ids = manager?.getAppWidgetIds(ComponentName(context, NextSessionWidgetReceiver::class.java))
        return ids != null && ids.isNotEmpty()
    }

    private fun hasAnotherTextSize() = drawn.contains(TEXT_SIZE) && drawn.getFloat(TEXT_SIZE, 0f) != textSize()

    /** What the list of widgets shows, once for each version of the app and each text size it's fitted to: Android takes only a few an hour. */
    @RequiresApi(Build.VERSION_CODES.VANILLA_ICE_CREAM)
    private suspend fun offerThePreview() {
        val version = context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime
        val offered = "$version at ${textSize()}"
        if (drawn.getString(PREVIEW, null) == offered) return
        wentThrough {
            val taken = GlanceAppWidgetManager(context).setWidgetPreviews(NextSessionWidgetReceiver::class)
            val isTaken = taken == GlanceAppWidgetManager.SET_WIDGET_PREVIEWS_RESULT_SUCCESS
            if (isTaken) drawn.edit { putString(PREVIEW, offered) }
        }
    }

    private fun saying(text: String?): NextSessionSaid {
        // Looked up anew each time: the region and the language can have changed since the last.
        val texts = context.inTextLocale().resources
        val today = Instant.ofEpochMilli(clock()).atZone(zone()).toLocalDate()
        val words = NextSessionText.words(text, today, texts.strings(), texts.configuration.locales[0])
        return NextSessionSaid(words, textSize(), Locale.getDefault())
    }

    private fun textSize() = context.resources.configuration.fontScale

    private companion object {
        const val TAG = "NextSessionWidgets"
        const val TEXT = "text"
        const val TEXT_SIZE = "textSize"

        /** No phone's text size. */
        const val SEVERAL = 0f
        const val PREVIEW = "offered"
    }
}
