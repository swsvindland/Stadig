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
}
