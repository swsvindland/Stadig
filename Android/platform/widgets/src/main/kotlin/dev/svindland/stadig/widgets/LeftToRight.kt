package dev.svindland.stadig.widgets

import android.text.TextUtils
import android.view.View
import androidx.compose.runtime.Composable
import androidx.glance.GlanceModifier
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.ColumnScope
import androidx.glance.layout.Row
import androidx.glance.layout.RowScope
import androidx.glance.text.Text
import androidx.glance.text.TextAlign
import androidx.glance.text.TextStyle
import java.util.Locale

// The apps are in English alone, and read from left to right on an Arabic or a Hebrew phone too. A home screen there mirrors a widget, and
// nothing in it can say not to: each of Glance's layouts follows the phone's language from Android 13, and before that the home screen it's in,
// which follows it too. So what would be turned round is handed over the other way round.

/** A mark that's never seen: what stands between two of them is read from left to right, whatever it begins and ends with. */
private const val MARK = '\u200E'

/** As the home screen's own views ask it. */
private val isMirrored: Boolean
    get() = TextUtils.getLayoutDirectionFromLocale(Locale.getDefault()) == View.LAYOUT_DIRECTION_RTL

/** A row whose first of [parts] is the leftmost. */
@Composable
fun LeftToRightRow(
    parts: List<@Composable RowScope.() -> Unit>,
    modifier: GlanceModifier = GlanceModifier,
    verticalAlignment: Alignment.Vertical = Alignment.Top,
) {
    val order = if (isMirrored) parts.asReversed() else parts
    Row(modifier, verticalAlignment = verticalAlignment) { order.forEach { it() } }
}

/** A column whose parts are along its left side. */
@Composable
fun LeftToRightColumn(
    modifier: GlanceModifier = GlanceModifier,
    content: @Composable ColumnScope.() -> Unit,
) = Column(modifier, horizontalAlignment = if (isMirrored) Alignment.End else Alignment.Start, content = content)

/** A text from the left. Without the marks an Arabic phone's "1 of 4" would read "of 4 1". */
@Composable
fun LeftToRightText(
    text: String,
    style: TextStyle,
    modifier: GlanceModifier = GlanceModifier,
) = Text("$MARK$text$MARK", modifier, style.copy(textAlign = TextAlign.Left))
