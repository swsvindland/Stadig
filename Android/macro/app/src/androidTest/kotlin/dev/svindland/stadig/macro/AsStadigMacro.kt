package dev.svindland.stadig.macro

import android.app.Activity
import android.app.Instrumentation
import android.os.Bundle
import android.os.SystemClock
import dev.svindland.stadig.sharing.Family
import dev.svindland.stadig.sharing.InstalledPeerFiles
import dev.svindland.stadig.sharing.PeerReading
import dev.svindland.stadig.sharing.tellOfSharedFiles
import kotlinx.coroutines.runBlocking

/**
 * What Stadig Macro does with the shared files, in its own process and as itself, for `Scripts/build.sh android-family`: Stadig Macro
 * neither writes nor reads any yet. No test, and nothing but that command starts it, with `-e do` and one of these:
 *
 * - `tell`: says that it has written some, as an app does after a write. `told` is when, by the phone's clock.
 * - `read`: reads Stadig Lift's. `read` is the paths that came, or the kind of answer when none did.
 */
class AsStadigMacro : Instrumentation() {
    private var asked: String? = null

    override fun onCreate(arguments: Bundle?) {
        super.onCreate(arguments)
        asked = arguments?.getString("do")
        start()
    }

    override fun onStart() {
        val answer = Bundle()
        when (asked) {
            "tell" -> {
                answer.putString("told", System.currentTimeMillis().toString())
                tellOfSharedFiles(targetContext)
                // The process ends with this, and Stadig Lift is reading from it now: for as long as it gives a reading.
                SystemClock.sleep(A_READING_MILLIS)
            }

            "read" -> {
                answer.putString("read", read())
            }
        }
        finish(Activity.RESULT_OK, answer)
    }

    private fun read(): String =
        when (val reading = runBlocking { InstalledPeerFiles(targetContext, Family.lift).read() }) {
            is PeerReading.Files -> reading.byPath.keys.joinToString(" ")
            PeerReading.NotThere -> "NotThere"
            PeerReading.Failed -> "Failed"
        }

    private companion object {
        const val A_READING_MILLIS = 5_000L
    }
}
