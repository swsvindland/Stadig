package dev.svindland.stadig.macro

/**
 * The debug launch arguments, from the intent's string-array extra `args`, with iOS's names. Release builds read none
 * of them: [parse] gives [NONE] there whatever the intent says, so no one can open a person's real store in memory, or
 * skip their setup, by sending an intent.
 */
data class LaunchArguments(
    /**
     * `-inMemoryStore`: a store in memory alone, new for each launch. `-uiTesting`, what a UI test launches with, means the
     * same here: there's nothing else yet for it to keep a test off.
     */
    val inMemoryStore: Boolean,
    /** `-onboardingStep <step>`: open setup on that step (`about`, `weight` or `start`, which gets 82 kg to start from). */
    val onboardingStep: String?,
    /** `-skipOnboarding` (Android's own): finish setup with fresh answers before the first screen. */
    val skipOnboarding: Boolean,
    /**
     * `-locale <tag>` (Android's own): the device's locale the screens read, as a language tag (`nb-NO`). The units setup
     * starts in come from it on every API level the app runs on; the per-app language that sets it from outside is API 33 and up.
     */
    val locale: String?,
) {
    companion object {
        val NONE =
            LaunchArguments(
                inMemoryStore = false,
                onboardingStep = null,
                skipOnboarding = false,
                locale = null,
            )

        fun parse(
            args: List<String>,
            debug: Boolean,
        ): LaunchArguments {
            if (!debug) return NONE
            return LaunchArguments(
                inMemoryStore = "-inMemoryStore" in args || "-uiTesting" in args,
                onboardingStep = valueAfter("-onboardingStep", args),
                skipOnboarding = "-skipOnboarding" in args,
                locale = valueAfter("-locale", args),
            )
        }

        /** The word after [flag]; another flag in its place means the value was left out. */
        private fun valueAfter(
            flag: String,
            args: List<String>,
        ): String? {
            val at = args.indexOf(flag)
            return args.getOrNull(at + 1)?.takeIf { at >= 0 && !it.startsWith("-") }
        }
    }
}
