package dev.svindland.stadig.lift

import dev.svindland.stadig.lift.shared.DebugSession
import dev.svindland.stadig.lift.shared.TodaySheet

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
    /** `-seedSampleData`: an empty store gets the sample lifter's three weeks before the first screen. */
    val seedSampleData: Boolean = false,
    /** `-outOfStep`: a training block in the assessment's place, then a day a week more, so Plan and Today say it's out of step. */
    val outOfStep: Boolean = false,
    /** `-strengthBlock`: a block for strength alone in the assessment's place. */
    val strengthBlock: Boolean = false,
    /** `-forgotClass`: last week's class isn't logged, so the week's questions ask about it. */
    val forgotClass: Boolean = false,
    /** `-askRecovery`: the gym is one from before setup asked about a sauna, so Today does. */
    val askRecovery: Boolean = false,
    /** `-sheet <sheet>`: open that sheet over Today (`checkIn`, `logActivity`); see [todaySheet]. */
    val sheet: String? = null,
    /** `-todayPage <page>`: open that page over Today (`assessment`), which Today reads. */
    val todayPage: String? = null,
    /** `-lifeMode <kind>`: open a new life mode of that kind (`vacation`, `crunch`, `injury`, `illness`); see [todaySheet]. */
    val lifeMode: String? = null,
) {
    /** What to have Swift move the app to before the first screen; null when nothing here asks for it. */
    val debugSession: DebugSession?
        get() {
            val asked =
                seedSampleData || outOfStep || strengthBlock || forgotClass || askRecovery || startSession ||
                    sessionAt != null || gymSauna
            if (!asked) return null
            return DebugSession(
                seedSampleData = seedSampleData,
                outOfStep = outOfStep,
                strengthBlock = strengthBlock,
                forgotClass = forgotClass,
                askRecovery = askRecovery,
                startSession = startSession,
                sessionAt = sessionAt,
                gymSauna = gymSauna,
            )
        }

    /** Whether to finish onboarding with fresh answers. The sample lifter has been through it. */
    val skipsOnboarding: Boolean
        get() = skipOnboarding && !seedSampleData

    /** The sheet `-sheet` or `-lifeMode` opens over Today; null for a name it has none for. */
    val todaySheet: TodaySheet?
        get() =
            when {
                sheet == "checkIn" -> TodaySheet.CheckIn
                sheet == "logActivity" -> TodaySheet.LogActivity(declaredID = null, week = null)
                lifeMode in LIFE_MODES -> TodaySheet.LifeMode(periodID = null, choice = lifeMode)
                else -> null
            }

    companion object {
        private val LIFE_MODES = listOf("vacation", "crunch", "injury", "illness")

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
                seedSampleData = "-seedSampleData" in args,
                outOfStep = "-outOfStep" in args,
                strengthBlock = "-strengthBlock" in args,
                forgotClass = "-forgotClass" in args,
                askRecovery = "-askRecovery" in args,
                sheet = valueAfter("-sheet", args),
                todayPage = valueAfter("-todayPage", args),
                lifeMode = valueAfter("-lifeMode", args),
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
