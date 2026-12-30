package dev.svindland.stadig.design

import android.content.res.Resources
import androidx.annotation.PluralsRes
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalResources

/**
 * Looks up a string resource with its format arguments: `Resources` on a screen, a module's own strings.xml in a test.
 * Which words a screen shows is decided in the modules whose tests reach them; the screens only look up.
 */
interface Strings {
    fun get(
        @StringRes id: Int,
        vararg args: Any,
    ): String

    /** The plural for [count] in the locale's rules. [args] fill the format as [get]'s do; pass [count] among them to show it. */
    fun plural(
        @PluralsRes id: Int,
        count: Int,
        vararg args: Any,
    ): String
}

/**
 * The strings of this composition's resources, so a change of locale reaches them. Remembered by the resources it is made
 * for: a new `Resources` (a locale or a configuration change) makes new strings, and a recomposition makes none.
 */
@Composable
fun strings(): Strings {
    val resources = LocalResources.current
    return remember(resources) { resources.strings() }
}

/** The strings of these resources, for what has no composition: a notification's or a widget's, of a context `inTextLocale`. */
fun Resources.strings(): Strings =
    object : Strings {
        override fun get(
            id: Int,
            vararg args: Any,
        ): String = getString(id, *args)

        override fun plural(
            id: Int,
            count: Int,
            vararg args: Any,
        ): String = getQuantityString(id, count, *args)
    }
