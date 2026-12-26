package dev.svindland.stadig.design

import androidx.annotation.DrawableRes
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.sp

/** An item of a dropdown menu, in the warning's red when it is [destructive], with its [mark] in front where its menu has them. */
@Composable
fun MenuItem(
    words: Int,
    tag: String,
    destructive: Boolean = false,
    @DrawableRes mark: Int? = null,
    onClick: () -> Unit,
) = MenuItem(stringResource(words), tag, destructive, mark, onClick)

/** A [MenuItem] whose words say more than a string's. */
@Composable
fun MenuItem(
    words: String,
    tag: String,
    destructive: Boolean = false,
    @DrawableRes mark: Int? = null,
    onClick: () -> Unit,
) {
    val ink = (if (destructive) Ink.bad else Ink.text).resolve()
    DropdownMenuItem(
        text = { BasicText(words, style = menuStyle().copy(color = ink)) },
        onClick = onClick,
        modifier = Modifier.testTag(tag),
        leadingIcon = mark?.let { { Mark(it, ink, MENU_MARK) } },
    )
}

/** What every menu's words are set in, an item's and an option's. */
@Composable
fun menuStyle(): TextStyle = TextStyle(fontSize = 17.sp, color = Ink.text.resolve())

/** A menu item's mark, as tall as its line. */
val MENU_MARK = 22.sp
