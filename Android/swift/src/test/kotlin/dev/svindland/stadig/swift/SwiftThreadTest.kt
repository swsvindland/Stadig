package dev.svindland.stadig.swift

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlin.test.Test
import kotlin.test.assertEquals

class SwiftThreadTest {
    @Test
    fun everyBlockRunsOnTheOneThread() =
        runBlocking {
            val seen =
                withContext(Dispatchers.Default) {
                    (1..50)
                        .map { async { withContext(SwiftThread.dispatcher) { Thread.currentThread() } } }
                        .awaitAll()
                }
            assertEquals(50, seen.size)
            assertEquals(setOf(SwiftThread.NAME), seen.map { it.name }.toSet())
            // The same Thread object every time: one thread, not fifty with one name.
            assertEquals(1, seen.toSet().size)
        }

    @Test
    fun aJobThatThrowsDoesNotEndTheThread() =
        runBlocking {
            SwiftThread.scope.launch { error("a failed zone change") }.join()
            val after =
                SwiftThread.scope
                    .async { Thread.currentThread() }
                    .await()
                    .name
            assertEquals(SwiftThread.NAME, after)
        }
}
