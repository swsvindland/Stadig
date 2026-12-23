package dev.svindland.stadig.macro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LaunchArgumentsTest {
    private fun debug(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true)

    @Test
    fun eachArgumentReadsIntoItsOwnField() {
        val none = LaunchArguments.NONE
        assertEquals(none, debug())
        assertEquals(none.copy(inMemoryStore = true), debug("-inMemoryStore"))
        assertEquals(none.copy(onboardingStep = "weight"), debug("-onboardingStep", "weight"))
        assertEquals(none.copy(skipOnboarding = true), debug("-skipOnboarding"))
        assertEquals(none.copy(locale = "nb-NO"), debug("-locale", "nb-NO"))
    }

    @Test
    fun uiTestingIsInMemory() {
        assertEquals(LaunchArguments.NONE.copy(inMemoryStore = true), debug("-uiTesting"))
    }

    @Test
    fun severalReadTogetherInAnyOrder() {
        val parsed = debug("-locale", "en-US", "-onboardingStep", "start", "-inMemoryStore")
        assertEquals(
            LaunchArguments.NONE.copy(inMemoryStore = true, onboardingStep = "start", locale = "en-US"),
            parsed,
        )
    }

    @Test
    fun aValueLeftOutIsNoValue() {
        assertNull(debug("-onboardingStep").onboardingStep)
        val another = debug("-onboardingStep", "-inMemoryStore")
        assertNull(another.onboardingStep)
        assertEquals(true, another.inMemoryStore)
        assertNull(debug("-locale", "-uiTesting").locale)
    }

    @Test
    fun anUnknownArgumentIsLeftOut() {
        assertEquals(LaunchArguments.NONE, debug("-seedSampleData", "weight"))
    }

    @Test
    fun releaseReadsNothing() {
        val args =
            listOf("-inMemoryStore", "-uiTesting", "-onboardingStep", "weight", "-skipOnboarding", "-locale", "nb-NO")
        assertEquals(LaunchArguments.NONE, LaunchArguments.parse(args, debug = false))
    }
}
