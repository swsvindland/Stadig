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
}
