package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.Build
import android.os.LocaleList
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.unit.dp
import androidx.test.filters.SdkSuppress
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.MacroWeighInRequest
import dev.svindland.stadig.macro.shared.MacroWeighInRow
import dev.svindland.stadig.macro.shared.MacroWeighInSave
import dev.svindland.stadig.macro.shared.MacroWeighInScreen
import dev.svindland.stadig.macro.shared.MacroWeighIns
import dev.svindland.stadig.macro.shared.weighIn
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean

/** The real bridge, with a save that fails when a test asks for one. */
private class Weighings(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsASave = AtomicBoolean(false)
    val saves = CopyOnWriteArrayList<MacroWeighInSave>()

    override suspend fun saveWeighIn(
        save: MacroWeighInSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        saves += save
        if (failsASave.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.saveWeighIn(save, nowMillis, zoneId)
    }
}

/** The weigh-in from Today's tile, over the real Swift core with the sample person's weights, or on the first day with none. */
class WeighInSheetTest {
    private lateinit var bridge: Weighings

    @get:Rule(order = 0)
    val app = ModelRule { real -> Weighings(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val rule = createComposeRule()

    /** Today with the sheet over it, as a debug launch opens it. Without [seeds] it's the first day. */
    private fun open(
        vararg seeds: String = arrayOf("-seedSampleData"),
        locale: Locale = Locale.US,
    ) {
        if (seeds.isEmpty()) runBlocking { app.model.skipOnboarding() } else app.seed(*seeds)
        val parsed = LaunchArguments.parse(listOf("-sheet", "weighIn"), debug = true)
        rule.setContent {
            val base = LocalConfiguration.current
            val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(locale)) } }
            CompositionLocalProvider(LocalConfiguration provides phones) {
                MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) }
            }
        }
        waitFor("weighIn.value")
        rule.letADoubleTapPass()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil { exists(tag) }

    private fun waitUntilGone(tag: String) = waitUntil { !exists(tag) }

    private fun press(tag: String) = rule.onNodeWithTag(tag).performScrollTo().performClick()

    private fun type(text: String) = rule.onNodeWithTag("weighIn.value").performTextReplacement(text)

    private val typed: String
        get() =
            rule
                .onNodeWithTag("weighIn.value")
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.EditableText)
                ?.text
                .orEmpty()

    /** What Swift has: the sheet as it would open now. */
    private fun sheet(): MacroWeighInScreen =
        runBlocking {
            app.model.weighIn(
                MacroWeighInRequest(day = null, text = null, nudge = 0, dateMillis = null),
            ) as BridgeResult.Ok
        }.value

    private val recent: List<MacroWeighInRow> get() = sheet().recent

    private fun saveComesOn() =
        waitUntil { runCatching { rule.onNodeWithTag("weighIn.save").assertIsEnabled() }.isSuccess }

    // MARK: Saving one

    /** Most mornings: the last weight is there, one step, and Save. */
    @Test
    fun aStepAndSaveIsTodaysWeight() {
        open()
        val last = checkNotNull(sheet().text)
        assertEquals(last, typed)
        val before = recent
        rule.onNodeWithTag("weighIn.lighter").performClick()
        waitUntil { typed != last }
        val stepped = typed
        assertEquals(last.toBigDecimal() - "0.1".toBigDecimal(), stepped.toBigDecimal())
        saveComesOn()
        rule.onNodeWithTag("weighIn.save").performClick()
        waitUntilGone("weighIn.sheet")
        assertEquals(stepped, recent.first().weight.text)
        assertEquals(before.map { it.id }.take(9), recent.drop(1).map { it.id })
        waitUntil {
            runCatching {
                rule.onNodeWithTag("toast.message").assertTextContains("Weighed in", substring = true)
            }.isSuccess
        }
        assertFalse("There's no Undo for one", exists("toast.undo"))
        rule.onNodeWithTag("today.glance.weight").performScrollTo().assertIsDisplayed()
        val tile = heard("today.glance.weight")
        assertTrue(tile, tile.startsWith("Weight, $stepped kg"))
    }

    private fun heard(tag: String): String {
        val config = rule.onNodeWithTag(tag).fetchSemanticsNode().config
        return config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString { it.text }
    }

    @Test
    fun aDoubleTapOnSaveIsOneWeighIn() {
        open()
        val before = recent.map { it.id }
        saveComesOn()
        rule.onNodeWithTag("weighIn.save").performTouchInput {
            repeat(2) {
                down(center)
                up()
                advanceEventTime(60)
            }
        }
        waitUntilGone("weighIn.sheet")
        assertEquals(1, bridge.saves.size)
        assertEquals(1, recent.map { it.id }.minus(before.toSet()).size)
    }

    @Test
    fun whatIsntAWeightCantBeSaved() {
        open()
        for (text in listOf("8", "", "82..")) {
            type(text)
            waitUntil { runCatching { rule.onNodeWithTag("weighIn.save").assertIsNotEnabled() }.isSuccess }
            assertEquals(text, typed)
        }
        type("81.5")
        saveComesOn()
    }

    /** With a comma, and typed on a phone whose own mark is one. */
    @Test
    @SdkSuppress(minSdkVersion = Build.VERSION_CODES.TIRAMISU)
    @PhoneIn("nb-NO")
    fun aCommaIsReadAndShown() {
        open(locale = Locale.forLanguageTag("nb-NO"))
        type("81,5")
        waitUntil { typed == "81,5" }
        rule.onNodeWithTag("weighIn.heavier").performClick()
        waitUntil { typed == "81,6" }
        saveComesOn()
        rule.onNodeWithTag("weighIn.save").performClick()
        waitUntilGone("weighIn.sheet")
        assertEquals("81.6", recent.first().weight.text)
    }

    @Test
    fun aSaveThatFailsIsSaidInTheSheet() {
        open()
        type("81.5")
        saveComesOn()
        bridge.failsASave.set(true)
        rule.onNodeWithTag("weighIn.save").performClick()
        waitFor("weighIn.problem")
        assertFalse("The root is behind it", exists("root.problem"))
        assertEquals("81.5", typed)
        rule.letADoubleTapPass()
        press("weighIn.tryAgain")
        waitUntilGone("weighIn.sheet")
        assertEquals("81.5", recent.first().weight.text)
        assertEquals(
            "One weigh-in",
            1,
            bridge.saves
                .map { it.record }
                .distinct()
                .size,
        )
        assertFalse(exists("root.problem"))
    }

    // MARK: The first one

    /** There's nothing to step from, so the field has the keyboard. */
    @Test
    fun theFirstWeightIsTyped() {
        open(seeds = emptyArray())
        assertEquals("", typed)
        rule.onNodeWithTag("weighIn.save").assertIsNotEnabled()
        waitUntil { rule.onNodeWithTag("weighIn.value").fetchSemanticsNode().config[SemanticsProperties.Focused] }
        assertFalse(exists("weighIn.recent"))
        type("90")
        saveComesOn()
    }

    // MARK: The recent ones

    @Test
    fun oneThatsSwipedIsIgnoredAndCountsAgain() {
        open()
        val first = recent.first()
        type("70")
        val row = rule.onAllNodesWithTag("weighIn.recent")[0]
        row.performScrollTo().performTouchInput { swipeLeft() }
        waitUntil { recent.first().ignored }
        waitUntil { row.fetchSemanticsNode().config.getOrNull(SemanticsProperties.StateDescription) == "Ignored" }
        assertEquals("What's typed stays", "70", typed)
        rule.letADoubleTapPass()
        row.performScrollTo().performTouchInput { swipeLeft() }
        waitUntil { !recent.first().ignored }
        assertEquals(first.id, recent.first().id)
        assertEquals(listOf(MacroWeighIns.IGNORE, MacroWeighIns.USE), bridge.saves.map { it.kind })
    }

    /** It has no Undo, so it's two taps away and not a swipe. */
    @Test
    fun oneIsDeletedFromItsMenu() {
        open()
        val (first, second) = recent
        rule.onAllNodesWithTag("weighIn.recent")[0].performScrollTo().performClick()
        waitFor("weighIn.recent.delete")
        rule.onNodeWithTag("weighIn.recent.delete").performClick()
        waitUntil { recent.none { it.id == first.id } }
        assertEquals(second.id, recent.first().id)
        waitUntilGone("weighIn.recent.delete")
    }

    /** One tap does each for a reader: by its actions, and no gesture. */
    @Test
    fun aReaderHasBothAsActions() {
        open()
        val row = rule.onAllNodesWithTag("weighIn.recent")[0].performScrollTo()
        val actions = row.fetchSemanticsNode().config[SemanticsActions.CustomActions]
        assertEquals(listOf("Ignore", "Delete"), actions.map { it.label })
        rule.runOnUiThread { assertTrue(actions.first().action()) }
        waitUntil { recent.first().ignored }
        waitUntil {
            row.fetchSemanticsNode().config[SemanticsActions.CustomActions].map { it.label } == listOf("Use", "Delete")
        }
        row.performSemanticsAction(SemanticsActions.OnClick)
        waitFor("weighIn.recent.change")
    }

    @Test
    fun whatCouldntBeDeletedIsSaidInTheSheet() {
        open()
        val first = recent.first()
        rule.onAllNodesWithTag("weighIn.recent")[0].performScrollTo().performClick()
        waitFor("weighIn.recent.delete")
        bridge.failsASave.set(true)
        rule.onNodeWithTag("weighIn.recent.delete").performClick()
        waitFor("weighIn.problem")
        assertEquals(first.id, recent.first().id)
        rule.letADoubleTapPass()
        press("weighIn.tryAgain")
        waitUntil { recent.none { it.id == first.id } }
        waitUntilGone("weighIn.problem")
        assertTrue("The sheet stays", exists("weighIn.sheet"))
    }

    // MARK: Its size

    @Test
    @TwiceTheText
    fun itsWholeAtTwiceTheText() {
        open()
        rule.assertNothingIsCut(atLeast = 20, sheet = "weighIn.sheet")
    }

    /** With the keyboard up the field is in sight, and Save can be scrolled to. */
    @Test
    @OnItsSide
    fun onItsSideItsAllReachable() {
        open()
        rule.onNodeWithTag("weighIn.value").performScrollTo().performClick()
        type("81.5")
        saveComesOn()
        val save = rule.onNodeWithTag("weighIn.save").performScrollTo()
        save.assertIsDisplayed()
        val node = save.fetchSemanticsNode()
        with(rule.density) {
            assertTrue(
                "Save is ${node.boundsInRoot.height.toDp()} tall",
                node.boundsInRoot.height.toDp() >= 48.dp,
            )
        }
        save.performClick()
        waitUntilGone("weighIn.sheet")
        assertEquals("81.5", recent.first().weight.text)
    }
}
