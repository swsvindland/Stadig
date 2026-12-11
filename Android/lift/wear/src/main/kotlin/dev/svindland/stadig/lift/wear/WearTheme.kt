package dev.svindland.stadig.lift.wear

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.wear.compose.material3.ColorScheme
import androidx.wear.compose.material3.MaterialTheme
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.LocalInkDark

/** True black, the Watch app's ground (`.background(.black)`): the OLED is off where nothing is drawn. */
val WEAR_GROUND = Color.Black

/**
 * Wear's Material 3 theme restyled from [Ink], with no dynamic colour: the ground and card fills, the accent for the
 * primary, the word greys for text. The same mapping as the phone's `StadigTheme`, onto Wear's colour roles.
 */
@Composable
fun WearTheme(
    accent: InkColor,
    content: @Composable () -> Unit,
) {
    // A watch is dark in every setting, and its ground is true black, as the Watch app's is.
    fun InkColor.c() = at(dark = true, increased = false)
    val scheme =
        ColorScheme(
            primary = accent.c(),
            onPrimary = Ink.onAccent.c(),
            background = WEAR_GROUND,
            onBackground = Ink.text.c(),
            surfaceContainer = Ink.raised.c(),
            onSurface = Ink.text.c(),
            onSurfaceVariant = Ink.text2.c(),
            outline = Ink.text3.c(),
            outlineVariant = Ink.hairline.c(),
            error = Ink.bad.c(),
        )
    CompositionLocalProvider(LocalAccent provides accent, LocalInkDark provides true) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
