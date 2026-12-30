package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The taps outside the app's window: which they are, and which are let go of. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroWayInTest {
    private val state = MutableStateFlow<MacroAppState>(MacroAppState.Opening)
    private val ready = MacroAppState.Ready(MacroAppStatus(true, 1, 1, "2026-12-16", supplements = true))
    private val followed = mutableListOf<MacroWayIn>()

    /** The main screen is busy with something else until this is complete. */
    private var held = CompletableDeferred(Unit)

    private fun TestScope.following(waysIn: MacroWaysIn): Job =
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
            waysIn.each {
                held.await()
                followed += it
            }
        }

    @BeforeTest
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** Written out: a notification from before an update still has it. */
    @Test
    fun eachIsAnActionOfItsOwn() {
        assertEquals(MacroWayIn.SUPPLEMENTS, MacroWayIn.of("dev.svindland.stadig.macro.SUPPLEMENTS"))
        assertEquals(MacroWayIn.TODAY, MacroWayIn.of("dev.svindland.stadig.macro.TODAY"))
        for (other in listOf(null, "", "android.intent.action.MAIN", "dev.svindland.stadig.macro.today", "TODAY")) {
            assertNull(MacroWayIn.of(other), "$other")
        }
    }

    @Test
    fun oneWaitsForTheScreenAndIsFollowedOnce() =
        runTest {
            val waysIn = MacroWaysIn(state)
            waysIn.came(MacroWayIn.SUPPLEMENTS)
            state.value = ready
            following(waysIn)
            assertEquals(listOf(MacroWayIn.SUPPLEMENTS), followed)
            assertNull(waysIn.waiting.value)
            for (next in listOf(MacroWayIn.SUPPLEMENTS, MacroWayIn.TODAY)) waysIn.came(next)
            assertEquals(listOf(MacroWayIn.SUPPLEMENTS, MacroWayIn.SUPPLEMENTS, MacroWayIn.TODAY), followed)
            assertNull(waysIn.waiting.value)
        }

    /** The screen went before it had: the one made in its place follows it. */
    @Test
    fun oneThatWasntFollowedIsLeftForTheNextScreen() =
        runTest {
            val waysIn = MacroWaysIn(state)
            held = CompletableDeferred()
            val first = following(waysIn)
            waysIn.came(MacroWayIn.TODAY)
            first.cancel()
            following(waysIn)
            held.complete(Unit)
            assertEquals(listOf(MacroWayIn.TODAY), followed)
            assertNull(waysIn.waiting.value)
        }

    /** What failed is on the screen. Tried again, the app opens where it was. */
    @Test
    fun oneIsLetGoOfWhenTheStartFails() {
        val waysIn = MacroWaysIn(state)
        waysIn.came(MacroWayIn.TODAY)
        state.value = MacroAppState.Failed(BridgeProblem.Storage)
        assertNull(waysIn.waiting.value)
        state.value = MacroAppState.Opening
        waysIn.came(MacroWayIn.TODAY)
        assertNull(waysIn.waiting.value, "it's still coming up")
        state.value = ready
        waysIn.came(MacroWayIn.TODAY)
        assertEquals(MacroWayIn.TODAY, waysIn.waiting.value)
    }
}
