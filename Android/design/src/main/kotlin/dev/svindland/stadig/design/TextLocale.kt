package dev.svindland.stadig.design

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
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
