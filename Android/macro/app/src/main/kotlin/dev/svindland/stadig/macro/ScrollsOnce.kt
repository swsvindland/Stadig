package dev.svindland.stadig.macro

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/**
 * A page's column scrolls once there's something on it ([answered]: its screen, or that it couldn't be read). A page drawn shorter than the
 * place it was left at moves to its end for good. Of one made again after the system stopped the app that would be the top, so it has its
 * place back with the first answer. A page that scrolls by itself has the [state] to do it with.
 */
@Composable
internal fun Modifier.scrollsOnce(
    answered: Boolean,
    state: ScrollState = rememberScrollState(),
): Modifier = if (answered) verticalScroll(state) else this
