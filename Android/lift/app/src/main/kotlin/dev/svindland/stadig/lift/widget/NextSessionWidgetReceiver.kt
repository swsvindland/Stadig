package dev.svindland.stadig.lift.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import dev.svindland.stadig.lift.LiftApplication
import dev.svindland.stadig.widgets.WidgetRefreshReceiver

/** Where Android asks for the next session's widget: put on the home screen, and after a restart and an update of the app. */
class NextSessionWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget = NextSessionWidget()

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        nextSession(context).drawnNow()
    }

    /** The last one was taken away. */
    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        nextSession(context).stop()
    }
}

/** A new day, a clock or a zone that was set, and another language. */
class NextSessionRefreshReceiver : WidgetRefreshReceiver() {
    override suspend fun redraw(context: Context) = nextSession(context).redraw()
}

internal fun nextSession(context: Context): NextSessionWidgets =
    (context.applicationContext as LiftApplication).nextSession
