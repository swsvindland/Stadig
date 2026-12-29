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
) : HomeWidget {
    private val context = context.applicationContext

    // Not in a backup: it's made again at the first opening, and a new phone's plan can have moved on.
    private val file = WidgetFile(this.context.noBackupFilesDir.resolve("widgets/next-session.json"))
    private val drawn by lazy { this.context.getSharedPreferences("next_session_widget", Context.MODE_PRIVATE) }

    /** Whether the next day is waited for. What was before the process started isn't known: a force stop takes the alarm, and not the widget. */
    @Volatile private var waits = false

    /** One drawing at a time: a text size that changes in the middle of one is fitted after it, and not taken for what was drawn. */
    private val drawing = Mutex()
    private val now = MutableStateFlow(saying(null))

    /** What the widget says now. It watches this: Glance doesn't start a drawing over that's still up, so that one has to notice. */
    internal val said: StateFlow<NextSessionSaid> = now.asStateFlow()

    override suspend fun show(text: String) =
        withContext(Dispatchers.IO) {
            try {
                file.write(text)
            } catch (e: IOException) {
                // What it showed stands, and the next answer tries again.
                Log.w(TAG, "The widget's file couldn't be written: ${e.javaClass.simpleName}")
            }
            // By what was drawn, and not by whether this is new to the file: the app can have been ended between the two.
            drawing.withLock {
                if (drawn.getInt(TEXT, 0) != file.read().hashCode() || hasAnotherTextSize()) {
                    draw()
                } else if (!waits && isOnTheHomeScreen()) {
                    drawnNow()
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) offerThePreview()
        }

    /** Has every widget there is drawn again, and waits for the next day. */
    suspend fun redraw() = drawing.withLock { draw() }

    private suspend fun draw() {
        if (!isOnTheHomeScreen()) return stop()
        // From before it's drawn, since it can be another one after.
        val size = textSize()
        val text = look()
        NextSessionWidget().updateAll(context)
        drawn.edit { putInt(TEXT, text.hashCode()) }
        drawnNow(size)
    }

    /** The home screen draws the texts at the person's size by itself, but what there's room for was worked out at the size before. */
    suspend fun fitAgain() =
        drawing.withLock {
            if (hasAnotherTextSize()) draw()
        }

    /** Reads what there is to say today, for a widget that's about to be drawn, and gives the text it was read from. */
    internal suspend fun look(): String? =
        withContext(Dispatchers.IO) {
            val text = file.read()
            now.value = saying(text)
            text
        }

    /** The widgets are drawn as things are now, by [redraw] or because Android asked. The next day is what changes them then. */
    internal fun drawnNow(textSize: Float = textSize()) {
        drawn.edit { putFloat(TEXT_SIZE, textSize) }
        WidgetRefreshReceiver.wait(context, NextSessionRefreshReceiver::class.java, clock(), zone())
        waits = true
    }

    /** With no widget there's nothing to wait for. */
    internal fun stop() {
        WidgetRefreshReceiver.stop(context, NextSessionRefreshReceiver::class.java)
        drawn.edit {
            remove(TEXT)
            remove(TEXT_SIZE)
        }
        waits = false
    }

    private fun isOnTheHomeScreen() =
        AppWidgetManager
            .getInstance(context)
            .getAppWidgetIds(ComponentName(context, NextSessionWidgetReceiver::class.java))
            .isNotEmpty()

    private fun hasAnotherTextSize() = drawn.contains(TEXT_SIZE) && drawn.getFloat(TEXT_SIZE, 0f) != textSize()

    /** What the list of widgets shows, once for each version of the app: Android takes only a few an hour. */
    @RequiresApi(Build.VERSION_CODES.VANILLA_ICE_CREAM)
    private suspend fun offerThePreview() {
        val version = context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime
        if (drawn.getLong(PREVIEW, 0) == version) return
        val taken = GlanceAppWidgetManager(context).setWidgetPreviews(NextSessionWidgetReceiver::class)
        if (taken == GlanceAppWidgetManager.SET_WIDGET_PREVIEWS_RESULT_SUCCESS) drawn.edit { putLong(PREVIEW, version) }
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
        const val PREVIEW = "preview"
    }
}
