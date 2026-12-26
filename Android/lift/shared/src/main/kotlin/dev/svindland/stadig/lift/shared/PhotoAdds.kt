package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * The progress photos that were picked, on their way to being kept. They're the app model's and not the page's, as a delete is
 * ([Deletes]): a picture that's still in the cloud takes a while to read, and Back is quicker.
 *
 * A picture's bytes are held here alone, until it's kept or the person lets go of it. So trying again sends the same, by the same id, and
 * one that was kept while its answer was lost isn't kept twice.
 */
internal class PhotoAdds(
    private val scope: CoroutineScope,
    private val model: LiftAppModel,
) {
    private val beingRead = MutableStateFlow(0)

    /** How many pictures are being read. */
    val reading: StateFlow<Int> = beingRead.asStateFlow()

    private val couldNot = MutableStateFlow(false)

    /** Whether one couldn't be read, until the person has seen so ([seen]). There's nothing of it to try again with. */
    val unread: StateFlow<Boolean> = couldNot.asStateFlow()

    /** Keeps the picture that [read] makes, which is null for one that can't be read. */
    fun add(
        request: PhotoRequest,
        read: suspend () -> ByteArray?,
    ) {
        beingRead.update { it + 1 }
        scope.launch {
            val jpeg =
                try {
                    read()
                } finally {
                    beingRead.update { it - 1 }
                }
            if (jpeg == null) couldNot.value = true else Add(request, jpeg).send()
        }
    }

    fun seen() {
        couldNot.value = false
    }

    private inner class Add(
        private val request: PhotoRequest,
        private val jpeg: ByteArray,
    ) {
        private var isOut = false

        /** The person let go of it: if it's out again already and fails, that isn't said. */
        private var dismissed = false

        fun send() {
            dismissed = false
            if (isOut) return
            isOut = true
            scope.launch {
                val answer = model.addPhoto(request, jpeg)
                isOut = false
                when (answer) {
                    is BridgeResult.Ok -> model.settle(request.id)
                    is BridgeResult.Failed -> if (!dismissed) model.say(request.id, problem(answer))
                }
            }
        }

        private fun problem(answer: BridgeResult.Failed) =
            AppProblem(answer.problem, write = true, letGo = { dismissed = true }, again = ::send)
    }
}
