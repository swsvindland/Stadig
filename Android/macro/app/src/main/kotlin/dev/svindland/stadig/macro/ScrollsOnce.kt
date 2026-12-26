package dev.svindland.stadig.macro

import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/**
 * A page's column scrolls once there's something on it ([answered]: its screen, or that it couldn't be read). A page drawn shorter than the
 * place it was left at moves to its end for good. Of one made again after the system stopped the app that would be the top, so it has its
 * place back with the first answer.
 */
@Composable
internal fun Modifier.scrollsOnce(answered: Boolean): Modifier =
    if (answered) verticalScroll(rememberScrollState()) else this
