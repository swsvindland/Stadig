package dev.svindland.stadig.lift.health

import dev.svindland.stadig.health.FakeHealthGateway
import dev.svindland.stadig.health.HealthCore
import dev.svindland.stadig.health.HealthSync
import dev.svindland.stadig.health.MemoryHealthChoice
import dev.svindland.stadig.lift.shared.HealthNews
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

/** What the app's own doings have a round do. The rounds themselves are tested where they are, in :health. */
@OptIn(ExperimentalCoroutinesApi::class)
class LiftHealthTest {
    private val asked = mutableListOf<String>()

    private val core =
        object : HealthCore {
            override suspend fun opened() = Unit

            override suspend fun started() = Unit

            override suspend fun look(request: String): BridgeResult<String> {
                asked += "look"
                val link = """{"state":"connected","saves":true,"notAllowed":[]}"""
                return BridgeResult.Ok("""{"link":$link,"keep":"on"}""")
            }

            override suspend fun take(reading: String) = Unit

            override suspend fun writes(request: String): BridgeResult<String> {
                asked += "writes"
                return BridgeResult.Ok("""{"writes":[]}""")
            }
        }

    @Test
    fun aRestoreLooksAndASaveOnlyWrites() =
        runTest {
            val dispatcher = StandardTestDispatcher(testScheduler)
            val scope = CoroutineScope(dispatcher)
            val sync =
                HealthSync(
                    FakeHealthGateway(),
                    core,
                    MemoryHealthChoice(),
                    LiftHealth.KINDS,
                    scope,
                    { true },
                    dispatcher,
                )
            advanceUntilIdle()
            asked.clear()
            sync.hear(HealthNews.WRITES)
            advanceUntilIdle()
            assertEquals(listOf("writes"), asked)
            asked.clear()
            // What had been read went with the records, and nothing else would have it read again before the next return.
            sync.hear(HealthNews.READ_AGAIN)
            advanceUntilIdle()
            assertEquals(listOf("look", "writes"), asked)
            sync.close()
        }
}
