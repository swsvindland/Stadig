package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalCoroutinesApi::class)
class SourcesViewModelTest {
    private val dispatcher = StandardTestDispatcher()

    @BeforeTest
    fun setUp() = Dispatchers.setMain(dispatcher)

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** A page of the app's own text that couldn't be read is asked for again by its button, once however often that's tapped. */
    @Test
    fun aFailureIsAskedForAgainOnce() =
        runTest(dispatcher) {
            val every = SourcesView(topics = emptyList(), others = emptyList())
            val second = CompletableDeferred<BridgeResult<SourcesView>>()
            val answers = ArrayDeque(listOf(CompletableDeferred(STORAGE as BridgeResult<SourcesView>), second))
            val model = SourcesViewModel { answers.removeFirst().await() }
            // Nothing has failed yet, and the first is still out.
            model.retry()
            advanceUntilIdle()
            assertEquals(PageState(null, BridgeProblem.Storage), model.state.value)
            repeat(2) { model.retry() }
            second.complete(BridgeResult.Ok(every))
            advanceUntilIdle()
            assertEquals(PageState(every, null), model.state.value)
            // Read, it isn't asked for any more.
            model.retry()
            advanceUntilIdle()
            assertEquals(0, answers.size)
        }
}
