package dev.svindland.stadig.lift

import android.content.res.Configuration
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.TimePickerColors
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.ChoiceCard
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.PickChip
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.WeekdayChips
import dev.svindland.stadig.design.clockColors
import dev.svindland.stadig.design.contrastRatio
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.session.HurtRow
import dev.svindland.stadig.lift.shared.MobilityTestView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The colours :design draws its controls in, read off the screen: the theme's own on an accent fill, and Ink's on a switch. */
class ThemeColoursTest {
    @get:Rule
    val rule = createComposeRule()

    /** [content] on a card, under a theme that brings its own words-on-accent colour, light or [dark] whatever the device says. */
    private fun host(
        dark: Boolean = false,
        content: @Composable () -> Unit,
    ) {
        rule.setContent {
            val night = if (dark) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO
            val shown =
                Configuration(LocalConfiguration.current).apply {
                    uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or night
                }
            CompositionLocalProvider(LocalConfiguration provides shown) {
                StadigTheme(accent = Ink.macro, onAccent = OWN) {
                    Box(Modifier.background(Ink.surface.resolve())) { content() }
                }
            }
        }
    }

    private fun pixels(tag: String): PixelMap = rule.onNodeWithTag(tag).captureToImage().toPixelMap()

    private fun PixelMap.holds(colour: Color): Boolean =
        (0 until width).any { x -> (0 until height).any { y -> this[x, y].toArgb() == colour.toArgb() } }

    private fun assertOwn(tag: String) {
        val drawn = pixels(tag)
        assertTrue("$tag isn't drawn in the theme's own colour", drawn.holds(Color(0xFF000000L or OWN.light)))
    }

    @Test
    fun aThemesOwnColourReachesTheWordsOnAButton() {
        host { InkButton("Continue", enabled = true, testTag = "button", onClick = {}) }
        assertOwn("button")
    }

    @Test
    fun aThemesOwnColourReachesAPickedCardsCheck() {
        host {
            ChoiceCard("Stronger", null, selected = true, enabled = true, testTag = "card", onClick = {})
        }
        assertOwn("card")
    }

    @Test
    fun aThemesOwnColourReachesAPickedDay() {
        host { WeekdayChips(listOf("Mon", "Tue"), selected = setOf(1), testTagPrefix = "day", onToggle = {}) }
        assertOwn("day1")
    }

    @Test
    fun aThemesOwnColourReachesAPickedChip() {
        host { PickChip("Knee", on = true, tag = "chip", onClick = {}) }
        assertOwn("chip")
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @Test
    fun aThemesOwnColourReachesTheClock() {
        lateinit var colours: TimePickerColors
        host { colours = clockColors() }
        rule.runOnIdle {
            val own = Color(0xFF000000L or OWN.light)
            assertEquals(
                listOf(own, own, own),
                colours.run {
                    listOf(
                        clockDialSelectedContentColor,
                        periodSelectorSelectedContentColor,
                        timeSelectorSelectedContentColor,
                    )
                },
            )
        }
    }

    @Test
    fun aSwitchThatIsOffIsInksAndStandsOutFromItsCard() = offSwitch(dark = false)

    @Test
    fun aSwitchThatIsOffInTheDarkIsInksAndStandsOutFromItsCard() = offSwitch(dark = true)

    private fun offSwitch(dark: Boolean) {
        host(dark) { HurtRow(test(painful = false), tag = "hurt", onChange = {}) }
        val row = pixels("hurt")
        val card = Ink.surface.at(dark, increased = false)
        // The switch ends the row: its outline is at the very edge, and its track, with the thumb at the other end, inside it.
        val outline = row[row.width - px(1), row.height / 2]
        val track = row[row.width - px(12), row.height / 2]
        val ratio = contrastRatio(outline.rgb(), card.rgb())
        assertTrue("The outline $outline has $ratio to 1 on $card", ratio >= 3)
        assertEquals("The track is Ink's", Ink.raised.at(dark, increased = false).toArgb(), track.toArgb())
    }

    @Test
    fun aSwitchThatIsOnIsTheAccentWithTheThemesOwnThumb() {
        host { HurtRow(test(painful = true), tag = "hurt", onChange = {}) }
        val row = pixels("hurt")
        val thumb = row[row.width - px(16), row.height / 2]
        val track = row[row.width - px(40), row.height / 2]
        assertEquals("The track", Ink.macro.at(dark = false, increased = false).toArgb(), track.toArgb())
        assertEquals("The thumb", Color(0xFF000000L or OWN.light).toArgb(), thumb.toArgb())
    }

    private fun px(dp: Int): Int = with(rule.density) { dp.dp.roundToPx() }

    private fun Color.rgb(): Long = toArgb().toLong() and 0xFFFFFFL

    private fun test(painful: Boolean) =
        MobilityTestView(
            test = "deepSquat",
            label = "Deep squat",
            instructions = "Sit as low as you can.",
            timed = true,
            ratings = emptyList(),
            rating = null,
            holdStartedMillis = null,
            holdEndsAtMillis = null,
            heldSeconds = null,
            painful = painful,
            needsResult = false,
            hasResult = false,
        )

    private companion object {
        /** A colour no palette here has, so finding it says where it came from. */
        val OWN = InkColor(0xFF00FFL, 0xFF00FFL)
    }
}
