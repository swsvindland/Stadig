package dev.svindland.stadig.lift

/**
 * The debug launch arguments, from the intent's string-array extra `args`, with iOS's names. Release builds read none
 * of them: [parse] gives [NONE] there whatever the intent says, so no one can open a person's real store in memory, or
 * skip their onboarding, by sending an intent.
 */
data class LaunchArguments(
    /** `-inMemoryStore`: a store in memory alone, new for each launch. */
    val inMemoryStore: Boolean,
    /** `-onboardingStep <step>`: open onboarding on that step. */
    val onboardingStep: String?,
    /** `-skipOnboarding` (Android's own): finish onboarding with fresh answers before the first screen. */
    val skipOnboarding: Boolean,
    /** `-sampleSession` (Android's own): the M1 sample session, until M2b brings the real one. */
    val sampleSession: Boolean,
) {
    companion object {
        val NONE =
            LaunchArguments(inMemoryStore = false, onboardingStep = null, skipOnboarding = false, sampleSession = false)

        fun parse(
            args: List<String>,
            debug: Boolean,
        ): LaunchArguments {
            if (!debug) return NONE
            val at = args.indexOf("-onboardingStep")
            // A step named by the next word; another flag in its place means the step was left out.
            val step = args.getOrNull(at + 1)?.takeIf { at >= 0 && !it.startsWith("-") }
            return LaunchArguments(
                inMemoryStore = "-inMemoryStore" in args,
                onboardingStep = step,
                skipOnboarding = "-skipOnboarding" in args,
                sampleSession = "-sampleSession" in args,
            )
        }
    }
}
