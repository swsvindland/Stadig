package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeResult
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What a person is told of a backup. */
class DataTextTest {
    private val strings = XmlStrings()
    private val answer = golden<RestoreAnswer>("restore-answer.json")

    private fun said(answer: RestoreAnswer) = DataText.restored(BridgeResult.Ok(answer), strings)

    @Test
    fun aRestoreSaysHowMuchCameIn() {
        assertEquals("Restored 412 records.", said(answer))
        assertEquals("Restored 1 record.", said(answer.copy(records = 1)))
        assertEquals("Restored 0 records.", said(answer.copy(records = 0)))
    }

    /** Swift's words. */
    @Test
    fun aFileThatCantBeRestoredSaysWhy() {
        assertEquals("This file isn't a Stadig backup.", said(golden("restore-refused.json")))
    }

    /** It's in, and the words mustn't have anyone think that it isn't, or that the file is bad. */
    @Test
    fun aRestoreThatWasntReadBackIsSaidToBeIn() {
        val words =
            "The backup was restored, but Stadig Lift couldn't read it back. Restore the same file again; nothing is lost by it."
        assertEquals(words, said(golden("restore-unread.json")))
    }

    @Test
    fun whatARestoreGivesUpIsSaidFirst() {
        assertEquals(
            "What couldn't be saved before this won't be tried again.",
            DataText.beforeRestoring(letsGo = true, strings),
        )
        assertNull(DataText.beforeRestoring(letsGo = false, strings))
    }

    @Test
    fun aRestoreThatNeverWentInSaysNothingWasChanged() {
        val words = "The backup couldn't be restored, and nothing here was changed. Try again."
        assertEquals(words, DataText.restored(STORAGE, strings))
    }

    @Test
    fun whatBecameOfAFileIsSaid() {
        fun said(message: DataMessage) = DataText.said(message, strings)
        assertEquals("Restored 412 records.", said(DataMessage.Restored(BridgeResult.Ok(answer))))
        // Swift's own words for it, which it never saw.
        assertEquals(
            said(DataMessage.Restored(BridgeResult.Ok(golden("restore-refused.json")))),
            said(DataMessage.NoBackup),
        )
        assertEquals("Backup saved.", said(DataMessage.Saved(Made.BACKUP)))
        assertEquals("CSV files saved.", said(DataMessage.Saved(Made.TABLES)))
        assertEquals("The backup couldn't be made. Try again.", said(DataMessage.NotMade(Made.BACKUP)))
        assertEquals("The CSV files couldn't be made. Try again.", said(DataMessage.NotMade(Made.TABLES)))
        assertEquals("The backup wasn't saved.", said(DataMessage.NotSaved(Made.BACKUP, partLeft = false)))
        assertEquals("The CSV files weren't saved.", said(DataMessage.NotSaved(Made.TABLES, partLeft = false)))
        assertEquals(
            "The backup wasn't saved. The file that's there may not be complete: delete it.",
            said(DataMessage.NotSaved(Made.BACKUP, partLeft = true)),
        )
        assertEquals(
            "The CSV files weren't saved. What's there of them may not be complete: delete it.",
            said(DataMessage.NotSaved(Made.TABLES, partLeft = true)),
        )
        val replaced = DataMessage.NotSaved(Made.BACKUP, partLeft = false, oldGone = true)
        assertEquals("The backup wasn't saved. The file it was to replace is gone.", said(replaced))
        // A part that's there has to go, whatever it was written over.
        assertEquals(said(replaced.copy(partLeft = true, oldGone = false)), said(replaced.copy(partLeft = true)))
        assertEquals("No app on this phone can open or save files.", said(DataMessage.NoFilesApp))
    }

    /** The file may be a whole one, last week's too, so nobody is told to delete it. */
    @Test
    fun whatWasCutOffIsntSaidToBeBad() {
        assertEquals(
            "Stadig Lift was closed while it was saving a backup. The file may not be complete: save the backup again.",
            DataText.said(DataMessage.CutOff(Made.BACKUP), strings),
        )
        assertEquals(
            "Stadig Lift was closed while it was saving the CSV files. They may not be complete: save them again.",
            DataText.said(DataMessage.CutOff(Made.TABLES), strings),
        )
    }
}
