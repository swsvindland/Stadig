package dev.svindland.stadig.sharing

import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.atomic.AtomicInteger
import kotlin.time.Duration
import kotlin.time.TimeSource

/**
 * Reads the other app, one reading at a time, and hands [take] only what differs from what it had last.
 *
 * A reading that takes longer than [limit] is given up: what it got is dropped, and what's held stands. The call into the
 * other app can't be taken back, though, so no other is sent after it until it ends. Nobody is told of a reading that
 * failed (P247): the next one may do better.
 */
class SharedLink(
    private val peer: PeerFiles,
    /**
     * Hands Swift the files, then has it read them. Gives the paths it took or refused for good: one left out is handed over
     * again with the next reading.
     */
    private val take: suspend (Map<String, ByteArray>) -> Set<String>,
    scope: CoroutineScope,
    private val limit: Duration,
) {
    /** Conflated: any number of askings while a reading is under way come to one more. */
    private val askings = Channel<Unit>(Channel.CONFLATED)

    /** Moves on as each reading ends, a given up one too, and as there will be no more of them. */
    private val ended = MutableStateFlow(0)

    /** What [take] has had, by path. Only [reader] touches it. */
    private val held = mutableMapOf<String, ByteArray>()

    /** How often [askAfresh] has been called, and as of which of them [held] is: the other calls come from any thread. */
    private val replaced = AtomicInteger()
    private var heldAsOf = 0

    private val reader: Job =
        scope.launch {
            for (asking in askings) readOnce()
        }

    init {
        // A scope that ended before it had begun a reading.
        val _ = reader.invokeOnCompletion { ended.update { it + 1 } }
    }

    /** Reads now, or once more after the reading that's running. */
    fun ask() {
        val _ = askings.trySend(Unit)
    }

    /**
     * Reads now, and hands over all there is, had or not. For a restore: a backup's copy dated by a clock that was ahead can stand in the
     * place of what [take] had, or the file here be gone or damaged, and the other app's hasn't changed since, so nothing else would bring
     * it back.
     */
    fun askAfresh() {
        val _ = replaced.incrementAndGet()
        ask()
    }

    /**
     * Asks, and returns at the end of a reading or after [atMost], whichever is first, and at once where there will be none. For setup,
     * which may wait a moment.
     */
    suspend fun askAndWait(atMost: Duration) {
        val before = ended.value
        if (!reader.isActive || askings.trySend(Unit).isFailure) return
        val _ = withTimeoutOrNull(atMost) { ended.first { it != before } }
    }

    /** No reading begins after this, and what one under way brings isn't taken. Nobody waits for it any longer. */
    fun close() {
        val _ = askings.close()
        reader.cancel()
        ended.update { it + 1 }
    }

    private suspend fun readOnce() =
        coroutineScope {
            val began = TimeSource.Monotonic.markNow()
            // Beside the wait, not in it: a call stuck in the other app can't be cancelled, and the wait has to end all the same.
            val reading = async { read() }
            try {
                when (val answer = withTimeoutOrNull(limit) { reading.await() }) {
                    is PeerReading.Files -> {
                        val news = takeWhatDiffers(answer.byPath)
                        // For `android-start-times`, which asks for it with `setprop log.tag.SharedFiles DEBUG`.
                        if (Log.isLoggable(TAG, Log.DEBUG)) {
                            val took = began.elapsedNow().inWholeMilliseconds
                            Log.d(TAG, "Read in $took ms, $news of ${answer.byPath.size} files new")
                        }
                    }

                    PeerReading.NotThere, PeerReading.Failed -> {}

                    null -> {
                        // It's to send no more calls than the one it's in.
                        reading.cancel()
                        Log.w(TAG, "The other app took too long, and its answer is dropped")
                    }
                }
            } finally {
                ended.update { it + 1 }
            }
            // And here the scope waits for a reading that was given up, before the next asking is looked at.
        }

    private suspend fun read(): PeerReading =
        try {
            peer.read()
        } catch (failure: Exception) {
            // Closed meanwhile, which is no failure.
            currentCoroutineContext().ensureActive()
            Log.w(TAG, "The other app's files couldn't be read (${failure.javaClass.simpleName})")
            PeerReading.Failed
        }

    /** How many of them did. */
    private suspend fun takeWhatDiffers(files: Map<String, ByteArray>): Int {
        // Looked at before the files are handed over: what's replaced while they are is forgotten by the next reading, these with it.
        val now = replaced.get()
        if (now != heldAsOf) held.clear()
        heldAsOf = now
        val news = files.filter { (path, bytes) -> !bytes.contentEquals(held[path]) }
        if (news.isEmpty()) return 0
        val done =
            try {
                take(news)
            } catch (failure: Exception) {
                currentCoroutineContext().ensureActive()
                Log.w(TAG, "The other app's files couldn't be taken (${failure.javaClass.simpleName})")
                emptySet()
            }
        for ((path, bytes) in news) if (path in done) held[path] = bytes
        return news.size
    }

    private companion object {
        const val TAG = "SharedFiles"
    }
}
