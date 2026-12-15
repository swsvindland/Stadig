import ExerciseLibrary
import Foundation
import SystemCore

// A cardio piece in the session: its clock, swapped for another machine before it's done, and put right after.

extension LiveItem {
    /// Whether it can still be another exercise. A mobility test can't, and a cardio piece only until it's done: it's logged
    /// whole, so there'd be nothing left to do on the other machine.
    var takesSwap: Bool { mobilityTest == nil && (plan.conditioning == nil || !isDone) }

    fileprivate var isOpenCardio: Bool { plan.conditioning != nil && !isDone }

    /// The piece is over, or is another one now.
    mutating func putCardioClockAway() {
        cardioStarted = nil
        cardioEnded = nil
    }

    /// A cardio piece's row in the session's lists: what it asks for, and once it's logged what was done ("Level 8 · 50 floors
    /// · 25 min"), in the person's distance. Nil for anything else.
    public func cardioLine(_ distance: DistanceUnit) -> String? {
        guard let plan = plan.conditioning else { return nil }
        guard let log = conditioning else { return plan.summary }
        let spec = plan.target?.spec ?? ExerciseLibrary.byID[log.exerciseID]?.conditioning?.progression
        return log.summary(spec, distance: distance)
    }
}

extension LiveSession {
    // MARK: The clock

    /// Start, kept in the session so a piece goes on with the app closed (`CardioDraft(resuming:)`). Once, on a piece not done.
    /// The Watch has a clock of its own, which goes on from this one for a piece started on the phone (`CardioEntry`).
    public mutating func startConditioning(item index: Int, now: Date = Date()) {
        guard items.indices.contains(index), items[index].isOpenCardio, items[index].cardioStarted == nil, items[index].cardioEnded == nil
        else { return }
        items[index].cardioStarted = now
        updatedAt = now
    }

    /// Done, with Start before it or not: a piece left at "How did it go?" hasn't gone on meanwhile. Once, and not in the first
    /// half second after Start (`CardioDraft.finish`).
    public mutating func endConditioning(item index: Int, now: Date = Date()) {
        guard items.indices.contains(index), items[index].isOpenCardio, items[index].cardioEnded == nil,
            items[index].cardioStarted.map({ CardioDraft.isMeant(now, since: $0) }) ?? true
        else { return }
        items[index].cardioEnded = now
        updatedAt = now
    }

    /// Whether a piece's Done can be taken back, for its button on the phone and the Watch: there was a clock
    /// (`CardioDraft.canKeepGoing`), and nothing else has been logged since it stopped. Going on after some lifting would count
    /// the lifting as cardio.
    public func offersKeepGoing(_ draft: CardioDraft, item index: Int) -> Bool {
        guard items.indices.contains(index), draft.canKeepGoing, let finished = draft.finished else { return false }
        return !hasLogged(besides: items[index].id, since: finished)
    }

    /// Whether a set of any other item was done at `date` or after it, by the sets' own times: one done before can get here
    /// late from the Watch. `before` is the session as it was, to ask only of what's been logged since.
    func hasLogged(besides item: UUID, since date: Date, beyond before: LiveSession? = nil) -> Bool {
        let known = Set(before?.items.flatMap(\.sets).filter { $0.logged != nil }.map(\.id) ?? [])
        return items.contains { other in
            other.id != item && other.sets.contains { set in set.logged.map { $0.date >= date } == true && !known.contains(set.id) }
        }
    }

    /// A Done pressed by mistake taken back (`CardioDraft.keepGoing`): the clock goes on from its Start. Nothing without one,
    /// or once something else is logged (`offersKeepGoing`).
    public mutating func keepConditioningGoing(item index: Int, now: Date = Date()) {
        guard items.indices.contains(index), items[index].isOpenCardio, items[index].cardioStarted != nil, let ended = items[index].cardioEnded,
            CardioDraft.isMeant(now, since: ended), !hasLogged(besides: items[index].id, since: ended)
        else { return }
        items[index].cardioEnded = nil
        updatedAt = now
    }

    /// A set of another exercise was logged, so whoever was on the machine has left it: its clock would count the lifting as
    /// cardio. Returns the starts put away, for Undo. One that's done has its time and stays. So does one started since, as a
    /// set can get here from the Watch after the next thing was begun.
    mutating func stopRunningCardio(besides index: Int, at date: Date) -> [UUID: Date]? {
        var starts: [UUID: Date] = [:]
        for other in items.indices where other != index && items[other].cardioEnded == nil {
            guard let started = items[other].cardioStarted, started <= date else { continue }
            starts[items[other].id] = started
            items[other].putCardioClockAway()
        }
        return starts.isEmpty ? nil : starts
    }

    /// Undo's half of it.
    mutating func restartCardio(_ starts: [UUID: Date]?) {
        for (id, started) in starts ?? [:] {
            guard let index = item(id), items[index].isOpenCardio, items[index].cardioStarted == nil, items[index].cardioEnded == nil else {
                continue
            }
            items[index].cardioStarted = started
        }
    }

    // MARK: Ended with nobody having rated it

    /// Logs each piece that's done and not rated as the session ends at `now`: "How did it go?" left unanswered is no reason to
    /// lose the minutes (`CardioDraft.unrated`). `SessionEnding` does it for every way a session ends. A clock still running is
    /// left out, as nobody said that piece was done.
    mutating func logUnrated(_ timer: ItemTimer?, zones: HeartRateZones, now: Date) {
        for index in items.indices {
            guard let logged = CardioDraft.unrated(items[index], timer: timer) else { continue }
            logConditioning(
                item: index, minutes: logged.minutes, averageHeartRate: averageHeartRate(from: logged.from, to: logged.to),
                zoneMinutes: zoneMinutes(from: logged.from, to: logged.to, zones: zones), result: logged.result, doneAt: logged.to, now: now)
        }
    }

    /// Whether ending it would keep anything, for a Finish that offers to close without saving when it wouldn't: a set logged,
    /// or a cardio piece done and not rated. `timer` is the Watch's clock.
    public func keepsAnything(_ timer: ItemTimer? = nil) -> Bool {
        items.contains { !$0.loggedSets.isEmpty || CardioDraft.unrated($0, timer: timer) != nil }
    }

    /// Whether everything's done but for saying how a cardio piece went, so ending now isn't ending early.
    public func isAllDone(_ timer: ItemTimer? = nil) -> Bool {
        items.allSatisfy { $0.isDone || CardioDraft.unrated($0, timer: timer) != nil }
    }

    // MARK: Another machine

    /// Does the session's cardio on another machine: it asks what that machine's own logs say, in the same minutes and
    /// window, and easy where the week is. One already logged or skipped stays as it is, and so does one on that machine.
    mutating func swapConditioning(item index: Int, to exercise: Exercise, environment: SessionEnvironment, now: Date) {
        guard items[index].takesSwap, items[index].exerciseID != exercise.id, let before = items[index].plan.conditioning,
            exercise.conditioning != nil
        else { return }
        var item = items[index]
        let slice = before.target?.slice ?? max(1, before.minutes)
        let piece = CardioProgression.plan(
            for: exercise, slice: slice,
            // A plan with no target doesn't say: its own minutes, from an hour's shortest piece.
            window: before.target?.window ?? min(10, slice)...slice,
            easy: plan.deload || plan.reentry == true,
            logs: environment.cardio[exercise.id] ?? [],
            // Nor does it say the person's distance, and a gym in pounds is the nearest thing to it here.
            distance: before.target?.distance ?? (environment.gym.unit == .lb ? .mile : .km))
        let planned = item.plan.substitutedFor ?? item.exerciseID
        item.plan.substitutedFor = planned == exercise.id ? nil : planned
        item.exerciseID = exercise.id
        item.plan.conditioning = piece
        item.plan.seconds = piece.minutes * 60
        item.putCardioClockAway()
        // A new set, so a clock started for the old machine isn't this one's. The phone and the Watch each make the swap on
        // their own copy, and it's the same set on both. It's made from the set it replaces, so back on a machine it isn't
        // the one from before.
        let replaced = item.sets.first?.id ?? item.id
        item.sets = [
            LiveSet(
                id: UUID(replaced, salt: Self.salt(of: replaced.uuidString + exercise.id)),
                prescription: SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 3, seconds: piece.minutes * 60))
        ]
        items[index] = item
        undo = nil
        updatedAt = now
    }

    /// The same number for the same text everywhere (FNV-1a), where `hashValue` is another in each launch. In 31 bits, as
    /// some Watches' `Int` holds no more.
    private static func salt(of text: String) -> Int {
        let hash = text.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        return Int(hash >> 1)
    }

    // MARK: Putting one right

    /// A piece logged in this session, not skipped, whose exercise has a progression: only the library's have one.
    public func canCorrectConditioning(item index: Int) -> Bool {
        guard items.indices.contains(index), !items[index].skipped, items[index].conditioning != nil else { return false }
        return ExerciseLibrary.byID[items[index].exerciseID]?.conditioning?.progression != nil
    }

    /// Rewrites what was done: minutes, numbers, setting, rating, seconds. What was asked, whether it counts, the heart rate
    /// and the zones stay. The rest, `undo`, `message` and which exercise is in front don't change. A piece that asks for no
    /// numbers (`ConditioningPlan.spec`) takes none here either.
    public mutating func correctConditioning(item index: Int, minutes: Int, result: CardioResult, now: Date = Date()) {
        guard canCorrectConditioning(item: index), var log = items[index].conditioning, let exercise = ExerciseLibrary.byID[log.exerciseID]
        else { return }
        let takesNumbers = items[index].plan.conditioning?.spec(for: exercise) != nil
        log.minutes = minutes
        log.numbers = takesNumbers ? result.numbers : nil
        log.setting = takesNumbers ? result.setting : nil
        log.rating = result.rating
        log.seconds = result.seconds
        items[index].conditioning = log
        for set in items[index].sets.indices { items[index].sets[set].logged?.seconds = minutes * 60 }
        updatedAt = now
    }
}
