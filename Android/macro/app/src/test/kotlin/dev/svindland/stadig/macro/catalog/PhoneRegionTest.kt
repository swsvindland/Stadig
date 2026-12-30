package dev.svindland.stadig.macro.catalog

import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Locale

class PhoneRegionTest {
    private fun region(vararg tags: String) = phoneRegion(tags.map(Locale::forLanguageTag))

    @Test
    fun itsTheFirstLanguagesThatHasOne() {
        assertEquals("NO", region("nb-NO", "en-US"))
        assertEquals("The app's own language has none", "NO", region("en", "nb-NO"))
        assertEquals("419", region("es-419"))
        assertEquals("", region("en"))
        assertEquals("", region())
    }
}
