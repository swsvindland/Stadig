package dev.svindland.stadig.design

import android.content.Intent
import android.os.Bundle

/** The string array a debug build reads its launch arguments from. */
private const val ARGUMENTS = "args"

/**
 * The launch arguments a [debug] build is opened with, and none in a release, whose intent is left with nothing. In a debug build it keeps
 * them, for the activity made again.
 *
 * Any app can open this one, with whatever it likes along with the intent. `ComponentActivity` hands all of that to every ViewModel's saved
 * state, as if the app had kept it there itself: a length picked, or a sheet with something typed. So an activity asks this before it makes
 * its first ViewModel, and doesn't look at what was sent.
 */
fun Intent.takeArguments(debug: Boolean): List<String> {
    val arguments = if (debug) getStringArrayExtra(ARGUMENTS) else null
    val kept = arguments?.let { Bundle().apply { putStringArray(ARGUMENTS, it) } }
    replaceExtras(kept)
    return arguments?.toList().orEmpty()
}
