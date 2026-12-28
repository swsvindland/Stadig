package dev.svindland.stadig.lift

import android.graphics.Rect
import android.view.View
import android.view.ViewTreeObserver
import android.view.WindowInsets.Type
import android.view.WindowManager.LayoutParams

/**
 * FOR THE TRY ONLY: how far Android has slid a window up, frame by frame, with what it told of the keyboard then: the slide, the keyboard,
 * what `getSystemWindowInsets` gives for the foot, and what Android has for hidden there. It slides a window where the last is more than
 * the one before it.
 */
internal class WindowSlide(
    private val root: View,
) {
    private val seen = mutableListOf<String>()

    fun follow() =
        root.viewTreeObserver.addOnDrawListener(
            ViewTreeObserver.OnDrawListener {
                root.handler.postAtFrontOfQueue { now().let { if (seen.lastOrNull() != it) seen += it } }
            },
        )

    @Suppress("DEPRECATION")
    fun now(): String {
        val at = IntArray(2)
        root.getLocationInWindow(at)
        val insets = root.rootWindowInsets
        val shown = Rect().also(root::getWindowVisibleDisplayFrame)
        val foot = root.resources.displayMetrics.heightPixels
        return "${-at[1]}:${insets?.getInsets(Type.ime())?.bottom}:${insets?.systemWindowInsetBottom}:${shown.bottom}of$foot"
    }

    fun said(): String {
        val asks = root.layoutParams as? LayoutParams
        val frames = if (seen.size <= 22) seen else seen.take(15) + ".." + seen.takeLast(6)
        return "mode ${asks?.softInputMode?.toString(16)} flags ${asks?.flags?.toString(16)} high ${root.height}, now ${now()}, " +
            "${seen.size}: ${frames.joinToString(" ")}"
    }
}
