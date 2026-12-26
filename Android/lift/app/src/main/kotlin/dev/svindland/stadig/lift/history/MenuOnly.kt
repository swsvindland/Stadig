package dev.svindland.stadig.lift.history

import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.indication
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalInputModeManager

/**
 * For what has a menu and nothing else to it, an activity in the history or a photo: a long press opens it and, with a keyboard, Enter, as it's
 * let go of. It's no button, which it would be said to be with a press that does nothing.
 */
@Composable
internal fun Modifier.opensOnlyAMenu(onMenu: () -> Unit): Modifier {
    val menu by rememberUpdatedState(onMenu)
    val touch = LocalHapticFeedback.current
    return onKeyEvent { event ->
        val enter = event.key == Key.Enter || event.key == Key.NumPadEnter || event.key == Key.DirectionCenter
        if (enter && event.type == KeyEventType.KeyUp) menu()
        enter
    }.takesAKeyboardsFocus().pointerInput(Unit) {
        detectTapGestures(
            onLongPress = {
                touch.performHapticFeedback(HapticFeedbackType.LongPress)
                menu()
            },
        )
    }
}

/** For what's no button. Like a button's, its focus is a keyboard's alone. */
@Composable
internal fun Modifier.takesAKeyboardsFocus(): Modifier {
    val source = remember { MutableInteractionSource() }
    val modes = LocalInputModeManager.current
    return indication(source, LocalIndication.current)
        .focusProperties { canFocus = modes.inputMode == InputMode.Keyboard }
        .focusable(interactionSource = source)
}
