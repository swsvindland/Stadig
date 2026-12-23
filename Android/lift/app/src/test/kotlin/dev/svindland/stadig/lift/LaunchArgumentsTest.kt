package dev.svindland.stadig.lift

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LaunchArgumentsTest {
    @Test
    fun debugReadsIOSNames() {
        val parsed = LaunchArguments.parse(listOf("-inMemoryStore", "-onboardingStep", "goals"), debug = true)
        assertTrue(parsed.inMemoryStore)
        assertEquals("goals", parsed.onboardingStep)
        assertFalse(parsed.skipOnboarding)
        assertFalse(parsed.startSession)
        assertNull(parsed.sessionAt)
    }

    @Test
    fun debugReadsAndroidsOwnNames() {
        val parsed = LaunchArguments.parse(listOf("-skipOnboarding"), debug = true)
        assertTrue(parsed.skipOnboarding)
        assertFalse(parsed.inMemoryStore)
    }

    @Test
    fun sessionArgumentsReadIOSNames() {
        val parsed = LaunchArguments.parse(listOf("-startSession", "-sessionAt", "rest", "-gymSauna"), debug = true)
        assertTrue(parsed.startSession)
        assertEquals("rest", parsed.sessionAt)
        assertTrue(parsed.gymSauna)
        assertNull(parsed.sessionSheet)
        assertEquals("swap", LaunchArguments.parse(listOf("-sessionSheet", "swap"), debug = true).sessionSheet)
    }

    @Test
    fun theLookIsTheExercisesPlace() {
        assertEquals(3, LaunchArguments.parse(listOf("-sessionLook", "3"), debug = true).sessionLook)
        // Not a place in the session: nothing is opened.
        assertNull(LaunchArguments.parse(listOf("-sessionLook", "bench"), debug = true).sessionLook)
        assertNull(LaunchArguments.parse(listOf("-startSession"), debug = true).sessionLook)
        assertNull(LaunchArguments.parse(listOf("-sessionLook", "3"), debug = false).sessionLook)
    }

    @Test
    fun theLocaleIsTheTagAfterIt() {
        assertEquals("nb-NO", LaunchArguments.parse(listOf("-locale", "nb-NO"), debug = true).locale)
        assertNull(LaunchArguments.parse(listOf("-startSession"), debug = true).locale)
        assertNull(LaunchArguments.parse(listOf("-locale", "nb-NO"), debug = false).locale)
    }

    @Test
    fun uiTestingIsInMemory() {
        val parsed = LaunchArguments.parse(listOf("-uiTesting"), debug = true)
        assertTrue(parsed.uiTesting)
        assertTrue(parsed.inMemoryStore)
    }

    @Test
    fun sampleSessionIsGone() {
        // An argument no one reads any more is left out, as every unknown one is.
        val parsed = LaunchArguments.parse(listOf("-sampleSession"), debug = true)
        assertEquals(LaunchArguments.NONE, parsed)
    }

    @Test
    fun aPointWithNoValueIsIgnored() {
        assertNull(LaunchArguments.parse(listOf("-sessionAt"), debug = true).sessionAt)
        assertNull(LaunchArguments.parse(listOf("-sessionAt", "-startSession"), debug = true).sessionAt)
    }

    @Test
    fun releaseReadsNothing() {
        val args =
            listOf("-inMemoryStore", "-onboardingStep", "goals", "-skipOnboarding", "-startSession", "-uiTesting")
        assertEquals(LaunchArguments.NONE, LaunchArguments.parse(args, debug = false))
    }

    @Test
    fun aStepWithNoValueIsIgnored() {
        assertNull(LaunchArguments.parse(listOf("-onboardingStep"), debug = true).onboardingStep)
        // Another flag in the value's place isn't a step either.
        val parsed = LaunchArguments.parse(listOf("-onboardingStep", "-inMemoryStore"), debug = true)
        assertNull(parsed.onboardingStep)
        assertTrue(parsed.inMemoryStore)
    }

    @Test
    fun anUnknownArgumentIsLeftOut() {
        val parsed =
            LaunchArguments.parse(
                listOf("-uiTesting", "-inMemoryStore", "-tab", "plan", "-onboardingStep", "body"),
                debug = true,
            )
        assertTrue(parsed.inMemoryStore)
        assertEquals("body", parsed.onboardingStep)
        assertFalse(parsed.skipOnboarding)
    }

    @Test
    fun noArgumentsIsNone() {
        assertEquals(LaunchArguments.NONE, LaunchArguments.parse(emptyList(), debug = true))
    }
}
