package dev.svindland.stadig.design

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/**
 * A switch in the Ink look: the accent when it's on, and the raised grey ringed in the quietest word grey when it's off, which
 * stands out from a card where Material's own is lilac. It only shows a state: the row it's in is the control (`toggleable`, with
 * `Role.Switch`), so it takes no tap and says nothing to a screen reader itself.
 */
@Composable
fun InkSwitch(
    checked: Boolean,
    modifier: Modifier = Modifier,
) {
    val off = Ink.text3.resolve()
    Switch(
        checked = checked,
        onCheckedChange = null,
        modifier = modifier,
        colors =
            SwitchDefaults.colors(
                checkedThumbColor = MaterialTheme.colorScheme.onPrimary,
                checkedTrackColor = LocalAccent.current.resolve(),
                uncheckedThumbColor = off,
                uncheckedTrackColor = Ink.raised.resolve(),
                uncheckedBorderColor = off,
            ),
    )
}
