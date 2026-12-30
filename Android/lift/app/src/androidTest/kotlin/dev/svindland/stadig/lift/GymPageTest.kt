package dev.svindland.stadig.lift

import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.test.espresso.Espresso
import dev.svindland.stadig.lift.shared.GymEditRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The gym's page over the sample lifter's: what a tap comes to is Swift's, and it's saved as the page is left. */
class GymPageTest {
    @get:Rule
    val reader = ReaderRule()

    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    private val saves get() = host.bridge.asked.count { it is GymEditRequest && it.save }

    private fun open() {
        host.tabs("-seedSampleData", "-openSettings", first = "settings.screen")
        host.tap("settings.gym")
        host.waitFor("gym.name")
    }

    private fun waitForWords(
        tag: String,
        words: String,
    ) = host.waitUntil("$tag says $words") { host.exists(tag) && words in rule.drawn(tag) }

    private fun leave() {
        host.tap("settings.back")
        host.waitFor("settings.gymPage", shown = false)
    }

    @Test
    fun aKindSetsTheEquipment() {
        open()
        host.tap("gym.kind.bodyweightOnly")
        host.waitForPicked("gym.kind.bodyweightOnly")
        host.waitUntil("There's no barbell") { !host.isOn("gym.equipment.barbell") }
        assertEquals("Nothing is saved until it's left", 0, saves)
        leave()
        assertEquals(1, saves)
        host.tap("settings.gym")
        host.waitForPicked("gym.kind.bodyweightOnly")
    }

    /** A reader comes to a chip that only shows its top edge, below which its words are. */
    @Test
    fun aChipIsCalledByItsName() {
        open()
        for ((tag, name) in listOf("gym.kind.homeGym" to "Home gym", "gym.equipment.barbell" to "Barbell")) {
            assertEquals(name, reader.nameOf(rule.onNodeWithTag(tag).performScrollTo()))
        }
    }

    @Test
    fun poundsBringPoundPlates() {
        open()
        host.tap("gym.unitLb")
        waitForWords("gym.bar", "45\u00A0lb")
        waitForWords("gym.plates", "45")
        leave()
        waitForWords("settings.gym", "plates in lb")
    }

    /** The unit is picked with the name still being typed: the field is let go of, and both are the gym's. */
    @Test
    fun aNameBeingTypedIsKeptAsTheUnitIsPicked() {
        open()
        host.type("gym.name", "Garage", save = "gym.name")
        host.tap("gym.unitLb")
        waitForWords("gym.bar", "45\u00A0lb")
        rule.onNodeWithTag("gym.name").assertIsNotFocused()
        assertEquals("Garage", host.typed("gym.name"))
        leave()
        waitForWords("settings.gym", "Garage")
        waitForWords("settings.gym", "plates in lb")
        assertEquals(1, saves)
    }

    /** Neither is an answer too, and so is taking the sauna out here. */
    @Test
    fun aChipTurnsAtOnceAndTwoAreBothSaved() {
        open()
        val sauna = host.isOn("gym.recovery.sauna")
        host.tap("gym.recovery.sauna")
        host.tap("gym.fixture.dipStation")
        host.waitUntil("It has turned") { host.isOn("gym.recovery.sauna") != sauna }
        leave()
        host.tap("settings.gym")
        host.waitFor("gym.name")
        assertEquals(!sauna, host.isOn("gym.recovery.sauna"))
        assertEquals(1, saves)
    }

    @Test
    fun backWhileTheNameIsTypedSavesIt() {
        open()
        host.type("gym.name", "Garage", save = "gym.name")
        // The first Back puts the keyboard away.
        Espresso.pressBack()
        host.waitFor("settings.gymPage")
        Espresso.pressBack()
        host.waitFor("settings.gymPage", shown = false)
        waitForWords("settings.gym", "Garage")
        assertEquals(1, saves)
    }

    @Test
    fun aStepUpAndDownAgainIsNothingToSave() {
        open()
        val before = rule.drawn("settings.gymPage")
        host.tap("gym.machineStep.up")
        host.waitUntil("The stacks' step has moved") { rule.drawn("settings.gymPage") != before }
        host.tap("gym.machineStep.down")
        host.waitUntil("And back") { rule.drawn("settings.gymPage") == before }
        leave()
        assertEquals("As it was, there's nothing to save", 0, saves)
    }

    @Test
    fun aSaveThatFailsIsSaidOverSettingsAndTriedAgain() {
        open()
        host.tap("gym.unitLb")
        waitForWords("gym.bar", "45\u00A0lb")
        host.bridge.failing = { it is GymEditRequest && it.save }
        host.tap("settings.back")
        host.waitFor("root.problem")
        assertFalse("plates in lb" in rule.drawn("settings.gym"))
        host.tap("root.tryAgain")
        waitForWords("settings.gym", "plates in lb")
        host.waitFor("root.problem", shown = false)
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-openSettings", "-settingsPage", "gym", twiceTheText = true, first = "gym.name")
        rule.assertTextsUncut("settings.gymPage")
        assertTrue(host.exists("settings.gymPage"))
    }
}
