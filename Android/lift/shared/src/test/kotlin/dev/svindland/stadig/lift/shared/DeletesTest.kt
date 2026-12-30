package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNotSame
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/**
 * What the model does of a delete from a list and its Undo: what goes to Swift, how often, and what there is to say
 * after.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class DeletesTest {
    private lateinit var world: PlanWorld
    private val fake get() = world.fake
    private val model get() = world.model

    private fun TestScope.open() {
        world = PlanWorld(StandardTestDispatcher(testScheduler))
        fake.recordNow = { answer(done = true) }
        fake.batchNow = { answer(done = true) }
        model
        advanceUntilIdle()
    }

    /** Swift's answer; one that did something is a write. */
    private fun answer(done: Boolean): BridgeResult<RecordAnswer> {
        if (done) world.revision += 1
        return BridgeResult.Ok(RecordAnswer(world.status(), done))
    }

    private fun TestScope.delete(
        id: String,
        kind: String = "session",
    ): Deleted {
        model.delete(kind, id)
        advanceUntilIdle()
        return assertNotNull(model.deleted.value)
    }

    private val sent get() = fake.recordCalls.map { "${it.action} ${it.id}" }

    /**
     * Answers as Swift does: records that are there or deleted, and the last deletes held for their Undo. With one held,
     * as Swift had it at first, the two tests that use this fail.
     */
    private fun answersAsSwift(vararg ids: String): MutableSet<String> {
        val there = ids.toMutableSet()
        val held = mutableListOf<String>()
        fake.recordNow = { request ->
            val id = request.id
            when {
                request.action == "delete" && there.remove(id) -> {
                    held.remove(id)
                    held += id
                    if (held.size > HELD) held.removeAt(0)
                    answer(done = true)
                }

                request.action == "undo" && held.remove(id) -> {
                    there += id
                    answer(done = true)
                }

                else -> {
                    answer(done = false)
                }
            }
        }
        return there
    }

    /** The first's Undo is offered until the second delete's answer is in, and can be pressed when that has been made. */
    @Test
    fun undoPressedWhileTheNextDeleteIsOut() =
        runTest {
            open()
            val there = answersAsSwift("a", "b")
            val first = delete("a")
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            model.delete("session", "b")
            advanceUntilIdle()
            assertSame(first, model.deleted.value)
            model.undo(first)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf("delete a", "delete b", "undo a"), sent)
            assertEquals(setOf("a"), there)
            assertNull(model.problem.value)
            // And the second's is offered now.
            model.undo(assertNotNull(model.deleted.value))
            advanceUntilIdle()
            assertEquals(setOf("a", "b"), there)
            assertNull(model.problem.value)
        }

    /** What failed is said, another is deleted under it, and then the person presses Try again. */
    @Test
    fun anUndoIsTriedAgainAfterAnotherDelete() =
        runTest {
            open()
            val there = answersAsSwift("a", "b")
            val first = delete("a")
            fake.recordAnswers += STORAGE
            model.undo(first)
            advanceUntilIdle()
            delete("b")
            assertNotNull(model.problem.value)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("delete a", "undo a", "delete b", "undo a"), sent)
            assertEquals(setOf("a"), there)
            assertNull(model.problem.value)
            assertEquals("b", model.deleted.value?.id)
        }

    @Test
    fun aDeleteIsSaidOnceItsIn() =
        runTest {
            open()
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            model.delete("activity", "a")
            advanceUntilIdle()
            assertEquals(listOf(RecordRequest("delete", "activity", "a")), fake.recordCalls)
            assertNull(model.deleted.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals("activity", model.deleted.value?.kind)
            assertEquals(world.revision, model.mark?.revision, "the lists read again")
            assertNull(model.problem.value)
        }

    /** A list leaves it out from the tap on, and has it again at the tap on Undo: neither waits for Swift. */
    @Test
    fun aListIsWithoutItAtOnce() =
        runTest {
            open()
            model.delete("session", "a")
            assertEquals(setOf("a"), model.away.value)
            advanceUntilIdle()
            assertEquals(setOf("a"), model.away.value)
            model.undo(assertNotNull(model.deleted.value))
            assertEquals(emptySet(), model.away.value)
            advanceUntilIdle()
            assertEquals(emptySet(), model.away.value)
        }

    /** Each is as it was before the tap that failed, and Try again is that tap once more. */
    @Test
    fun oneThatFailsIsWhereItWas() =
        runTest {
            open()
            fake.recordAnswers += STORAGE
            model.delete("session", "a")
            advanceUntilIdle()
            assertEquals(emptySet(), model.away.value)
            model.tryAgain()
            assertEquals(setOf("a"), model.away.value)
            advanceUntilIdle()
            fake.recordAnswers += STORAGE
            model.undo(assertNotNull(model.deleted.value))
            advanceUntilIdle()
            assertEquals(setOf("a"), model.away.value)
        }

    @Test
    fun aDoubleTapDeletesOnce() =
        runTest {
            open()
            model.delete("session", "a")
            model.delete("session", "a")
            advanceUntilIdle()
            assertEquals(listOf("delete a"), sent)
        }

    /** The message goes at the press, and a second press as it goes sends nothing. */
    @Test
    fun undoGoesOnce() =
        runTest {
            open()
            val deleted = delete("a")
            model.undo(deleted)
            assertNull(model.deleted.value)
            model.undo(deleted)
            model.gone(deleted)
            advanceUntilIdle()
            assertEquals(listOf("delete a", "undo a"), sent)
            assertNull(model.problem.value)
            assertNull(model.deleted.value)
        }

    @Test
    fun oneWhoseTimeIsUpGoes() =
        runTest {
            open()
            val deleted = delete("a")
            model.gone(deleted)
            assertNull(model.deleted.value)
            advanceUntilIdle()
            assertEquals(listOf("delete a"), sent)
        }

    /** The one before it is over: its time running out doesn't take the newer down, and its button does nothing. */
    @Test
    fun aNewerDeleteTakesThePlace() =
        runTest {
            open()
            val first = delete("a")
            val second = delete("b")
            assertNotSame(first, second)
            model.gone(first)
            model.undo(first)
            advanceUntilIdle()
            assertSame(second, model.deleted.value)
            assertEquals(listOf("delete a", "delete b"), sent)
        }

    /** Back, and deleted again: another message, with a time of its own. */
    @Test
    fun theSameRecordDeletedAgainIsSaidAgain() =
        runTest {
            open()
            val first = delete("a")
            model.undo(first)
            advanceUntilIdle()
            assertNotSame(first, delete("a"))
            assertEquals(listOf("delete a", "undo a", "delete a"), sent)
        }

    /** What another device deleted meanwhile, say, or a record Swift won't delete. It's for the lists to say, which read again. */
    @Test
    fun nothingToDeleteIsNothingToSay() =
        runTest {
            open()
            world.revision += 1
            fake.recordAnswers += answer(done = false)
            model.delete("session", "a")
            assertEquals(setOf("a"), model.away.value)
            advanceUntilIdle()
            assertNull(model.deleted.value)
            assertNull(model.problem.value)
            assertEquals(emptySet(), model.away.value)
            assertEquals(world.revision, model.mark?.revision, "the lists read again")
        }

    /** Swift still holds the one before, so its Undo is still up. Tried again, the newer is the one to undo. */
    @Test
    fun aDeleteThatFailsLeavesTheOneBefore() =
        runTest {
            open()
            val first = delete("a")
            fake.recordAnswers += STORAGE
            model.delete("session", "b")
            advanceUntilIdle()
            assertSame(first, model.deleted.value)
            val problem = assertNotNull(model.problem.value)
            assertTrue(problem.write && problem.canTryAgain)

            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("delete a", "delete b", "delete b"), sent)
            assertNull(model.problem.value)
            assertNotSame(first, model.deleted.value)
        }

    @Test
    fun anUndoThatFailsIsTriedAgain() =
        runTest {
            open()
            val deleted = delete("a")
            fake.recordAnswers += STORAGE
            model.undo(deleted)
            advanceUntilIdle()
            assertEquals(true, model.problem.value?.canTryAgain)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("delete a", "undo a", "undo a"), sent)
            assertNull(model.problem.value)
        }

    /** Asked again it would be the same: it's said, and dismissed. */
    @Test
    fun anUndoThatCantBeIsOnlySaid() =
        runTest {
            open()
            val deleted = delete("a")
            fake.recordAnswers += answer(done = false)
            model.undo(deleted)
            advanceUntilIdle()
            val problem = assertNotNull(model.problem.value)
            assertTrue(problem.write)
            assertFalse(problem.canTryAgain)
            assertEquals(BridgeProblem.InvalidInput, problem.problem)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("delete a", "undo a"), sent)
            model.dismiss()
            assertNull(model.problem.value)
        }

    /** As the person pressed them, so what's offered back at the end is what was deleted last. */
    @Test
    fun theyGoInTheOrderTheyWereMade() =
        runTest {
            open()
            val deleted = delete("a")
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            model.undo(deleted)
            model.delete("activity", "b")
            advanceUntilIdle()
            assertEquals(listOf("delete a", "undo a"), sent, "the next waits for its answer")
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf("delete a", "undo a", "delete b"), sent)
            assertEquals("activity", model.deleted.value?.kind)
        }

    /** The person has changed their mind: what's said of the Undo is over, and it isn't sent again. */
    @Test
    fun aDeleteAfterAnUndoThatFailedIsTheOneThatCounts() =
        runTest {
            open()
            val deleted = delete("a")
            fake.recordAnswers += STORAGE
            model.undo(deleted)
            advanceUntilIdle()
            val problem = assertNotNull(model.problem.value)
            delete("a")
            assertNull(model.problem.value)
            assertEquals(listOf("delete a", "undo a", "delete a"), sent)

            // Try again, pressed as the delete was already on its way: it would put back what was just deleted.
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            model.delete("session", "a")
            problem.again()
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals("delete a", sent.last())
        }

    /** Dismissed while it's out again: if that fails too, nobody wants to know. */
    @Test
    fun oneThatWasDismissedIsNotSaidAgain() =
        runTest {
            open()
            fake.recordAnswers += STORAGE
            model.delete("session", "a")
            advanceUntilIdle()
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            fake.recordAnswers += STORAGE
            model.tryAgain()
            advanceUntilIdle()
            model.dismiss()
            hold.complete(Unit)
            advanceUntilIdle()
            assertNull(model.problem.value)
            assertNull(model.deleted.value)
        }

    private val batches
        get() =
            fake.batchCalls.map { call ->
                val ids = call.items.map { it.id }
                "${call.action} ${ids.joinToString("+")}"
            }

    /** The ids the batches went under. */
    private val batchIDs get() = fake.batchCalls.map { it.batchID }.toSet()

    /** Three from the table and one alone after it: each is one call, one message and one Undo, whichever is pressed first. */
    @Test
    fun severalAndOneHaveAnUndoEach() =
        runTest {
            open()
            model.delete(listOf(RecordItem("session", "a"), RecordItem("activity", "b"), RecordItem("session", "c")))
            assertEquals(setOf("a", "b", "c"), model.away.value)
            advanceUntilIdle()
            val several = assertNotNull(model.deleted.value)
            assertEquals(listOf("a", "b", "c"), several.items.map { it.id })
            val one = delete("d")
            assertEquals(listOf("d"), one.items.map { it.id })

            model.undo(one)
            advanceUntilIdle()
            assertEquals(setOf("a", "b", "c"), model.away.value)
            // Its message is over, as any is once a newer one has come.
            model.undo(several)
            advanceUntilIdle()
            assertEquals(listOf("delete a+b+c"), batches)
            assertEquals(listOf("delete d", "undo d"), sent)
        }

    @Test
    fun severalComeBackTogether() =
        runTest {
            open()
            model.delete(listOf(RecordItem("session", "a"), RecordItem("activity", "b")))
            advanceUntilIdle()
            model.undo(assertNotNull(model.deleted.value))
            assertEquals(emptySet(), model.away.value)
            advanceUntilIdle()
            assertEquals(listOf("delete a+b", "undo a+b"), batches)
            assertEquals(1, batchIDs.size, "the Undo names its delete")
            assertNull(model.problem.value)
        }

    /** The Delete key pressed twice, or held: what's away already isn't asked for again. */
    @Test
    fun aSecondPressDeletesNothingMore() =
        runTest {
            open()
            val items = listOf(RecordItem("session", "a"), RecordItem("session", "b"))
            model.delete(items)
            model.delete(items)
            advanceUntilIdle()
            model.delete(items)
            advanceUntilIdle()
            assertEquals(listOf("delete a+b"), batches)
            // One that's left of a selection goes as one.
            model.delete(items + RecordItem("activity", "c"))
            advanceUntilIdle()
            assertEquals(listOf("delete c"), sent)
        }

    @Test
    fun severalThatFailAreAllWhereTheyWere() =
        runTest {
            open()
            fake.batchAnswers += STORAGE
            model.delete(listOf(RecordItem("session", "a"), RecordItem("session", "b")))
            advanceUntilIdle()
            assertEquals(emptySet(), model.away.value)
            assertEquals(true, model.problem.value?.canTryAgain)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("delete a+b", "delete a+b"), batches)
            assertEquals(1, batchIDs.size, "the same one again")
            assertNull(model.problem.value)
            assertEquals(2, assertNotNull(model.deleted.value).items.size)
        }

    private companion object {
        /** `LiftApp.LastDeleted.most`. */
        const val HELD = 8
    }
}
