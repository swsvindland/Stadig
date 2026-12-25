package dev.svindland.stadig.sharing

import android.app.ActivityManager
import android.net.Uri
import android.os.Process
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.FileDescriptor
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

/** The other app's files read across to another process, on a device. */
@RunWith(AndroidJUnit4::class)
class InstalledPeerFilesTest {
    private val folder = TestFolder()

    @Before
    fun emptyTheFolder() = folder.clear()

    @After
    fun emptyItAgain() = folder.clear()

    private fun peer(
        provider: String,
        applicationId: String = folder.context.packageName,
    ) = InstalledPeerFiles(
        folder.context,
        Family(applicationId, folder.authority(provider), Family.lift.served),
    )

    private fun read(peer: PeerFiles): PeerReading = runBlocking { withTimeout(30.seconds) { peer.read() } }

    private fun files(peer: PeerFiles): Map<String, ByteArray> = (read(peer) as PeerReading.Files).byPath

    @Test
    fun whatItHasComesAndWhatItLacksIsLeftOut() {
        val peer = peer("open")
        assertTrue(peer.isThere())
        assertEquals("A folder that isn't there yet", emptySet<String>(), files(peer).keys)

        val summary = ByteArray(300_000) { (it % 251).toByte() }
        folder.write("core/profile.json", "the profile")
        folder.write("apps/liftTrack/summary.json", summary)
        // Not one of its own, so not asked for.
        folder.write("apps/macroTrack/nutrition.json", "the plan")
        val read = files(peer)
        assertEquals(setOf("core/profile.json", "apps/liftTrack/summary.json"), read.keys)
        assertEquals("the profile", read.getValue("core/profile.json").decodeToString())
        assertArrayEquals(summary, read.getValue("apps/liftTrack/summary.json"))
    }

    @Test
    fun aFileOverTheLimitIsLeftOutAndTheRestCome() {
        folder.write("core/profile.json", ByteArray((4 shl 20) + 1))
        folder.write("core/life-modes.json", ByteArray(4 shl 20))
        folder.write("core/calendar.json", "the calendar")
        assertEquals(setOf("core/life-modes.json", "core/calendar.json"), files(peer("open")).keys)
    }

    /** Whoever is installed first has the authority. */
    @Test
    fun anAuthorityAnotherAppTookIsNotThere() {
        folder.write("core/profile.json", "the profile")
        val taken = peer("open", applicationId = "dev.svindland.stadig.macro")
        assertFalse(taken.isThere())
        assertEquals(PeerReading.NotThere, read(taken))
    }

    /** Android's own settings: the package and the authority are as they should be, and the key isn't this app's. */
    @Test
    fun anotherKeyIsNotThere() {
        assertNotNull("It can be seen", folder.context.packageManager.resolveContentProvider("settings", 0))
        val settings = Family("com.android.providers.settings", "settings", listOf("system"))
        assertFalse(InstalledPeerFiles(folder.context, settings).isThere())
        assertEquals(PeerReading.NotThere, read(InstalledPeerFiles(folder.context, settings)))
    }

    @Test
    fun anAppThatIsntInstalledIsNotThere() {
        val nobody = peer("nobody")
        assertFalse(nobody.isThere())
        assertEquals(PeerReading.NotThere, read(nobody))
    }

    /** It has the authority and the key, and says no: what's held stands, as with a crash. */
    @Test
    fun aRefusalIsAFailure() {
        folder.write("core/profile.json", "the profile")
        assertEquals(PeerReading.Failed, read(peer("shell")))
    }

    @Test
    fun anAppThatDiesWhileItsReadIsAFailureAndThisOneGoesOn() {
        folder.write("core/profile.json", "the profile")
        val before = Process.myPid()
        repeat(2) { assertEquals(PeerReading.Failed, read(peer("dies"))) }
        assertEquals(before, Process.myPid())
        assertEquals(setOf("core/profile.json"), files(peer("open")).keys)
    }

    /**
     * With one of its files still open here. Where the client isn't unstable, Android ends this process as it hears of the
     * death; in the test above the reader has mostly let go before that.
     */
    @Test
    fun anAppThatDiesWithItsFileOpenHereDoesntTakeThisOneAlong() =
        runBlocking {
            val pipe = folder.pipe()
            val reading = async(Dispatchers.IO) { peer("pipe").read() }
            try {
                withTimeout(30.seconds) {
                    // More than a pipe holds, so it has gone in only once the other end is being read.
                    var left = 1 shl 18
                    while (left > 0) left -= written(pipe, left)
                    Process.killProcess(checkNotNull(processOf("pipe")))
                    // Android takes a dead process off this list after it has seen to those that depend on it.
                    while (processOf("pipe") != null) delay(20.milliseconds)
                }
            } finally {
                Os.close(pipe)
            }
            assertEquals("The next file isn't there to be had", PeerReading.Failed, reading.await())
        }

    /** The other app is left alone from then on, but for the call it's in. */
    @Test
    fun aClosedLinkSendsNoFurtherCall() =
        runBlocking {
            folder.write("core/profile.json", "the profile")
            val scope = CoroutineScope(Job() + Dispatchers.Default)
            val link =
                SharedLink(
                    peer("holds"),
                    take = { error("It took what came after the close") },
                    scope,
                    limit = 30.seconds,
                )
            link.ask()
            withTimeout(30.seconds) {
                while (HoldsTheFirstCall.calls.get() == 0) delay(20.milliseconds)
                link.close()
                HoldsTheFirstCall.goOn.countDown()
                scope.coroutineContext.job.children
                    .forEach { it.join() }
            }
            assertEquals(1, HoldsTheFirstCall.calls.get())
        }

    /** How much of [most] bytes the pipe took; none while it's full. */
    private suspend fun written(
        pipe: FileDescriptor,
        most: Int,
    ): Int =
        try {
            Os.write(pipe, ByteArray(most), 0, most)
        } catch (full: ErrnoException) {
            if (full.errno != OsConstants.EAGAIN) throw full
            delay(20.milliseconds)
            0
        }

    /** The process this package's provider of that name runs in, while it does. */
    private fun processOf(name: String): Int? =
        folder.context
            .getSystemService(ActivityManager::class.java)
            .runningAppProcesses
            .orEmpty()
            .find { it.processName == "${folder.context.packageName}:$name" }
            ?.pid

    /** It says so on its authority alone, whichever file it wrote. */
    @Test
    fun itsNewsComesWhileItsListenedTo() =
        runBlocking {
            val said = CompletableDeferred<Unit>()
            val listening = launch(Dispatchers.Default) { peer("open").changes().collect { said.complete(Unit) } }
            withTimeout(30.seconds) {
                // Said until it's heard: nothing tells when the listening has begun.
                while (!said.isCompleted) {
                    folder.context.contentResolver.notifyChange(
                        Uri.parse("content://${folder.authority("open")}"),
                        null,
                    )
                    delay(50.milliseconds)
                }
            }
            listening.cancel()
        }

    @Test
    fun withNobodyToListenToItEndsQuietly() =
        runBlocking {
            for (peer in listOf(peer("nobody"), peer("open", applicationId = "dev.svindland.stadig.macro"))) {
                assertEquals(emptyList<Unit>(), withTimeout(30.seconds) { peer.changes().toList() })
            }
        }
}
