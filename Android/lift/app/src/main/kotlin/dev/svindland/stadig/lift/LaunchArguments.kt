package dev.svindland.stadig.lift

import dev.svindland.stadig.lift.shared.DebugSession
import dev.svindland.stadig.lift.shared.ProgressRange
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
    /**
     * `-sessionSheet <sheet>`: open that sheet over the session (`feedback`, `swap`, `edit`, and Android's own `discard`), or the
     * exercise's page (`about`), which the session page reads.
     */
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
    /**
     * `-sheet <sheet>`: open that sheet over Today (`checkIn`, `logActivity`; see [todaySheet]), with `-tab body` over Body
     * (`measurements`), or over any tab (`nextBlock`, `replan`; see [nextBlockReplans]).
     */
    val sheet: String? = null,
    /** `-todayPage <page>`: open that page over Today (`assessment`, `steps`), which Today reads. */
    val todayPage: String? = null,
    /** `-lifeMode <kind>`: open a new life mode of that kind (`vacation`, `crunch`, `injury`, `illness`) over Plan; see [planSheet]. */
    val lifeMode: String? = null,
    /** `-tab <tab>`: open on that tab, by iOS's names; see [opensPlan], [opensProgress] and [opensBody]. */
    val tab: String? = null,
    /** `-planPage <page>`: open that page of Plan's (`why`, `days`, the next `day`, or `swap`: its first lift's swap over it), which Plan reads. */
    val planPage: String? = null,
    /** `-exercise <id>`: open that exercise's page, on Plan. */
    val exercise: String? = null,
    /** `-progressRange <range>`: start Progress on that range (`month` or `year`). */
    val progressRange: ProgressRange? = null,
    /** `-yourShape`: with `-tab progress`, open Your shape over it. */
    val yourShape: Boolean = false,
    /** `-history`: with `-tab progress`, open History over it. */
    val history: Boolean = false,
    /** `-sessionDetail`: with `-tab progress`, open the newest session in full, over History. */
    val sessionDetail: Boolean = false,
    /** `-proportions`: with `-tab body`, open Proportions over it. */
    val proportions: Boolean = false,
    /** `-photos`: with `-tab body`, open the progress photos over it. */
    val photos: Boolean = false,
    /** `-openSettings`: open Settings, over Today. */
    val openSettings: Boolean = false,
    /** `-settingsPage <page>`: with `-openSettings`, open that page over it (`profile`, `outside`, `gym`, `focus`, `sources`). */
    val settingsPage: String? = null,
    /** `-addActivity`: with `-settingsPage outside`, open a new activity's sheet. */
    val addActivity: Boolean = false,
    /** `-macro <state>`: what Stadig Macro has shared, by Swift's names (`cut`, `plan`, `learning`, ...). Only where nothing is kept. */
    val macro: String? = null,
    /** `-sharedProfile`: Stadig Macro has set the profile up already, for a setup that goes on from it. Only where nothing is kept. */
    val sharedProfile: Boolean = false,
    /** `-liveNotice`: the running session's notification, which `-inMemoryStore` and `-uiTesting` go without. */
    val liveNotice: Boolean = false,
    /** `-widgetFile`: the next session on the home screen is this launch's, though its lifter is made up or nothing of theirs is kept. */
    val widgetFile: Boolean = false,
    /**
     * `-health <state>`: a made-up Health Connect in the place of the phone's (`off`, `missing`, `unavailable`, `notAsked`, `refused`, `noSteps`,
     * `connected`, `slow`, `failing`). What was chosen for the phone's own is left as it is. A launch that keeps nothing has none without it.
     */
    val health: String? = null,
) {
    /** Whether the home screen's widget is fed: the person's own launch does it, and a made-up lifter's only when it's asked for. */
    val feedsTheWidget: Boolean
        get() = widgetFile || (!inMemoryStore && !skipsOnboarding && debugSession == null)

    /** What to have Swift move the app to before the first screen; null when nothing here asks for it. */
    val debugSession: DebugSession?
        get() {
            val asked =
                seedSampleData || outOfStep || strengthBlock || forgotClass || askRecovery || startSession ||
                    sessionAt != null || gymSauna || macro != null || sharedProfile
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
                macro = macro,
                sharedProfile = sharedProfile,
            )
        }

    /** Whether to finish onboarding with fresh answers. The sample lifter has been through it. */
    val skipsOnboarding: Boolean
        get() = skipOnboarding && !seedSampleData

    /** The sheet `-sheet` opens over Today; null for a name it has none for. */
    val todaySheet: TodaySheet?
        get() =
            when {
                sheet == "checkIn" -> TodaySheet.CheckIn
                sheet == "logActivity" -> TodaySheet.LogActivity(declaredID = null, week = null)
                else -> null
            }

    /** The sheet `-lifeMode` opens over Plan, as iOS does; null for a kind there isn't. */
    val planSheet: TodaySheet?
        get() = if (lifeMode in LIFE_MODES) TodaySheet.LifeMode(periodID = null, choice = lifeMode) else null

    /**
     * Whether to open on Plan. It reaches the program and the library, which have no tab here, and an exercise's page and a new life mode
     * open on it. The rest open on Progress ([opensProgress]) or on Today, where what they name isn't on Android yet.
     */
    val opensPlan: Boolean
        get() = exercise != null || planSheet != null || tab in PLAN_TABS

    /** Whether to open on Progress, which reaches the history too. */
    val opensProgress: Boolean
        get() = !opensPlan && tab in PROGRESS_TABS

    val opensBody: Boolean
        get() = !opensPlan && tab == "body"

    /** Whether to open the tape's sheet over Body, on a new check-in. */
    val measures: Boolean
        get() = sheet == "measurements"

    /**
     * Whether the next block's sheet that `-sheet` opens is a replan's (`replan`, not `nextBlock`), as `NextBlockViewModel.open` takes
     * it; null for any other sheet, or none.
     */
    val nextBlockReplans: Boolean?
        get() =
            when (sheet) {
                "nextBlock" -> false
                "replan" -> true
                else -> null
            }

    companion object {
        private val LIFE_MODES = listOf("vacation", "crunch", "injury", "illness")
        private val PLAN_TABS = listOf("plan", "program", "library")
        private val PROGRESS_TABS = listOf("progress", "history")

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
                tab = valueAfter("-tab", args),
                planPage = valueAfter("-planPage", args),
                exercise = valueAfter("-exercise", args),
                progressRange =
                    valueAfter("-progressRange", args)?.let { name -> ProgressRange.entries.find { it.token == name } },
                yourShape = "-yourShape" in args,
                history = "-history" in args,
                sessionDetail = "-sessionDetail" in args,
                proportions = "-proportions" in args,
                photos = "-photos" in args,
                openSettings = "-openSettings" in args,
                settingsPage = valueAfter("-settingsPage", args),
                addActivity = "-addActivity" in args,
                macro = valueAfter("-macro", args),
                sharedProfile = "-sharedProfile" in args,
                liveNotice = "-liveNotice" in args,
                widgetFile = "-widgetFile" in args,
                health = valueAfter("-health", args),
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
