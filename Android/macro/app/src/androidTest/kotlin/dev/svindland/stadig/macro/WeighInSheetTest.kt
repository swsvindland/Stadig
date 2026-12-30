package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.Build
import android.os.LocaleList
import android.view.KeyEvent
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.dp
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.forgetEnters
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
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean

/** The real bridge, with a save that fails when a test asks for one, or a sheet that can't be read. */
private class Weighings(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsASave = AtomicBoolean(false)
    val isUnread = AtomicBoolean(false)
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

    override suspend fun weighIn(
        request: MacroWeighInRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroWeighInScreen> =
        if (isUnread.get()) BridgeResult.Failed(BridgeProblem.Storage) else real.weighIn(request, nowMillis, zoneId)
}

/** The weigh-in from Today's tile, over the real Swift core with the sample person's weights, or on the first day with none. */
class WeighInSheetTest {
    private lateinit var bridge: Weighings

    @get:Rule(order = 0)
    val app = ModelRule { real -> Weighings(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val reader = ReaderRule()

    @get:Rule(order = 3)
    val rule = createComposeRule()

    /** A key takes the whole phone out of touch mode, and an Enter could pass for the first of two in the next test. */
    @After
    fun afterTheKeys() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        forgetEnters()
    }

    /** Today with the sheet over it, as a debug launch opens it, or by itself. Without [seeds] it's the first day. */
    private fun open(
        vararg seeds: String = arrayOf("-seedSampleData"),
        locale: Locale = Locale.US,
        sheet: Boolean = true,
        unread: Boolean = false,
    ) {
        if (seeds.isEmpty()) runBlocking { app.model.skipOnboarding() } else app.seed(*seeds)
        bridge.isUnread.set(unread)
        val opens = if (sheet) listOf("-sheet", "weighIn") else emptyList()
        val parsed = LaunchArguments.parse(opens, debug = true)
        rule.setContent {
            val base = LocalConfiguration.current
            val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(locale)) } }
            CompositionLocalProvider(LocalConfiguration provides phones) {
                MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) }
            }
        }
        waitFor(
            if (!sheet) {
                "today.glance.weight"
            } else if (unread) {
                "weighIn.problem"
            } else {
                "weighIn.value"
            },
        )
        rule.letADoubleTapPass()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitUntil(
        what: String = "It's as it should be",
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil("$tag is there") { exists(tag) }

    private fun waitUntilGone(tag: String) = waitUntil("$tag has gone") { !exists(tag) }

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

    private fun state(tag: String) =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.StateDescription)

    /** What has been said of a weight that nobody has, without the mark that makes the same words a change. */
    private fun refusals() =
        rule
            .onAllNodesWithTag("weighIn.refused.announcement")
            .fetchSemanticsNodes()
            .map { it.config[SemanticsProperties.ContentDescription].single().trimEnd('\u200B') }

    private fun tab() = InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_TAB)

    private fun saveComesOn() =
        waitUntil { runCatching { rule.onNodeWithTag("weighIn.save").assertIsEnabled() }.isSuccess }

    // MARK: Saving one

    /** Most mornings: the last weight is there, one step, and Save. */
    @Test
    fun aStepAndSaveIsTodaysWeight() {
        open()
        rule
            .onNodeWithTag(
                "weighIn.sheet",
            ).assert(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Weigh in"))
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

    /** On the way to 82 it was 8, so it's said once the field is left. An empty one isn't refused. */
    @Test
    fun whatNobodyWeighsIsRefusedOnceItsTyped() {
        open()
        type("8")
        waitUntil { runCatching { rule.onNodeWithTag("weighIn.save").assertIsNotEnabled() }.isSuccess }
        rule.waitForIdle()
        assertFalse("While it's typed", exists("weighIn.refused"))
        assertEquals("While it's typed", emptyList<String>(), refusals())
        tab()
        val refused = "That doesn't look like a weight in kg. Check the number."
        waitUntil { refusals() == listOf(refused) }
        rule.onNodeWithTag("weighIn.refused").assertTextEquals(refused)
        type("")
        waitUntilGone("weighIn.refused")
        tab()
        waitUntil {
            rule
                .onNodeWithTag("weighIn.value")
                .fetchSemanticsNode()
                .config[SemanticsProperties.Focused]
                .not()
        }
        assertEquals(emptyList<String>(), refusals())
        assertFalse(exists("weighIn.refused"))
    }

    /** As iOS's default button does. With nothing to save it does nothing. */
    @Test
    fun enterOnAKeyboardSaves() {
        open()
        val field = rule.onNodeWithTag("weighIn.value")
        type("8")
        waitUntil { runCatching { rule.onNodeWithTag("weighIn.save").assertIsNotEnabled() }.isSuccess }
        field.performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertTrue(exists("weighIn.sheet"))
        type("81.5")
        saveComesOn()
        field.performKeyInput { pressKey(Key.Enter) }
        waitUntilGone("weighIn.sheet")
        assertEquals("81.5", recent.first().weight.text)
        assertEquals(1, bridge.saves.size)
    }

    /** A step pressed while they're in the field makes the number longer: a caret at its end is at the end of that, and one inside it stays. */
    @Test
    fun afterAStepTheCaretIsWhereItWasInTheNumber() {
        open()
        val field = rule.onNodeWithTag("weighIn.value")
        type("82")
        rule.waitForTheKeyboard("weighIn.sheet")
        rule.onNodeWithTag("weighIn.heavier").performClick()
        waitUntil { typed == "82.1" }
        field.performTextInput("5")
        waitUntil { typed == "82.15" }
        type("82")
        field.performTextInputSelection(TextRange(1))
        rule.onNodeWithTag("weighIn.heavier").performClick()
        waitUntil { typed == "82.1" }
        field.performTextInput("5")
        waitUntil { typed == "852.1" }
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
        rule.waitForTheKeyboard("weighIn.sheet")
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

    /** Once the sheet has closed the page says it, and which one it is: there can be another morning's. */
    @Test
    fun oneThatCouldntBeSavedIsSaidByItsDayAndWeight() {
        open()
        type("81.5")
        saveComesOn()
        rule.waitForTheKeyboard("weighIn.sheet")
        bridge.failsASave.set(true)
        rule.onNodeWithTag("weighIn.save").performClick()
        waitFor("weighIn.problem")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("weighIn.cancel").performClick()
        waitUntilGone("weighIn.sheet")
        waitFor("root.problem")
        rule.onNodeWithText("Couldn't save Wed, Dec 16, 81.5 kg", substring = true).assertExists()
    }

    /** What's beside "When" goes with it, however long the sheet has been open. */
    @Test
    fun itsSavedAtTheMomentItShows() {
        open()
        val shown = app.now
        app.now += 2 * HOUR
        saveComesOn()
        rule.onNodeWithTag("weighIn.save").performClick()
        waitUntilGone("weighIn.sheet")
        assertEquals(shown, bridge.saves.single().dateMillis)
    }

    /** There's nothing else on it to let go of. It went away and came back. */
    @Test
    fun aSheetThatCouldntBeReadClosesAsItsDismissed() {
        open(unread = true)
        assertFalse(exists("weighIn.value"))
        bridge.isUnread.set(false)
        rule.onNodeWithTag("weighIn.dismiss").performScrollTo().performClick()
        waitUntilGone("weighIn.sheet")
        assertTrue("It can be read by now", recent.isNotEmpty())
        rule.waitForIdle()
        assertFalse(exists("weighIn.sheet"))
        assertFalse("There's nothing to say of it", exists("root.problem"))
    }

    /** It's been open since yesterday with a time picked. Nothing about the sheet has moved since, but the day has. */
    @Test
    fun theCalendarGoesOnToTheDayItIs() {
        open()
        rule.onNodeWithTag("weighIn.date").performScrollTo().performClick()
        waitFor("weighIn.date.ok")
        rule.onNode(hasText("December 17, 2026", substring = true)).assertIsNotEnabled()
        // The calendar's, and then the clock's in the same place. Neither takes the second tap of a double one.
        repeat(2) {
            rule.letADoubleTapPass()
            rule.onNodeWithTag("weighIn.date.ok").performClick()
            rule.waitForIdle()
        }
        waitUntilGone("weighIn.date.ok")
        app.now += 24 * HOUR
        rule.letADoubleTapPass()
        rule.onNodeWithTag("weighIn.date").performClick()
        waitFor("weighIn.date.ok")
        rule.onNode(hasText("December 17, 2026", substring = true)).assertIsEnabled()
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
        rule.waitForTheKeyboard("weighIn.sheet")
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

    /** By its name, since the sheet can have a failure of its own as well. */
    @Test
    fun whatCouldntBeDeletedIsSaidInTheSheet() {
        open()
        val first = recent.first()
        val name =
            rule
                .onAllNodesWithTag("weighIn.recent")[0]
                .fetchSemanticsNode()
                .config[SemanticsProperties.Text]
                .single()
                .text
        rule.onAllNodesWithTag("weighIn.recent")[0].performScrollTo().performClick()
        waitFor("weighIn.recent.delete")
        bridge.failsASave.set(true)
        rule.onNodeWithTag("weighIn.recent.delete").performClick()
        waitFor("weighIn.recent.problem")
        rule.onNodeWithText("Couldn't delete $name", substring = true).assertExists()
        assertFalse(exists("weighIn.problem"))
        assertEquals(first.id, recent.first().id)
        rule.letADoubleTapPass()
        press("weighIn.recent.tryAgain")
        waitUntil { recent.none { it.id == first.id } }
        waitUntilGone("weighIn.recent.problem")
        assertTrue("The sheet stays", exists("weighIn.sheet"))
    }

    // MARK: With a screen reader

    /** It said "Heavier" at each step and nothing of what that came to. */
    @Test
    fun aStepSaysWhatItComesTo() {
        open()
        val last = typed
        assertEquals("$last kg", state("weighIn.heavier"))
        rule.onNodeWithTag("weighIn.heavier").performClick()
        waitUntil { typed != last }
        waitUntil { state("weighIn.heavier") == "$typed kg" && state("weighIn.lighter") == "$typed kg" }
    }

    @Test
    fun aReaderIsntToldToSwipe() {
        open()
        val hint = rule.onNodeWithText("Swipe to ignore one").fetchSemanticsNode()
        assertTrue(SemanticsProperties.HideFromAccessibility in hint.config)
    }

    private fun waitForTheReaderOn(node: SemanticsNodeInteraction) = waitUntil { reader.isOn(node) }

    /** What was done in the menu changes the row, and TalkBack was left on the sheet's Cancel. */
    @Test
    fun afterIgnoreAReaderIsBackOnTheRow() {
        open()
        reader.turn(true)
        val row = rule.onAllNodesWithTag("weighIn.recent")[1].performScrollTo()
        reader.goTo(row)
        waitForTheReaderOn(row)
        row.performSemanticsAction(SemanticsActions.OnClick)
        waitFor("weighIn.recent.change")
        val ignore = rule.onNodeWithTag("weighIn.recent.change")
        reader.goTo(ignore)
        ignore.performSemanticsAction(SemanticsActions.OnClick)
        waitUntilGone("weighIn.recent.change")
        waitUntil { row.fetchSemanticsNode().config.getOrNull(SemanticsProperties.StateDescription) == "Ignored" }
        waitForTheReaderOn(row)
    }

    /** From its menu, which goes first. What had TalkBack's focus was gone with the row, and it was left on Cancel here too. */
    @Test
    fun afterDeleteAReaderIsOnTheNextOne() {
        open()
        reader.turn(true)
        val rows = rule.onAllNodesWithTag("weighIn.recent")
        val said = { at: Int ->
            rows[at]
                .fetchSemanticsNode()
                .config[SemanticsProperties.Text]
                .single()
                .text
        }
        val row = rows[1].performScrollTo()
        val next = said(2)
        reader.goTo(row)
        waitForTheReaderOn(row)
        row.performSemanticsAction(SemanticsActions.OnClick)
        waitFor("weighIn.recent.delete")
        val delete = rule.onNodeWithTag("weighIn.recent.delete")
        reader.goTo(delete)
        delete.performSemanticsAction(SemanticsActions.OnClick)
        waitUntilGone("weighIn.recent.delete")
        waitUntil { said(1) == next }
        waitForTheReaderOn(rows[1])
    }

    /** The first day's, with the only weigh-in there is in it. */
    private fun openOnTheOnlyOne() {
        open(seeds = emptyArray())
        rule.waitForTheKeyboard("weighIn.sheet")
        type("81")
        saveComesOn()
        rule.onNodeWithTag("weighIn.save").performClick()
        waitUntilGone("weighIn.sheet")
        // Today's reading is in, so the tile there is the way to the trend, and the sheet's is beside that.
        rule.letADoubleTapPass()
        press("today.glance.weight")
        waitFor("progress.weightCard")
        rule.letADoubleTapPass()
        press("progress.weighIn")
        waitFor("weighIn.recent")
    }

    /** By the row's own action. The rows go with it, their heading too, and what stood over them is there still. */
    @Test
    fun afterDeletingTheOnlyOneAReaderIsWhereItWas() {
        openOnTheOnlyOne()
        reader.turn(true)
        val row = rule.onNodeWithTag("weighIn.recent").performScrollTo()
        reader.goTo(row)
        waitForTheReaderOn(row)
        val delete = row.fetchSemanticsNode().config[SemanticsActions.CustomActions].single { it.label == "Delete" }
        rule.runOnUiThread { assertTrue(delete.action()) }
        waitUntilGone("weighIn.recent")
        waitForTheReaderOn(rule.onNodeWithTag("weighIn.note"))
    }

    /** A keyboard's focus had nowhere to go but to the first thing on the sheet, Cancel, and the next Enter closed it. */
    @Test
    fun afterDeletingTheOnlyOneAKeyboardIsThereToo() {
        openOnTheOnlyOne()
        rule.letADoubleTapPass()
        useTheKeys()

        // The window can hear a moment later that no finger is in use, and nothing but a field takes the focus until then.
        fun enter(tag: String) {
            val node = rule.onNodeWithTag(tag)
            waitUntil("$tag has the focus") {
                node.performSemanticsAction(SemanticsActions.RequestFocus)
                node.fetchSemanticsNode().config.getOrNull(SemanticsProperties.Focused) == true
            }
            rule.letADoubleTapPass()
            node.performKeyInput { pressKey(Key.Enter) }
        }
        enter("weighIn.recent")
        waitFor("weighIn.recent.delete")
        enter("weighIn.recent.delete")
        waitUntilGone("weighIn.recent")
        rule.waitForIdle()
        val note = rule.onNodeWithTag("weighIn.note").assertIsFocused()
        rule.letADoubleTapPass()
        note.performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertTrue(exists("weighIn.sheet"))
    }

    /** The tile says another weight by then, and the message is over it. */
    @Test
    fun afterSaveAReaderIsBackOnTheTile() {
        open(sheet = false)
        reader.turn(true)
        val tile = rule.onNodeWithTag("today.glance.weight").performScrollTo()
        reader.goTo(tile)
        waitForTheReaderOn(tile)
        tile.performSemanticsAction(SemanticsActions.OnClick)
        waitFor("weighIn.value")
        saveComesOn()
        val save = rule.onNodeWithTag("weighIn.save")
        reader.goTo(save)
        save.performSemanticsAction(SemanticsActions.OnClick)
        waitUntilGone("weighIn.sheet")
        waitForTheReaderOn(tile)
        tile.assertIsDisplayed()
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

    private companion object {
        const val HOUR = 3_600_000L
    }

    // MARK: For the try only, whether the keyboard comes each time

    @Test
    fun forTheTryKeyboard1() = openOnTheOnlyOne()

    @Test
    fun forTheTryKeyboard2() = openOnTheOnlyOne()

    @Test
    fun forTheTryKeyboard3() = openOnTheOnlyOne()

    @Test
    fun forTheTryKeyboard4() = openOnTheOnlyOne()

    @Test
    fun forTheTryKeyboard5() = openOnTheOnlyOne()
}
