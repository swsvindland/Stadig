package dev.svindland.stadig.lift.shared

import android.util.Log
import kotlinx.coroutines.flow.Flow
import kotlin.time.Duration

/**
 * Takes in files Stadig Macro shares, by path, and has them read. Gives the paths that are done with: one left out is handed over again with
 * the next reading.
 */
typealias TakesFiles = suspend (Map<String, ByteArray>) -> Set<String>

/**
 * Stadig Macro on this phone, as [LiftAppModel] asks after it. The phone app's is `:sharing`'s link. It isn't named here, because the watch's
 * app is built on this module too, and `:sharing` would bring it a provider of files it doesn't have.
 */
interface MacroLink {
    /** Whether it's here to be read: installed, and with this app's key. */
    fun isThere(): Boolean

    /** Reads it now, or once more after the reading that's running. */
    fun ask()

    /** Reads it now, and has all of it taken again: after a restore, which can leave another copy in the files than the one it had. */
    fun askAfresh()

    /** Asks, and returns at the end of a reading or after [atMost], whichever is first. */
    suspend fun askAndWait(atMost: Duration)

    /** One for each time it says something changed, while collected. */
    fun changes(): Flow<Unit>

    fun close()
}

/**
 * Tells Stadig Macro of what this app writes in the shared files, once Swift is done with the call that wrote it. That call's answer stands
 * if the telling fails: what it saved is saved, and Stadig Macro reads the files when it's next opened.
 */
internal class OwnWrites(
    private val told: () -> Unit,
) {
    private var count = 0L

    /** Swift has written [now] of them by now, since it was opened. */
    fun are(now: Long) {
        if (now == count) return
        count = now
        try {
            told()
        } catch (failure: RuntimeException) {
            Log.w("OwnWrites", "Stadig Macro couldn't be told of a write (${failure.javaClass.simpleName})")
        }
    }
}
