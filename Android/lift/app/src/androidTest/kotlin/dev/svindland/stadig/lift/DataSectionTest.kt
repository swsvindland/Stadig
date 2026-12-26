package dev.svindland.stadig.lift

import android.app.Activity
import android.app.Instrumentation
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.core.content.FileProvider
import androidx.core.content.IntentCompat
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.files.AppFiles
import dev.svindland.stadig.lift.shared.SettingRequest
import kotlinx.coroutines.CompletableDeferred
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.util.UUID

/** Your data in Settings and on the welcome, over the real Swift, with stand-ins for Android's own pickers and share sheet. */
class DataSectionTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val host = SheetHost(rule)
    private val pickers = Pickers().also(instrumentation::addMonitor)
    private val folder = File(context.filesDir, "data-test-${UUID.randomUUID()}").also { check(it.mkdirs()) }

    @After
    fun close() {
        instrumentation.removeMonitor(pickers)
        host.close()
        folder.deleteRecursively()
        AppFiles(context).run {
            clear()
            listOf("BACKUP", "TABLES").forEach(::forgetSaving)
        }
    }

    /** Answers each picker with [picked], or as if it had been backed out of, and keeps what it was asked. Or [none] is on the phone. */
    private class Pickers : Instrumentation.ActivityMonitor() {
        @Volatile var picked: Uri? = null

        @Volatile var asked: List<Intent> = emptyList()

        @Volatile var none = false

        override fun onStartActivity(intent: Intent): Instrumentation.ActivityResult? {
            if (intent.action !in ANDROIDS_OWN) return null
            asked = asked + intent
            if (none) throw ActivityNotFoundException()
            val result = if (picked == null) Activity.RESULT_CANCELED else Activity.RESULT_OK
            return Instrumentation.ActivityResult(result, Intent().setData(picked))
        }
    }

    private fun settings() {
        host.tabs("-seedSampleData", "-openSettings", first = "settings.backup")
    }

    private fun golden(): Uri {
        val file = File(folder, "picked")
        instrumentation.context.assets
            .open("ios.liftbackup")
            .use { from -> file.outputStream().use(from::copyTo) }
        return Uri.fromFile(file)
    }

    private fun waitForMessage(words: String) =
        host.waitUntil("It says $words") { host.exists("settings.message") && rule.drawn("settings.message") == words }

    @Test
    fun restoringOnTheWelcomeOpensToday() {
        host.launch(seeded = false, first = "onboarding.restore")
        pickers.picked = golden()
        host.tap("onboarding.restore")
        host.waitFor("today.scores")
        assertEquals(listOf(Intent.ACTION_OPEN_DOCUMENT), pickers.asked.map { it.action })
        host.tap("today.settings")
        host.waitFor("settings.backup")
        assertFalse("It says so by opening", host.exists("settings.message"))
    }

    /** It says why, and the person can go on to set up. */
    @Test
    fun aFileThatIsNoBackupLeavesTheWelcome() {
        host.launch(seeded = false, first = "onboarding.restore")
        pickers.picked = Uri.fromFile(File(folder, "picture").also { it.writeText("no backup") })
        host.tap("onboarding.restore")
        waitForMessage("This file isn't a Stadig backup.")
        host.tap("settings.messageOK")
        host.waitFor("settings.dialog", shown = false)
        host.tap("onboarding.next")
        host.waitFor("onboarding.restore", shown = false)
    }

    @Test
    fun aBackupIsMadeSavedAndRestored() {
        settings()
        host.tap("settings.backup")
        host.waitFor("settings.saveBackup")
        assertFalse(host.exists("settings.backup"))
        val saved = File(folder, "saved")
        pickers.picked = Uri.fromFile(saved)
        host.tap("settings.saveBackup")
        waitForMessage("Backup saved.")
        val asked = pickers.asked.single()
        assertEquals("Stadig Lift 2026-12-16.liftbackup", asked.getStringExtra(Intent.EXTRA_TITLE))
        assertEquals("application/octet-stream", asked.type)
        assertTrue(saved.length() > 10_000)
        host.tap("settings.messageOK")
        host.waitFor("settings.dialog", shown = false)
        host.tap("settings.restore")
        // All of it is here already.
        waitForMessage("Restored 0 records.")
    }

    @Test
    fun aCancelledPickerSaysNothing() {
        settings()
        host.tap("settings.backup")
        host.tap("settings.saveBackup")
        host.tap("settings.restore")
        host.waitUntil("Both were asked") { pickers.asked.size == 2 }
        rule.waitForIdle()
        assertFalse(host.exists("settings.message"))
        assertTrue(host.exists("settings.saveBackup"))
    }

    /** Another over the first would be there once that one's answered. */
    private fun assertADoubleTapOpensOne(tag: String) {
        pickers.asked = emptyList()
        host.waitFor(tag)
        if (host.exists("settings.screen")) rule.onNodeWithTag(tag).performScrollTo()
        rule.doubleTap(tag, under = tag) { pickers.asked.isNotEmpty() }
        assertEquals(tag, 1, pickers.asked.size)
    }

    @Test
    fun aDoubleTapOpensOnePicker() {
        settings()
        host.tap("settings.backup")
        assertADoubleTapOpensOne("settings.saveBackup")
        assertADoubleTapOpensOne("settings.shareBackup")
        host.tap("settings.exportCSV")
        assertADoubleTapOpensOne("settings.saveCSV")
        assertADoubleTapOpensOne("settings.shareCSV")
        assertADoubleTapOpensOne("settings.restore")
        // And one isn't kept out for good.
        host.tap("settings.restore")
        host.waitUntil("It's asked again") { pickers.asked.size == 2 }
    }

    /** The row that makes one turns into the one that saves it, in its place. */
    @Test
    fun aDoubleTapOnMakingOneDoesntSaveIt() {
        settings()
        host.waitFor("settings.backup")
        rule.onNodeWithTag("settings.restore").performScrollTo()
        rule.doubleTapInPlace("settings.backup", within = "settings.screen") { host.exists("settings.saveBackup") }
        assertEquals(0, pickers.asked.size)
    }

    @Test
    fun aDoubleTapOnTheWelcomeOpensOnePicker() {
        host.launch(seeded = false, first = "onboarding.restore")
        assertADoubleTapOpensOne("onboarding.restore")
    }

    @Test
    fun aPhoneWithNoFilesAppSaysSo() {
        settings()
        host.tap("settings.backup")
        pickers.none = true
        for (row in listOf("settings.saveBackup", "settings.restore")) {
            host.tap(row)
            waitForMessage("No app on this phone can open or save files.")
            host.tap("settings.messageOK")
            host.waitFor("settings.dialog", shown = false)
        }
    }

    /** The app was ended as it wrote: what's there has a backup's name, and only this app knows that it may not be one. */
    @Test
    fun whatWasCutOffIsSaidOnce() {
        val files = AppFiles(context)
        files.noteSaving("BACKUP")
        settings()
        waitForMessage(CUT_OFF)
        assertEquals("BACKUP", files.wasSaving())
        host.tap("settings.messageOK")
        host.waitFor("settings.dialog", shown = false)
        host.waitUntil("The note's gone") { files.wasSaving() == null }
    }

    /** What another app is given can be read and is the backup, and nothing else of this app's has an address. */
    @Test
    fun theShareSheetIsGivenTheBackup() {
        settings()
        host.tap("settings.backup")
        host.tap("settings.shareBackup")
        host.waitUntil("The sheet is asked for") { pickers.asked.isNotEmpty() }
        val chooser = pickers.asked.single()
        val send = checkNotNull(IntentCompat.getParcelableExtra(chooser, Intent.EXTRA_INTENT, Intent::class.java))
        assertEquals(Intent.ACTION_SEND, send.action)
        assertTrue(send.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0)
        val uri = checkNotNull(send.clipData).getItemAt(0).uri
        assertEquals("${context.packageName}.files", uri.authority)
        val shared = checkNotNull(context.contentResolver.openInputStream(uri)).use { it.readBytes() }
        assertTrue(shared.decodeToString().contains("\"app\" : \"liftTrack\""))
    }

    @Test
    fun theTablesAreShared() {
        settings()
        host.tap("settings.exportCSV")
        host.waitFor("settings.shareCSV")
        val count = Regex("\\d+").find(rule.drawn("settings.saveCSV"))!!.value.toInt()
        host.tap("settings.shareCSV")
        host.waitUntil("The sheet is asked for") { pickers.asked.isNotEmpty() }
        val send =
            checkNotNull(
                IntentCompat.getParcelableExtra(pickers.asked.single(), Intent.EXTRA_INTENT, Intent::class.java),
            )
        assertEquals(Intent.ACTION_SEND_MULTIPLE, send.action)
        assertEquals("text/csv", send.type)
        assertEquals(count, checkNotNull(send.clipData).itemCount)
    }

    @Test
    fun theProviderServesOnlyWhatIsShared() {
        fun address(file: File) = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        assertEquals("/share/backup/one", address(File(context.cacheDir, "share/backup/one")).path)
        for (file in listOf(
            File(context.noBackupFilesDir, "lift.sqlite"),
            File(context.cacheDir, "restore/picked"),
            File(context.filesDir, "anything"),
        )) {
            assertThrows(file.path, IllegalArgumentException::class.java) { address(file) }
        }
    }

    @Test
    fun noStoragePermissionIsAskedFor() {
        // The one that takes flags of its own kind is API 33 and up.
        @Suppress("DEPRECATION")
        val asked =
            context.packageManager
                .getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS)
                .requestedPermissions
                .orEmpty()
        assertEquals(emptyList<String>(), asked.filter { "STORAGE" in it || "MEDIA" in it })
    }

    /** Said as the dialog opens, by what there is then: the setting failed while the page was up. */
    @Test
    fun whatARestoreGivesUpIsSaidBeforeIt() {
        settings()
        host.bridge.failing = { it is SettingRequest }
        host.tap("settings.mobility")
        host.waitFor("root.tryAgain")
        pickers.picked = golden()
        host.tap("settings.restore")
        waitForMessage("What couldn't be saved before this won't be tried again.")
        assertEquals(0, pickers.asked.size)
        host.tap("settings.restoreCancel")
        host.waitFor("settings.dialog", shown = false)
        assertTrue("Nothing's given up yet", host.exists("root.tryAgain"))
        host.tap("settings.restore")
        host.tap("settings.restoreGoOn")
        host.waitFor("settings.messageOK")
        assertFalse(host.exists("root.problem"))
    }

    /** One sent again would run after the restore had let go of it, and nobody would be told that it wasn't saved. */
    @Test
    fun nothingIsTriedAgainWhileARestoreRuns() {
        settings()
        host.bridge.failing = { it is SettingRequest }
        host.tap("settings.mobility")
        host.waitFor("root.tryAgain")
        pickers.picked = Uri.fromFile(File(folder, "picture").also { it.writeText("no backup") })
        val hold = CompletableDeferred<Unit>()
        host.bridge.answersAfter = hold
        host.tap("settings.restore")
        host.tap("settings.restoreGoOn")
        host.waitFor("settings.working")
        host.waitFor("root.tryAgain", shown = false)
        assertTrue("It's still said", host.exists("root.problem"))
        assertFalse(host.isEnabled("settings.backup"))
        host.bridge.answersAfter = null
        hold.complete(Unit)
        host.tap("settings.messageOK")
        host.waitFor("root.tryAgain")
    }

    @Test
    fun anEraseGoesBackToTheWelcome() {
        settings()
        host.tap("settings.erase")
        host.waitFor("onboarding.restore")
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        AppFiles(context).noteSaving("BACKUP")
        host.launch("-openSettings", twiceTheText = true, first = "settings.backup")
        waitForMessage(CUT_OFF)
        rule.assertTextsUncut("settings.dialog")
        host.tap("settings.messageOK")
        host.waitFor("settings.dialog", shown = false)
        host.tap("settings.backup")
        host.waitFor("settings.saveBackup")
        rule.assertTextsUncut("settings.screen")
        pickers.picked = Uri.fromFile(File(folder, "picture").also { it.writeText("no backup") })
        host.tap("settings.restore")
        host.waitFor("settings.message")
        rule.assertTextsUncut("settings.dialog")
    }

    private companion object {
        const val CUT_OFF =
            "Stadig Lift was closed while it was saving a backup. The file may not be complete: save the backup again."
        val ANDROIDS_OWN =
            setOf(
                Intent.ACTION_OPEN_DOCUMENT,
                Intent.ACTION_CREATE_DOCUMENT,
                Intent.ACTION_OPEN_DOCUMENT_TREE,
                Intent.ACTION_CHOOSER,
            )
    }
}
