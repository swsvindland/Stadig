package dev.svindland.stadig.design

import android.app.UiModeManager
import android.content.Context
import android.os.Build
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.gestures.LocalBringIntoViewSpec
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.ProvidableCompositionLocal
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext

/** The running app's accent; the screens read it for links, fills and rulers. */
val LocalAccent: ProvidableCompositionLocal<InkColor> = compositionLocalOf { Ink.lift }

/** Whether the person turned the system's contrast up (Android 14's contrast setting at its high step). */
val LocalIncreasedContrast: ProvidableCompositionLocal<Boolean> = compositionLocalOf { false }

/** Android's contrast setting, 0 to 1 in three steps; 0.5 is its "medium", which is where "increased" starts. */
private const val INCREASED_CONTRAST = 0.5f

internal fun isIncreasedContrast(contrast: Float): Boolean = contrast >= INCREASED_CONTRAST

/**
 * The contrast setting, read when the theme is made and then followed: the state starts from the setting
 * itself (so a person with increased contrast never sees a normal-contrast frame on rotation or recreate),
 * and a listener (API 34 and later; below it the setting doesn't exist) updates it and goes when the theme
 * leaves the composition. The read is one call on the system service, with nothing to pull out and test
 * without a device; [isIncreasedContrast] holds the rule.
 */
@Composable
private fun rememberIncreasedContrast(context: Context): Boolean {
    val supported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE
    val modes = if (supported) context.getSystemService(UiModeManager::class.java) else null
    val state =
        remember(context) {
            mutableStateOf(
                if (supported && modes != null) isIncreasedContrast(modes.contrast) else false,
            )
        }
    if (supported && modes != null) {
        DisposableEffect(context) {
            state.value = isIncreasedContrast(modes.contrast)
            val listener = UiModeManager.ContrastChangeListener { state.value = isIncreasedContrast(it) }
            modes.addContrastChangeListener(context.mainExecutor, listener)
            onDispose { modes.removeContrastChangeListener(listener) }
        }
    }
    return state.value
}

/**
 * Material 3 restyled from [Ink] with no dynamic colour: the ground and card fills, the accent for
 * primary, the word greys for text and the hairline for outlines. Something is brought in sight as [InSight] has it.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun StadigTheme(
    accent: InkColor,
    onAccent: InkColor = Ink.onAccent,
    content: @Composable () -> Unit,
) {
    val dark = isSystemInDarkTheme()
    val increased = rememberIncreasedContrast(LocalContext.current)

    fun InkColor.c() = at(dark, increased)
    val scheme =
        if (dark) {
            darkColorScheme(
                primary = accent.c(),
                onPrimary = onAccent.c(),
                background = Ink.ground.c(),
                onBackground = Ink.text.c(),
                surface = Ink.ground.c(),
                onSurface = Ink.text.c(),
                onSurfaceVariant = Ink.text2.c(),
                surfaceVariant = Ink.raised.c(),
                surfaceContainer = Ink.surface.c(),
                surfaceContainerHigh = Ink.raised.c(),
                outline = Ink.text3.c(),
                outlineVariant = Ink.hairline.c(),
                error = Ink.bad.c(),
            )
        } else {
            lightColorScheme(
                primary = accent.c(),
                onPrimary = onAccent.c(),
                background = Ink.ground.c(),
                onBackground = Ink.text.c(),
                surface = Ink.ground.c(),
                onSurface = Ink.text.c(),
                onSurfaceVariant = Ink.text2.c(),
                surfaceVariant = Ink.raised.c(),
                surfaceContainer = Ink.surface.c(),
                surfaceContainerHigh = Ink.raised.c(),
                outline = Ink.text3.c(),
                outlineVariant = Ink.hairline.c(),
                error = Ink.bad.c(),
            )
        }
    CompositionLocalProvider(
        LocalAccent provides accent,
        LocalIncreasedContrast provides increased,
        LocalBringIntoViewSpec provides InSight,
    ) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
