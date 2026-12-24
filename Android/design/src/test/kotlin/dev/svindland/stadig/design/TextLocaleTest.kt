package dev.svindland.stadig.design

import org.junit.Test
import java.text.NumberFormat
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale
import kotlin.test.assertEquals

class TextLocaleTest {
    @Test
    fun theAppsLanguageWithTheDevicesRegion() {
        val locale = textLocale("en", Locale.forLanguageTag("nb-NO"))
        assertEquals("en", locale.language)
        assertEquals("NO", locale.country)
        assertEquals("Monday", DayOfWeek.MONDAY.getDisplayName(TextStyle.FULL, locale))
        assertEquals("Sat", DayOfWeek.SATURDAY.getDisplayName(TextStyle.SHORT, locale))
    }

    @Test
    fun aDaysNumberIsInTheTextsDigits() {
        val day = LocalDate.of(2026, 10, 19)
        val egypt = Locale.forLanguageTag("ar-EG")
        assertEquals("19", dayNumber(day, textLocale("en", egypt)))
        assertEquals("١٩", dayNumber(day, textLocale("ar", egypt)))
    }

    @Test
    fun aDeviceWithNoRegionGivesNone() {
        assertEquals("", textLocale("en", Locale.forLanguageTag("nb")).country)
    }

    /** The phone's marks, in the text's digits: a Norwegian's comma stays, and Arabic digits don't stand in an English sentence. */
    @Test
    fun aNumberHasThePhonesMarksInTheTextsDigits() {
        fun written(locale: Locale) = NumberFormat.getNumberInstance(locale).format(82.5)
        val egypt = Locale.forLanguageTag("ar-EG")
        assertEquals("٨٢٫٥", written(egypt))
        assertEquals("82.5", written(numberLocale(egypt)))
        for (own in listOf("nb-NO", "fr-FR", "pt-BR")) {
            val phone = Locale.forLanguageTag(own)
            assertEquals("82,5", written(numberLocale(phone)), own)
            assertEquals(phone.country, numberLocale(phone).country)
        }
    }

    /** A first day of the week they've picked themselves (Android's regional preferences) is theirs in any language. */
    @Test
    fun thePersonsOwnFirstDayOfTheWeekGoesAlongAndNothingElse() {
        val own = Locale.forLanguageTag("ar-EG-u-fw-mon-hc-h12-mu-celsius-nu-arab")
        assertEquals("en-EG-u-fw-mon", textLocale("en", own).toLanguageTag())
        assertEquals("en-NO", textLocale("en", Locale.forLanguageTag("nb-NO-u-nu-latn")).toLanguageTag())
    }

    private fun locales(vararg tags: String) = tags.map(Locale::forLanguageTag)

    private fun tags(locales: List<Locale>) = locales.map(Locale::toLanguageTag)

    /** What a phone in [phone]'s languages becomes, and what's then read of it as the phone's own. */
    private fun assertSettled(
        phone: List<Locale>,
        becomes: List<String>,
        own: String,
    ) {
        val settled = settledLocales("en", phone)
        assertEquals(becomes, tags(settled))
        assertEquals(own, phoneLocale("en", settled).toLanguageTag())
    }

    /** A person can pick the digits of each of their languages, so the second of a phone's can look as if it were put there here. */
    @Test
    fun aSecondLanguageIsntTakenForTheFirst() {
        val phone = locales("nb-NO", "ar-EG-u-nu-latn")
        assertEquals("nb-NO", phoneLocale("en", phone).toLanguageTag())
        assertSettled(phone, becomes = listOf("en-NO", "nb-NO-u-nu-latn"), own = "nb-NO-u-nu-latn")
        val bothPicked = locales("pt-BR-u-nu-latn", "ar-EG-u-nu-latn")
        assertEquals("pt-BR-u-nu-latn", phoneLocale("en", bothPicked).toLanguageTag())
        assertSettled(bothPicked, becomes = listOf("en-BR", "pt-BR-u-nu-latn"), own = "pt-BR-u-nu-latn")
    }

    @Test
    fun onlyOneLanguageIsThePhones() {
        for (own in listOf("nb-NO", "nb-NO-u-nu-latn")) {
            assertEquals(own, phoneLocale("en", locales(own)).toLanguageTag())
            assertSettled(locales(own), becomes = listOf("en-NO", "nb-NO-u-nu-latn"), own = "nb-NO-u-nu-latn")
        }
    }

    /** It's still English in Norway. The marks are English's then, so it's for the phone's own context. */
    @Test
    fun settledTwiceTheTextIsTheSame() {
        val once = settledLocales("en", locales("nb-NO", "ar-EG-u-nu-latn"))
        assertSettled(once, becomes = listOf("en-NO", "en-NO-u-nu-latn"), own = "en-NO-u-nu-latn")
    }
}
