package dev.svindland.stadig.files

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class FileWorkTest {
    @Test
    fun onePieceAtATime() =
        runTest {
            val work = FileWork(backgroundScope)
            val hold = CompletableDeferred<Unit>()
            var done = 0
            work.start { hold.await().also { done += 1 } }
            // The second of two taps, before the first has begun and after.
            work.start { done += 10 }
            runCurrent()
            assertTrue(work.working.value)
            work.start { done += 10 }
            hold.complete(Unit)
            runCurrent()
            assertFalse(work.working.value)
            work.start { done += 1 }
            runCurrent()
            assertEquals(2, done)
        }

    @Test
    fun oneThatFailsMakesWayForTheNext() =
        runTest {
            val quiet = CoroutineExceptionHandler { _, _ -> }
            val work = FileWork(CoroutineScope(StandardTestDispatcher(testScheduler) + SupervisorJob() + quiet))
            work.start { error("gone") }
            runCurrent()
            assertFalse(work.working.value)
            var done = false
            work.start { done = true }
            runCurrent()
            assertTrue(done)
        }
}
