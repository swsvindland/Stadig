package dev.svindland.stadig.sharing

import android.os.ParcelFileDescriptor
import android.os.Process
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.time.Duration.Companion.seconds

/** How long a reading took is in the phone's log for `android-start-times`, and for nobody who hasn't asked for it. */
@RunWith(AndroidJUnit4::class)
class ReadingTimeTest {
    private object Peer : PeerFiles {
        override fun isThere() = true

        override suspend fun read() = PeerReading.Files(mapOf("core/profile.json" to "made up".toByteArray()))

        override fun changes(): Flow<Unit> = emptyFlow()
    }

    @After
    fun askNoLonger() {
        shell("setprop log.tag.SharedFiles \"\"")
    }

    @Test
    fun itIsLoggedOnlyWhenAskedFor() {
        val before = lines().size
        read()
        assertEquals("Nobody asked", before, lines().size)
        shell("setprop log.tag.SharedFiles DEBUG")
        read()
        val told = lines().drop(before)
        assertEquals("$told", 1, told.size)
        // A time and two counts, and nothing of what was in the files.
        assertTrue("$told", Regex(""".*: Read in \d+ ms, 1 of 1 files new""").matches(told.single()))
    }

    private fun read() =
        runBlocking {
            val scope = CoroutineScope(Job() + Dispatchers.IO)
            SharedLink(Peer, take = { it.keys }, scope, limit = 5.seconds).askAndWait(5.seconds)
            scope.cancel()
        }

    /** What this process has logged of a reading so far. */
    private fun lines(): List<String> {
        val log = shell("logcat -d --pid=${Process.myPid()} -s SharedFiles:D")
        return log.lines().filter { " D SharedFiles" in it }
    }

    private fun shell(command: String): String {
        val said = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand(command)
        return ParcelFileDescriptor.AutoCloseInputStream(said).use { it.readBytes().decodeToString() }
    }
}
