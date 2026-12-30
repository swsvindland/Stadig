package dev.svindland.stadig.macro

import dev.svindland.stadig.macro.shared.MacroDebugSeed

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
    /**
     * What to fill an empty store with before the first screen, by iOS's names for it: `-seedSampleData`, the sample person, and
     * with them `-seedPlan`, `-seedToday`, `-seedOwnTargets`, `-imperial`, `-sampleProcessed`, `-sampleEmptyYesterday`,
     * `-sampleNoMeals`, `-seedUpcoming` (food for later) and Android's own `-seedOwnFoods`; for Plan, `-seedCheckIn`,
     * `-seedPhase <kind>`, `-seedManagedCut`, `-seedCutDecision`, `-seedFinishLine`, `-seedGoalsChanged`, `-seedTrip` and
     * Android's own `-seedPlanCheck`; for what else is tracked, `-seedSupplements`, `-seedMealTiming`, `-seedFast` and Android's own
     * `-seedOverLimit`, `-reminders` (the doses', turned on) and `-remindersAt <minutes>` (and the next of them that soon); or
     * `-seedLongHistory [years]`, a person with that many years of log, five without a number. Null when none is given. What each does,
     * and that the others do nothing alone, is Swift's.
     */
    val seed: MacroDebugSeed?,
    /** `-tab log`: the tab to open on. */
    val tab: String?,
    /** `-daysAgo <n>`: the day the Log tab opens on, that many before today. It goes with `-tab log`. */
    val daysAgo: Int?,
    /**
     * `-sheet <name>`: the sheet to open on, `weighIn`, `targets` (at the end of setup too), `finishLine`, `lifeMode` for a new vacation,
     * `replan`, or `phase` for the phases to choose from; or `time`, with `-log search`, for the logger's clock.
     */
    val sheet: String?,
    /** `-miniCutLength`, with `-sheet phase`: on to how long a mini-cut runs. */
    val miniCutLength: Boolean,
    /** `-log search`, the logger, or `-log quickAdd`, over whichever tab it is. The logger's other pages open nothing yet. */
    val log: String?,
    /** `-logHour <h>`, with `-log search`: the hour it logs at, as from that hour's +. */
    val logHour: Int?,
    /** `-showShape`, with `-tab progress`: Your shape, over it. */
    val showShape: Boolean,
    /**
     * `-catalogs <state>`: the packaged foods and the supplements' labels as if they'd come no further than `coming`, `wifi` (waiting for it),
     * `placing`, `noRoom` or `failed`, or the foods as if they waited for the `nextTime`, and without either.
     */
    val catalogs: String?,
) {
    /**
     * Whether what shows outside the window goes by this launch: the person's own, or one that asks for reminders (`-reminders`,
     * `-remindersAt`). A made-up person's supplements would else ring on the phone days later.
     */
    val tellsOutside: Boolean
        get() =
            seed.let { it != null && (it.reminders || it.remindersAt != null) } ||
                (!inMemoryStore && !skipOnboarding && seed == null)

    companion object {
        val NONE =
            LaunchArguments(
                inMemoryStore = false,
                onboardingStep = null,
                skipOnboarding = false,
                locale = null,
                seed = null,
                tab = null,
                daysAgo = null,
                sheet = null,
                miniCutLength = false,
                log = null,
                logHour = null,
                showShape = false,
                catalogs = null,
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
                seed = seed(args),
                tab = valueAfter("-tab", args),
                daysAgo = valueAfter("-daysAgo", args)?.toIntOrNull(),
                sheet = valueAfter("-sheet", args),
                miniCutLength = "-miniCutLength" in args,
                log = valueAfter("-log", args),
                logHour = valueAfter("-logHour", args)?.toIntOrNull()?.takeIf { it in 0..23 },
                showShape = "-showShape" in args,
                catalogs = valueAfter("-catalogs", args),
            )
        }

        private const val LONG_HISTORY = "-seedLongHistory"
        private const val HISTORY_YEARS = 5
        private const val PHASE = "-seedPhase"
        private const val REMINDERS_AT = "-remindersAt"

        private fun seed(args: List<String>): MacroDebugSeed? {
            if (SEEDS.none { it in args }) return null
            return MacroDebugSeed(
                sample = "-seedSampleData" in args,
                plan = "-seedPlan" in args,
                today = "-seedToday" in args,
                ownTargets = "-seedOwnTargets" in args,
                imperial = "-imperial" in args,
                processed = "-sampleProcessed" in args,
                emptyYesterday = "-sampleEmptyYesterday" in args,
                noMeals = "-sampleNoMeals" in args,
                upcoming = "-seedUpcoming" in args,
                ownFoods = "-seedOwnFoods" in args,
                checkIn = "-seedCheckIn" in args,
                managedCut = "-seedManagedCut" in args,
                cutDecision = "-seedCutDecision" in args,
                finishLine = "-seedFinishLine" in args,
                goalsChanged = "-seedGoalsChanged" in args,
                planCheck = "-seedPlanCheck" in args,
                trip = "-seedTrip" in args,
                phase = valueAfter(PHASE, args),
                supplements = "-seedSupplements" in args,
                overLimit = "-seedOverLimit" in args,
                mealTiming = "-seedMealTiming" in args,
                fast = "-seedFast" in args,
                reminders = "-reminders" in args,
                remindersAt = valueAfter(REMINDERS_AT, args)?.toIntOrNull(),
                longHistoryYears =
                    if (LONG_HISTORY in args) valueAfter(LONG_HISTORY, args)?.toIntOrNull() ?: HISTORY_YEARS else null,
            )
        }

        private val SEEDS =
            listOf(
                "-seedSampleData",
                "-seedPlan",
                "-seedToday",
                "-seedOwnTargets",
                "-imperial",
                "-sampleProcessed",
                "-sampleEmptyYesterday",
                "-sampleNoMeals",
                "-seedUpcoming",
                "-seedOwnFoods",
                "-seedCheckIn",
                "-seedManagedCut",
                "-seedCutDecision",
                "-seedFinishLine",
                "-seedGoalsChanged",
                "-seedPlanCheck",
                "-seedTrip",
                "-seedSupplements",
                "-seedOverLimit",
                "-seedMealTiming",
                "-seedFast",
                "-reminders",
                REMINDERS_AT,
                PHASE,
                LONG_HISTORY,
            )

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
