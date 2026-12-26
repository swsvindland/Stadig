package dev.svindland.stadig.sharing

/**
 * One of the two Stadig apps as the other sees it: its application id, its [SharedFilesProvider]'s authority and the
 * paths it serves, which are the files it writes itself. The lists are Swift's (`SharedExchange.served(by:)`); a test
 * holds these to them.
 */
class Family(
    val applicationId: String,
    val authority: String,
    val served: List<String>,
) {
    companion object {
        val lift =
            Family(
                applicationId = "dev.svindland.stadig.lift",
                authority = "dev.svindland.stadig.lift.shared",
                served =
                    listOf(
                        "core/profile.json",
                        "core/life-modes.json",
                        "core/calendar.json",
                        "apps/liftTrack/summary.json",
                        "apps/liftTrack/scores.json",
                    ),
            )

        val macro =
            Family(
                applicationId = "dev.svindland.stadig.macro",
                authority = "dev.svindland.stadig.macro.shared",
                served =
                    listOf(
                        "core/profile.json",
                        "core/life-modes.json",
                        "apps/macroTrack/nutrition.json",
                        "apps/macroTrack/summary.json",
                        "apps/macroTrack/scores.json",
                    ),
            )

        /** The app whose application id this is; null for any other package (the Drive check's, a test's). */
        internal fun of(applicationId: String): Family? = listOf(lift, macro).find { it.applicationId == applicationId }

        /** The one that isn't [applicationId]; null for a package that is neither, which reads nobody and serves nobody. */
        fun otherThan(applicationId: String): Family? =
            when (of(applicationId)) {
                lift -> macro
                macro -> lift
                else -> null
            }
    }
}
