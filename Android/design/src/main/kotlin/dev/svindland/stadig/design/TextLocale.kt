package dev.svindland.stadig.design

import android.text.TextUtils
import android.view.View
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.LayoutDirection
import java.util.Locale

/**
 * The locale for day names and dates: the app's own language (the app is English only, so its words are English)
 * with the device's region, so one screen never mixes languages ("LORDAG 12. DESEMBER" over English text). iOS gets
 * the same from `en_NO`. [language] is the `text_language` resource; the locale handed to Swift is the device's.
 */
fun textLocale(
    language: String,
    device: Locale,
): Locale =
    Locale
        .Builder()
        .setLanguage(language)
        .setRegion(device.country)
        .build()

@Composable
fun textLocale(): Locale {
    val language = stringResource(R.string.text_language)
    val device = LocalConfiguration.current.locales[0]
    return remember(language, device) { textLocale(language, device) }
}

/**
 * Lays [content] out in the direction of the app's own language, not the device's. The app is English only, so on an
 * Arabic or Hebrew phone it reads left to right, as iOS's does; without this the system mirrors an English layout.
 * Each app's root wraps itself in it.
 */
@Composable
fun TextLayoutDirection(content: @Composable () -> Unit) {
    val locale = textLocale()
    val direction =
        remember(locale) {
            if (TextUtils.getLayoutDirectionFromLocale(locale) == View.LAYOUT_DIRECTION_RTL) {
                LayoutDirection.Rtl
            } else {
                LayoutDirection.Ltr
            }
        }
    CompositionLocalProvider(LocalLayoutDirection provides direction, content = content)
}
