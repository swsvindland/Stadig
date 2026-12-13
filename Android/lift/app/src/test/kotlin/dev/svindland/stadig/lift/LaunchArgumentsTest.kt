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
        assertFalse(parsed.sampleSession)
    }

    @Test
    fun debugReadsAndroidsOwnNames() {
        val parsed = LaunchArguments.parse(listOf("-skipOnboarding", "-sampleSession"), debug = true)
        assertTrue(parsed.skipOnboarding)
        assertTrue(parsed.sampleSession)
        assertFalse(parsed.inMemoryStore)
    }

    @Test
    fun releaseReadsNothing() {
        val args = listOf("-inMemoryStore", "-onboardingStep", "goals", "-skipOnboarding", "-sampleSession")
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
        assertFalse(parsed.sampleSession)
    }

    @Test
    fun noArgumentsIsNone() {
        assertEquals(LaunchArguments.NONE, LaunchArguments.parse(emptyList(), debug = true))
    }
}
