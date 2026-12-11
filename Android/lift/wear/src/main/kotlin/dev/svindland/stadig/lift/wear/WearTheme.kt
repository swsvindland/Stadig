package dev.svindland.stadig.lift.wear

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.wear.compose.material3.ColorScheme
import androidx.wear.compose.material3.MaterialTheme
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent

/**
 * Wear's Material 3 theme restyled from [Ink], with no dynamic colour: the ground and card fills, the accent for the
 * primary, the word greys for text. The same mapping as the phone's `StadigTheme`, onto Wear's colour roles.
 */
@Composable
fun WearTheme(
    accent: InkColor,
    content: @Composable () -> Unit,
) {
    val dark = isSystemInDarkTheme()

    fun InkColor.c() = at(dark = dark, increased = false)
    val scheme =
        ColorScheme(
            primary = accent.c(),
            onPrimary = Ink.onAccent.c(),
            background = Ink.ground.c(),
            onBackground = Ink.text.c(),
            surfaceContainer = Ink.raised.c(),
            onSurface = Ink.text.c(),
            onSurfaceVariant = Ink.text2.c(),
            outline = Ink.text3.c(),
            outlineVariant = Ink.hairline.c(),
            error = Ink.bad.c(),
        )
    CompositionLocalProvider(LocalAccent provides accent) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
