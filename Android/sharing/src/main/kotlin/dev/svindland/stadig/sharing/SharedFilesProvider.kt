package dev.svindland.stadig.sharing

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Binder
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.os.Process
import android.util.Log
import java.io.File
import java.io.FileNotFoundException

/**
 * The folder of the shared files: this app's own and its copies of the other's, under the paths iOS has. Only Swift
 * writes there, each file whole and renamed into place. In `noBackupFilesDir`, which Android never copies to another
 * phone.
 */
fun sharedFolder(context: Context): File = File(context.noBackupFilesDir, "shared")

/** Says that this app has written some of what it serves, to the other app if it's listening ([PeerFiles.changes]). Not which: it reads all of it. */
fun tellOfSharedFiles(context: Context) =
    context.contentResolver.notifyChange(Uri.parse("content://${context.packageName}.shared"), null)

/**
 * Serves this app's own shared files to the other Stadig app: read only, a fixed list of them, and to nobody else.
 *
 * A caller needs two things. Android asks for the first, the manifest's `signature` permission, before it lets anyone
 * reach the provider with anything but [getType]. The second is asked here, of every call that could say anything: that
 * the caller is the other app's package and has this app's signing key. The second is the one that counts, and holds
 * without the first.
 *
 * It runs before `Application.onCreate`, and may be all this process was started for. So it never calls Swift.
 */
open class SharedFilesProvider : ContentProvider() {
    /** The paths this app serves; none in a package that is neither of the two. For tests to say otherwise. */
    internal open val served: List<String>
        get() = Family.of(requireContext().packageName)?.served.orEmpty()

    /** The package that may read them. For tests to say otherwise. */
    internal open val reader: String?
        get() = Family.otherThan(requireContext().packageName)?.applicationId

    /** Touches nothing: this is on the main thread, at the start of every process the app has. */
    override fun onCreate(): Boolean = true

    /**
     * The file at [uri] as it is on disk now: one replaced while it's read is still the old one, whole. A path off the
     * list, any mode but reading and a file that isn't there are all the same answer. What's opened is the list's own
     * path, never one made from the caller's, so no dots or encoded slashes in an address ever reach the disk.
     */
    override fun openFile(
        uri: Uri,
        mode: String,
    ): ParcelFileDescriptor {
        checkCaller()
        val path = served.find { uri.encodedPath == "/$it" }
        val file = path?.let { File(sharedFolder(requireContext()), it) }
        if (mode != "r" || file == null || !file.isFile) throw FileNotFoundException("Nothing is served there")
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    /** Throws for any caller but the other app: its package, with this app's key. Neither alone will do. */
    private fun checkCaller() {
        val packages = requireContext().packageManager
        val caller = Binder.getCallingUid()
        val isTheOther = reader in packages.getPackagesForUid(caller).orEmpty()
        val hasOurKey = packages.checkSignatures(Process.myUid(), caller) == PackageManager.SIGNATURE_MATCH
        if (isTheOther && hasOurKey) return
        Log.w(TAG, "A caller that isn't the other Stadig app was refused")
        throw SecurityException("Only the other Stadig app may read here")
    }

    /**
     * Nothing, to anyone: Android itself asks this for callers it doesn't name, so there is no one to check. It asks for an
     * app without the permission too, and starts this process for it, which the manifest can't prevent.
     */
    override fun getType(uri: Uri): String? = null

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor? {
        checkCaller()
        return null
    }

    override fun insert(
        uri: Uri,
        values: ContentValues?,
    ): Uri? {
        checkCaller()
        return null
    }

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int {
        checkCaller()
        return 0
    }

    override fun delete(
        uri: Uri,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int {
        checkCaller()
        return 0
    }

    override fun call(
        method: String,
        arg: String?,
        extras: Bundle?,
    ): Bundle? {
        checkCaller()
        return null
    }

    private companion object {
        const val TAG = "SharedFiles"
    }
}
