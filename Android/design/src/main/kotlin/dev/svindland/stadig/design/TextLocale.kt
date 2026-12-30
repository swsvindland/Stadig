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
 *
 * The first day of the week goes by the region, unless the person has picked one themselves: Android's regional preferences write that
 * into the locale, so it's carried over. Nothing else of theirs is: their digits aren't the text's.
 */
fun textLocale(
    language: String,
    device: Locale,
): Locale =
    Locale
        .Builder()
        .setLanguage(language)
        .setRegion(device.country)
        .setUnicodeLocaleKeyword(FIRST_DAY, device.getUnicodeLocaleType(FIRST_DAY))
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

/** Unicode's names for what a locale can have picked: the first day of the week, and the digits, with its name for English's. */
private const val FIRST_DAY = "fw"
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
    val language = stringResource(R.string.text_language)
    val locales = LocalConfiguration.current.locales
    return remember(language, locales) { numberLocale(phoneLocale(language, locales.all())) }
}

/** The same for what has no composition, of its own context or one that's [inTextLocale]. */
fun Context.numberLocale(): Locale =
    numberLocale(phoneLocale(getString(R.string.text_language), resources.configuration.locales.all()))

/**
 * What a window goes by once its text is settled, on a phone with the languages [phone]: the text's locale, and after it the phone's own
 * for [phoneLocale] to find, which is the first of them. The rest say nothing of what the person reads here.
 */
internal fun settledLocales(
    language: String,
    phone: List<Locale>,
): List<Locale> = listOf(textLocale(language, phone[0]), numberLocale(phone[0]))

/**
 * The phone's own locale, of a window's [locales]: the second when they're [settledLocales]', and otherwise the first. Only what's made of
 * the second can tell: a phone's own second language can have English's digits too, since a person can pick the digits of each.
 */
internal fun phoneLocale(
    language: String,
    locales: List<Locale>,
): Locale = locales.getOrNull(1)?.takeIf { locales == settledLocales(language, listOf(it)) } ?: locales[0]

private fun LocaleList.all(): List<Locale> = List(size()) { this[it] }

/**
 * Whether the phone's clock has twenty-four hours. Until the person has chosen, Android goes by the language of the context it's asked
 * with, and doesn't know for every region what English there does. So it's asked with the phone's, as [numberLocale] has it.
 */
@Composable
fun clockHas24Hours(): Boolean {
    val context = LocalContext.current
    val phone = numberLocale()
    return DateFormat.is24HourFormat(remember(context, phone) { context.goingBy(listOf(phone)) })
}

/**
 * This context with its resources in the language of the app's text and the phone's region, as [textLocale] has it. Android writes a
 * string's numbers in the digits of its resources' language, and picks one or many by its rules, so on an Arabic phone an English
 * sentence would have Arabic digits, and a French one would say "0 session".
 *
 * An activity's own goes over what it's given, and then every window it opens has it, a sheet and a menu too:
 *
 *     override fun attachBaseContext(newBase: Context) = super.attachBaseContext(newBase.inTextLocale())
 *
 * What has no activity, a widget or a notification, asks this of the context it has, for its strings. That's the phone's own, never one
 * that has been through this: the text would be the same, but the phone's marks for [numberLocale] would be lost. The locale for Swift is
 * still `Locale.getDefault()`.
 */
fun Context.inTextLocale(): Context =
    goingBy(settledLocales(getString(R.string.text_language), resources.configuration.locales.all()))

/**
 * This activity as it is on a phone in [phone] (a language tag), for the debug `-locale`. It's a context to show the screens in, since an
 * activity can't change its own by the time it has its arguments, and a sheet's window takes after the view it's opened from.
 */
fun Activity.asOnAPhoneIn(phone: String): Context {
    val locales = settledLocales(getString(R.string.text_language), listOf(Locale.forLanguageTag(phone)))
    return ContextThemeWrapper(this, theme).also { it.applyOverrideConfiguration(configuration(locales)) }
}

private fun Context.goingBy(locales: List<Locale>): Context = createConfigurationContext(configuration(locales))

/**
 * What a context changes to go by [locales]: them alone, so the rest stays the phone's and is followed as it changes. On some versions of
 * Android a new configuration has a text size of its own, which would take the place of the person's; 0 is none.
 *
 * Lint's warning is about a bundle that leaves out the languages a phone doesn't have. The apps have one.
 */
@SuppressLint("AppBundleLocaleChanges")
private fun configuration(locales: List<Locale>): Configuration =
    Configuration().apply {
        fontScale = 0f
        setLocales(LocaleList(*locales.toTypedArray()))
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
