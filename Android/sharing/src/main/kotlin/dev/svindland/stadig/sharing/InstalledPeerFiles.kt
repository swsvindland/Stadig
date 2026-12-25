package dev.svindland.stadig.sharing

import android.content.ContentProviderClient
import android.content.Context
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream

/**
 * The files [family] serves, read through its [SharedFilesProvider]. No line in the log says which file, or what was in
 * it: only how many weren't read, and the kind of failure.
 */
class InstalledPeerFiles(
    context: Context,
    private val family: Family,
) : PeerFiles {
    private val context = context.applicationContext
    private val everyFile = Uri.parse("content://${family.authority}")

    /**
     * Whether the authority belongs to the other app's package, and that package has this app's key. An authority goes to
     * whichever app is installed first with it, so one that isn't the other's is never read.
     */
    override fun isThere(): Boolean {
        val packages = context.packageManager
        val owner = packages.resolveContentProvider(family.authority, 0)?.packageName
        return owner == family.applicationId &&
            packages.checkSignatures(context.packageName, family.applicationId) == PackageManager.SIGNATURE_MATCH
    }

    override suspend fun read(): PeerReading =
        withContext(Dispatchers.IO) {
            try {
                if (isThere()) readAll() else PeerReading.NotThere
            } catch (failure: Exception) {
                // Given up meanwhile, which is no failure.
                ensureActive()
                // Its process died, or it refused. The words could name a file, so only the kind is said.
                Log.w(TAG, "The other app's files couldn't be read (${failure.javaClass.simpleName})")
                PeerReading.Failed
            }
        }

    private suspend fun readAll(): PeerReading {
        // Unstable: with a stable one, Android ends this app too when the other's process dies while it's read.
        val client = context.contentResolver.acquireUnstableContentProviderClient(family.authority)
        if (client == null) {
            Log.w(TAG, "The other app didn't start")
            return PeerReading.Failed
        }
        var unread = 0
        val files =
            client.use {
                buildMap {
                    for (path in family.served) {
                        currentCoroutineContext().ensureActive()
                        try {
                            val bytes = it.bytes(path)
                            if (bytes != null) put(path, bytes) else unread += 1
                        } catch (_: FileNotFoundException) {
                            // It has none yet, or can't open it, which it says in the same way.
                        } catch (_: IOException) {
                            unread += 1
                        }
                    }
                }
            }
        if (unread > 0) Log.w(TAG, "$unread of the other app's files were over the limit or couldn't be read")
        return PeerReading.Files(files)
    }

    /** The file at [path], or null when it's over the limit. */
    private fun ContentProviderClient.bytes(path: String): ByteArray? {
        val file = openFile(everyFile.buildUpon().appendEncodedPath(path).build(), "r") ?: throw FileNotFoundException()
        return ParcelFileDescriptor.AutoCloseInputStream(file).use { it.readAtMost(LARGEST_FILE) }
    }

    /** What the other app says with `notifyChange` on its authority alone, whichever file it wrote. */
    override fun changes(): Flow<Unit> =
        callbackFlow {
            val observer =
                object : ContentObserver(null) {
                    override fun onChange(selfChange: Boolean) {
                        val _ = trySend(Unit)
                    }
                }
            if (!observe(observer)) close()
            awaitClose { context.contentResolver.unregisterContentObserver(observer) }
        }.conflate()

    private fun observe(observer: ContentObserver): Boolean =
        try {
            val there = isThere()
            if (there) context.contentResolver.registerContentObserver(everyFile, true, observer)
            there
        } catch (_: SecurityException) {
            // Removed since it was looked for, or its permission isn't given to this app yet. The next time asks again.
            Log.w(TAG, "The other app can't be listened to")
            false
        }

    private companion object {
        const val TAG = "SharedFiles"

        /** `SharedExchange.largestFile`: more than any of them comes to, and little enough to hold all at once (P260). */
        const val LARGEST_FILE = 4 shl 20
    }
}

/** All of it, or null when there is more than [most]. */
internal fun InputStream.readAtMost(most: Int): ByteArray? {
    val all = ByteArrayOutputStream()
    val some = ByteArray(DEFAULT_BUFFER_SIZE)
    while (true) {
        val count = read(some)
        if (count < 0) return all.toByteArray()
        all.write(some, 0, count)
        if (all.size() > most) return null
    }
}
