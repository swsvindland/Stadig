package dev.svindland.stadig.sharing

import android.content.Context
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.os.Process
import android.system.Os
import android.system.OsConstants
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.io.FileDescriptor
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

/** Stadig Lift's provider, with this test's own package in Stadig Macro's place. */
open class OpenToThisPackage : SharedFilesProvider() {
    override val served = Family.lift.served
    override val reader: String? get() = requireContext().packageName
}

/** The same in this process. */
class OpenHere : OpenToThisPackage()

/** Its first call waits for the test, and all of them are counted. */
class HoldsTheFirstCall : OpenToThisPackage() {
    override fun openFile(
        uri: Uri,
        mode: String,
    ): ParcelFileDescriptor {
        if (calls.incrementAndGet() == 1) check(goOn.await(30, TimeUnit.SECONDS)) { "Nobody let it go on" }
        return super.openFile(uri, mode)
    }

    companion object {
        val calls = AtomicInteger(0)
        val goOn = CountDownLatch(1)
    }
}

/** With the shell in Stadig Macro's place, which has another key. */
class OpenToTheShell : SharedFilesProvider() {
    override val served = Family.lift.served
    override val reader = "com.android.shell"
}

/** Checks nobody: what shows that the shell can read a provider here at all. */
class OpenToAll : SharedFilesProvider() {
    override fun openFile(
        uri: Uri,
        mode: String,
    ): ParcelFileDescriptor =
        ParcelFileDescriptor.open(
            File(sharedFolder(requireContext()), Family.lift.served.first()),
            ParcelFileDescriptor.MODE_READ_ONLY,
        )
}

/** Its process ends with a call still in it. */
class DiesWhenRead : OpenToThisPackage() {
    override fun openFile(
        uri: Uri,
        mode: String,
    ): ParcelFileDescriptor {
        Process.killProcess(Process.myPid())
        error("Still here")
    }
}

/** Every file is the test's pipe, which stays open in the reader for as long as the test likes. */
class OpensAPipe : OpenToThisPackage() {
    override fun openFile(
        uri: Uri,
        mode: String,
    ): ParcelFileDescriptor =
        ParcelFileDescriptor.open(pipeIn(sharedFolder(requireContext())), ParcelFileDescriptor.MODE_READ_ONLY)
}

private fun pipeIn(folder: File) = File(folder, "pipe")

/** This test package's own shared folder, empty at the start and gone at the end. */
class TestFolder {
    val context: Context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = sharedFolder(context)

    fun authority(name: String) = "${context.packageName}.$name"

    /** As Swift writes one: beside it, then renamed into place. */
    fun write(
        path: String,
        content: ByteArray,
    ) {
        val file = File(folder, path)
        val beside = File(folder, "$path.new")
        check(beside.parentFile?.isDirectory == true || beside.parentFile?.mkdirs() == true)
        beside.writeBytes(content)
        check(beside.renameTo(file))
    }

    fun write(
        path: String,
        content: String,
    ) = write(path, content.toByteArray())

    /** A pipe [OpensAPipe] opens, with its writing end: never waited on, so a test that fails doesn't hang in it. */
    fun pipe(): FileDescriptor {
        val pipe = pipeIn(folder)
        check(folder.isDirectory || folder.mkdirs())
        Os.mkfifo(pipe.path, OsConstants.S_IRUSR or OsConstants.S_IWUSR)
        // For both, because a pipe nobody reads yet can't be opened for writing alone without waiting.
        return Os.open(pipe.path, OsConstants.O_RDWR or OsConstants.O_NONBLOCK, 0)
    }

    fun clear() {
        folder.deleteRecursively()
    }
}
