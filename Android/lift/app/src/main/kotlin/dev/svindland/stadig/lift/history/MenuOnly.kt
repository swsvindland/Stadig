package dev.svindland.stadig.lift.history

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import dev.svindland.stadig.design.takesAKeyboardsFocus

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
