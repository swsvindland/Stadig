package dev.svindland.stadig.macro

import android.graphics.Insets
import android.view.View
import android.view.Window
import android.view.WindowInsets
import android.view.WindowInsetsAnimation
import android.view.WindowManager
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsAnimationCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.graphics.Insets as InsetsCompat

/**
 * A keyboard that isn't there. [page], Compose's own view in [window], hears of it as Android tells of one, first where it's headed and
 * then how far it has come, and hears of no other. All of it, the making too, is for the main thread.
 */
internal class ToldKeyboard(
    private val page: View,
    window: Window,
) {
    private var headedFor = 0
    private val motion = WindowInsetsAnimation(WindowInsets.Type.ime(), null, MILLIS)

    init {
        window.addFlags(WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM)
        val frame = page.parent as View
        ViewCompat.setOnApplyWindowInsetsListener(frame) { _, insets -> insets.with(headedFor) }
        ViewCompat.setWindowInsetsAnimationCallback(
            frame,
            object : WindowInsetsAnimationCompat.Callback(DISPATCH_MODE_STOP) {
                override fun onProgress(
                    insets: WindowInsetsCompat,
                    runningAnimations: List<WindowInsetsAnimationCompat>,
                ) = insets
            },
        )
    }

    /** It's on its way to being [height] pixels high, up or down, and hasn't moved yet. */
    fun headsFor(height: Int) {
        page.dispatchWindowInsetsAnimationPrepare(motion)
        tell(height)
        val _ = page.dispatchWindowInsetsAnimationStart(motion, WindowInsetsAnimation.Bounds(Insets.NONE, Insets.NONE))
    }

    /** It isn't to come after all. That's all that Android says of it: the motion there was goes on to where that was headed. */
    fun isCalledOff() = tell(0)

    /** It has come as far as [height], and goes on. */
    fun passes(height: Int) {
        val insets = checkNotNull(whole().with(height).toWindowInsets())
        val _ = page.dispatchWindowInsetsAnimationProgress(insets, listOf(motion))
    }

    /** It's where it was headed. */
    fun arrives() {
        passes(headedFor)
        stops()
    }

    fun stops() = page.dispatchWindowInsetsAnimationEnd(motion)

    private fun tell(height: Int) {
        headedFor = height
        val _ = ViewCompat.dispatchApplyWindowInsets(page, whole().with(height))
    }

    private fun whole() = checkNotNull(ViewCompat.getRootWindowInsets(page)) { "The page is in no window" }

    private fun WindowInsetsCompat.with(keyboard: Int): WindowInsetsCompat =
        WindowInsetsCompat
            .Builder(
                this,
            ).setInsets(WindowInsetsCompat.Type.ime(), InsetsCompat.of(0, 0, 0, keyboard))
            .build()

    private companion object {
        const val MILLIS = 300L
    }
}
