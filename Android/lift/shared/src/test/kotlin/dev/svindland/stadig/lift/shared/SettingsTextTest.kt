package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** What Settings' rows say is set, in iOS's own English (SettingsView.swift). */
class SettingsTextTest {
    private val strings = XmlStrings()

    private val person =
        ProfileFactsView(
            goals = listOf("Stronger", "Leaner"),
            daysPerWeek = 4,
            minutes = 60,
            outside = listOf(OutsideFactsView("BJJ", listOf(2, 4)), OutsideFactsView("Yoga", listOf(6))),
        )

    @Test
    fun theProfileInOneLine() {
        assertEquals("Stronger, leaner · 4 days · 60 min", SettingsText.profile(person, strings))
        val nobody = person.copy(goals = emptyList(), daysPerWeek = 1, minutes = 45)
        assertEquals("No goals · 1 day · 45 min", SettingsText.profile(nobody, strings))
    }

    @Test
    fun whatsOutsideTheGym() {
        assertEquals("BJJ Tue, Thu · Yoga Sat", SettingsText.outside(person, strings, Locale.UK, canHaveHealth = false))
        assertEquals("None yet.", SettingsText.outside(person.copy(outside = emptyList()), strings, Locale.UK, false))
    }

    @Test
    fun theGymInOneLine() {
        val gym = GymFactsView("Home gym", equipment = 9, unit = "kg")
        assertEquals("Home gym · 9 kinds of equipment · plates in kg", SettingsText.gym(gym, strings))
        val bare = gym.copy(equipment = 1, unit = "lb")
        assertEquals("Home gym · 1 kind of equipment · plates in lb", SettingsText.gym(bare, strings))
    }

    @Test
    fun theFocus() {
        assertEquals("Shoulders, Back", SettingsText.focus(listOf("Shoulders", "Back"), strings))
        assertEquals("None", SettingsText.focus(emptyList(), strings))
        val screen = golden<SettingsScreen>("settings-screen.json").copy(focus = listOf("chest"), focusLimit = 2)
        assertEquals("1 of 2", SettingsText.picked(screen, strings))
    }
}
