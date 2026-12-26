package dev.svindland.stadig.files

import android.content.ClipData
import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

/** Hands files the app made to another app, by Android's share sheet. What becomes of them there, it doesn't say. */
object ShareFiles {
    /** The sheet for [files], all of one [type]. They're of [AppFiles]' to share: any other has no address, and throws. */
    fun intent(
        context: Context,
        files: List<File>,
        type: String,
    ): Intent {
        val uris = files.map { FileProvider.getUriForFile(context, "${context.packageName}.files", it) }
        val send =
            if (uris.size == 1) {
                Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris.single())
            } else {
                Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
            }
        send.type = type
        // The sheet's own preview reads them too, and the permission goes with the clip.
        send.clipData =
            ClipData.newUri(context.contentResolver, null, uris.first()).apply {
                uris.drop(1).forEach { addItem(ClipData.Item(it)) }
            }
        send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return Intent.createChooser(send, null)
    }
}
