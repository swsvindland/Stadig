package dev.svindland.stadig.lift

import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.espresso.Espresso
import dev.svindland.stadig.lift.shared.ProfileEditRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import kotlin.math.roundToInt

/** About you and Outside the gym over the real Swift, from Settings: what's changed on one is saved as it's left. */
class ProfilePagesTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    private val saves get() = host.bridge.asked.count { it is ProfileEditRequest && it.save }

    /** The page is opened from Settings' own row, which says what's set there. */
    private fun open(page: String) {
        host.tabs("-seedSampleData", "-openSettings", first = "settings.screen")
        host.tap("settings.$page")
        host.waitFor("settings.${page}Page")
    }

    private fun waitForWords(
        tag: String,
        words: String,
    ) = host.waitUntil("$tag says $words") { host.exists(tag) && words in rule.drawn(tag) }

    @Test
    fun aChangedDayShowsInSettings() {
        open("profile")
        host.tap("settings.days6")
        host.waitForPicked("settings.days6")
        assertEquals("Nothing is saved until it's left", 0, saves)
        host.tap("settings.back")
        waitForWords("settings.profile", "6 days")
        assertEquals(1, saves)
    }

    @Test
    fun aHalfTypedYearKeepsTheOldOne() {
        open("profile")
        host.waitFor("settings.birthYear")
        val year = host.typed("settings.birthYear")
        host.type("settings.birthYear", "19", save = "settings.birthYear")
        waitForWords("settings.profilePage", "Enter the full year, 1926 to 2016.")
        // The first Back puts the keyboard away.
        Espresso.pressBack()
        host.waitFor("settings.profilePage")
        Espresso.pressBack()
        host.waitFor("settings.profilePage", shown = false)
        host.tap("settings.profile")
        host.waitFor("settings.birthYear")
        assertEquals(year, host.typed("settings.birthYear"))
        assertEquals(0, saves)
    }

    @Test
    fun backFromTheKeyboardThenBackSaves() {
        open("profile")
        host.type("settings.birthYear", "1988", save = "settings.birthYear")
        Espresso.pressBack()
        host.waitFor("settings.profilePage")
        Espresso.pressBack()
        host.waitFor("settings.profilePage", shown = false)
        host.tap("settings.profile")
        host.waitUntil("It's 1988") { host.exists("settings.birthYear") && host.typed("settings.birthYear") == "1988" }
        assertEquals(1, saves)
    }

    /** Seven of them in a card is the least room they get. On two lines, "Mon" would make them all taller. */
    @Test
    fun aDaysNameStaysInOnePiece() {
        open("profile")
        host.waitFor("settings.weekday1")
        val chip = rule.onNodeWithTag("settings.weekday1").fetchSemanticsNode()
        assertEquals(44f, chip.size.height / chip.layoutInfo.density.density, 0.5f)
    }

    @Test
    fun theUnitsChangeTheHeightShown() {
        open("profile")
        host.waitFor("settings.height")
        val centimetres = host.typed("settings.height").toDouble()
        host.tap("settings.lengthUnitInch")
        val inches = (centimetres / 2.54 * 10).roundToInt() / 10.0
        host.waitUntil("It's $inches in") { host.typed("settings.height").toDoubleOrNull() == inches }
    }

    /** The unit is picked from the keyboard, with the number still being typed. */
    @Test
    fun aHeightBeingTypedIsSaidInTheOtherUnit() {
        open("profile")
        host.type("settings.height", "175", save = "settings.height")
        host.tap("settings.lengthUnitInch")
        host.waitUntil("It's 68.9 in") { host.typed("settings.height") == "68.9" }
        host.tap("settings.lengthUnitCm")
        host.waitUntil("It's 175 cm") { host.typed("settings.height") == "175" }
    }

    /** A screen reader goes from one to the next: a card has several. */
    @Test
    fun aCardsPartsAreHeadings() {
        open("profile")
        host.waitFor("settings.days6")
        for (part in listOf("Days a week", "Longest session", "Preferred days")) {
            rule.onNode(hasText(part) and isHeading()).assertExists()
        }
    }

    @Test
    fun aSaveThatFailsIsSaidOverSettingsAndTriedAgain() {
        open("profile")
        host.tap("settings.days6")
        host.waitForPicked("settings.days6")
        host.bridge.failing = { it is ProfileEditRequest && it.save }
        host.tap("settings.back")
        host.waitFor("root.problem")
        assertFalse("6 days" in rule.drawn("settings.profile"))
        host.tap("root.tryAgain")
        waitForWords("settings.profile", "6 days")
        host.waitFor("root.problem", shown = false)
    }

    /** The sample lifter does BJJ on Tuesdays and Thursdays, and today is a Wednesday. */
    @Test
    fun anActivityAddedIsOnToday() {
        open("outside")
        host.tap("outside.add")
        host.tap("recurring.weekday3")
        host.waitForPicked("recurring.weekday3")
        host.tap("recurring.save")
        host.waitUntil("There are two") { host.count("outside.activity") == 2 }
        host.tap("settings.back")
        waitForWords("settings.outside", "Wed")
        host.tap("settings.back")
        waitForWords("today.next", "BJJ")
    }

    @Test
    fun anActivityIsChangedAndRemoved() {
        open("outside")
        host.tap("outside.activity")
        host.tap("recurring.weekday6")
        host.tap("recurring.save")
        waitForWords("outside.activity", "Tue, Thu, Sat")
        host.tap("outside.activity")
        host.tap("recurring.remove")
        host.waitFor("outside.activity", shown = false)
        host.tap("settings.back")
        waitForWords("settings.outside", "None yet.")
    }

    @Test
    fun theSheetsCancelChangesNothing() {
        open("outside")
        host.tap("outside.activity")
        host.tap("recurring.weekday6")
        host.tap("recurring.cancel")
        host.waitFor("recurring.sheet", shown = false)
        assertFalse("Sat" in rule.drawn("outside.activity"))
        host.tap("settings.back")
        host.waitFor("settings.outsidePage", shown = false)
        assertEquals(0, saves)
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-openSettings", twiceTheText = true, first = "settings.screen")
        for ((page, last) in listOf("profile" to "settings.lengthUnitInch", "outside" to "outside.add")) {
            host.tap("settings.$page")
            host.waitFor(last)
            rule.assertTextsUncut("settings.${page}Page")
            host.tap("settings.back")
            host.waitFor("settings.${page}Page", shown = false)
        }
        assertTrue(host.exists("settings.screen"))
    }
}
