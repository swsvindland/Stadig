package dev.svindland.stadig.design

import org.junit.Test
import java.time.DayOfWeek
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
    fun aDeviceWithNoRegionGivesNone() {
        assertEquals("", textLocale("en", Locale.forLanguageTag("nb")).country)
    }
}
