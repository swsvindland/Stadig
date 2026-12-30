package dev.svindland.stadig.sharing

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.cancel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withContext
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

@OptIn(ExperimentalCoroutinesApi::class)
class SharedLinkTest {
    /** The other app, whose every answer the test gives when it likes. */
    private class Peer : PeerFiles {
        val readings = mutableListOf<CompletableDeferred<PeerReading>>()

        /** For each reading that's back, whether it was still wanted by then. */
        val wanted = mutableListOf<Boolean>()

        override fun isThere() = true

        override suspend fun read(): PeerReading {
            val reading = CompletableDeferred<PeerReading>()
            readings += reading
            // As a call into another process: what cancels the caller doesn't end it.
            return withContext(NonCancellable) { reading.await() }.also { wanted += currentCoroutineContext().isActive }
        }

        override fun changes(): Flow<Unit> = emptyFlow()

        /** The last call's answer. */
        fun answers(reading: PeerReading) {
            assertTrue(readings.last().complete(reading), "The last call has been answered already")
        }

        fun answers(vararg files: Pair<String, String>) =
            answers(PeerReading.Files(files.associate { (path, content) -> path to content.toByteArray() }))
    }

    private val peer = Peer()

    /** What was handed over, a map each time. */
    private val taken = mutableListOf<Map<String, String>>()

    /** What the next hand-over says it's done with; everything unless a test says otherwise. */
    private var done: (Set<String>) -> Set<String> = { it }

    private fun TestScope.link(scope: CoroutineScope = backgroundScope) =
        SharedLink(
            peer = peer,
            take = { files ->
                taken += files.mapValues { (_, bytes) -> bytes.decodeToString() }
                done(files.keys)
            },
            scope = scope,
            limit = 5.seconds,
        )

    /** One reading from asking to its end. */
    private fun TestScope.read(
        link: SharedLink,
        vararg files: Pair<String, String>,
    ) {
        link.ask()
        runCurrent()
        peer.answers(*files)
        runCurrent()
    }

    @Test
    fun oneReadingAtATime() =
        runTest {
            val link = link()
            runCurrent()
            assertEquals(0, peer.readings.size, "Nothing is read before it's asked for")
            repeat(3) { link.ask() }
            runCurrent()
            assertEquals(1, peer.readings.size)
            repeat(3) {
                link.ask()
                runCurrent()
            }
            assertEquals(1, peer.readings.size, "The first hasn't ended")
        }

    @Test
    fun askedMeanwhileItReadsOnceMore() =
        runTest {
            val link = link()
            link.ask()
            runCurrent()
            repeat(3) { link.ask() }
            peer.answers("a" to "1")
            runCurrent()
            assertEquals(2, peer.readings.size)
            peer.answers("a" to "2")
            runCurrent()
            assertEquals(2, peer.readings.size, "Three askings are one more reading")
            assertEquals(listOf(mapOf("a" to "1"), mapOf("a" to "2")), taken)
        }

    @Test
    fun onlyWhatDiffersIsTaken() =
        runTest {
            val link = link()
            read(link, "a" to "1", "b" to "1")
            read(link, "a" to "1", "b" to "1")
            assertEquals(1, taken.size, "With nothing new, nothing is handed over")
            read(link, "a" to "1", "b" to "2")
            // One that's missing for a while and comes back as it was is no news either.
            read(link, "b" to "2")
            read(link, "a" to "1", "b" to "2")
            assertEquals(listOf(mapOf("a" to "1", "b" to "1"), mapOf("b" to "2")), taken)
        }

    @Test
    fun aTakeThatFailedIsHandedOverAgain() =
        runTest {
            val link = link()
            done = { setOf("a") }
            read(link, "a" to "1", "b" to "1")
            done = { error("The disk refused") }
            read(link, "a" to "1", "b" to "1")
            done = { it }
            read(link, "a" to "1", "b" to "1")
            read(link, "a" to "1", "b" to "1")
            assertEquals(listOf(mapOf("a" to "1", "b" to "1"), mapOf("b" to "1"), mapOf("b" to "1")), taken)
        }

    /** What was held before a change that wasn't taken isn't what's held now, nor is the change. */
    @Test
    fun aChangeThatFailedIsHandedOverAgain() =
        runTest {
            val link = link()
            read(link, "a" to "1")
            done = { emptySet() }
            read(link, "a" to "2")
            done = { it }
            read(link, "a" to "2")
            assertEquals(listOf("1", "2", "2"), taken.map { it["a"] })
        }

    /** A restore can have put other files in the place of those that were taken. */
    @Test
    fun askedAfreshItHandsOverWhatItHad() =
        runTest {
            val link = link()
            read(link, "a" to "1", "b" to "1")
            link.askAfresh()
            runCurrent()
            peer.answers("a" to "1", "b" to "1")
            runCurrent()
            read(link, "a" to "1", "b" to "1")
            assertEquals(List(2) { mapOf("a" to "1", "b" to "1") }, taken, "Once, and then it's had again")
        }

    /** The restore waited for the thread that was taking them, or came between two of them. */
    @Test
    fun askedAfreshAsFilesAreTakenItHandsThemOverAgain() =
        runTest {
            val swift = CompletableDeferred<Unit>()
            val link =
                SharedLink(
                    peer = peer,
                    take = { files ->
                        taken += files.mapValues { (_, bytes) -> bytes.decodeToString() }
                        swift.await()
                        files.keys
                    },
                    scope = backgroundScope,
                    limit = 5.seconds,
                )
            read(link, "a" to "1")
            link.askAfresh()
            assertTrue(swift.complete(Unit))
            runCurrent()
            peer.answers("a" to "1")
            runCurrent()
            assertEquals(listOf(mapOf("a" to "1"), mapOf("a" to "1")), taken)
        }

    @Test
    fun aSlowPeerIsGivenUpAndItsLateAnswerDropped() =
        runTest {
            val link = link()
            link.ask()
            advanceTimeBy(6.seconds)
            peer.answers("a" to "late")
            runCurrent()
            assertEquals(emptyList(), taken)

            read(link, "a" to "1")
            assertEquals(listOf(mapOf("a" to "1")), taken, "The next reading is as any other")
            assertEquals(listOf(false, true), peer.wanted, "Given up, it's told to go no further")
        }

    /** The limit itself: an answer just within it is taken. */
    @Test
    fun anAnswerWithinTheLimitIsTaken() =
        runTest {
            val link = link()
            link.ask()
            advanceTimeBy(4_999.milliseconds)
            peer.answers("a" to "1")
            runCurrent()
            assertEquals(1, taken.size)
        }

    @Test
    fun aStuckCallIsntFollowedByAnother() =
        runTest {
            val link = link()
            link.ask()
            advanceTimeBy(6.seconds)
            repeat(3) {
                link.ask()
                advanceTimeBy(6.seconds)
            }
            assertEquals(1, peer.readings.size, "The first call is still in the other app")

            peer.answers("a" to "late")
            runCurrent()
            assertEquals(2, peer.readings.size, "What was asked for meanwhile is read once it's back")
            assertEquals(emptyList(), taken)
        }

    @Test
    fun nothingIsReadAfterClose() =
        runTest {
            val link = link()
            link.ask()
            runCurrent()
            link.ask()
            link.close()
            peer.answers("a" to "1")
            runCurrent()
            link.ask()
            runCurrent()
            assertEquals(1, peer.readings.size)
            assertEquals(emptyList(), taken, "Nor is what was on its way taken")

            link.askAndWait(1.seconds)
            assertEquals(0, currentTime, "There is nothing to wait for")
        }

    @Test
    fun aReadingThatFailedLeavesWhatIsHeld() =
        runTest {
            val link = link()
            read(link, "a" to "1")
            for (nothing in listOf(PeerReading.Failed, PeerReading.NotThere)) {
                link.ask()
                runCurrent()
                peer.answers(nothing)
                runCurrent()
            }
            // Nor does one that threw end the readings, not even with what a coroutine is cancelled by.
            for (thrown in listOf(IllegalStateException("It threw"), CancellationException("A wait of its own"))) {
                link.ask()
                runCurrent()
                assertTrue(peer.readings.last().completeExceptionally(thrown))
                runCurrent()
            }
            read(link, "a" to "1")
            assertEquals(6, peer.readings.size)
            assertEquals(1, taken.size)
        }

    @Test
    fun aWaitEndsWithTheReading() =
        runTest {
            for (answer in listOf(PeerReading.Files(emptyMap()), PeerReading.Failed, PeerReading.NotThere)) {
                val link = link()
                val began = currentTime
                val waiting = launch { link.askAndWait(1.seconds) }
                advanceTimeBy(300.milliseconds)
                assertTrue(waiting.isActive)
                peer.answers(answer)
                waiting.join()
                assertEquals(300, currentTime - began)
            }
        }

    @Test
    fun aWaitEndsWhenTheReadingIsGivenUp() =
        runTest {
            link().askAndWait(10.seconds)
            assertEquals(5_000, currentTime)
        }

    /** The call it was in is stuck in the other app meanwhile. */
    @Test
    fun aWaitEndsWhenItsClosed() =
        runTest {
            val link = link()
            val waiting = launch { link.askAndWait(10.seconds) }
            advanceTimeBy(300.milliseconds)
            link.close()
            waiting.join()
            assertEquals(300, currentTime)
        }

    /** Swift is still at what came, which can't be cancelled either. */
    @Test
    fun aWaitEndsWhenItsClosedAsSwiftReads() =
        runTest {
            val swift = CompletableDeferred<Unit>()
            val link =
                SharedLink(
                    peer = peer,
                    take = {
                        withContext(NonCancellable) { swift.await() }
                        it.keys
                    },
                    scope = backgroundScope,
                    limit = 5.seconds,
                )
            val waiting = launch { link.askAndWait(10.seconds) }
            runCurrent()
            peer.answers("a" to "1")
            advanceTimeBy(300.milliseconds)
            assertTrue(waiting.isActive)
            link.close()
            waiting.join()
            assertEquals(300, currentTime)
            assertTrue(swift.complete(Unit))
        }

    /** The app's own scope: with a reading under way, before the first has begun, and from then on. */
    @Test
    fun aWaitEndsWithTheScope() =
        runTest {
            for (begun in listOf(true, false)) {
                val began = currentTime
                val scope = CoroutineScope(backgroundScope.coroutineContext + Job())
                val link = link(scope)
                if (begun) runCurrent()
                val waiting = launch(start = CoroutineStart.UNDISPATCHED) { link.askAndWait(10.seconds) }
                if (begun) advanceTimeBy(300.milliseconds)
                scope.cancel()
                waiting.join()
                link.askAndWait(10.seconds)
                assertEquals(if (begun) 300 else 0, currentTime - began)
            }
            assertEquals(1, peer.readings.size)
        }

    /** What came is on the page as the wait ends, not a moment after. */
    @Test
    fun aWaitEndsAfterWhatCameIsTaken() =
        runTest {
            val swift = CompletableDeferred<Unit>()
            val link =
                SharedLink(
                    peer = peer,
                    take = {
                        swift.await()
                        it.keys
                    },
                    scope = backgroundScope,
                    limit = 5.seconds,
                )
            val waiting = launch { link.askAndWait(1.seconds) }
            runCurrent()
            peer.answers("a" to "1")
            runCurrent()
            assertTrue(waiting.isActive)
            assertTrue(swift.complete(Unit))
            waiting.join()
            assertEquals(0, currentTime)
        }

    @Test
    fun aWaitIsNoLongerThanItsOwnTime() =
        runTest {
            val link = link()
            link.askAndWait(1.seconds)
            assertEquals(1_000, currentTime)

            // The reading goes on without it.
            peer.answers("a" to "1")
            runCurrent()
            assertEquals(1, taken.size)
        }
}
