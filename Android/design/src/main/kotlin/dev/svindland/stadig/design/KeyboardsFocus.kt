package dev.svindland.stadig.design

import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.focusable
import androidx.compose.foundation.indication
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.platform.LocalInputModeManager

/** For what's no button. Like a button's, its focus is a keyboard's alone. */
@Composable
fun Modifier.takesAKeyboardsFocus(): Modifier {
    val source = remember { MutableInteractionSource() }
    val modes = LocalInputModeManager.current
    return indication(source, LocalIndication.current)
        .focusProperties { canFocus = modes.inputMode == InputMode.Keyboard }
        .focusable(interactionSource = source)
}
