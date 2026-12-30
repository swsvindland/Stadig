package dev.svindland.stadig.macro.outside

import dev.svindland.stadig.macro.shared.MacroDoseReminder
import dev.svindland.stadig.macro.shared.MacroFastReminder
import dev.svindland.stadig.macro.shared.MacroReminderDose
import dev.svindland.stadig.macro.shared.MacroReminders
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.IOException
import java.time.ZoneId

/** The app's reminders in the phone's shade. */
internal interface ReminderShade {
    /** The tags of those that are up. */
    fun up(): Set<String>

    fun show(reminder: KeptReminder)

    fun takeDown(tag: String)
}

/** The one alarm there is, for the next of them. */
internal interface ReminderAlarm {
    fun set(atMillis: Long)

    fun cancel()
}

/** Where they're written down. */
internal interface ReminderFile {
    /** Null when there's nothing, or it can't be read. */
    fun read(): String?

    /** All of [text] or none of it. */
    @Throws(IOException::class)
    fun write(text: String)

    @Throws(IOException::class)
    fun delete()
}

/**
 * The one place that gives the reminders of supplements and of a fast's hours, and takes them back. [take] has what Swift answered last, with
 * the app open, and writes it down. [ring] gives what's due by that, in a process that an alarm, a restart, an update or a new clock can have
 * started, and with no Swift in it.
 *
 * What's due is written down as said, and the alarm set for the next one, before it's given: a process that ends in between doesn't give it
 * twice, and doesn't leave the rest of them with nothing to ring them. A phone can be late with one: it was off, or it doesn't let the app have exact alarms. It's given late for as long as it's worth it, and once the app has been
 * opened only as far as it's still true.
 */
internal class Reminders(
    private val file: ReminderFile,
    private val alarm: ReminderAlarm,
    private val shade: ReminderShade,
    private val clock: () -> Long,
    private val zone: () -> ZoneId,
    /** "Fish oil (2 softgels), Magnesium (1 capsule)", as the phone writes numbers. */
    private val text: (List<MacroReminderDose>) -> String,
    /** Where the file is read and written. */
    private val files: CoroutineDispatcher,
    /** Told what went wrong, by the error's class alone. */
    private val log: (String) -> Unit,
) {
    /** One at a time: an alarm can ring while an answer is being written down. */
    private val turn = Mutex()

    /**
     * What there is from now on, with the [fast] that runs. What isn't open any more goes from the shade, and the alarm is for the next one.
     * If it can't be written down, the alarm that's set stands with the file it was set by, and the next answer tries again.
     */
    suspend fun take(
        reminders: MacroReminders,
        fast: String?,
    ) = turn.withLock {
        val now = clock()
        val zone = zone()
        val before = read() ?: RemindersKept()
        val answer =
            RemindersKept(
                doses = reminders.doses.map(::kept),
                fast = reminders.fast.map(::kept),
                said = before.said,
            )
        tidy(reminders, fast)
        val late = before.due(now, zone).mapNotNull { asItIsNow(it, reminders, fast) }
        // One's time can have come since Swift was asked, too.
        val due = (late + answer.due(now, zone)).distinctBy { it.key }.filterNot(answer::hasSaid)
        val next = answer.saying(due, now)
        if (write(next)) {
            wait(next, now, zone)
            due.forEach(shade::show)
        }
    }

    /** Gives what's due, and has the alarm come for the next. */
    suspend fun ring() =
        turn.withLock {
            val now = clock()
            val zone = zone()
            val kept = read() ?: return@withLock
            val due = kept.due(now, zone)
            val next = kept.saying(due, now)
            // One that can't be written down is given all the same: twice is less of a harm than not at all.
            if (due.isNotEmpty()) write(next)
            wait(next, now, zone)
            due.forEach(shade::show)
        }

    /** The app's records are gone, or are somebody else's: so is all that was said of them. */
    suspend fun forget() =
        turn.withLock {
            alarm.cancel()
            shade.up().forEach(shade::takeDown)
            withContext(files) {
                try {
                    file.delete()
                } catch (e: IOException) {
                    log("The reminders couldn't be deleted: ${e.javaClass.simpleName}")
                }
            }
        }

    /** Takes down what has been marked since it was given, and the hours of a fast that's over. Turning them off leaves what's there, as on iOS. */
    private fun tidy(
        reminders: MacroReminders,
        fast: String?,
    ) {
        val open = reminders.open.map { it.id }.toSet()
        shade.up().forEach { tag ->
            val ofTheFast = fast != null && tag.startsWith(KeptHour.ofFast(fast))
            val stays = if (tag.startsWith(KeptHour.FASTS)) ofTheFast else tag in open
            if (!stays) shade.takeDown(tag)
        }
    }

    /**
     * A reminder that's [late] as it is by what Swift says [now], or null if there's nothing to say any more: they've been turned off, its time
     * was moved and is still to come, all its doses have been marked, or the [fast] is over. One of doses names those that are open still, and
     * none that has been marked.
     */
    private fun asItIsNow(
        late: KeptReminder,
        now: MacroReminders,
        fast: String?,
    ): KeptReminder? =
        when (late) {
            is KeptDoses -> {
                val isToCome = now.doses.any { it.id == late.id }
                if (now.saysDoses && !isToCome) now.open.firstOrNull { it.id == late.id }?.let(::kept) else null
            }

            is KeptHour -> {
                // A goal that was raised after it was reached is still ahead, and has another name.
                val isToCome = now.fast.map(::kept).any { it.hour == late.hour || (it.isGoal && late.isGoal) }
                late.takeIf { now.saysFast && fast == late.fast && !isToCome }
            }
        }

    private fun kept(reminder: MacroDoseReminder) =
        KeptDoses(
            id = reminder.id,
            day = reminder.day,
            minutes = reminder.minutes,
            untilMinutes = reminder.untilMinutes,
            title = reminder.title,
            text = text(reminder.doses),
        )

    private fun kept(reminder: MacroFastReminder) =
        KeptHour(
            fast = reminder.fast,
            hour = reminder.hour,
            atMillis = reminder.atMillis,
            untilMillis = reminder.untilMillis,
            title = reminder.title,
            text = reminder.text,
        )

    private fun wait(
        kept: RemindersKept,
        now: Long,
        zone: ZoneId,
    ) {
        val next = kept.next(now, zone)
        if (next == null) alarm.cancel() else alarm.set(next)
    }

    private suspend fun read(): RemindersKept? = withContext(files) { file.read()?.let(RemindersKept::of) }

    private suspend fun write(kept: RemindersKept): Boolean =
        withContext(files) {
            try {
                file.write(kept.text())
                true
            } catch (e: IOException) {
                log("The reminders couldn't be written down: ${e.javaClass.simpleName}")
                false
            }
        }
}
