package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.UUID

/**
 * What was just deleted and can be put back, for the root to say with an Undo ([LiftAppModel.deleted]): a record, or
 * several that went at once. Each delete is one of its own, also of a record deleted before: two of them are never the
 * same message.
 */
class Deleted(
    /** One, or all that went together. */
    val items: List<RecordItem>,
    /** What Swift holds several under. Null for one. */
    internal val batchID: String?,
) {
    /** What it was, "session", "activity", "measurement" or "photo": of several, the first. */
    val kind: String get() = items.first().kind
    val id: String get() = items.first().id
}

/** What a delete and its Undo are both about: a record, or the several that go at once under an id of their own. */
internal data class DeletedRecords(
    val items: List<RecordItem>,
    val batchID: String?,
)

/**
 * The records the person deletes from a list, and their Undo. They're the app model's and not a page's, as Plan's
 * taps are: a delete goes at once, Back is quicker than Swift, and the way to take it back is said wherever the
 * person is by then.
 *
 * They go to Swift one at a time and in the order they were made. The last delete is the one that's offered back, until
 * the answer to the next; Swift holds the ones before it too, for an Undo pressed in that moment or tried again. One about
 * the same record waits for the one before it, and the same again before its answer is a double tap and goes once. What
 * fails is said about the record, whichever of the two it was, until one gets through or the person dismisses it: a
 * delete that comes after an Undo that failed is the one that counts.
 */
internal class Deletes(
    private val scope: CoroutineScope,
    private val model: LiftAppModel,
) {
    /** What Swift is asked: to delete them, or to put them back. */
    private data class Asked(
        val action: String,
        val about: DeletedRecords,
    )

    /** One tap: a delete, or its Undo. */
    private class Tap(
        val asked: Asked,
    ) {
        /** The person let go of it after it failed: if it's out again already and fails, that isn't said. */
        var dismissed = false
    }

    private val last = MutableStateFlow<Deleted?>(null)
    val deleted: StateFlow<Deleted?> = last.asStateFlow()

    private val leftOut = MutableStateFlow(emptySet<String>())

    /**
     * The records a list leaves out from the tap on, whatever it was last sent: one that's deleted, until it's put back or the delete fails or
     * is refused.
     */
    val away: StateFlow<Set<String>> = leftOut.asStateFlow()

    /** The newest tap about each record and each batch, until it's answered. */
    private val newest = mutableMapOf<DeletedRecords, Tap>()
    private val oneAtATime = Mutex()

    fun delete(
        kind: String,
        id: String,
    ) = send(Tap(Asked(DELETE, DeletedRecords(listOf(RecordItem(kind, id)), batchID = null))))

    /**
     * Several at once, with one Undo. One that's away already went with a delete before: what's left of a second press is nothing. One
     * record goes as one.
     */
    fun delete(items: List<RecordItem>) {
        val there = items.distinct().filter { it.id !in leftOut.value }
        if (there.isEmpty()) return
        send(Tap(Asked(DELETE, DeletedRecords(there, UUID.randomUUID().toString().takeIf { there.size > 1 }))))
    }

    /** Once: the answer may be on its way when the button is pressed again, or a newer delete may have come instead. */
    fun undo(deleted: Deleted) {
        if (last.compareAndSet(deleted, null)) send(Tap(Asked(UNDO, DeletedRecords(deleted.items, deleted.batchID))))
    }

    fun gone(deleted: Deleted) {
        last.compareAndSet(deleted, null)
    }

    /**
     * The records have others in their place, and Swift has let go of the deleted ones too. One that was deleted here can be there again, if
     * the backup had it changed since: a list shows what it's sent. A delete that's still out is made after this, and is answered.
     */
    fun forget() {
        last.value = null
        val out = newest.values.map { it.asked }.filter { it.action == DELETE }
        leftOut.update { it intersect out.flatMap { asked -> asked.about.items }.map { item -> item.id }.toSet() }
    }

    private fun send(tap: Tap) {
        leaveOut(tap.asked.about.items, tap.asked.action == DELETE)
        val before = newest.put(tap.asked.about, tap)
        if (before == null) scope.launch { sendNewest(tap.asked.about) }
    }

    private suspend fun sendNewest(about: DeletedRecords) {
        while (true) {
            val asked = newest.getValue(about).asked
            val result = oneAtATime.withLock { ask(asked) }
            // Another one meanwhile goes now, and says how it went.
            val tap = newest.getValue(about)
            if (tap.asked != asked) continue
            newest.remove(about)
            answered(tap, result)
            return
        }
    }

    private suspend fun ask(asked: Asked): BridgeResult<RecordAnswer> {
        val (items, batch) = asked.about
        if (batch != null) return model.records(RecordBatchRequest(asked.action, items, batch))
        val item = items.single()
        return model.recordAnswer(RecordRequest(asked.action, item.kind, item.id))
    }

    private fun answered(
        tap: Tap,
        result: BridgeResult<RecordAnswer>,
    ) {
        val about = tap.asked.about
        val undone = tap.asked.action == UNDO
        when (result) {
            is BridgeResult.Ok -> {
                model.settle(about)
                when {
                    // It isn't there to put back: Swift has let go of it, with eight deleted since. Asked again it's the
                    // same.
                    undone && !result.value.done -> {
                        model.say(about, AppProblem(BridgeProblem.InvalidInput, write = true) {})
                    }

                    !undone && result.value.done -> {
                        last.value = Deleted(about.items, about.batchID)
                    }

                    // Gone by another way, or one that Swift won't delete. The answer has the lists read again, and they
                    // say which.
                    !undone -> {
                        leaveOut(about.items, false)
                    }
                }
            }

            is BridgeResult.Failed -> {
                // It's as it was before the tap.
                leaveOut(about.items, undone)
                val letGo = { tap.dismissed = true }
                if (tap.dismissed) return
                model.say(about, AppProblem(result.problem, write = true, letGo = letGo) { sendAgain(tap) })
            }
        }
    }

    private fun leaveOut(
        items: List<RecordItem>,
        out: Boolean,
    ) {
        val ids = items.map { it.id }.toSet()
        leftOut.update { if (out) it + ids else it - ids }
    }

    /** Try again. With a newer tap about the same record on its way it would undo that. */
    private fun sendAgain(tap: Tap) {
        if (tap.asked.about in newest) return
        tap.dismissed = false
        send(tap)
    }

    private companion object {
        const val DELETE = "delete"
        const val UNDO = "undo"
    }
}
