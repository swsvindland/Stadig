package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.currentCoroutineContext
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
class LiftLinkTest {
    private val state = MutableStateFlow<AppState>(AppState.Opening)
    private val replacing = MutableStateFlow(false)
    private val ready = AppState.Ready(AppStatus(onboarded = true, revision = 1, summary = null, today = "2026-12-16"))

    private val followed = mutableListOf<LiftLink>()

    /** Swift's answer to whether a session runs: it's busy with something else until this is complete. */
    private var held = CompletableDeferred(Unit)

    /** As the main screen does: a start is asked for at once, and the session opens when Swift has answered. */
    private fun TestScope.following(links: LiftLinks): Job =
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
            links.each {
                if (it == LiftLink.SESSION) held.await()
                followed += it
            }
        }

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
    fun oneWaitsForTheFirstReadAndIsFollowedOnce() =
        runTest {
            val links = LiftLinks(state, replacing)
            links.came(LiftLink.START)
            state.value = ready
            assertEquals(LiftLink.START, links.waiting.value)
            following(links)
            assertEquals(listOf(LiftLink.START), followed)
            assertNull(links.waiting.value)
            // With the app open, the next is followed at once, the same one or the other.
            for (next in listOf(LiftLink.START, LiftLink.SESSION)) links.came(next)
            assertEquals(listOf(LiftLink.START, LiftLink.START, LiftLink.SESSION), followed)
            assertNull(links.waiting.value)
        }

    /** It takes a while behind a backup that's being made, which is when somebody taps again. */
    @Test
    fun twoTapsWhileSwiftIsBusyAreOneAndTheNextIsAnother() =
        runTest {
            val links = LiftLinks(state, replacing)
            following(links)
            held = CompletableDeferred()
            repeat(2) { links.came(LiftLink.SESSION) }
            held.complete(Unit)
            assertEquals(listOf(LiftLink.SESSION), followed)
            assertNull(links.waiting.value, "what's left would open the session by itself, later")
            links.came(LiftLink.SESSION)
            assertEquals(listOf(LiftLink.SESSION, LiftLink.SESSION), followed)
            assertNull(links.waiting.value)
        }

    @Test
    fun aStartWhileSwiftIsBusyWithTheSessionsIsFollowedToo() =
        runTest {
            val links = LiftLinks(state, replacing)
            following(links)
            held = CompletableDeferred()
            for (link in listOf(LiftLink.SESSION, LiftLink.START)) links.came(link)
            held.complete(Unit)
            assertEquals(listOf(LiftLink.SESSION, LiftLink.START), followed)
            assertNull(links.waiting.value)
        }

    /** The screen went while Swift was asked, and nothing was opened: the one made in its place does it. */
    @Test
    fun oneThatWasntFollowedIsLeftForTheNextScreen() =
        runTest {
            val links = LiftLinks(state, replacing)
            held = CompletableDeferred()
            val first = following(links)
            links.came(LiftLink.SESSION)
            first.cancel()
            following(links)
            held.complete(Unit)
            assertEquals(listOf(LiftLink.SESSION), followed)
            assertNull(links.waiting.value)
        }

    /** A session that's started twice is one to Swift, but the page would be asked for twice, and so would the notifications. */
    @Test
    fun aStartIsFollowedOnceThoughTheScreenGoesWithIt() =
        runTest {
            val links = LiftLinks(state, replacing)
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                links.each {
                    followed += it
                    currentCoroutineContext().cancel()
                }
            }
            links.came(LiftLink.START)
            following(links)
            assertEquals(listOf(LiftLink.START), followed)
            assertNull(links.waiting.value)
        }

    /** What failed is on the screen. Tried again, the app opens, and starts nothing that was asked for before that. */
    @Test
    fun oneIsLetGoOfWhenTheStartFails() {
        val links = LiftLinks(state, replacing)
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
        val links = LiftLinks(state, replacing)
        replacing.value = true
        links.came(LiftLink.START)
        replacing.value = false
        assertNull(links.waiting.value)
    }
}
