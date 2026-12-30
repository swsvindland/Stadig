package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * What the scoreboard and its tape say from the facts Swift sends, in iOS's words (ScoreboardSet.swift, ScoreboardRest.swift,
 * ScoreboardPlates.swift and SessionTape.swift). BoardTextTest holds each to the string iOS makes for the same facts.
 */
object BoardText {
    /** Over the exercise's name: "Main lifts · Chest · Exercise 1 of 6", and "Drop set · …" while it has one to do. */
    fun eyebrow(
        view: BoardSetView,
        strings: Strings,
    ): String {
        val lead =
            view.style?.let { LiveText.styleLabel(it, strings) }
                ?: if (view.superset) strings.get(R.string.live_superset) else view.block
        val exercise = strings.get(R.string.board_exercise, view.exercise, view.exercises)
        return joined(listOfNotNull(lead, view.muscle, exercise), strings)
    }

    /** "Set 2 of 3", "Warm-up 1 of 2", or "Mobility" for a drill done once. */
    fun place(
        view: BoardSetView,
        strings: Strings,
    ): String = view.placeBlock ?: position(view.warmup, view.fast, view.number, view.count, strings)

    /** "Last time 70 kg × 7". Null for a set that has none to say. */
    fun lastTime(
        view: BoardSetView,
        strings: Strings,
        locale: Locale,
    ): String? = view.lastTime?.let { strings.get(R.string.board_last_time, LiveText.setLine(it, strings, locale)) }

    /** What it asks for, over the buttons. */
    fun prompt(
        view: BoardSetView,
        strings: Strings,
    ): String =
        when (view.prompt) {
            BoardPrompt.Rate -> {
                strings.get(R.string.board_prompt_rate)
            }

            BoardPrompt.Warmup -> {
                strings.get(R.string.board_prompt_warmup)
            }

            BoardPrompt.Fast -> {
                strings.get(R.string.board_prompt_fast)
            }

            BoardPrompt.Stop -> {
                strings.get(R.string.board_prompt_stop)
            }

            BoardPrompt.Max -> {
                strings.get(R.string.board_prompt_max)
            }

            BoardPrompt.Hold -> {
                val seconds = view.holdSeconds.carried("A hold carries its seconds")
                strings.get(R.string.board_prompt_hold, LiveText.duration(seconds, strings))
            }

            BoardPrompt.Holding -> {
                strings.get(R.string.board_prompt_holding)
            }

            BoardPrompt.Log -> {
                strings.get(R.string.board_prompt_log)
            }
        }

    /** "25 kg a side". */
    fun plates(
        view: PlatesView,
        strings: Strings,
        locale: Locale,
    ): String {
        val unit = strings.get(view.unit.symbolRes())
        return strings.get(R.string.live_plates_total, formatLoadNumber(view.side, locale), unit)
    }

    /** Under it, "20 + 5 · bar 20". */
    fun plateList(
        view: PlatesView,
        strings: Strings,
        locale: Locale,
    ): String {
        val plates =
            view.perSide
                .map { formatLoadNumber(it, locale) }
                .reduceOrNull { all, next -> strings.get(R.string.live_plates_plus, all, next) }
                .orEmpty()
        return strings.get(R.string.board_plates_bar, plates, formatLoadNumber(view.bar, locale))
    }

    /** Over the rest's clock: "Rest · exercise 2 of 6". */
    fun restEyebrow(
        view: BoardRestView,
        strings: Strings,
    ): String =
        view.exercise?.let { strings.get(R.string.board_rest_exercise, it, view.exercises) }
            ?: strings.get(R.string.live_rest)

    // The tape.

    /** Over the session's name: "Block week 2", "Deload · Check-in", and "Today" outside a block. */
    fun tapeEyebrow(
        tape: TapeView,
        strings: Strings,
    ): String {
        val stage =
            when (tape.stage) {
                "assessment" -> strings.get(R.string.today_stage_assessment)
                "deload" -> strings.get(R.string.today_stage_deload)
                "week" -> tape.blockWeek?.let { strings.get(R.string.today_stage_week, it) }
                else -> null
            }
        val checkIn = if (tape.checkIn) strings.get(R.string.today_check_in) else null
        return joined(listOfNotNull(stage, checkIn), strings).ifEmpty { strings.get(R.string.board_today) }
    }

    /** Under an exercise: "Set 2 of 3 · 60 kg × 8", "Rest, then set 2 of 3 · Drop set", "3 × 8 · 60 kg", "Done". */
    fun line(
        line: TapeLineView,
        strings: Strings,
        locale: Locale,
    ): String =
        when (line.kind) {
            TapeLineKind.Set -> {
                val target = line.target.carried("A set in front carries what it asks for")
                joined(listOf(which(line, strings), LiveText.setLine(target, strings, locale)), strings)
            }

            TapeLineKind.RestThenSet -> {
                val which = which(line, strings).replaceFirstChar { it.lowercase(Locale.ROOT) }
                strings.get(R.string.board_rest_then, which)
            }

            TapeLineKind.MobilityTest -> {
                strings.get(R.string.board_mobility_test)
            }

            TapeLineKind.RestThenMobility -> {
                strings.get(R.string.board_rest_then_mobility)
            }

            TapeLineKind.RestThenCardio -> {
                strings.get(R.string.board_rest_then_cardio)
            }

            TapeLineKind.Done -> {
                strings.get(R.string.board_done)
            }

            TapeLineKind.Skipped -> {
                strings.get(R.string.live_other_skipped)
            }

            TapeLineKind.Sets -> {
                val sets = line.styled ?: sets(line, strings)
                joined(listOfNotNull(sets, line.load?.line(locale, strings)), strings)
            }

            TapeLineKind.Cardio, TapeLineKind.Block -> {
                line.words.carried("A piece of cardio and a block carry their words")
            }
        }

    /** What a screen reader says of a row: "Bench press, Set 2 of 3 · 60 kg × 8, now". */
    fun spoken(
        row: TapeRowView,
        strings: Strings,
        locale: Locale,
    ): String {
        val said = strings.get(R.string.board_row_spoken, row.name, line(row.line, strings, locale))
        return if (row.current) strings.get(R.string.board_row_spoken, said, strings.get(R.string.board_now)) else said
    }

    /** Over the rest at the foot: "Resting", or "Rest after" for the one still to come. */
    fun restTitle(
        tape: TapeView,
        strings: Strings,
    ): String = strings.get(if (tape.resting) R.string.board_resting else R.string.board_rest_after)

    /** "3 × 8", "2 × 45 s". */
    private fun sets(
        line: TapeLineView,
        strings: Strings,
    ): String {
        val count = line.sets.carried("Sets carry their count")
        return line.seconds?.let { strings.get(R.string.live_item_timed, count, LiveText.duration(it, strings)) }
            ?: strings.get(R.string.live_item_sets, count, line.reps.carried("Sets carry their reps"))
    }

    /** "Set 2 of 3 · Drop set": a rest-pause or drop set says so, as the list's pill does. */
    private fun which(
        line: TapeLineView,
        strings: Strings,
    ): String {
        val number = line.number.carried("A set's line carries its number")
        val count = line.count.carried("A set's line carries how many there are")
        val place = position(line.warmup, line.fast, number, count, strings)
        return joined(listOfNotNull(place, line.style?.let { LiveText.styleLabel(it, strings) }), strings)
    }

    private fun position(
        warmup: Boolean,
        fast: Boolean,
        number: Int,
        count: Int,
        strings: Strings,
    ): String =
        when {
            warmup -> strings.get(R.string.warmup_position, number, count)
            fast -> strings.get(R.string.fast_position, number, count)
            else -> strings.get(R.string.set_position, number, count)
        }

    private fun joined(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduceOrNull { all, next -> strings.get(R.string.live_joined, all, next) }.orEmpty()

    /** A fact the contract says is there when the token is what it is, as [LiveText]'s. */
    private fun <T : Any> T?.carried(what: String): T = checkNotNull(this) { "$what (Swift's contract)" }
}
