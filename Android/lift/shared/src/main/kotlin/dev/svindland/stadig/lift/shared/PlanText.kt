package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * Plan's sentences and the next block's, assembled from the facts Swift decides, in iOS's words (PlanView.swift, NextBlockView.swift
 * and RootView.swift's sheet and bar). A word that stands alone is only a resource, for the screens to look up.
 */
object PlanText {
    // The block running now.

    /** Over Plan's title: "Current block · ends 20 Dec". */
    fun eyebrow(
        block: PlanBlockView,
        strings: Strings,
        dayAndMonth: String,
        locale: Locale,
    ): String = strings.get(R.string.plan_current_block, DayText.dayAndMonth(block.end, dayAndMonth, locale))

    /** What the block is for and how far along: "Cut focus · week 2 of 5", "Assessment · week 1 of 3". */
    fun blockLine(
        block: PlanBlockView,
        strings: Strings,
    ): String =
        block.phase?.let { strings.get(R.string.plan_focus_line, it, block.week, block.weeks) }
            ?: strings.get(R.string.plan_kind_line, block.kind, block.week, block.weeks)

    /** Under a week's bar: "Week 3", or "Deload". */
    fun weekName(
        bar: WeekBarView,
        strings: Strings,
    ): String = if (bar.deload) strings.get(R.string.plan_week_deload) else strings.get(R.string.plan_week, bar.number)

    /** Under its name; null when there's nothing to say, where the line keeps its height. */
    fun weekState(
        bar: WeekBarView,
        strings: Strings,
    ): String? =
        when (bar.state) {
            "away" -> strings.get(R.string.plan_week_away)
            "now" -> strings.get(R.string.plan_week_now)
            "done" -> strings.get(R.string.plan_week_done)
            "heaviest" -> strings.get(R.string.plan_week_heaviest)
            else -> null
        }

    /** The bar to a screen reader: its name and state as drawn, "Week 3, Now". A week away that is this week says both. */
    fun weekSpoken(
        bar: WeekBarView,
        strings: Strings,
    ): String {
        val thisWeek = strings.get(R.string.plan_week_this_spoken).takeIf { bar.away && bar.current }
        return listed(listOfNotNull(weekName(bar, strings), weekState(bar, strings), thisWeek), strings)
    }

    /** Why the block has more of it, or "Less of it: chest leads". */
    fun priorityReason(
        priority: PriorityView,
        strings: Strings,
    ): String = if (priority.less) strings.get(R.string.plan_less, priority.reason) else priority.reason

    // This week.

    /** "1 of 3 done"; null when nothing comes next. */
    fun weekDone(
        week: PlanWeekView,
        strings: Strings,
    ): String? = week.planned?.let { strings.get(R.string.plan_this_week_done, week.done, it) }

    /** What a session took, "52 min", or about what one to come will, "~60 min". */
    fun sessionMinutes(
        row: PlanSessionRow,
        strings: Strings,
    ): String =
        strings.get(if (row.state == "done") R.string.plan_minutes else R.string.plan_minutes_about, row.minutes)

    /** "Done" or "Today"; one to come has only its dot. */
    fun sessionState(
        row: PlanSessionRow,
        strings: Strings,
    ): String? = if (row.state == "planned") null else sessionStateSpoken(row, strings)

    /** The same to a screen reader, which can't see the dot. */
    fun sessionStateSpoken(
        row: PlanSessionRow,
        strings: Strings,
    ): String =
        when (row.state) {
            "done" -> strings.get(R.string.plan_session_done)
            "today" -> strings.get(R.string.plan_session_today)
            else -> strings.get(R.string.plan_session_planned)
        }

    // Life.

    /** What a [kind] of life mode is called ([PlanLifeRow.kind]), in the menu and on its row. */
    fun lifeName(
        kind: String,
        strings: Strings,
    ): String =
        when (kind) {
            "vacation" -> strings.get(R.string.today_add_vacation)
            "crunch" -> strings.get(R.string.today_add_crunch)
            "injury" -> strings.get(R.string.today_add_injury)
            else -> strings.get(R.string.today_add_illness)
        }

    /** "7 Dec – 13 Dec", or "Since Wed 16 Dec" while it's open-ended. */
    fun lifeDays(
        row: PlanLifeRow,
        strings: Strings,
        dayAndMonth: String,
        locale: Locale,
    ): String =
        row.end?.let { DayText.range(row.start, it, strings, dayAndMonth, locale) }
            ?: strings.get(R.string.plan_since, DayText.day(row.start, dayAndMonth, locale))

    // The next block's card, and the one that says the plan is out of step.

    fun promptTitle(
        prompt: NextBlockPromptView,
        strings: Strings,
        dayAndMonth: String,
        locale: Locale,
    ): String =
        when (prompt.kind) {
            "assessmentDone" -> {
                strings.get(R.string.plan_assessment_done)
            }

            "assessmentEarly" -> {
                strings.get(R.string.plan_assessment_early)
            }

            "wrappingUp" -> {
                strings.get(R.string.plan_wrapping_up)
            }

            else -> {
                strings.get(
                    R.string.plan_next_starts,
                    prompt.start?.let { DayText.day(it, dayAndMonth, locale) }.orEmpty(),
                )
            }
        }

    /** The planned block's headline, or what the next one is built from. */
    fun promptDetail(
        prompt: NextBlockPromptView,
        strings: Strings,
    ): String = prompt.headline ?: strings.get(R.string.plan_next_detail)

    fun replanTitle(
        prompt: ReplanPromptView,
        strings: Strings,
    ): String = strings.get(if (prompt.waiting) R.string.plan_out_of_step_next else R.string.plan_out_of_step_this)

    /** The card's button. */
    fun replanButton(
        prompt: ReplanPromptView,
        strings: Strings,
    ): String =
        when {
            prompt.waiting -> strings.get(R.string.plan_replan_waiting)
            prompt.fromToday -> strings.get(R.string.plan_replan_today)
            else -> strings.get(R.string.plan_replan_tomorrow)
        }

    /** The menu's, for what [PlanOptionsView.replan] offers. */
    fun replanMenu(
        offer: String,
        strings: Strings,
    ): String =
        when (offer) {
            "waiting" -> strings.get(R.string.plan_replan_waiting)
            "startNext" -> strings.get(R.string.plan_replan_start_next)
            else -> strings.get(R.string.plan_replan_this_block)
        }

    // A day.

    /** "57 min". */
    fun minutes(
        minutes: Int,
        strings: Strings,
    ): String = strings.get(R.string.plan_minutes, minutes)

    /** What's offered after the hour: "+10 min mobility". */
    fun mobility(
        minutes: Int,
        strings: Strings,
    ): String = strings.get(R.string.today_mobility, minutes)

    /** Beside a lift on a day's card: "3 × 5–8". */
    fun lift(
        lift: PlanLiftView,
        strings: Strings,
    ): String = strings.get(R.string.plan_sets, lift.sets, lift.reps)

    /** The last line of a day's card: "Conditioning 25 min · Sauna after, 10 min"; null with neither. */
    fun extras(
        card: PlanDayCard,
        strings: Strings,
    ): String? {
        val extras = card.extras.map { strings.get(R.string.plan_extra, it.label, it.minutes) }
        val heat = card.heat?.let { strings.get(R.string.plan_heat_after, it.name, it.minutes) }
        return joined(extras + listOfNotNull(heat), strings)
    }

    /** Over a day's name: "Plan · 60 min · +10 min mobility · 5 lifts". */
    fun dayEyebrow(
        day: PlanDayView,
        strings: Strings,
    ): String =
        joined(
            listOfNotNull(
                strings.get(R.string.plan_title),
                minutes(day.minutes, strings),
                day.mobilityMinutes?.let { mobility(it, strings) },
                strings.plural(R.plurals.plan_lifts, day.liftCount, day.liftCount),
            ),
            strings,
        ).orEmpty()

    /** Beside a part of the day: "24 min", "Optional · 8 min". */
    fun blockMinutes(
        block: PlanDayBlock,
        strings: Strings,
    ): String =
        joined(
            listOfNotNull(
                strings.get(R.string.plan_optional).takeIf { block.optional },
                minutes(block.minutes, strings),
            ),
            strings,
        ).orEmpty()

    /** Beside a slot: "3 × 5–8", "3–4 × 5–8" when the weeks differ, cardio's own summary, or a hold's length. */
    fun amount(
        amount: SlotAmountView,
        strings: Strings,
    ): String? {
        val (text, low, high) = amount
        val reps = amount.reps.orEmpty()
        return when {
            text != null -> text
            low != null && high != null && low != high -> strings.get(R.string.plan_sets_range, low, high, reps)
            low != null -> strings.get(R.string.plan_sets, low, reps)
            else -> amount.seconds?.let { LiveText.duration(it, strings) }
        }
    }

    /**
     * Under a lift: "Sets 3/3/4 · rest 2:30 · fail with setup", the sets of each week when they change, or "Rest 2:30 · fail with
     * setup". Null for anything else.
     */
    fun strengthLine(
        slot: PlanSlotView,
        strings: Strings,
    ): String? {
        val rest = LiveText.duration(slot.restSeconds ?: return null, strings)
        val safety = slot.safety ?: return null
        return slot.weekSets?.let { strings.get(R.string.plan_sets_rest, it.joinToString("/"), rest, safety) }
            ?: strings.get(R.string.plan_rest, rest, safety)
    }

    /** "In the rests: Wall Slides"; null without a drill there. */
    fun inTheRests(
        slot: PlanSlotView,
        strings: Strings,
    ): String? = slot.filler?.let { strings.get(R.string.plan_in_the_rests, it) }

    /** A lift's round button to a screen reader. */
    fun swapSpoken(
        slot: PlanSlotView,
        strings: Strings,
    ): String = strings.get(R.string.plan_swap_spoken, slot.name)

    // Why this plan?

    /** "30 Nov – 3 Jan". */
    fun dates(
        block: PlanBlockView,
        strings: Strings,
        dayAndMonth: String,
        locale: Locale,
    ): String = DayText.range(block.start, block.end, strings, dayAndMonth, locale)

    /** "3 a week · 60 min". */
    fun sessions(
        block: PlanBlockView,
        strings: Strings,
    ): String = strings.get(R.string.plan_sessions_a_week, block.days.size, block.minutes)

    // The next block's sheet.

    /** Over its title. [replan] is what the sheet was opened for ([NextBlockViewModel.replan]). */
    fun nextBlockEyebrow(
        screen: NextBlockScreen,
        replan: Boolean,
        strings: Strings,
    ): String =
        when {
            replan -> strings.get(R.string.next_block_replan)
            screen.kind == "question" -> strings.get(R.string.plan_next_block)
            else -> strings.get(R.string.plan_title)
        }

    fun nextBlockTitle(
        screen: NextBlockScreen,
        strings: Strings,
    ): String =
        when (screen.kind) {
            "question" -> {
                strings.get(R.string.next_block_question)
            }

            "nothing" -> {
                strings.get(R.string.next_block_nothing)
            }

            else -> {
                when (screen.replan?.title) {
                    "waiting" -> strings.get(R.string.next_block_title_waiting)
                    "thisBlock" -> strings.get(R.string.next_block_title_this_block)
                    else -> strings.get(R.string.next_block_title)
                }
            }
        }

    /** Under it: what the question is for, why the block is planned as it is, or what a replan does. */
    fun nextBlockDetail(
        screen: NextBlockScreen,
        strings: Strings,
        dayAndMonth: String,
        locale: Locale,
    ): String =
        when (screen.kind) {
            "question" -> strings.get(R.string.next_block_question_detail)
            "nothing" -> strings.get(R.string.next_block_nothing_detail)
            else -> screen.replan?.let { replanDetail(it, strings, dayAndMonth, locale) } ?: screen.reason.orEmpty()
        }

    private fun replanDetail(
        replan: ReplanEffectView,
        strings: Strings,
        dayAndMonth: String,
        locale: Locale,
    ): String {
        val from =
            if (replan.startsToday) {
                strings.get(R.string.next_block_today)
            } else {
                DayText.weekdayName(replan.start, locale)
            }
        return when (replan.effect) {
            "afterDeload" -> strings.get(R.string.next_block_after_deload, from)
            "waiting" -> strings.get(R.string.next_block_waiting, DayText.day(replan.start, dayAndMonth, locale))
            "inPlace" -> strings.get(R.string.next_block_in_place)
            else -> strings.get(R.string.next_block_cut_short, from)
        }
    }

    /** "4 weeks + deload · 3 days a week · 60 min". */
    fun nextBlockLength(
        plan: NextBlockPlanView,
        strings: Strings,
    ): String =
        strings.get(
            R.string.next_block_length,
            strings.plural(R.plurals.next_block_weeks, plan.loadingWeeks, plan.loadingWeeks),
            strings.plural(R.plurals.next_block_days, plan.days.size, plan.days.size),
            plan.minutes,
        )

    /** Beside a day of it: "57 min · +8 min mobility". */
    fun nextBlockDayMinutes(
        day: NextBlockDayView,
        strings: Strings,
    ): String =
        joined(
            listOfNotNull(minutes(day.minutes, strings), day.mobilityMinutes?.let { mobility(it, strings) }),
            strings,
        ).orEmpty()

    /** Its lifts by name: "Barbell Bench Press · Cable Row". */
    fun nextBlockLifts(
        day: NextBlockDayView,
        strings: Strings,
    ): String = joined(day.lifts, strings).orEmpty()

    /** The reasons' button: "Why?", and "Hide why" while they show. */
    fun whyButton(
        open: Boolean,
        strings: Strings,
    ): String = strings.get(if (open) R.string.next_block_hide_why else R.string.next_block_why)

    /** What saves the plan, at the sheet's foot. */
    fun startButton(
        replan: Boolean,
        strings: Strings,
    ): String = strings.get(if (replan) R.string.next_block_use else R.string.next_block_start)

    // The session's bar.

    /** What the bar says: "Rest" while Swift says there is one (its clock follows), then the exercise in front, or "Finish session". */
    fun bar(
        live: LiveBarView,
        strings: Strings,
    ): String =
        when {
            live.restEndsAtMillis != null -> strings.get(R.string.live_rest)
            else -> live.next ?: strings.get(R.string.live_bar_finish)
        }

    /** "Upper A · Lower B"; null for nothing. */
    private fun joined(
        parts: List<String>,
        strings: Strings,
    ): String? = parts.reduceOrNull { all, next -> strings.get(R.string.today_joined, all, next) }

    /** "Upper A, Lower B". */
    private fun listed(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduce { all, next -> strings.get(R.string.onboarding_names_comma, all, next) }
}
