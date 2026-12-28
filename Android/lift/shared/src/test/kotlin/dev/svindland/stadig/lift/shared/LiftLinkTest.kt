package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The taps outside the app's window: which they are, and which are let go of. */
@OptIn(ExperimentalCoroutinesApi::class)
class LiftLinkTest {
    private val state = MutableStateFlow<AppState>(AppState.Opening)
    private val restoring = MutableStateFlow(false)
    private val ready = AppState.Ready(AppStatus(onboarded = true, revision = 1, summary = null, today = "2026-12-16"))

    @BeforeTest
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** Written out: the shortcut's file has the first by hand, and a widget or a notification from before an update still has either. */
    @Test
    fun eachIsAnActionOfItsOwn() {
        assertEquals(LiftLink.START, LiftLink.of("dev.svindland.stadig.lift.START"))
        assertEquals(LiftLink.SESSION, LiftLink.of("dev.svindland.stadig.lift.SESSION"))
        for (other in listOf(null, "", "android.intent.action.MAIN", "dev.svindland.stadig.lift.start", "START")) {
            assertNull(LiftLink.of(other), "$other")
        }
    }

    @Test
    fun oneWaitsForTheFirstReadAndIsTakenOnce() {
        val links = LiftLinks(state, restoring)
        links.came(LiftLink.START)
        state.value = ready
        assertEquals(LiftLink.START, links.waiting.value)
        links.taken()
        assertNull(links.waiting.value)
        // With the app open, the next is there at once.
        links.came(LiftLink.SESSION)
        assertEquals(LiftLink.SESSION, links.waiting.value)
    }

    /** What failed is on the screen. Tried again, the app opens, and starts nothing that was asked for before that. */
    @Test
    fun oneIsLetGoOfWhenTheStartFails() {
        val links = LiftLinks(state, restoring)
        links.came(LiftLink.START)
        state.value = AppState.Failed(BridgeProblem.Storage)
        assertNull(links.waiting.value)
        links.came(LiftLink.START)
        assertNull(links.waiting.value)
        state.value = AppState.Opening
        links.came(LiftLink.START)
        assertNull(links.waiting.value, "it's still coming up")
        state.value = ready
        assertNull(links.waiting.value)
        links.came(LiftLink.START)
        assertEquals(LiftLink.START, links.waiting.value)
    }

    /** The session would begin over the records that come in, when the person thinks of something else. */
    @Test
    fun oneIsLetGoOfWhileARestoreRuns() {
        state.value = ready
        val links = LiftLinks(state, restoring)
        restoring.value = true
        links.came(LiftLink.START)
        restoring.value = false
        assertNull(links.waiting.value)
    }
}
