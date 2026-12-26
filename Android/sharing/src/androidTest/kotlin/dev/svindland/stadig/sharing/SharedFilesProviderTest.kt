package dev.svindland.stadig.sharing

import android.content.ContentValues
import android.net.Uri
import android.os.ParcelFileDescriptor
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.io.FileNotFoundException

/** Who gets what from the provider, on a device: through Android's own checks, and past them to the one in code. */
@RunWith(AndroidJUnit4::class)
class SharedFilesProviderTest {
    private val folder = TestFolder()
    private val resolver = folder.context.contentResolver

    /** Beside the shared folder, as the app's own store is. */
    private val store = File(folder.context.noBackupFilesDir, "lift.sqlite")

    @Before
    fun fillTheFolder() {
        folder.clear()
        folder.write(PROFILE, "the profile")
        store.writeText("the store")
    }

    @After
    fun emptyIt() {
        folder.clear()
        store.delete()
    }

    private fun address(
        provider: String,
        path: String = PROFILE,
    ): Uri = Uri.parse("content://${folder.authority(provider)}/$path")

    private fun open(
        uri: Uri,
        mode: String = "r",
    ): ParcelFileDescriptor = checkNotNull(resolver.openFileDescriptor(uri, mode))

    private fun read(uri: Uri): ByteArray = ParcelFileDescriptor.AutoCloseInputStream(open(uri)).use { it.readBytes() }

    /** What the shell, which has neither the permission nor the key, prints for `content read`. */
    private fun shellReads(uri: Uri): String {
        val printed =
            InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand("content read --uri $uri")
        return ParcelFileDescriptor.AutoCloseInputStream(printed).use { it.readBytes().decodeToString() }
    }

    @Test
    fun aServedFileComesWhole() {
        val big = ByteArray(1 shl 20) { (it % 251).toByte() }
        folder.write("apps/liftTrack/summary.json", big)
        assertArrayEquals(big, read(address("open", "apps/liftTrack/summary.json")))
        assertEquals("the profile", read(address("open")).decodeToString())
    }

    @Test
    fun aPathNotOnTheListDoesnt() {
        // Each of these is there on the disk, so only the list keeps it back.
        folder.write("apps/macroTrack/nutrition.json", "Stadig Macro's plan")
        folder.write("core/other.json", "something else")
        folder.write(".hidden/core/profile.json", "a hidden folder's")
        for (path in listOf(
            "../lift.sqlite",
            "core/../../lift.sqlite",
            "..%2Flift.sqlite",
            "core%2Fprofile.json",
            "core/./profile.json",
            "core/../core/profile.json",
            ".hidden/core/profile.json",
            "apps/macroTrack/nutrition.json",
            "core/other.json",
            "core/profile.json/",
            "core/profile.json%00",
            "core",
            "",
        )) {
            for (mode in listOf("r", "w", "rw")) {
                assertThrows("$path in $mode", FileNotFoundException::class.java) {
                    open(address("open", path), mode).close()
                }
            }
        }
        // On the list, and not written yet.
        assertThrows(FileNotFoundException::class.java) { open(address("open", "core/calendar.json")).close() }
    }

    @Test
    fun nothingCanBeWritten() {
        for (mode in listOf("w", "rw", "wt", "wa", "rwt")) {
            assertThrows(mode, FileNotFoundException::class.java) { open(address("open"), mode).close() }
        }
        val uri = address("open")
        val values = ContentValues().apply { put("name", "value") }
        assertNull(resolver.insert(uri, values))
        assertEquals(0, resolver.update(uri, values, null, null))
        assertEquals(0, resolver.delete(uri, null, null))
        assertNull(resolver.call(uri, "write", null, null))
        assertNull(resolver.query(uri, null, null, null, null))
        assertNull(resolver.getType(uri))
        // What it does open can't be written through either.
        val file = open(uri)
        assertThrows(java.io.IOException::class.java) {
            ParcelFileDescriptor.AutoCloseOutputStream(file).use { it.write(1) }
        }
        assertEquals("the profile", read(uri).decodeToString())
    }

    /** By Android at the permission, and by the provider where there is none: the shell has another key. */
    @Test
    fun theShellIsRefused() {
        assertEquals("The shell can read what anyone may", "the profile", shellReads(address("all")))
        assertEquals("Its permission", "", shellReads(address("open")))
        assertEquals("Its key", "", shellReads(address("shell")))
        assertEquals("The module's own, as the apps have it", "", shellReads(address("shared")))
    }

    /** This package has the key, and isn't the one that may read: neither of the two checks is enough alone. */
    @Test
    fun theKeyAloneIsRefused() {
        val uri = address("shell")
        val values = ContentValues()
        assertThrows(SecurityException::class.java) { open(uri).close() }
        assertThrows(SecurityException::class.java) { open(uri, "w").close() }
        assertThrows(SecurityException::class.java) { resolver.query(uri, null, null, null, null)?.close() }
        assertThrows(SecurityException::class.java) { resolver.insert(uri, values) }
        assertThrows(SecurityException::class.java) { resolver.update(uri, values, null, null) }
        assertThrows(SecurityException::class.java) { resolver.delete(uri, null, null) }
        assertThrows(SecurityException::class.java) { resolver.call(uri, "read", null, null) }
        assertNull(resolver.getType(uri))
    }

    /** A build under another application id, as the Drive check's is, has the apps' key and is neither. */
    @Test
    fun aPackageThatIsNeitherAppServesNobody() {
        assertThrows(SecurityException::class.java) { open(address("shared")).close() }
    }

    @Test
    fun aFileReplacedWhileItsReadComesWhole() {
        val before = ByteArray(1 shl 20) { 1 }
        val after = ByteArray(1 shl 19) { 2 }
        folder.write(PROFILE, before)
        ParcelFileDescriptor.AutoCloseInputStream(open(address("open"))).use { reading ->
            val begun = ByteArray(1000)
            assertEquals(begun.size, reading.read(begun))
            folder.write(PROFILE, after)
            assertArrayEquals(before, begun + reading.readBytes())
        }
        assertArrayEquals(after, read(address("open")))
    }

    /** In this process, whose libraries this can look at. That the apps' own start loads none is DeviceZoneFirstAnswerTest's. */
    @Test
    fun itAnswersWithNoSwiftLoaded() {
        assertEquals("the profile", read(address("here")).decodeToString())
        // A library an app packs is mapped from its APK, or from beside it when Android unpacked it.
        val code = File("/proc/self/maps").readLines().filter { "r-xp" in it }
        assertTrue("The process has code to look at", code.any { it.endsWith(".so") })
        val own = code.filter { folder.context.packageName in it && (it.endsWith(".apk") || it.endsWith(".so")) }
        assertEquals("No library of this app's own", emptyList<String>(), own)
    }

    private companion object {
        const val PROFILE = "core/profile.json"
    }
}
