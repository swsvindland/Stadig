package dev.svindland.stadig.macro.amount

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroAmountKeys
import dev.svindland.stadig.macro.shared.MacroNumbers

private val GAP = 8.dp

/** The digits as they stand, three across, each row with a fraction beside it. The last has the mark, nought and delete. */
private val ROWS = listOf(listOf("1", "2", "3") to "½", listOf("4", "5", "6") to "¼", listOf("7", "8", "9") to "¾")
private const val LAST_FRACTION = "⅓"

/**
 * The keys an amount is typed on, as iOS's: digits, the phone's own decimal mark, delete, and the fractions beside them, which are off
 * where [fractions] says that nobody halves what's counted. [onKey] gets one of [MacroAmountKeys] and what's on the key. With less room
 * than its rows want they share what there is, or the last of them would be out of it.
 */
@Composable
internal fun AmountKeypad(
    fractions: Boolean,
    onKey: (kind: String, value: String?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val digit: @Composable (String, Modifier) -> Unit = { value, modifier ->
        TextKey(value, value, modifier) { onKey(MacroAmountKeys.DIGIT, value) }
    }
    val fraction: @Composable (String, Modifier) -> Unit = { glyph, modifier ->
        TextKey(glyph, glyph, modifier, quiet = true, enabled = fractions) { onKey(MacroAmountKeys.FRACTION, glyph) }
    }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(GAP)) {
        for ((digits, glyph) in ROWS) {
            Row(Modifier.weight(1f, fill = false), horizontalArrangement = Arrangement.spacedBy(GAP)) {
                for (value in digits) digit(value, Modifier.weight(1f))
                fraction(glyph, Modifier.weight(1f))
            }
        }
        Row(Modifier.weight(1f, fill = false), horizontalArrangement = Arrangement.spacedBy(GAP)) {
            TextKey(
                MacroNumbers.mark(numberLocale()),
                "point",
                Modifier.weight(1f),
            ) { onKey(MacroAmountKeys.POINT, null) }
            digit("0", Modifier.weight(1f))
            DeleteKey(Modifier.weight(1f)) { onKey(MacroAmountKeys.DELETE, null) }
            fraction(LAST_FRACTION, Modifier.weight(1f))
        }
    }
}

/** A key with what it types on it. The fractions are [quiet]er, beside the digits. */
@Composable
private fun TextKey(
    title: String,
    id: String,
    modifier: Modifier,
    quiet: Boolean = false,
    enabled: Boolean = true,
    onClick: () -> Unit,
) = Key(id, modifier, enabled, onClick) {
    BasicText(
        title,
        maxLines = 1,
        style =
            TextStyle(
                fontSize = 20.sp,
                fontWeight = if (quiet) FontWeight.Medium else FontWeight.SemiBold,
                fontFeatureSettings = "tnum",
                color = (if (quiet) Ink.text2 else Ink.text).resolve(),
            ),
    )
}

@Composable
private fun DeleteKey(
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val delete = stringResource(R.string.amount_delete)
    Key("delete", modifier.semantics { contentDescription = delete }, enabled = true, onClick) {
        Image(
            painterResource(R.drawable.ic_backspace),
            contentDescription = null,
            colorFilter = ColorFilter.tint(Ink.text.resolve()),
            modifier = Modifier.size(with(LocalDensity.current) { 22.sp.toDp() }),
        )
    }
}

@Composable
private fun Key(
    id: String,
    modifier: Modifier,
    enabled: Boolean,
    onClick: () -> Unit,
    content: @Composable () -> Unit,
) = Box(
    modifier
        .heightIn(min = 46.dp)
        .alpha(if (enabled) 1f else 0.35f)
        .clip(RoundedCornerShape(12.dp))
        .background(Ink.raised.resolve())
        .testTag("amount.key.$id")
        .clickable(enabled = enabled, role = Role.Button, onClick = onClick),
    contentAlignment = Alignment.Center,
) { content() }
