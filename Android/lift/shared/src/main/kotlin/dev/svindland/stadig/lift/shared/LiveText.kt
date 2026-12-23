package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale
import kotlin.math.roundToInt

/**
 * What the live session says from the facts Swift sends, in iOS's words: each function is a piece of iOS's English
 * (Format.swift, SetLogger.swift, SessionFocus.swift, SessionScreen.swift, SetDraft.swift), and LiveTextTest holds each to
 * the string iOS makes for the same facts. The facts are numbers, names and tokens, so there is nothing to decide here,
 * only words to put in order; a sentence the engine words itself (a plan's summary, a lesson, a swap's reason) arrives as a
 * string and is shown as it is.
 */
object LiveText {
    /**
     * A set's value: "180 kg × 12 + 4 + 4 + 3", "45 kg × 12 → 35 × 8 → 25 × 7", "8 reps", "45 s". A rep-out's reps read "8+"
     * (the set list's). The load is written in its own unit.
     */
    fun setLine(
        line: SetLineView,
        strings: Strings,
        locale: Locale,
    ): String = words(line, strings, locale, plus = line.plus)

    /**
     * The target the rest says for the set after it, which sets the first set alone and adds a rep-out's "+" at the end, as
     * iOS's rest does: "70 kg × 7+".
     */
    fun nextTarget(
        next: NextSetView,
        strings: Strings,
        locale: Locale,
    ): String = words(next.target, strings, locale, plus = false) + if (next.target.plus) "+" else ""

    /**
     * [nextTarget] in the pieces [setLineRuns] makes, for the rest's next set: the figures big and the unit small, and a
     * rep-out's "+" after them in the style of what it follows. The runs joined are [nextTarget]'s words.
     */
    fun nextTargetRuns(
        next: NextSetView,
        strings: Strings,
        locale: Locale,
    ): List<Run> {
        val runs = runs(next.target, strings, locale, plus = false)
        return if (next.target.plus) runs + Run("+", runs.lastOrNull()?.figure ?: true) else runs
    }

    private fun words(
        line: SetLineView,
        strings: Strings,
        locale: Locale,
        plus: Boolean,
    ): String = runs(line, strings, locale, plus).joinToString("") { it.text }

    /** A piece of a set's line: [figure] is a number the set is read by (big), the rest is a unit or the parts (small). */
    data class Run(
        val text: String,
        val figure: Boolean,
    )

    /**
     * [setLine] in the pieces iOS's `SetValue` sets at two sizes: the figures (a load's number, the reps, a duration) big, the
     * unit and a styled set's parts small. The runs joined are [setLine]'s words.
     */
    fun setLineRuns(
        line: SetLineView,
        strings: Strings,
        locale: Locale,
    ): List<Run> = runs(line, strings, locale, plus = line.plus)

    private fun runs(
        line: SetLineView,
        strings: Strings,
        locale: Locale,
        plus: Boolean,
    ): List<Run> {
        if (line.kind == LineKind.Duration) {
            return listOf(Run(duration(line.seconds.carried("A duration line carries its seconds"), strings), true))
        }
        val reps = if (plus) strings.get(R.string.live_reps_plus, line.reps) else line.reps.toString()
        val load = if (line.kind == LineKind.Load) line.load?.line(locale, strings) else null
        val out = mutableListOf<Run>()

        fun add(
            text: String,
            figure: Boolean,
        ) {
            if (text.isNotEmpty()) out += Run(text, figure)
        }
        if (load == null) {
            // The sentence's own words around the reps: "8 reps" is the figure and " reps".
            val (before, after) = strings.get(R.string.live_line_reps, MARK_FIRST).split(MARK_FIRST, limit = 2)
            add(before, false)
            add(reps, true)
            add(after, false)
        } else {
            val (before, rest) =
                strings
                    .get(
                        R.string.live_line_load,
                        MARK_FIRST,
                        MARK_SECOND,
                    ).split(MARK_FIRST, limit = 2)
            val (between, after) = rest.split(MARK_SECOND, limit = 2)
            // The load splits at its first space, as iOS's scoreboard does: "82.5" big, " kg" small.
            val number = load.substringBefore(' ')
            add(before, false)
            add(number, true)
            add(load.removePrefix(number), false)
            add(between, true)
            add(reps, true)
            add(after, false)
        }
        add(parts(line.parts, strings, locale), false)
        return out
    }

    /** What follows a styled set's first set: " + 4 + 4 + 3", or " → 35 × 8 → 25 × about 7", each drop's weight a bare number. */
    private fun parts(
        parts: List<PartView>,
        strings: Strings,
        locale: Locale,
    ): String =
        parts.joinToString("") { part ->
            val amount = part.amount
            " " +
                when {
                    amount == null -> {
                        strings.get(R.string.live_part_burst, part.reps)
                    }

                    part.guess -> {
                        strings.get(
                            R.string.live_part_drop_guess,
                            formatLoadNumber(amount, locale),
                            part.reps,
                        )
                    }

                    else -> {
                        strings.get(R.string.live_part_drop, formatLoadNumber(amount, locale), part.reps)
                    }
                }
        }

    /** A folded warm-up: "40×5", or the reps alone when there is no load. */
    fun short(
        view: ShortView,
        strings: Strings,
        locale: Locale,
    ): String =
        view.amount?.let { strings.get(R.string.live_short_load, formatLoadNumber(it, locale), view.reps) }
            ?: strings.get(R.string.live_short_reps, view.reps)

    /** The warm-ups folded into one line: "Warm-up · 40×5 · 60×3". */
    fun warmups(
        view: WarmupsView,
        strings: Strings,
        locale: Locale,
    ): String {
        val folded = view.sets.map { short(it, strings, locale) }
        return strings.get(R.string.live_warmups, joined(folded, strings))
    }

    /**
     * The set's header over the logger: "Set 2 of 3", "Warm-up 1 of 2", "Fast 1 of 2", "Rep-out: as many good reps as you
     * can", "Pick a weight you think you can do for 8", "Finding your weight · set 1 of 3", "Drop set · set 2 of 3", and with
     * a last time "Set 2 of 3 · last time 80 kg × 5".
     */
    fun header(
        header: HeaderView,
        strings: Strings,
        locale: Locale,
    ): String {
        val number = { header.number.carried("A ${header.label} header carries its number") }
        val count = { header.count.carried("A ${header.label} header carries its count") }
        val label =
            when (header.label) {
                HeaderLabel.Warmup -> {
                    strings.get(R.string.warmup_position, number(), count())
                }

                HeaderLabel.Fast -> {
                    strings.get(R.string.fast_position, number(), count())
                }

                HeaderLabel.RepOut -> {
                    val stop = header.stopAtFormBreakdown
                    val words = if (stop) R.string.live_header_rep_out_stop else R.string.live_header_rep_out
                    strings.get(words)
                }

                HeaderLabel.PickWeight -> {
                    strings.get(
                        R.string.live_header_pick_weight,
                        header.reps.carried("A pickWeight header carries its reps"),
                    )
                }

                HeaderLabel.FindingWeight -> {
                    strings.get(R.string.live_header_finding_weight, number(), count())
                }

                HeaderLabel.Work -> {
                    header.style?.let {
                        strings.get(
                            R.string.live_header_styled,
                            styleLabel(it, strings),
                            number(),
                            count(),
                        )
                    }
                        ?: strings.get(R.string.set_position, number(), count())
                }
            }
        return header.lastTime?.let { strings.get(R.string.live_header_last_time, label, setLine(it, strings, locale)) }
            ?: label
    }

    /**
     * The set after a rest: "Next · set 3 of 3", "Next · drop set · set 3 of 3", "Next · fast 1 of 2", "Next · warm-up", then " · as many as you
     * can" for a rep-out and " · Cable Row" when it is another exercise's.
     */
    fun nextSet(
        next: NextSetView,
        strings: Strings,
    ): String {
        var label =
            when {
                next.warmup -> {
                    strings.get(R.string.live_next_warmup)
                }

                next.fast -> {
                    strings.get(R.string.live_next_fast, next.number, next.count)
                }

                next.style != null -> {
                    strings.get(
                        R.string.live_next_styled_set,
                        styleLabel(next.style, strings).lowercase(Locale.ROOT),
                        next.number,
                        next.count,
                    )
                }

                else -> {
                    strings.get(R.string.live_next_set, next.number, next.count)
                }
            }
        if (next.repOut) label = strings.get(R.string.live_joined, label, strings.get(R.string.live_next_as_many))
        next.exercise?.let { label = strings.get(R.string.live_joined, label, it) }
        return label
    }

    /** The set just logged: "Set 2 logged · Just right", "Warm-up logged", "Set 3 logged · 9 reps". */
    fun justLogged(
        view: JustLoggedView,
        strings: Strings,
    ): String {
        val name = justLoggedName(view, strings)
        val detail =
            if (view.warmup) {
                null
            } else {
                view.ratingLabel
                    ?: view.repOutReps?.let { strings.plural(R.plurals.live_just_rep_out, it, it) }
            }
        return detail?.let { strings.get(R.string.live_logged_detail, name, it) }
            ?: strings.get(R.string.live_logged, name)
    }

    /** What the set just logged is called: "Set 2", "Warm-up", "Fast 1". */
    fun justLoggedName(
        view: JustLoggedView,
        strings: Strings,
    ): String =
        when {
            view.warmup -> strings.get(R.string.live_just_warmup)
            view.fast -> strings.get(R.string.live_just_fast, view.number)
            else -> strings.get(R.string.live_just_set, view.number)
        }

    /**
     * What goes on the bar: "25 kg a side · 20 + 5" for two plates, and the total alone, "45 kg a side", for one or for three
     * or more, where the list no longer fits beside the set. Null with nothing to put on.
     */
    fun plates(
        perSide: List<Double>?,
        unit: WeightUnit,
        strings: Strings,
        locale: Locale,
    ): String? {
        if (perSide.isNullOrEmpty()) return null
        val total = formatLoadNumber(perSide.sum(), locale)
        val symbol = strings.get(unit.symbolRes())
        if (perSide.size != 2) return strings.get(R.string.live_plates_total, total, symbol)
        val list =
            strings.get(
                R.string.live_plates_plus,
                formatLoadNumber(perSide[0], locale),
                formatLoadNumber(perSide[1], locale),
            )
        return strings.get(R.string.live_plates_list, total, symbol, list)
    }

    /** A length of time, as iOS's `Format.duration` writes it: "45 s", "1 min", "2:30". */
    fun duration(
        seconds: Int,
        strings: Strings,
    ): String =
        when {
            seconds < SECONDS_A_MINUTE -> {
                strings.get(R.string.live_duration_seconds, seconds)
            }

            seconds % SECONDS_A_MINUTE == 0 -> {
                strings.get(R.string.live_duration_minutes, seconds / SECONDS_A_MINUTE)
            }

            else -> {
                strings.get(
                    R.string.live_duration_minutes_seconds,
                    seconds / SECONDS_A_MINUTE,
                    seconds % SECONDS_A_MINUTE,
                )
            }
        }

    /**
     * The session's elapsed time on the top bar, as iOS's `Text(startedAt, style: .timer)` reads it: "0:59", "59:59", and
     * from an hour "1:02:03". Nothing before zero. The rest's clock is [clock], which keeps counting minutes past an hour.
     */
    fun elapsed(seconds: Long): String {
        val left = seconds.coerceAtLeast(0)
        val hours = left / SECONDS_AN_HOUR
        val minutes = left % SECONDS_AN_HOUR / SECONDS_A_MINUTE
        val rest = left % SECONDS_A_MINUTE
        return if (hours == 0L) {
            String.format(Locale.ROOT, "%d:%02d", minutes, rest)
        } else {
            String.format(Locale.ROOT, "%d:%02d:%02d", hours, minutes, rest)
        }
    }

    /**
     * A clock's face, as iOS's `Format.clock` writes it: minutes and two-digit seconds, with the minutes running on past an
     * hour ("62:03"), and nothing before zero. Digits are plain, as iOS's.
     */
    fun clock(seconds: Long): String {
        val left = seconds.coerceAtLeast(0)
        return String.format(Locale.ROOT, "%d:%02d", left / SECONDS_A_MINUTE, left % SECONDS_A_MINUTE)
    }

    /** The exercise's eyebrow: "Main lift · Chest", "Superset · Back", and "Drop set · Hamstrings" while it has a styled set to do. */
    fun eyebrow(
        focus: FocusView,
        strings: Strings,
    ): String {
        val first =
            focus.style?.let { styleLabel(it, strings) }
                ?: if (focus.superset) strings.get(R.string.live_superset) else focus.block
        return focus.muscle?.let { strings.get(R.string.live_joined, first, it) } ?: first
    }

    /** The Next line's figures: "3 × 8 · 60 kg", "2 × 12, then a drop set", "3 × 45 s", and a conditioning plan or a block as they are. */
    fun itemLine(
        view: NextExerciseView,
        strings: Strings,
        locale: Locale,
    ): String {
        view.conditioning?.let { return it }
        view.block?.let { return it }
        val count = view.sets.carried("A next exercise with sets carries their count")
        view.timed?.let { return strings.get(R.string.live_item_timed, count, setLine(it, strings, locale)) }
        val sets =
            view.styled
                ?: strings.get(
                    R.string.live_item_sets,
                    count,
                    view.reps.carried("A next exercise with sets carries their reps"),
                )
        val load = view.load?.line(locale, strings) ?: return sets
        return strings.get(R.string.live_joined, sets, load)
    }

    /** How far along another exercise is: "Skipped", "2 of 3 sets", "1 of 1 set", or its conditioning plan or block as they are. */
    fun otherStatus(
        row: OtherRow,
        strings: Strings,
    ): String {
        if (row.skipped) return strings.get(R.string.live_other_skipped)
        row.conditioning?.let { return it }
        row.block?.let { return it }
        val total = row.setsCount.carried("An exercise with sets carries their count")
        return strings.plural(
            R.plurals.live_other_sets_done,
            total,
            row.setsDone.carried("An exercise with sets carries how many are done"),
            total,
        )
    }

    /** Where the sauna's minutes come from: the first time, or what the last time said and what changed. */
    fun heat(
        view: HeatExplanationView,
        fahrenheit: Boolean,
        strings: Strings,
    ): String {
        if (view.first) {
            val usual =
                temperature(
                    view.shown.carried("A first-time sauna explanation carries the usual reading"),
                    fahrenheit,
                    strings,
                )
            return strings.plural(R.plurals.live_heat_first, view.minutes, view.minutes, usual)
        }
        val reading = view.shown?.let { temperature(it, fahrenheit, strings) } ?: strings.get(R.string.live_heat_usual)
        val then = strings.get(R.string.live_heat_then, view.minutes, reading)
        val felt =
            when (view.change) {
                HeatChange.More -> R.string.live_heat_felt_more
                HeatChange.Less -> R.string.live_heat_felt_less
                HeatChange.Same, null -> R.string.live_heat_felt_same
            }
        val last = strings.get(R.string.live_heat_last, then, strings.get(felt))
        val today =
            when (view.today) {
                HeatToday.Hotter -> R.string.live_heat_hotter
                HeatToday.Cooler -> R.string.live_heat_cooler
                null -> return last
            }
        return strings.get(R.string.live_heat_sentences, last, strings.get(today))
    }

    /** A reading in whole degrees: "190°F", "88°C". */
    fun temperature(
        shown: Int,
        fahrenheit: Boolean,
        strings: Strings,
    ): String =
        strings.get(if (fahrenheit) R.string.live_temperature_fahrenheit else R.string.live_temperature_celsius, shown)

    /** A chip's words: "Rest-pause", "To form breakdown", "As many as you can", "Find weight", "Easy", "Fast". */
    fun chip(
        chip: Chip,
        strings: Strings,
    ): String =
        when (chip) {
            Chip.RestPause -> strings.get(R.string.live_style_rest_pause)
            Chip.DropSet -> strings.get(R.string.live_style_drop_set)
            Chip.ToFormBreakdown -> strings.get(R.string.live_chip_to_form_breakdown)
            Chip.AsManyAsYouCan -> strings.get(R.string.live_chip_as_many_as_you_can)
            Chip.FindWeight -> strings.get(R.string.live_chip_find_weight)
            Chip.Easy -> strings.get(R.string.live_chip_easy)
            Chip.Fast -> strings.get(R.string.live_chip_fast)
        }

    /** A set style's name: "Rest-pause", "Drop set". */
    fun styleLabel(
        style: SetStyle,
        strings: Strings,
    ): String =
        when (style) {
            SetStyle.RestPause -> strings.get(R.string.live_style_rest_pause)
            SetStyle.DropSet -> strings.get(R.string.live_style_drop_set)
        }

    /** Why a styled set has no parts. */
    fun partsEmpty(
        empty: PartsEmpty,
        strings: Strings,
    ): String =
        when (empty) {
            PartsEmpty.NoBursts -> strings.get(R.string.live_parts_no_bursts)
            PartsEmpty.NoDrops -> strings.get(R.string.live_parts_no_drops)
            PartsEmpty.NothingLighter -> strings.get(R.string.live_parts_nothing_lighter)
        }

    /** What the load is called over its stepper: "Weight", "Added", "Assistance", "Each hand". */
    fun loadTitle(
        title: LoadTitle,
        strings: Strings,
    ): String =
        when (title) {
            LoadTitle.Added -> strings.get(R.string.live_load_title_added)
            LoadTitle.Assistance -> strings.get(R.string.live_load_title_assistance)
            LoadTitle.EachHand -> strings.get(R.string.live_load_title_each_hand)
            LoadTitle.Weight -> strings.get(R.string.live_load_title_weight)
        }

    /** The feedback sheet's eyebrow, over "How was it?": "Upper A · Finish" (SetLogger.swift's FeedbackSheet). */
    fun feedbackEyebrow(
        title: String,
        strings: Strings,
    ): String = strings.get(R.string.live_feedback_eyebrow, title)

    /** What the joint pain question has so far, at its right: "None", or "2 picked". */
    fun jointsPicked(
        count: Int,
        strings: Strings,
    ): String =
        if (count <= 0) {
            strings.get(R.string.live_joints_none)
        } else {
            strings.plural(R.plurals.live_joints_picked, count, count)
        }

    /** The rest's eyebrow: "Rest · Set 2 logged", and "Rest" when nothing was logged before it (SessionScreen.swift's RestPanel). */
    fun restEyebrow(
        logged: JustLoggedView?,
        strings: Strings,
    ): String =
        logged?.let { strings.get(R.string.live_rest_logged, justLoggedName(it, strings)) }
            ?: strings.get(R.string.live_rest)

    /** What a screen reader calls Undo for the set just logged: "Undo set 2", "Undo warm-up" (UndoButton). */
    fun undoLabel(
        view: JustLoggedView,
        strings: Strings,
    ): String = strings.get(R.string.live_undo_label, justLoggedName(view, strings).lowercase(Locale.ROOT))

    /** What it adds: "Set 2 logged · Just right. Takes it back to log again." */
    fun undoHint(
        view: JustLoggedView,
        strings: Strings,
    ): String = strings.get(R.string.live_undo_hint, justLogged(view, strings))

    /** What is announced after Undo: "Set 2 undone" (SetDraft.swift). */
    fun undone(
        view: JustLoggedView,
        strings: Strings,
    ): String = strings.get(R.string.live_undone, justLoggedName(view, strings))

    /** The length of the rest under its ruler: "of 1:30" (RestPanel), as long as it has run to its end now, whole seconds. */
    fun restOf(
        startedMillis: Long,
        endsAtMillis: Long,
        strings: Strings,
    ): String {
        val seconds = ((endsAtMillis - startedMillis) / MILLIS_A_SECOND.toDouble()).roundToInt().coerceAtLeast(1)
        return strings.get(R.string.live_rest_of, duration(seconds, strings))
    }

    /** The button that logs a rep-out: "Log 9 reps". */
    fun logRepOut(
        reps: Int,
        strings: Strings,
    ): String = strings.plural(R.plurals.live_log_rep_out, reps, reps)

    /** A choice under "How many did you get?": "5 reps". */
    fun missedReps(
        reps: Int,
        strings: Strings,
    ): String = strings.plural(R.plurals.live_missed_reps, reps, reps)

    /** The button that starts a timed set's clock: "Start 45 s". */
    fun startTimer(
        seconds: Int,
        strings: Strings,
    ): String = strings.get(R.string.live_start_timer, duration(seconds, strings))

    /** The reps a hold or a drill is done for, in the figure and its words: "8" and " reps", or " reps each side". */
    fun holdReps(
        reps: Int,
        unilateral: Boolean,
        strings: Strings,
    ): List<Run> =
        listOf(
            Run(reps.toString(), true),
            Run(" " + strings.get(if (unilateral) R.string.live_hold_each_side else R.string.live_hold_reps), false),
        )

    /** The sauna's start button: "Start 10 min". */
    fun heatStart(
        minutes: Int,
        strings: Strings,
    ): String = strings.get(R.string.live_heat_start, minutes)

    /** The minutes aimed for, as the sauna's figure and its unit: "10" and " min". */
    fun heatAim(
        minutes: Int,
        strings: Strings,
    ): List<Run> = listOf(Run(minutes.toString(), true), Run(" " + strings.get(R.string.live_heat_unit), false))

    /** A finished cardio piece: "Done: level 8 · 120 floors · 15 min · avg 142 bpm". The engine's line, in the middle of a sentence. */
    fun cardioDone(
        view: ConditioningDoneView,
        strings: Strings,
    ): String {
        val done = view.summary.replaceFirstChar { it.lowercase(Locale.ROOT) }
        return view.averageHeartRate?.let { strings.get(R.string.live_cardio_done_avg, done, it) }
            ?: strings.get(R.string.live_cardio_done, done)
    }

    /** One of a cardio piece's numbers for a screen reader, which has its name already: "120 floors", "8", "not filled in". */
    fun cardioSpoken(
        field: CardioFieldView,
        strings: Strings,
    ): String =
        when {
            field.blank -> strings.get(R.string.live_cardio_blank)
            else -> field.symbol?.let { strings.get(R.string.live_cardio_number, field.number, it) } ?: field.number
        }

    /** A burst's or drop's name: "Burst 2", "Drop 1" (SetPartsRow). */
    fun partName(
        style: SetStyle,
        number: Int,
        strings: Strings,
    ): String =
        strings.get(
            if (style ==
                SetStyle.RestPause
            ) {
                R.string.live_part_name_burst
            } else {
                R.string.live_part_name_drop
            },
            number,
        )

    /** What a screen reader calls a part: a burst by its name, a drop by its name and its weight, "Drop 1, 35 kg". */
    fun partLabel(
        style: SetStyle,
        number: Int,
        weight: LoadView?,
        locale: Locale,
        strings: Strings,
    ): String {
        val name = partName(style, number, strings)
        val load = if (style == SetStyle.DropSet) weight?.line(locale, strings) else null
        return load?.let { strings.get(R.string.live_part_label_weight, name, it) } ?: name
    }

    /** A part's reps in words: "8 reps", "about 8 reps" while they are the logger's guess. */
    fun partReps(
        part: PartView,
        strings: Strings,
    ): String {
        val reps = strings.plural(R.plurals.live_part_reps, part.reps, part.reps)
        return if (part.guess) strings.get(R.string.live_part_about_reps, reps) else reps
    }

    private fun joined(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduceOrNull { all, next -> strings.get(R.string.live_joined, all, next) }.orEmpty()

    /** A fact the contract says is there when the token is what it is. Swift's tests pin it; a screen that finds it missing says so. */
    private fun <T : Any> T?.carried(what: String): T = checkNotNull(this) { "$what (Swift's contract)" }

    private const val SECONDS_A_MINUTE = 60
    private const val MILLIS_A_SECOND = 1_000L
    private const val SECONDS_AN_HOUR = 3_600

    // Stand in for an argument while a sentence's own words are split from it; no string has them.
    private const val MARK_FIRST = "\u0001"
    private const val MARK_SECOND = "\u0002"
}
