package dev.svindland.stadig.lift.settings

import android.content.ActivityNotFoundException
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.files.AppFiles
import dev.svindland.stadig.files.DocumentWriter
import dev.svindland.stadig.files.PickedDocument
import dev.svindland.stadig.files.PickedFolder
import dev.svindland.stadig.files.ShareFiles
import dev.svindland.stadig.lift.shared.DataWork
import java.io.File
import dev.svindland.stadig.lift.shared.R as SharedR

/** Where the files the app makes lie. */
@Composable
internal fun rememberAppFiles(): AppFiles {
    val context = LocalContext.current
    return remember(context) { AppFiles(context.applicationContext) }
}

/**
 * What opens over the app from the rows here and belongs to another: Android's pickers and its share sheet. The second tap of two would open
 * another over the first, so the rows hold theirs back by how many there [were].
 */
@Stable
internal class OtherApps(
    private val data: DataWork,
) {
    var were by mutableIntStateOf(0)
        private set

    fun open(launch: () -> Unit) {
        were++
        try {
            launch()
        } catch (_: ActivityNotFoundException) {
            data.hasNoFilesApp()
        }
    }
}

/** Android's own pickers, each opened by its row. One that's cancelled does nothing and says nothing. */
internal class DataPickers(
    val saveBackup: (name: String) -> Unit,
    val saveTables: () -> Unit,
    val restore: () -> Unit,
)

@Composable
internal fun rememberDataPickers(
    data: DataWork,
    others: OtherApps,
): DataPickers {
    val context = LocalContext.current.applicationContext
    val files = rememberAppFiles()
    val resolver = context.contentResolver
    val writer = remember { DocumentWriter() }
    val backup =
        rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument(BACKUP_TYPE)) { uri ->
            if (uri != null) data.saveBackup(files, writer, PickedDocument(resolver, uri))
        }
    val tables =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
            if (uri != null) {
                val folder = PickedFolder(resolver, uri)
                data.saveTables(files, writer) { name -> folder.create(name, TABLE_TYPE) }
            }
        }
    val restore = rememberRestorePicker(data, others)
    return remember(backup, tables, restore, others) {
        DataPickers(
            saveBackup = { name -> others.open { backup.launch(name) } },
            saveTables = { others.open { tables.launch(null) } },
            restore = restore,
        )
    }
}

/**
 * Asks for a backup, and restores it. What a restore gives up trying is said before the picker opens, asked as it's tapped: it can change
 * at any time. No picker knows a backup's extension, so it offers every file and Swift refuses what isn't one.
 */
@Composable
internal fun rememberRestorePicker(
    data: DataWork,
    others: OtherApps,
): () -> Unit {
    val resolver = LocalContext.current.applicationContext.contentResolver
    val files = rememberAppFiles()
    var asking by rememberSaveable { mutableStateOf(false) }
    val picker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null) data.restore(files, PickedDocument(resolver, uri))
        }
    val pick = { others.open { picker.launch(arrayOf("*/*")) } }
    if (asking) {
        val words = stringResource(SharedR.string.data_restore_lets_go)
        DataDialog(onDismiss = { asking = false }, buttons = {
            InkButton(
                stringResource(SharedR.string.data_restore_go_on),
                enabled = true,
                testTag = "settings.restoreGoOn",
                onClick = {
                    asking = false
                    pick()
                },
            )
            InkSecondaryButton(
                stringResource(SharedR.string.sheet_cancel),
                testTag = "settings.restoreCancel",
                onClick = { asking = false },
            )
        }) { DialogWords(stringResource(SharedR.string.data_restore), words) }
    }
    return remember(picker, data, others) { { if (data.restoreLetsGo) asking = true else pick() } }
}

/** Shares files of one [type] by Android's sheet. */
@Composable
internal fun rememberShare(
    type: String,
    others: OtherApps,
): (List<File>) -> Unit {
    val context = LocalContext.current
    return remember(context, type, others) {
        { files -> others.open { context.startActivity(ShareFiles.intent(context, files, type)) } }
    }
}

/** What Android's own files app leaves the name alone for: with a type it knows, it would add that type's extension. */
internal const val BACKUP_TYPE = "application/octet-stream"
internal const val TABLE_TYPE = "text/csv"
