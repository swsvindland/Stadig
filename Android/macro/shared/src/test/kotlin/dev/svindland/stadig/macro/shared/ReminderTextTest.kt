package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** A reminder's doses, in the words the iPhone has (SupplementReminders.swift). */
class ReminderTextTest {
    private val strings = XmlStrings()

    private fun dose(
        name: String,
        count: Double,
        unit: String,
    ) = MacroReminderDose(name, "dose of $name", name, MacroServing(count, unit))

    @Test
    fun eachDoseHasItsAmount() {
        val doses =
            listOf(
                dose("Fish oil", 2.0, "softgels"),
                dose("Magnesium", 1.0, "capsule"),
                dose("Vitamin D", 0.5, "tablet"),
            )
        assertEquals(
            "Fish oil (2 softgels), Magnesium (1 capsule), Vitamin D (0.5 tablet)",
            ReminderText.doses(doses, strings, Locale.US),
        )
        assertEquals("Fish oil (2 softgels)", ReminderText.doses(doses.take(1), strings, Locale.US))
        assertEquals("", ReminderText.doses(emptyList(), strings, Locale.US))
    }

    @Test
    fun theDecimalMarkIsThePhones() {
        val norwegian = Locale.forLanguageTag("nb-NO")
        assertEquals("Creatine (2,5 g)", ReminderText.doses(listOf(dose("Creatine", 2.5, "g")), strings, norwegian))
    }
}
