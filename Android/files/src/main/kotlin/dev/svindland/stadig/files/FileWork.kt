package dev.svindland.stadig.files

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** One piece of work with the person's files at a time, in the app's [scope]: it goes on though the page that asked for it has gone. */
class FileWork(
    private val scope: CoroutineScope,
) {
    private val busy = MutableStateFlow(false)
    val working: StateFlow<Boolean> = busy.asStateFlow()

    /** Nothing is done while there's another: this is the second tap of two, mostly. */
    fun start(work: suspend () -> Unit) {
        if (!busy.compareAndSet(expect = false, update = true)) return
        scope.launch {
            try {
                work()
            } finally {
                busy.value = false
            }
        }
    }
}
