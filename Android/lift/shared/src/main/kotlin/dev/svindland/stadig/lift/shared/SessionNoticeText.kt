package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale
import kotlin.math.roundToInt

/** What the running session's notification says. */
data class SessionNoticeWords(
    val title: String,
    val text: String,
    /** The end of the rest that's being taken, for Android to count down to. */
    val countDownTo: Long?,
    /** What the status bar has, where there's nothing to count down to; null for the icon alone. */
    val chip: String?,
    /** All there is to read on a locked phone that hides what notifications say. */
    val publicTitle: String,
)

/**
 * The running session's notification in the words of iOS's Live Activity (LiveActivityBridge.swift, SessionLiveActivity.swift). The one thing
 * decided here is whether the rest it was told of has ended, as the session's page does by the clock.
 */
object SessionNoticeText {
    fun words(
        notice: SessionNotice,
        now: Long,
        strings: Strings,
        locale: Locale,
    ): SessionNoticeWords {
        val glance = notice.glance
        val exercise =
            glance.exercise
                ?: return SessionNoticeWords(
                    title = strings.get(R.string.live_bar_finish),
                    text = strings.get(R.string.notice_session_done, percent(notice.progress)),
                    countDownTo = null,
                    chip = null,
                    publicTitle = strings.get(R.string.notice_running),
                )
        val restEnds = notice.restEndsAtMillis?.takeIf { it > now }
        val upNow = up(glance, strings, locale)
        if (restEnds == null) {
            return SessionNoticeWords(
                title = exercise,
                text = strings.get(R.string.notice_up_now, upNow),
                countDownTo = null,
                chip = chip(glance, strings),
                publicTitle = strings.get(R.string.notice_running),
            )
        }
        // The message comes last: a line that's too long is cut at its end, and it's the part that can go.
        val next = strings.get(R.string.notice_next, upNow)
        return SessionNoticeWords(
            title = strings.get(R.string.live_joined, strings.get(R.string.live_rest), exercise),
            text = notice.message?.let { strings.get(R.string.live_joined, next, it) } ?: next,
            countDownTo = restEnds,
            chip = null,
            publicTitle = strings.get(R.string.live_rest),
        )
    }

    /** "Set 2 of 3 · 60 kg × 8", "Drop set · set 2 of 2 · 45 kg × 12", what a cardio piece asks for, or that it's a mobility test. */
    private fun up(
        glance: SessionGlanceView,
        strings: Strings,
        locale: Locale,
    ): String {
        val place = glance.position
        val target = glance.target
        if (place == null || target == null) return glance.words ?: strings.get(R.string.live_mobility_test)
        val style = glance.style
        val label =
            when {
                place.warmup -> {
                    strings.get(R.string.live_just_warmup)
                }

                // The style first, so that a line that's cut loses the count and not the style.
                style != null -> {
                    strings.get(
                        R.string.live_header_styled,
                        LiveText.styleLabel(style, strings),
                        place.number,
                        place.count,
                    )
                }

                place.fast -> {
                    strings.get(R.string.fast_position, place.number, place.count)
                }

                else -> {
                    strings.get(R.string.set_position, place.number, place.count)
                }
            }
        return strings.get(R.string.live_joined, label, LiveText.setLine(target, strings, locale))
    }

    /** "2 of 3", "Warm-up" or "Level 8", if Android shows the whole of it: "Level 1" of a "Level 12" would be another level. */
    private fun chip(
        glance: SessionGlanceView,
        strings: Strings,
    ): String? {
        val place = glance.position
        val words =
            when {
                place == null -> glance.short
                place.warmup -> strings.get(R.string.live_just_warmup)
                else -> strings.get(R.string.notice_chip_set, place.number, place.count)
            }
        return words?.takeIf { it.length <= CHIP_CHARACTERS }
    }

    private fun percent(progress: Double): Int = (progress.coerceIn(0.0, 1.0) * PERCENT).roundToInt()

    private const val CHIP_CHARACTERS = 7
    private const val PERCENT = 100
}
