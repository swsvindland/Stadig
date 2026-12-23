package dev.svindland.stadig.lift

/**
 * The debug launch arguments, from the intent's string-array extra `args`, with iOS's names. Release builds read none
 * of them: [parse] gives [NONE] there whatever the intent says, so no one can open a person's real store in memory, or
 * skip their onboarding, by sending an intent.
 */
data class LaunchArguments(
    /** `-inMemoryStore`: a store in memory alone, new for each launch. `-uiTesting` implies it. */
    val inMemoryStore: Boolean,
    /** `-onboardingStep <step>`: open onboarding on that step. */
    val onboardingStep: String?,
    /** `-skipOnboarding` (Android's own): finish onboarding with fresh answers before the first screen. */
    val skipOnboarding: Boolean,
    /** `-uiTesting`: what a UI test launches with, which keeps the app off the person's own data and the clock's alarms. */
    val uiTesting: Boolean,
    /** `-startSession`: start today's session before the first screen, and open its page. */
    val startSession: Boolean,
    /** `-sessionAt <point>`: move that session on to a point (`set`, `rest`, `mobility`, `heat`, `summary`, ...) by Swift's names. */
    val sessionAt: String?,
    /** `-gymSauna`: give the gym a sauna, for the heat step. */
    val gymSauna: Boolean,
    /** `-sessionSheet <sheet>`: open that sheet over the session (`feedback`, `swap`, `edit`, and Android's own `discard`), which the session page reads. */
    val sessionSheet: String?,
    /** `-sessionLook <n>`: open the session's nth exercise on its page, counted from 1. */
    val sessionLook: Int? = null,
    /**
     * `-locale <tag>` (Android's own): the device's locale the screens read, as a language tag (`nb-NO`). A test of a decimal
     * comma needs it on every API level the app runs on, and the per-app language that sets it from outside is API 33 and up.
     */
    val locale: String? = null,
) {
    companion object {
        val NONE =
            LaunchArguments(
                inMemoryStore = false,
                onboardingStep = null,
                skipOnboarding = false,
                uiTesting = false,
                startSession = false,
                sessionAt = null,
                gymSauna = false,
                sessionSheet = null,
            )

        fun parse(
            args: List<String>,
            debug: Boolean,
        ): LaunchArguments {
            if (!debug) return NONE
            val uiTesting = "-uiTesting" in args
            return LaunchArguments(
                inMemoryStore = "-inMemoryStore" in args || uiTesting,
                onboardingStep = valueAfter("-onboardingStep", args),
                skipOnboarding = "-skipOnboarding" in args,
                uiTesting = uiTesting,
                startSession = "-startSession" in args,
                sessionAt = valueAfter("-sessionAt", args),
                gymSauna = "-gymSauna" in args,
                sessionSheet = valueAfter("-sessionSheet", args),
                sessionLook = valueAfter("-sessionLook", args)?.toIntOrNull(),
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
