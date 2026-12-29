package dev.svindland.stadig.widgets

import android.util.Log
import androidx.work.Configuration
import kotlinx.coroutines.CancellationException

private const val TAG = "Widgets"

/**
 * WorkManager, for an app that has it for its widgets alone: the app's `Application` is a [Configuration.Provider] that gives this, and its
 * manifest takes `WorkManagerInitializer` out, so that it starts at the first drawing and not with every process. A start on a full or a
 * damaged disk, and a job Android won't take, are thrown on a thread of WorkManager's where nobody catches them, unless they're asked for here.
 */
fun widgetWork(): Configuration =
    Configuration
        .Builder()
        .setInitializationExceptionHandler { failed("WorkManager couldn't start", it.cause ?: it) }
        .setSchedulingExceptionHandler { failed("WorkManager couldn't schedule", it.cause ?: it) }
        .build()

/**
 * Does [what] with the app's widgets, and says whether it went through. A drawing goes by way of a file of Glance's and WorkManager's database, and
 * a full disk takes neither. What they throw, with what Android itself refuses, has only [Exception] in common. It isn't worth the app: what was
 * drawn before stands, and the next time tries again.
 */
suspend fun wentThrough(what: suspend () -> Unit): Boolean =
    try {
        what()
        true
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        failed("A widget couldn't be drawn", e)
        false
    }

/** Never its message, nor where it came from: a kind is enough. */
private fun failed(
    what: String,
    why: Throwable,
) {
    Log.w(TAG, "$what: ${why.javaClass.simpleName}")
}
