package dev.svindland.stadig.macro

import android.content.Intent
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextInput
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.catalog.DebugCatalogs
import dev.svindland.stadig.macro.shared.Catalog
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroBarcodeAsk
import dev.svindland.stadig.macro.shared.MacroCatalogsOpened
import dev.svindland.stadig.macro.shared.MacroPackageKinds
import dev.svindland.stadig.macro.shared.PackState
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeFalse
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.util.UUID

/** The packaged foods come to a phone while the app is in use, from the folder a debug build looks in. The files are the tests' own. */
class CatalogsArriveTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = File(context.noBackupFilesDir, "arrive-test-${UUID.randomUUID()}")
    private val packs = DebugCatalogs(folder)

    private lateinit var bridge: MacroAppBridge

    @get:Rule(order = 0)
    val app = ModelRule(packs) { real -> real.also { bridge = it } }

    @get:Rule(order = 1)
    val rule = createEmptyComposeRule()

    /** What a test has put in the app's own folder. */
    private var inTheApps: File? = null

    @After
    fun takeThemAway() {
        folder.deleteRecursively()
        inTheApps?.delete()
    }

    private fun waitUntil(
        what: String,
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun isThere(tag: String) = rule.onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty()

    private fun isListed(food: String) =
        rule
            .onAllNodes(hasText(food, substring = true) or hasContentDescription(food, substring = true))
            .fetchSemanticsNodes()
            .isNotEmpty()

    /** The app as it's installed, with a word in the logger that nothing is found for until the file is there. Nobody types again. */
    @Test
    fun theyArriveWhileASearchIsUp() {
        val foods = File(context.noBackupFilesDir, "catalogs/${Catalog.FOODS.file}")
        assumeFalse("Somebody's own catalog is there", foods.exists())
        val args = arrayOf("-inMemoryStore", "-seedSampleData", "-log", "search")
        val intent = Intent(context, MainActivity::class.java).putExtra("args", args)
        ActivityScenario.launch<MainActivity>(intent).use { activity ->
            waitUntil("The logger is open") { isThere("logger.search") }
            rule.onNodeWithTag("logger.search").performTextInput("quillon")
            waitUntil("Nothing was found") { isThere("logger.noMatches") }

            inTheApps = foods
            writeFoods(foods)
            activity.moveToState(Lifecycle.State.CREATED)
            activity.moveToState(Lifecycle.State.RESUMED)
            waitUntil("It's found") { isListed(MADE_FOOD) }

            assertTrue(foods.delete())
            activity.moveToState(Lifecycle.State.CREATED)
            activity.moveToState(Lifecycle.State.RESUMED)
            waitUntil("It's gone with its file") { isThere("logger.noMatches") && !isListed(MADE_FOOD) }
        }
    }

    /** They're the phone's, and nothing in them is the person's: whoever sets up next has them. */
    @Test
    fun anErasedPhoneKeepsTheCatalogs() {
        folder.mkdirs()
        val foods = File(folder, Catalog.FOODS.file)
        writeFoods(foods)
        app.seed("-seedSampleData")
        runBlocking {
            suspend fun known(): String? {
                val ask = MacroBarcodeAsk(MADE_FOODS_BARCODE, MacroPackageKinds.FOOD)
                return (bridge.barcode(ask, app.now, "UTC") as BridgeResult.Ok).value.food?.id
            }

            val opened =
                MacroCatalogsOpened(
                    foods = true,
                    foodsNextTime = false,
                    supplements = false,
                    changed = true,
                )
            assertEquals(BridgeResult.Ok(opened), app.model.openCatalogs())
            assertEquals(MADE_FOOD_ID, known())
            app.model.debugErase()
            assertEquals(MADE_FOOD_ID, known())
            assertTrue(foods.isFile)
            assertEquals(BridgeResult.Ok(opened.copy(changed = false)), app.model.openCatalogs())
            val states = mapOf(Catalog.FOODS to PackState.Here, Catalog.SUPPLEMENTS to PackState.NotInThisBuild)
            assertEquals(states, packs.states.value)
        }
    }
}
