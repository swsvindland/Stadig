package dev.svindland.stadig.files

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** One piece of work with the person's files at a time, in the app's [scope]: it goes on though the page that asked for it has gone. */
class FileWork(
    private val scope: CoroutineScope,
) {
    private val turn = Mutex()
    private val busy = MutableStateFlow(false)
    val working: StateFlow<Boolean> = busy.asStateFlow()

    /** While there's another it isn't done, being the second tap of two, mostly. What it leaves is for [dropped] then, [afterwards]. */
    fun start(
        dropped: (suspend () -> Unit)? = null,
        work: suspend () -> Unit,
    ) {
        if (!busy.compareAndSet(expect = false, update = true)) {
            if (dropped != null) afterwards(dropped)
            return
        }
        scope.launch {
            try {
                turn.withLock { work() }
            } finally {
                busy.value = false
            }
        }
    }

    /** Once what's going on is over, and not as [working]: nobody asked for it or waits for it. */
    fun afterwards(work: suspend () -> Unit) {
        scope.launch { turn.withLock { work() } }
    }
}
