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

/**
 * A record that was just deleted and can be put back, for the root to say with an Undo ([LiftAppModel.deleted]). Each
 * delete is one of its own, also of a record deleted before: two of them are never the same message.
 */
class Deleted(
    /** What it was, "session", "activity", "measurement" or "photo", which is all that's said of it. */
    val kind: String,
    val id: String,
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
    /** One tap: a delete, or its Undo. */
    private class Tap(
        val request: RecordRequest,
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

    /** The newest tap about each record, until it's answered. */
    private val newest = mutableMapOf<RecordRequest, Tap>()
    private val oneAtATime = Mutex()

    fun delete(
        kind: String,
        id: String,
    ) = send(Tap(RecordRequest(DELETE, kind, id)))

    /** Once: the answer may be on its way when the button is pressed again, or a newer delete may have come instead. */
    fun undo(deleted: Deleted) {
        if (last.compareAndSet(deleted, null)) send(Tap(RecordRequest(UNDO, deleted.kind, deleted.id)))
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
        val out = newest.values.map { it.request }.filter { it.action == DELETE }
        leftOut.update { it intersect out.map { request -> request.id }.toSet() }
    }

    private fun send(tap: Tap) {
        leaveOut(tap.request.id, tap.request.action == DELETE)
        val before = newest.put(tap.request.about, tap)
        if (before == null) scope.launch { sendNewest(tap.request.about) }
    }

    private suspend fun sendNewest(about: RecordRequest) {
        while (true) {
            val request = newest.getValue(about).request
            val result = oneAtATime.withLock { model.recordAnswer(request) }
            // Another one meanwhile goes now, and says how it went.
            val tap = newest.getValue(about)
            if (tap.request != request) continue
            newest.remove(about)
            answered(tap, result)
            return
        }
    }

    private fun answered(
        tap: Tap,
        result: BridgeResult<RecordAnswer>,
    ) {
        val about = tap.request.about
        val undone = tap.request.action == UNDO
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
                        last.value = Deleted(tap.request.kind, tap.request.id)
                    }

                    // Gone by another way, or one that Swift won't delete. The answer has the lists read again, and they
                    // say which.
                    !undone -> {
                        leaveOut(tap.request.id, false)
                    }
                }
            }

            is BridgeResult.Failed -> {
                // It's as it was before the tap.
                leaveOut(tap.request.id, undone)
                val letGo = { tap.dismissed = true }
                if (tap.dismissed) return
                model.say(about, AppProblem(result.problem, write = true, letGo = letGo) { sendAgain(tap) })
            }
        }
    }

    private fun leaveOut(
        id: String,
        out: Boolean,
    ) = leftOut.update { if (out) it + id else it - id }

    /** Try again. With a newer tap about the same record on its way it would undo that. */
    private fun sendAgain(tap: Tap) {
        if (tap.request.about in newest) return
        tap.dismissed = false
        send(tap)
    }

    private companion object {
        const val DELETE = "delete"
        const val UNDO = "undo"

        /** The record, whichever of the two is asked. */
        val RecordRequest.about: RecordRequest get() = copy(action = "")
    }
}
