package dev.svindland.stadig.swift

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertSame
import kotlin.test.assertTrue

class SwiftThreadTest {
    @Test
    fun everyBlockRunsOnTheOneThread() =
        runBlocking {
            val seen =
                withContext(Dispatchers.Default) {
                    (1..50)
                        .map {
                            async {
                                withContext(SwiftThread.dispatcher) {
                                    SwiftThread.isCurrent() to
                                        Thread.currentThread()
                                }
                            }
                        }.awaitAll()
                }
            assertEquals(50, seen.size)
            // Asked for on the thread: read from here, its name can still have the mark coroutines' debug mode puts on it.
            assertTrue(seen.all { (isCurrent, _) -> isCurrent })
            // The same Thread object every time: one thread, not fifty with one name.
            assertEquals(1, seen.map { (_, thread) -> thread }.toSet().size)
        }

    @Test
    fun aJobThatThrowsDoesNotEndTheThread() =
        runBlocking {
            val reported = CopyOnWriteArrayList<Throwable>()
            val thread = SwiftThread.scope.async { Thread.currentThread() }.await()
            val before = SwiftThread.failureLog
            SwiftThread.failureLog = { reported += it }
            try {
                SwiftThread.scope.launch { error("a failed zone change") }.join()
            } finally {
                SwiftThread.failureLog = before
            }
            assertEquals(1, reported.size)
            assertTrue(reported.single() is IllegalStateException)
            assertEquals("a failed zone change", reported.single().message)
            assertSame(thread, SwiftThread.scope.async { Thread.currentThread() }.await())
        }

    /** The phone's log goes with a report to its maker, and a message can have a session's or an exercise's id in it. */
    @Test
    fun theLogSaysWhatFailedAndNotOver() {
        val said = SwiftThread.nameOf(IllegalStateException("No session 7741, bench press"))
        assertTrue(said.startsWith("IllegalStateException at ") && "SwiftThreadTest" in said, said)
        assertFalse("7741" in said, said)
        assertTrue("libLiftCore" in SwiftThread.nameOf(UnsatisfiedLinkError("no libLiftCore")))
    }

    @Test
    fun isCurrentOnlyOnTheSwiftThread() =
        runBlocking {
            assertFalse(SwiftThread.isCurrent())
            assertTrue(withContext(SwiftThread.dispatcher) { SwiftThread.isCurrent() })
        }

    @Test
    fun anErrorInAJobIsReportedNotUncaught() =
        runBlocking {
            // A LinkageError isn't an Exception: a library that failed to load fails a job this way.
            val reported = CopyOnWriteArrayList<Throwable>()
            val before = SwiftThread.failureLog
            SwiftThread.failureLog = { reported += it }
            try {
                SwiftThread.scope.launch { throw UnsatisfiedLinkError("no libLiftCore") }.join()
            } finally {
                SwiftThread.failureLog = before
            }
            assertEquals(1, reported.size)
            assertTrue(reported.single() is UnsatisfiedLinkError)
        }
}
