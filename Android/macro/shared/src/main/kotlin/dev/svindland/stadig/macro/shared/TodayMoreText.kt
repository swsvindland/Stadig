package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale
import kotlin.math.abs

/**
 * A row of Up next in words: the [title] over its [caption], which a screen reader has as [spoken], where a sign or a letter wouldn't do.
 * [inFull] is for a caption that's the point of the row: it isn't cut to two lines.
 */
data class UpNextWords(
    val title: String,
    val caption: String,
    val spoken: String = caption,
    val inFull: Boolean = false,
)

/** What a row's button does, one of [MacroUpNextActions], what it says, and what a screen reader says for it, who comes to it without the row. */
data class UpNextAction(
    val does: String,
    val title: String,
    val spoken: String,
)

/**
 * The sentences of what's waiting on Today, its Weight tile, the weigh-in and the day's mark, in iOS's words (UpNextSection.swift,
 * GlanceTiles.swift, TodayView.swift and Editors.swift). Every number is Swift's, and so is what's waiting. `locale` is the one for
 * numbers (`numberLocale()`), and `words` the text's (`textLocale()`).
 */
object TodayMoreText {
    /** What waits and why: Swift's own words, under what kind it is where those don't say it. */
    fun words(
        item: MacroUpNextItem,
        strings: Strings,
        locale: Locale,
        words: Locale,
    ): UpNextWords {
        val detail = item.detail.orEmpty()
        return when (item.kind) {
            MacroUpNextKinds.OVER_LIMIT -> {
                overLimit(item, strings, locale)
            }

            MacroUpNextKinds.PLAN_CHECK -> {
                UpNextWords(strings.get(R.string.up_next_plan_check), detail)
            }

            MacroUpNextKinds.DECISION -> {
                UpNextWords(item.title.orEmpty(), detail, inFull = true)
            }

            // Not "Plan check": a plan the person runs can have one of those beside it.
            MacroUpNextKinds.GOALS_CHANGED -> {
                UpNextWords(strings.get(R.string.up_next_goals_changed), detail, inFull = true)
            }

            MacroUpNextKinds.WHAT_FITS -> {
                fits(item, strings, locale)
            }

            MacroUpNextKinds.CHECK_IN -> {
                checkIn(item, strings, locale, words)
            }

            else -> {
                UpNextWords(item.title.orEmpty(), detail)
            }
        }
    }

    /**
     * "Zinc is over the safe upper limit" over where most of it's from and what to do about that, or over the limit where that isn't
     * known. In full, which on an iPhone it's only at the larger text sizes: the doctor comes last.
     */
    private fun overLimit(
        item: MacroUpNextItem,
        strings: Strings,
        locale: Locale,
    ): UpNextWords {
        val over = item.overLimit
        val limit =
            over?.upper?.let {
                strings.get(
                    R.string.up_next_over_limit_of,
                    NutrientText.quantity(it, strings, locale),
                )
            }
        return UpNextWords(
            strings.get(R.string.up_next_over_limit, over?.label.orEmpty()),
            over?.source?.let { strings.get(R.string.up_next_over_limit_from, it) } ?: limit.orEmpty(),
            inFull = true,
        )
    }

    /** "Weekly check-in · Monday" over "2,340 kcal a day −100. You're losing slower than planned.", or "2,340 kcal a day holds.". */
    private fun checkIn(
        item: MacroUpNextItem,
        strings: Strings,
        locale: Locale,
        words: Locale,
    ): UpNextWords {
        val title =
            when (item.said) {
                MacroCheckInDays.NEXT_WEEK -> {
                    strings.get(R.string.up_next_next_week)
                }

                MacroCheckInDays.PAST -> {
                    strings.get(
                        R.string.up_next_check_in_on,
                        DayText.weekday(item.day.orEmpty(), words),
                    )
                }

                else -> {
                    strings.get(R.string.up_next_check_in)
                }
            }
        val change = item.change ?: 0
        val by = MacroNumbers.whole(abs(change), locale)
        val (shown, spoken) =
            when {
                change > 0 -> R.string.up_next_up to R.string.up_next_more
                change < 0 -> R.string.up_next_down to R.string.up_next_less
                else -> R.string.up_next_holds to R.string.up_next_holding
            }
        val kcal = kcal(item.kcal, strings, locale)
        return UpNextWords(
            title,
            strings.get(R.string.up_next_week, kcal, strings.get(shown, by), item.detail.orEmpty()),
            strings.get(R.string.up_next_week_spoken, kcal, strings.get(spoken, by), item.detail.orEmpty()),
        )
    }

    /** "What fits tonight" over "Greek yogurt + Blueberries · 225 kcal · on target". */
    private fun fits(
        item: MacroUpNextItem,
        strings: Strings,
        locale: Locale,
    ): UpNextWords {
        val kcal = kcal(item.kcal, strings, locale)
        val leaves = MacroNumbers.whole(item.leaves ?: 0, locale)
        val left = strings.get(R.string.up_next_leaves, leaves).takeUnless { item.onTarget }
        val leftSpoken =
            strings
                .get(
                    R.string.up_next_leaves,
                    kcal(item.leaves, strings, locale),
                ).takeUnless { item.onTarget }
        val onTarget = strings.get(R.string.up_next_on_target)
        return UpNextWords(
            title = strings.get(R.string.up_next_what_fits),
            caption =
                strings.get(
                    R.string.up_next_fits,
                    item.foods.map { it.title }.joined(R.string.up_next_plus, strings),
                    kcal,
                    left ?: onTarget,
                ),
            spoken =
                strings.get(
                    R.string.up_next_fits_spoken,
                    item.foods.map { it.title }.joined(R.string.up_next_and, strings),
                    kcal,
                    leftSpoken ?: onTarget,
                ),
        )
    }

    /** What its buttons do, without any this app doesn't know: a row with none isn't drawn. */
    fun actions(
        item: MacroUpNextItem,
        strings: Strings,
        locale: Locale,
    ): List<UpNextAction> =
        item.actions.mapNotNull { does ->
            fun action(
                title: Int,
                spoken: Int,
            ) = UpNextAction(does, strings.get(title), strings.get(spoken))
            when (does) {
                MacroUpNextActions.REVIEW -> {
                    action(R.string.up_next_review, R.string.up_next_review_spoken)
                }

                MacroUpNextActions.SEE_PLAN -> {
                    action(R.string.up_next_see_plan, R.string.up_next_see_plan_spoken)
                }

                MacroUpNextActions.KEEP_CUTTING -> {
                    action(
                        R.string.up_next_keep_cutting,
                        R.string.up_next_keep_cutting_spoken,
                    )
                }

                MacroUpNextActions.CHANGE_GOAL -> {
                    action(
                        R.string.up_next_change_goal,
                        R.string.up_next_change_goal_spoken,
                    )
                }

                MacroUpNextActions.NOT_NOW -> {
                    action(R.string.up_next_not_now, R.string.up_next_not_now_spoken)
                }

                MacroUpNextActions.REPLAN -> {
                    action(R.string.up_next_replan, R.string.up_next_replan_spoken)
                }

                MacroUpNextActions.CATCH_UP -> {
                    action(R.string.up_next_catch_up, R.string.up_next_catch_up_spoken)
                }

                MacroUpNextActions.GOT_IT -> {
                    action(R.string.up_next_got_it, R.string.up_next_got_it_spoken)
                }

                MacroUpNextActions.LOG -> {
                    log(item, strings, locale)
                }

                MacroUpNextActions.PUT_AWAY -> {
                    item.overLimit?.let {
                        UpNextAction(
                            does,
                            strings.get(R.string.up_next_not_now),
                            strings.get(R.string.up_next_put_away_spoken, it.label),
                        )
                    }
                }

                else -> {
                    null
                }
            }
        }

    private fun log(
        item: MacroUpNextItem,
        strings: Strings,
        locale: Locale,
    ): UpNextAction {
        val foods = item.foods.map { it.short }.joined(R.string.up_next_and, strings)
        val spoken =
            if (item.kind == MacroUpNextKinds.PROTEIN) {
                strings.get(R.string.up_next_log_protein)
            } else {
                strings.get(R.string.up_next_log_spoken, foods, kcal(item.kcal, strings, locale))
            }
        return UpNextAction(MacroUpNextActions.LOG, strings.get(R.string.up_next_log), spoken)
    }

    /** Under "Weigh in": "Last 82.3 kg, yesterday", or how to when there's no last one. [day] writes a day within a sentence. */
    fun last(
        tile: MacroWeightTile,
        strings: Strings,
        locale: Locale,
        day: (MacroRelativeDay) -> String,
    ): String {
        val weight = tile.weight
        val last = tile.day
        if (weight == null || last == null) return strings.get(R.string.weight_first_thing)
        return strings.get(R.string.weight_last, weight(weight, strings, locale), day(last))
    }

    /** Under today's reading: "−0.45 a week, slower than planned". Null without a trend. */
    fun pace(
        tile: MacroWeightTile,
        strings: Strings,
        locale: Locale,
    ): String? {
        val weekly = tile.weekly ?: return null
        val change = strings.get(R.string.weight_weekly, PlanText.weekly(weekly, locale))
        return tile.pace?.let { strings.get(R.string.list_joined, change, it) } ?: change
    }

    /** "82.3 kg", with the locale's mark. */
    fun weight(
        weight: MacroWeight,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.number_with_unit, MacroNumbers.marked(weight.text, locale), weight.unit)

    /** Why what's typed for a weight can't be saved, with the unit beside it ("kg"). */
    fun refused(
        unit: String,
        strings: Strings,
    ): String = strings.get(R.string.weigh_in_refused, unit)

    /** What the mark under a day is asked with: today may still have food to come. */
    fun dayStateTitle(
        isToday: Boolean,
        strings: Strings,
    ): String = strings.get(if (isToday) R.string.day_state_today else R.string.day_state_past)

    /** What the weigh-in's sheet couldn't do. A read has no tap to say it by. */
    fun failed(
        problem: MacroProblem,
        strings: Strings,
    ): String = ReceiptText.failed(problem, planShows = false, strings) ?: strings.get(R.string.weigh_in_problem)

    private fun kcal(
        kcal: Int?,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.receipt_kcal, MacroNumbers.whole(kcal ?: 0, locale))

    private fun List<String>.joined(
        by: Int,
        strings: Strings,
    ): String = reduceOrNull { all, next -> strings.get(by, all, next) }.orEmpty()
}
