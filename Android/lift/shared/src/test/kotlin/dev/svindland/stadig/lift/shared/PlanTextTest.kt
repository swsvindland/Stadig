package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** Plan's sentences and the next block's, each iOS's own English (PlanView.swift, NextBlockView.swift, RootView.swift). */
class PlanTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK
    private val us = Locale.US

    private val plan = golden<PlanScreen>("plan-screen.json")
    private val block = checkNotNull(plan.block)
    private val card = block.days.first()
    private val day = checkNotNull(golden<PlanDayScreen>("plan-day-screen.json").day)
    private val slots = day.blocks.flatMap { it.slots }.associateBy { it.exerciseID }
    private val next = golden<NextBlockScreen>("next-block-plan.json")
    private val nextPlan = checkNotNull(next.plan)

    // The block.

    @Test
    fun theHeaderSaysWhenTheBlockEnds() {
        val ending = block.copy(end = "2026-12-20")
        assertEquals("Current block · ends 20 Dec", PlanText.eyebrow(ending, strings, DAY_FIRST, uk))
        assertEquals("Current block · ends Dec 20", PlanText.eyebrow(ending, strings, MONTH_FIRST, us))
    }

    /** A standard block goes by the phase it's for, and any other by its kind. */
    @Test
    fun theBlocksLineIsItsFocusAndItsWeek() {
        val cut = block.copy(phase = "Cut", week = 2, weeks = 5)
        assertEquals("Cut focus · week 2 of 5", PlanText.blockLine(cut, strings))
        val assessment = block.copy(phase = null, kind = "Assessment", week = 1, weeks = 3)
        assertEquals("Assessment · week 1 of 3", PlanText.blockLine(assessment, strings))
    }

    @Test
    fun aWeeksBarHasItsNameAndOneThingSaidOfIt() {
        fun bar(
            state: String?,
            current: Boolean = false,
            deload: Boolean = false,
        ) = block.bars.first().copy(number = 3, state = state, current = current, deload = deload)
        assertEquals("Week 3", PlanText.weekName(bar(null), strings))
        assertEquals("Deload", PlanText.weekName(bar(null, deload = true), strings))
        val states = listOf("away", "now", "done", "heaviest", null).map { PlanText.weekState(bar(it), strings) }
        assertEquals(listOf("Away", "Now", "Done", "Heaviest", null), states)
        assertEquals("Week 3", PlanText.weekSpoken(bar(null), strings))
        assertEquals("Week 3, Now", PlanText.weekSpoken(bar("now", current = true).copy(away = false), strings))
        // A week away that is this week says both.
        val away = bar("away", current = true).copy(away = true)
        assertEquals("Week 3, Away, this week", PlanText.weekSpoken(away, strings))
        assertEquals("Deload, Away", PlanText.weekSpoken(away.copy(current = false, deload = true), strings))
    }

    @Test
    fun aPriorityMayBeLessOfSomething() {
        val more = PriorityView("Conditioning", "Your engine lags your lifts.", less = false, score = 38)
        assertEquals("Your engine lags your lifts.", PlanText.priorityReason(more, strings))
        val less = PriorityView("Chest", "chest leads", less = true, score = null)
        assertEquals("Less of it: chest leads", PlanText.priorityReason(less, strings))
    }

    // This week.

    @Test
    fun theWeekCountsWhatsDone() {
        val week = checkNotNull(plan.week).copy(done = 1, planned = 3)
        assertEquals("1 of 3 done", PlanText.weekDone(week, strings))
        assertNull(PlanText.weekDone(week.copy(planned = null), strings))
    }

    @Test
    fun aSessionSaysWhatItTookOrAboutWhatItWill() {
        fun row(state: String) = PlanSessionRow("2026-12-16", "Upper A", 52, state, dayID = null, sessionID = null)
        assertEquals("52 min", PlanText.sessionMinutes(row("done"), strings))
        assertEquals("~52 min", PlanText.sessionMinutes(row("today"), strings))
        assertEquals("~52 min", PlanText.sessionMinutes(row("planned"), strings))
        val states = listOf("done", "today", "planned").map { row(it) }
        assertEquals(listOf("Done", "Today", null), states.map { PlanText.sessionState(it, strings) })
        // The dot of one to come is all there is to see, so it's said.
        assertEquals(listOf("Done", "Today", "Planned"), states.map { PlanText.sessionStateSpoken(it, strings) })
    }

    // Life.

    @Test
    fun aLifeModeHasItsDays() {
        val vacation = PlanLifeRow("id", "vacation", "2026-12-07", "2026-12-13")
        assertEquals("7 Dec – 13 Dec", PlanText.lifeDays(vacation, strings, DAY_FIRST, uk))
        assertEquals("Dec 7 – Dec 13", PlanText.lifeDays(vacation, strings, MONTH_FIRST, us))
        val injury = PlanLifeRow("id", "injury", "2026-12-16", end = null)
        assertEquals("Since Wed 16 Dec", PlanText.lifeDays(injury, strings, DAY_FIRST, uk))
        assertEquals("Since Wed, Dec 16", PlanText.lifeDays(injury, strings, MONTH_FIRST, us))
        val names = listOf("vacation", "crunch", "injury", "illness").map { PlanText.lifeName(it, strings) }
        assertEquals(listOf("Vacation", "Crunch mode", "Injury", "Illness"), names)
    }

    // The next block's card, and the one that says the plan is out of step.

    @Test
    fun theNextBlocksCard() {
        val waiting = NextBlockPromptView("waiting", "2026-12-21", "Your chest gets the extra sets.")
        assertEquals("Next block starts Mon 21 Dec", PlanText.promptTitle(waiting, strings, DAY_FIRST, uk))
        assertEquals("Next block starts Mon, Dec 21", PlanText.promptTitle(waiting, strings, MONTH_FIRST, us))
        assertEquals("Your chest gets the extra sets.", PlanText.promptDetail(waiting, strings))
        val built =
            "Your next block is built from everything learned: scores, imbalances, recovery and your schedule."
        val titles =
            mapOf(
                "assessmentDone" to "Assessment done",
                "assessmentEarly" to "Ready to finish the assessment early",
                "wrappingUp" to "This block is wrapping up",
            )
        for ((kind, title) in titles) {
            val prompt = NextBlockPromptView(kind, start = null, headline = null)
            assertEquals(title, PlanText.promptTitle(prompt, strings, DAY_FIRST, uk))
            assertEquals(built, PlanText.promptDetail(prompt, strings))
        }
    }

    @Test
    fun whatsOutOfStepAndHowToRebuildIt() {
        fun prompt(
            waiting: Boolean,
            fromToday: Boolean,
        ) = ReplanPromptView(waiting, fromToday, listOf("You now train 5."))
        assertEquals("The next block is out of step", PlanText.replanTitle(prompt(true, false), strings))
        assertEquals("This block is out of step", PlanText.replanTitle(prompt(false, true), strings))
        assertEquals("Replan the next block", PlanText.replanButton(prompt(true, true), strings))
        assertEquals("Replan from today", PlanText.replanButton(prompt(false, true), strings))
        assertEquals("Replan from tomorrow", PlanText.replanButton(prompt(false, false), strings))
        val offers = listOf("waiting", "startNext", "thisBlock").map { PlanText.replanMenu(it, strings) }
        assertEquals(listOf("Replan the next block", "Start the next block", "Replan this block"), offers)
    }

    // A day, on its card and in full.

    @Test
    fun aDaysCard() {
        assertEquals("57 min", PlanText.minutes(card.minutes, strings))
        assertEquals("+8 min mobility", card.mobilityMinutes?.let { PlanText.mobility(it, strings) })
        assertEquals("3 × 3–6", PlanText.lift(card.lifts.first(), strings))
        assertEquals("Conditioning 25 min · Sauna after, 10 min", PlanText.extras(card, strings))
        val heat = checkNotNull(card.heat).copy(minutes = 15)
        assertEquals("Sauna after, 15 min", PlanText.extras(card.copy(extras = emptyList(), heat = heat), strings))
        assertNull(PlanText.extras(card.copy(extras = emptyList(), heat = null), strings))
    }

    @Test
    fun aDaysHeader() {
        val full = day.copy(minutes = 60, mobilityMinutes = 10, liftCount = 5)
        assertEquals("Plan · 60 min · +10 min mobility · 5 lifts", PlanText.dayEyebrow(full, strings))
        val short = full.copy(mobilityMinutes = null, liftCount = 1)
        assertEquals("Plan · 60 min · 1 lift", PlanText.dayEyebrow(short, strings))
        val (main, mobility) = day.blocks.first() to day.blocks.last()
        assertEquals("24 min", PlanText.blockMinutes(main, strings))
        assertEquals("Optional · 8 min", PlanText.blockMinutes(mobility, strings))
    }

    @Test
    fun whatASlotAsksFor() {
        fun amount(
            text: String? = null,
            low: Int? = null,
            high: Int? = null,
            seconds: Int? = null,
        ) = SlotAmountView(text, low, high, reps = "5–8".takeIf { low != null }, seconds)
        assertEquals("3 × 5–8", PlanText.amount(amount(low = 3, high = 3), strings))
        assertEquals("3–4 × 5–8", PlanText.amount(amount(low = 3, high = 4), strings))
        assertEquals("25 min in zone 2", PlanText.amount(amount(text = "25 min in zone 2"), strings))
        assertEquals("45 s", PlanText.amount(amount(seconds = 45), strings))
        assertEquals("1:30", PlanText.amount(amount(seconds = 90), strings))
    }

    @Test
    fun aLiftsLine() {
        val bench = slots.getValue("barbell-bench-press").copy(weekSets = listOf(3, 3, 4), restSeconds = 150)
        assertEquals("Sets 3/3/4 · rest 2:30 · fail with setup", PlanText.strengthLine(bench, strings))
        assertEquals("Rest 2:30 · fail with setup", PlanText.strengthLine(bench.copy(weekSets = null), strings))
        assertNull(PlanText.strengthLine(slots.getValue("couch-stretch"), strings))
        assertEquals("In the rests: Couch Stretch", PlanText.inTheRests(bench, strings))
        assertNull(PlanText.inTheRests(bench.copy(filler = null), strings))
        assertEquals("Swap Barbell Bench Press for the rest of the block", PlanText.swapSpoken(bench, strings))
    }

    @Test
    fun whyThisPlanHasItsFacts() {
        val three = block.copy(days = List(3) { card }, minutes = 60)
        assertEquals("3 a week · 60 min", PlanText.sessions(three, strings))
        assertEquals("30 Nov – 3 Jan", PlanText.dates(three, strings, DAY_FIRST, uk))
        assertEquals("Nov 30 – Jan 3", PlanText.dates(three, strings, MONTH_FIRST, us))
    }

    // The next block's sheet.

    @Test
    fun overTheQuestion() {
        val question = golden<NextBlockScreen>("next-block-question.json")
        assertEquals("Plan the next block", PlanText.nextBlockEyebrow(question, replan = false, strings))
        assertEquals("Replan", PlanText.nextBlockEyebrow(question, replan = true, strings))
        assertEquals("Right now, are you…", PlanText.nextBlockTitle(question, strings))
        assertEquals(
            "One tap. With Stadig Macro this is decided from your data instead.",
            PlanText.nextBlockDetail(question, strings, DAY_FIRST, uk),
        )
    }

    @Test
    fun overTheNextBlock() {
        val plan = next.copy(reason = "Planned for cutting, as you said.", replan = null)
        assertEquals("Plan", PlanText.nextBlockEyebrow(plan, replan = false, strings))
        assertEquals("The next block", PlanText.nextBlockTitle(plan, strings))
        assertEquals("Planned for cutting, as you said.", PlanText.nextBlockDetail(plan, strings, DAY_FIRST, uk))
        assertEquals("Start this block", PlanText.startButton(replan = false, strings))
        assertEquals("Use this plan", PlanText.startButton(replan = true, strings))
    }

    private fun replan(
        effect: String,
        startsToday: Boolean = false,
        title: String = "thisBlock",
        start: String = "2026-12-16",
    ) = next.copy(reason = null, replan = ReplanEffectView(title, effect, start, startsToday))

    @Test
    fun overAReplan() {
        val titles =
            mapOf(
                "waiting" to "The next block, rebuilt",
                "startNext" to "The next block",
                "thisBlock" to "This block, rebuilt",
            )
        for ((title, words) in titles) {
            val screen = replan("inPlace", title = title)
            assertEquals("Replan", PlanText.nextBlockEyebrow(screen, replan = true, strings))
            assertEquals(words, PlanText.nextBlockTitle(screen, strings))
        }
    }

    @Test
    fun whatAReplanDoes() {
        fun detail(
            screen: NextBlockScreen,
            dayAndMonth: String = DAY_FIRST,
            locale: Locale = uk,
        ) = PlanText.nextBlockDetail(screen, strings, dayAndMonth, locale)
        val basis = "from your settings and Stadig Macro's plan as they are now"
        val deload = "The deload ends the day before, and what you've done in it stays in History."
        assertEquals(
            "Starting Monday, $basis. $deload",
            detail(replan("afterDeload", start = "2026-12-21")),
        )
        assertEquals("Starting today, $basis. $deload", detail(replan("afterDeload", startsToday = true)))
        assertEquals("Rebuilt for its start, Wed 16 Dec, $basis.", detail(replan("waiting")))
        assertEquals("Rebuilt for its start, Wed, Dec 16, $basis.", detail(replan("waiting"), MONTH_FIRST, us))
        assertEquals("Rebuilt from today, $basis.", detail(replan("inPlace", startsToday = true)))
        val stops = "The block running now stops there, and what you've done in it stays in History."
        assertEquals("Rebuilt from today, $basis. $stops", detail(replan("cutShort", startsToday = true)))
        assertEquals("Rebuilt from Thursday, $basis. $stops", detail(replan("cutShort", start = "2026-12-17")))
    }

    @Test
    fun nothingToReplan() {
        val nothing = golden<NextBlockScreen>("next-block-nothing.json")
        assertEquals("Replan", PlanText.nextBlockEyebrow(nothing, replan = true, strings))
        assertEquals("Nothing to replan", PlanText.nextBlockTitle(nothing, strings))
        assertEquals(
            "An assessment isn't replanned: the next block is planned from your settings when it comes.",
            PlanText.nextBlockDetail(nothing, strings, DAY_FIRST, uk),
        )
    }

    @Test
    fun thePlansLengthAndItsDays() {
        val three = nextPlan.copy(loadingWeeks = 4, days = List(3) { nextPlan.days.first() }, minutes = 60)
        assertEquals("4 weeks + deload · 3 days a week · 60 min", PlanText.nextBlockLength(three, strings))
        val one = three.copy(loadingWeeks = 1)
        assertEquals("1 week + deload · 3 days a week · 60 min", PlanText.nextBlockLength(one, strings))
        val single = three.copy(days = three.days.take(1))
        assertEquals("4 weeks + deload · 1 day a week · 60 min", PlanText.nextBlockLength(single, strings))
        val (upper, lower) = nextPlan.days
        assertEquals("57 min · +8 min mobility", PlanText.nextBlockDayMinutes(upper, strings))
        assertEquals("60 min", PlanText.nextBlockDayMinutes(lower, strings))
        assertEquals("Barbell Bench Press · Cable Row", PlanText.nextBlockLifts(upper, strings))
    }

    @Test
    fun whyOpensAndCloses() {
        assertEquals("Why?", PlanText.whyButton(open = false, strings))
        assertEquals("Hide why", PlanText.whyButton(open = true, strings))
    }

    // The session's bar.

    @Test
    fun theBarSaysTheRestThenWhatsNext() {
        // Swift names a rest's end only while the rest is on, so there's no clock to ask here.
        val live = LiveBarView(restEndsAtMillis = 1L, next = "Barbell Bench Press")
        assertEquals("Rest", PlanText.bar(live, strings))
        val rested = live.copy(restEndsAtMillis = null)
        assertEquals("Barbell Bench Press", PlanText.bar(rested, strings))
        assertEquals("Finish session", PlanText.bar(rested.copy(next = null), strings))
    }

    /** The words that stand alone, by the screen they're on. */
    @Test
    fun theWordsThatStandAlone() {
        val words =
            mapOf(
                R.string.plan_title to "Plan",
                R.string.plan_options to "Plan options",
                R.string.plan_next_block to "Plan the next block",
                R.string.plan_life to "Life",
                R.string.plan_options_next_block to "Next block",
                R.string.plan_prioritise to "Prioritise automatically",
                R.string.plan_why to "Why this plan?",
                R.string.plan_priorities to "Priorities",
                R.string.plan_balanced to "Balanced: nothing lagging enough to favour.",
                R.string.plan_this_week to "This week",
                R.string.plan_every_day to "Every day of the block",
                R.string.plan_no_block to "No block yet",
                R.string.plan_no_block_detail to "Finish setup to start your assessment.",
                R.string.plan_start_assessment to "Start your assessment",
                R.string.plan_next to "Next",
                R.string.plan_optional to "Optional",
                R.string.plan_heat_detail to
                    "After the session, outside its time. Read the thermometer if there is one, and the minutes follow.",
                R.string.plan_overflow to "Didn't fit, offered as quests",
                R.string.plan_day_footer to
                    "Sets change week to week through the block. " +
                    "A lift's round button swaps it for the rest of the block.",
                R.string.plan_swap_eyebrow to "Swap · for the rest of the block",
                R.string.plan_swap_fits to "Best fits in this gym",
                R.string.plan_why_dates to "Dates",
                R.string.plan_why_split to "Split",
                R.string.plan_why_sessions to "Sessions",
                R.string.plan_days to "The block's days",
                R.string.plan_days_bar to "Days",
                R.string.next_block_each_week to "Each week",
                R.string.live_bar_resume to "Resume",
            )
        for ((res, text) in words) assertEquals(text, strings.get(res))
    }
}
