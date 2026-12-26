package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.ActionRow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.BuildConfig
import dev.svindland.stadig.lift.plan.PlanRow
import dev.svindland.stadig.lift.shared.DataState
import dev.svindland.stadig.lift.shared.DataText
import dev.svindland.stadig.lift.shared.DataWork
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * "Your data": the CSV files and a backup, each made first and then saved or shared, and a restore. The app model does the work
 * ([DataWork]), so it goes on when Settings is left.
 */
@Composable
internal fun ColumnScope.DataSection(data: DataWork) {
    val state by data.state.collectAsStateWithLifecycle(DataState.NOTHING)
    val others = remember(data) { OtherApps(data) }
    val pickers = rememberDataPickers(data, others)
    // Each row's place is another's as the work goes on.
    val step = Triple(state.working, state.message, others.were)
    SettingsSection(
        stringResource(SharedR.string.settings_data),
        stringResource(SharedR.string.settings_data_detail),
    ) {
        Tables(state, data, pickers, others, step)
        Backup(state, data, pickers, others, step)
        DataRow(
            stringResource(SharedR.string.data_restore),
            "settings.restore",
            enabled = !state.working,
            step,
            onClick = pickers.restore,
        )
        if (state.working) Working()
    }
    if (BuildConfig.DEBUG) {
        val files = rememberAppFiles()
        SettingsSection(stringResource(SharedR.string.settings_debug)) {
            val words = stringResource(SharedR.string.data_erase)
            DataRow(words, "settings.erase", !state.working, step, destructive = true) { data.erase(files) }
        }
    }
    DataMessages(state, data)
}

/**
 * The welcome's: on a new phone a backup is the only way to what the person had, and once they've set up here, those answers and their
 * assessment are newer than the backup's and stay in front of them.
 */
@Composable
internal fun RestoreOnTheWelcome(
    data: DataWork,
    state: DataState,
) {
    val others = remember(data) { OtherApps(data) }
    if (state.working) {
        Working()
    } else {
        InkSecondaryButton(
            stringResource(SharedR.string.data_restore),
            testTag = "onboarding.restore",
            onClick = rememberRestorePicker(data, others),
            modifier = Modifier.ignoringSecondTap(state.message to others.were),
        )
    }
    DataMessages(state, data)
}

@Composable
private fun Tables(
    state: DataState,
    data: DataWork,
    pickers: DataPickers,
    others: OtherApps,
    step: Any,
) {
    val files = rememberAppFiles()
    val count = state.tables.size
    if (count == 0) {
        DataRow(stringResource(SharedR.string.data_export_csv), "settings.exportCSV", !state.working, step) {
            data.makeTables(files)
        }
        return
    }
    DataRow(
        pluralStringResource(SharedR.plurals.data_save_csv, count, count),
        "settings.saveCSV",
        !state.working,
        step,
        onClick = pickers.saveTables,
    )
    val share = rememberShare(TABLE_TYPE, others)
    val words = pluralStringResource(SharedR.plurals.data_share_csv, count, count)
    DataRow(words, "settings.shareCSV", !state.working, step) {
        data.shareTables(files, share)
    }
}

@Composable
private fun Backup(
    state: DataState,
    data: DataWork,
    pickers: DataPickers,
    others: OtherApps,
    step: Any,
) {
    val files = rememberAppFiles()
    val backup = state.backup
    if (backup == null) {
        DataRow(stringResource(SharedR.string.data_make_backup), "settings.backup", !state.working, step) {
            data.makeBackup(files)
        }
        return
    }
    DataRow(stringResource(SharedR.string.data_save_backup), "settings.saveBackup", !state.working, step) {
        pickers.saveBackup(backup.name)
    }
    val share = rememberShare(BACKUP_TYPE, others)
    DataRow(stringResource(SharedR.string.data_share_backup), "settings.shareBackup", !state.working, step) {
        data.shareBackup(files, share)
    }
}

/** A row that does something with the person's files, and not for the second tap of two when the first brought the [step]. */
@Composable
internal fun DataRow(
    words: String,
    tag: String,
    enabled: Boolean,
    step: Any,
    destructive: Boolean = false,
    onClick: () -> Unit,
) = ActionRow(tag, onClick, Modifier.ignoringSecondTap(step), enabled) {
    BasicText(
        words,
        Modifier.weight(1f),
        style = TextStyle(fontSize = 17.sp, color = (if (destructive) Ink.bad else Ink.text).resolve()),
    )
}

/** Said once by a screen reader, as it comes. */
@Composable
internal fun Working(modifier: Modifier = Modifier) =
    PlanRow(
        modifier.testTag("settings.working").semantics(mergeDescendants = true) {
            liveRegion = LiveRegionMode.Polite
        },
    ) {
        CircularProgressIndicator(Modifier.size(20.dp), color = Ink.text2.resolve(), strokeWidth = 2.dp)
        BasicText(
            stringResource(SharedR.string.data_working),
            style = TextStyle(fontSize = 15.sp, color = Ink.text2.resolve()),
        )
    }

/** What became of it, over whichever page shows it, and of what was being saved when the app was last ended. */
@Composable
internal fun DataMessages(
    state: DataState,
    data: DataWork,
) {
    val files = rememberAppFiles()
    LaunchedEffect(data, files) { data.lookBack(files) }
    val message = state.message ?: return
    val words = DataText.said(message, strings())
    val read = { data.read(files) }
    DataDialog(onDismiss = read, buttons = {
        InkButton(
            stringResource(SharedR.string.data_ok),
            enabled = true,
            testTag = "settings.messageOK",
            onClick = read,
        )
    }) { DialogWords(stringResource(SharedR.string.data_title), words) }
}
