package dev.svindland.stadig.lift

import android.app.Activity
import android.content.Intent
import android.graphics.Rect
import androidx.activity.compose.setContent
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.DpRect
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.window.layout.DisplayFeature
import androidx.window.layout.FoldingFeature
import dev.svindland.stadig.design.Fold
import dev.svindland.stadig.design.LocalWindow
import dev.svindland.stadig.design.Posture
import dev.svindland.stadig.design.ProvideWindow
import dev.svindland.stadig.design.Window
import dev.svindland.stadig.design.WindowShape
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flowOf
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * The window as the app hears of it: another size reaches every page without the activity being made again, and nothing on them is lost by
 * either. What shape a size has is WindowShapeRuleTest's. The folds are made up here and handed over: that Android's own reach the page is
 * looked at by hand (docs/android.md).
 */
class WindowShapeTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    @get:Rule
    val sizes = WindowSizes()

    private var scenario: ActivityScenario<MainActivity>? = null
    private var window: Window? = null
    private var density = Density(1f)

    @After
    fun close() {
        scenario?.close()
    }

    /** The app at setup's body step, with a weight typed. */
    private fun type80(): ActivityScenario<MainActivity> {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-inMemoryStore", "-onboardingStep", "body"))
        val launched = ActivityScenario.launch<MainActivity>(intent)
        scenario = launched
        waitForTheField()
        rule.onNodeWithTag(FIELD).performScrollTo().performTextInput("80")
        assertHas80()
        return launched
    }

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitForTheField() =
        rule.waitUntil("The field is there", 30_000) {
            rule.onAllNodesWithTag(FIELD).fetchSemanticsNodes().isNotEmpty()
        }

    private fun assertHas80() =
        rule.waitUntil("The field has what was typed", 10_000) {
            runCatching { rule.onNodeWithTag(FIELD).assertTextContains("80") }.isSuccess
        }

    /** The app's activity with nothing on its page but what hears of the window, and the folds of [features]. */
    private fun listen(features: Flow<List<DisplayFeature>> = flowOf(emptyList())) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val launched =
            ActivityScenario.launch<MainActivity>(
                Intent(context, MainActivity::class.java).putExtra("args", arrayOf("-inMemoryStore")),
            )
        scenario = launched
        launched.onActivity {
            it.setContent {
                ProvideWindow(features) {
                    val now = LocalWindow.current
                    val dp = LocalDensity.current
                    SideEffect {
                        window = now
                        density = dp
                    }
                }
            }
        }
        rule.waitUntil("The page has a window", 10_000) { window != null }
    }

    private fun waitFor(
        what: String,
        isIt: (Window) -> Boolean,
    ) = rule.waitUntil(what, 10_000) { window?.let(isIt) == true }

    private fun ActivityScenario<MainActivity>.activity(): Activity {
        lateinit var found: Activity
        onActivity { found = it }
        return found
    }

    @Test
    fun aRotationKeepsTheActivity() {
        val launched = type80()
        val before = launched.activity()
        sizes.resize(WindowSize.Side)
        rule.waitForIdle()
        assertSame(before, launched.activity())
    }

    /** What's typed, and the field it's typed in with it: the keyboard goes when that has lost the focus. */
    @Test
    fun anUnfoldedPhoneKeepsWhatWasTyped() {
        type80()
        for (size in listOf(WindowSize.Fold, WindowSize.Side)) {
            sizes.resize(size)
            rule.waitForIdle()
            assertHas80()
            rule.onNodeWithTag(FIELD).assertIsFocused()
        }
    }

    /** What another language, text size or density still does, here with another size as well. */
    @Test
    fun aRealRecreationKeepsItToo() {
        val launched = type80()
        val before = launched.activity()
        sizes.resize(WindowSize.Fold)
        launched.recreate()
        waitForTheField()
        assertHas80()
        assertTrue("It was made again", launched.activity() !== before)
    }

    @Test
    fun aPageHearsOfEachSize() {
        listen()
        val shapes =
            listOf(
                WindowSize.Side to WindowShape.Low,
                WindowSize.Tablet to WindowShape.Wide,
                WindowSize.SideSmall to WindowShape.Low,
                WindowSize.TabletUpright to WindowShape.Wide,
            )
        for ((size, shape) in shapes) {
            sizes.resize(size)
            waitFor("$size is $shape") { it.width == size.across.dp && it.height == size.down.dp && it.shape == shape }
        }
    }

    @Test
    fun aFoldIsHalfOpen() {
        val features = MutableStateFlow(emptyList<DisplayFeature>())
        listen(features)
        assertNull(window?.fold)
        val across = Rect(0, 300, 320, 340)
        features.value = listOf(Hinge(across, FoldingFeature.Orientation.HORIZONTAL))
        waitFor("It stands like a laptop") { it.fold?.posture == Posture.Tabletop }
        val bounds = with(density) { DpRect(0.dp, 300.toDp(), 320.toDp(), 340.toDp()) }
        assertEquals(Fold(bounds, Posture.Tabletop, separating = true), window?.fold)
        features.value = listOf(Hinge(Rect(150, 0, 170, 640), FoldingFeature.Orientation.VERTICAL))
        waitFor("It's held like a book") { it.fold?.posture == Posture.Book }
        features.value = emptyList()
        waitFor("It's folded shut, on the screen that has none") { it.fold == null }
    }

    /** The line in the glass is still there, and nothing goes by it. */
    @Test
    fun aFoldThatLiesFlatHasNoPosture() {
        val flat =
            Hinge(
                Rect(0, 320, 320, 320),
                FoldingFeature.Orientation.HORIZONTAL,
                FoldingFeature.State.FLAT,
                isSeparating = false,
            )
        listen(flowOf(listOf(flat)))
        waitFor("The fold is there") { it.fold != null }
        assertNull(window?.fold?.posture)
        assertEquals(false, window?.fold?.separating)
    }

    /** With a gap between them, two screens are two parts however they lie. */
    @Test
    fun twoScreensAreInTwoPartsLyingFlatToo() {
        val gap = Hinge(Rect(150, 0, 170, 640), FoldingFeature.Orientation.VERTICAL, FoldingFeature.State.FLAT)
        listen(flowOf(listOf(gap)))
        waitFor("It's like a book") { it.fold?.posture == Posture.Book }
        assertEquals(true, window?.fold?.separating)
    }

    private class Hinge(
        override val bounds: Rect,
        override val orientation: FoldingFeature.Orientation,
        override val state: FoldingFeature.State = FoldingFeature.State.HALF_OPENED,
        override val isSeparating: Boolean = true,
    ) : FoldingFeature {
        override val occlusionType = FoldingFeature.OcclusionType.NONE
    }

    private companion object {
        const val FIELD = "onboarding.bodyweight"
    }
}
