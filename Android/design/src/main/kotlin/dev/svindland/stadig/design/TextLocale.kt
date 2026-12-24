package dev.svindland.stadig.design

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.res.Configuration
import android.os.LocaleList
import android.text.TextUtils
import android.text.format.DateFormat
import android.view.ContextThemeWrapper
import android.view.View
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.LayoutDirection
import java.time.LocalDate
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

/**
 * A day's number alone, "19", in the digits of [locale]: that's [textLocale], as for the day's name beside it, so the two are of
 * one language whatever the phone's own digits are.
 */
fun dayNumber(
    day: LocalDate,
    locale: Locale,
): String = String.format(locale, "%d", day.dayOfMonth)

@Composable
fun textLocale(): Locale {
    val language = stringResource(R.string.text_language)
    val device = LocalConfiguration.current.locales[0]
    return remember(language, device) { textLocale(language, device) }
}

/** Unicode's name for a locale's digits, and for the ones English has. */
private const val DIGITS = "nu"
private const val ENGLISH_DIGITS = "latn"

/** [device] with the digits of the app's text, and all else its own: the decimal mark, how thousands are parted. */
internal fun numberLocale(device: Locale): Locale =
    Locale
        .Builder()
        .setLocale(device)
        .setUnicodeLocaleKeyword(DIGITS, ENGLISH_DIGITS)
        .build()

/**
 * The locale for a number that's written with a `NumberFormat`: the phone's own marks in the text's digits, "82,5" on a Norwegian phone.
 * [textLocale] has the same marks where Android knows how English is written in the region. It doesn't for all of them, and on older
 * phones not for Norway or France, whose "82,5" would be "82.5".
 */
@Composable
fun numberLocale(): Locale {
    val locales = LocalConfiguration.current.locales
    return remember(locales) { numberLocale(phoneLocale(locales)) }
}

/** The phone's own locale: the second of a window's in the text's ([inTextLocale] puts it there), the first of any other. */
private fun phoneLocale(locales: LocaleList): Locale =
    if (locales.size() > 1 && locales[1].getUnicodeLocaleType(DIGITS) == ENGLISH_DIGITS) locales[1] else locales[0]

/**
 * Whether the phone's clock has twenty-four hours. Asked of the app and not of the window: until the person has chosen, Android goes by
 * the language, and doesn't know for every region what English there does ([numberLocale]).
 */
@Composable
fun clockHas24Hours(): Boolean = DateFormat.is24HourFormat(LocalContext.current.applicationContext)

/**
 * This context with its resources in the language of the app's text and the phone's region, as [textLocale] has it. Android writes a
 * string's numbers in the digits of its resources' language, and picks one or many by its rules, so on an Arabic phone an English
 * sentence would have Arabic digits, and a French one would say "0 session".
 *
 * An activity's own goes over what it's given, and then every window it opens has it, a sheet and a menu too:
 *
 *     override fun attachBaseContext(newBase: Context) = super.attachBaseContext(newBase.inTextLocale())
 *
 * What has no activity, a widget or a notification, asks this of the context it has, for its strings. The phone's own locale is still
 * `Locale.getDefault()`, which is the one for Swift, and [numberLocale]'s and [clockHas24Hours]'s.
 */
fun Context.inTextLocale(): Context =
    createConfigurationContext(textConfiguration(phoneLocale(resources.configuration.locales)))

/**
 * This activity as it is on a phone in [phone] (a language tag), for the debug `-locale`. It's a context to show the screens in, since an
 * activity can't change its own by the time it has its arguments, and a sheet's window takes after the view it's opened from.
 */
fun Activity.asOnAPhoneIn(phone: String): Context =
    ContextThemeWrapper(
        this,
        theme,
    ).also { it.applyOverrideConfiguration(textConfiguration(Locale.forLanguageTag(phone))) }

/**
 * What [inTextLocale] changes for a phone in [device]: the locale alone, so the rest stays the phone's and is followed as it changes. On
 * some versions of Android a new configuration has a text size of its own, which would take the place of the person's; 0 is none.
 *
 * Lint's warning is about a bundle that leaves out the languages a phone doesn't have. The apps have one.
 */
@SuppressLint("AppBundleLocaleChanges")
private fun Context.textConfiguration(device: Locale): Configuration =
    Configuration().apply {
        fontScale = 0f
        setLocales(LocaleList(textLocale(getString(R.string.text_language), device), numberLocale(device)))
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
