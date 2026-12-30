package dev.svindland.stadig.lift

import android.app.Activity
import android.content.res.Configuration
import android.graphics.Insets
import android.os.SystemClock
import android.view.WindowInsets
import android.view.WindowInsetsAnimationControlListener
import android.view.WindowInsetsAnimationController
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/** How far up the window the keyboard reaches, in pixels: 0 while it's away. */
internal fun keyboardHeight(scenario: ActivityScenario<out Activity>): Int {
    var pixels = 0
    scenario.onActivity {
        val insets = it.window.decorView.rootWindowInsets
        pixels = insets?.getInsets(WindowInsets.Type.ime())?.bottom ?: 0
    }
    return pixels
}

/**
 * Waits for the keyboard a field has just asked for, and then for [tag] to have come to rest over it, as a person who has typed
 * sees it. It comes some time after the field takes the focus and the dock rises with it, so a tap aimed at once lands where
 * the button was.
 */
internal fun ComposeTestRule.waitForTheKeyboard(
    scenario: ActivityScenario<out Activity>,
    tag: String,
) {
    try {
        waitUntil("The keyboard comes", timeoutMillis = 10_000) { keyboardHeight(scenario) > 0 }
    } catch (never: ComposeTimeoutException) {
        // An emulator that types with the Mac's keys shows none. On any other the test would go on without what it's about.
        if (!hasKeys()) throw never
    }
    waitToStandStill(tag)
}

/**
 * Lowers the keyboard to its last [pixels] and holds it there, for a test of what's drawn just before it has gone: on a busy emulator it can
 * go in one step. What's returned takes the rest of it away.
 */
internal fun lowerTheKeyboard(
    scenario: ActivityScenario<out Activity>,
    pixels: Int = 8,
): () -> Unit {
    val held = AtomicReference<WindowInsetsAnimationController>()
    val answered = CountDownLatch(1)
    val listener =
        object : WindowInsetsAnimationControlListener {
            override fun onReady(
                controller: WindowInsetsAnimationController,
                types: Int,
            ) {
                held.set(controller)
                controller.setInsetsAndAlpha(Insets.of(0, 0, 0, pixels), 1f, 1f)
                answered.countDown()
            }

            override fun onFinished(controller: WindowInsetsAnimationController) = Unit

            override fun onCancelled(controller: WindowInsetsAnimationController?) = answered.countDown()
        }
    scenario.onActivity {
        val keyboard = WindowInsets.Type.ime()
        checkNotNull(it.window.insetsController).controlWindowInsetsAnimation(keyboard, -1, null, null, listener)
    }
    answered.await(10, TimeUnit.SECONDS)
    val keyboard = checkNotNull(held.get()) { "Android doesn't hand the keyboard over" }
    return { scenario.onActivity { keyboard.finish(false) } }
}

/** Waits for [tag] to have come to rest, as after the keyboard has come or gone. */
internal fun ComposeTestRule.waitToStandStill(tag: String) {
    fun place() = onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot
    var last = place()
    var since = SystemClock.uptimeMillis()
    waitUntil("$tag stands still", timeoutMillis = 30_000) {
        val now = place()
        if (now != last) {
            last = now
            since = SystemClock.uptimeMillis()
        }
        SystemClock.uptimeMillis() - since >= STILL_MILLIS
    }
}

/** Whether the device has keys of its own to type with. */
private fun hasKeys(): Boolean {
    val context = InstrumentationRegistry.getInstrumentation().targetContext
    return context.resources.configuration.keyboard != Configuration.KEYBOARD_NOKEYS
}

/** Longer than the keyboard's way up between two frames of a busy emulator. */
private const val STILL_MILLIS = 500L
