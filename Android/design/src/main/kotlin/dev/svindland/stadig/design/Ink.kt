package dev.svindland.stadig.design

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ProvidableCompositionLocal
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.graphics.Color
import kotlin.math.pow

/**
 * One of Stadig's colours: 0xRRGGBB for light and for dark, and, with Increase Contrast on (Android's
 * contrast setting), the `increased` pair and alphas in their place. Ported from `Color(light:dark:...)`
 * in Apps/LiftTrack/iOS/Components/Stadig.swift.
 */
data class InkColor(
    val light: Long,
    val dark: Long,
    val increasedLight: Long? = null,
    val increasedDark: Long? = null,
    val lightAlpha: Float = 1f,
    val darkAlpha: Float = 1f,
    val increasedLightAlpha: Float? = null,
    val increasedDarkAlpha: Float? = null,
) {
    /** The colour for an appearance. A missing increased value falls back to the plain one, as on iOS. */
    fun at(
        dark: Boolean,
        increased: Boolean,
    ): Color {
        val rgb: Long
        val alpha: Float
        if (dark) {
            rgb = if (increased) increasedDark ?: this.dark else this.dark
            alpha = if (increased) increasedDarkAlpha ?: darkAlpha else darkAlpha
        } else {
            rgb = if (increased) increasedLight ?: light else light
            alpha = if (increased) increasedLightAlpha ?: lightAlpha else lightAlpha
        }
        return Color(0xFF000000L or rgb).copy(alpha = alpha)
    }
}

/**
 * Forces dark (or light) for the colours below it, whatever the system says; null follows the system. A watch is
 * dark in every setting, so Wear's theme provides true.
 */
val LocalInkDark: ProvidableCompositionLocal<Boolean?> = compositionLocalOf { null }

/** Whether Ink's dark values apply: a forced appearance wins over the system's. */
fun inkIsDark(
    forced: Boolean?,
    system: Boolean,
): Boolean = forced ?: system

/** The colour for the system's dark mode (or [LocalInkDark]) and contrast setting right now. */
@Composable
fun InkColor.resolve(): Color =
    at(dark = inkIsDark(LocalInkDark.current, isSystemInDarkTheme()), increased = LocalIncreasedContrast.current)

/**
 * Stadig's palette, the non-visionOS branches of `Ink` in Stadig.swift, value for value. There is no
 * dynamic colour: the look is the same on every phone.
 */
object Ink {
    val ground = InkColor(0xF4F2EDL, 0x0D0E10L)

    // With Increase Contrast every fill a word or a fill sits on steps further from the card, and
    // every colour below steps further from them (iOS's comment, which holds here).
    val surface = InkColor(0xFFFFFFL, 0x17191CL)
    val raised = InkColor(0xEBE8E1L, 0x212429L, 0xE2DED6L, 0x2A2E34L)
    val track = InkColor(0xE4E1DAL, 0x2A2D32L, 0xD9D5CDL, 0x33363CL)

    /** The ruler's tick marks, cut into the fill. */
    val tick = InkColor(0xFFFFFFL, 0x0D0E10L, lightAlpha = 0.7f, darkAlpha = 0.55f)

    val hairline =
        InkColor(
            0x16171AL,
            0xFFFFFFL,
            lightAlpha = 0.10f,
            darkAlpha = 0.09f,
            increasedLightAlpha = 0.28f,
            increasedDarkAlpha = 0.24f,
        )
    val text = InkColor(0x16171AL, 0xF4F2EEL)

    /** Every grey that carries words passes 4.5:1 on both grounds and the card. */
    val text2 = InkColor(0x55575AL, 0xB1B2ADL, 0x3F4144L, 0xD0D1CCL)
    val text3 = InkColor(0x6C6E70L, 0x8D8F8AL, 0x505255L, 0xB4B5B0L)

    val good = InkColor(0x12804FL, 0x3ECF8EL, 0x0D6B42L, 0x5BDDA0L)
    val ok = InkColor(0xA86400L, 0xF5B544L, 0x875000L, 0xF8C463L)
    val bad = InkColor(0xC8372BL, 0xFF6B5EL, 0xA82E24L, 0xFF8A7FL)

    val protein = InkColor(0xC63B30L, 0xFF7A70L, 0xA8302AL, 0xFF958CL)
    val carbs = InkColor(0x1F6FD0L, 0x5AA9FFL, 0x1A5CAEL, 0x7DBBFFL)
    val fat = InkColor(0xA86400L, 0xF5B544L, 0x875000L, 0xF8C463L)

    /** The two apps' accents, for saying which app measures a score. */
    val lift = InkColor(0x3355E0L, 0x6D8BFFL, 0x2B4CD0L, 0x8AA2FFL)
    val macro = InkColor(0x12804FL, 0x3ECF8EL, 0x0D6B42L, 0x5BDDA0L)

    /**
     * Words and marks on an accent fill: Stadig Lift's (Theme.swift in each iOS app has its own; Stadig
     * Macro's dark is 0x04291A, passed to `StadigTheme`).
     */
    val onAccent = InkColor(0xFFFFFFL, 0x0B1030L)

    /** A colour for words: the accent on a link, good on "+2". On iOS only Vision Pro changes it. */
    fun words(color: InkColor): InkColor = color
}

/** WCAG 2 contrast ratio, 1 to 21, between two opaque 0xRRGGBB colours. */
fun contrastRatio(
    foreground: Long,
    background: Long,
): Double {
    val a = luminance(foreground)
    val b = luminance(background)
    return (maxOf(a, b) + 0.05) / (minOf(a, b) + 0.05)
}

private fun luminance(rgb: Long): Double {
    fun channel(shift: Int): Double {
        val c = ((rgb shr shift) and 0xFF) / 255.0
        return if (c <= 0.03928) c / 12.92 else ((c + 0.055) / 1.055).pow(2.4)
    }
    return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
}
