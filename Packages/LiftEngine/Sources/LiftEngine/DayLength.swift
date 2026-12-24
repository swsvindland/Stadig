import ExerciseLibrary
import Foundation
import SystemCore

// A session under an hour keeps to its length. `Builder.fitTime` shares a day's time out by block,
// with a flat allowance for warm-ups; here it's timed the way the session will be
// (`SessionPlan.estimatedMinutes`, each lift's warm-ups and all) and comes down until it fits. The
// generator does it for the block, with the weights it can guess at, and the planner again for the
// day, with the weights and rests it has. The hour itself stays soft.

extension SessionLength {
    /// Whether a session this long mustn't be planned past it: under an hour, the time set aside is
    /// usually all there is.
    static func isHardStop(minutes: Int) -> Bool { minutes < hour }
}

extension TrainingBlock {
    /// The most weeks gone through one by one, ten years of them. The scheduler makes blocks of four to eight; a damaged
    /// backup can hold any number, under none or in the billions, and a page that went through those would never be drawn.
    static let mostWeeks = 520
    /// `loadingWeeks` to go through one by one.
    var countedLoadingWeeks: Int { Self.counted(loadingWeeks) }
    /// `weeksTotal` to go through one by one, one at least. A block with an end of its own is as long as its days say: a
    /// far-off trip stretches it past any number here.
    var countedWeeks: Int { endOverride == nil ? max(1, Self.counted(weeksTotal)) : max(1, weeksTotal) }

    static func counted(_ weeks: Int) -> Int { clamp(weeks, 0, mostWeeks) }

    /// The loading week whose sets `date` trains: the first before the block, the last from its deload on.
    func loadingWeek(of date: Day) -> Int {
        switch week(of: date) {
        case .loading(let week): week
        case .before: 0
        case .after, .deload: loadingWeeks - 1
        }
    }
}

/// What comes off a day that runs past its length, what's missed least first.
enum DayTrim {
    /// Two sets at least: a lone set isn't worth walking over to the equipment for.
    static let fewestSets = 2
    /// A main lift's sets before any are extra.
    static let mainSets = 3

    enum Cut: Hashable {
        /// One set fewer, this week.
        case set(UUID)
        /// A strength block's fast sets.
        case fast(UUID)
        /// The lift left out.
        case lift(UUID)

        var id: UUID {
            switch self {
            case .set(let id), .fast(let id), .lift(let id): id
            }
        }
    }

    /// The next thing to go in a week of the block, the latest in the session first: an accessory's
    /// sets past two, a main lift's past three, the fast sets, then an accessory whole (never one in `kept`, the
    /// week's only work for a scored lift, nor one paired with the day's first lift, whose rests it
    /// fills), and only then a main lift's third set. Nil when there's nothing left to give.
    static func next(_ day: PlannedDay, week: Int, kept: Set<UUID>) -> Cut? {
        let main = day.strengthSlots.filter { $0.role == .main }
        let accessories = day.strengthSlots.filter { $0.role != .main }
        let over = { (sets: Int) in { (slot: SlotPlan) in slot.sets(week: week) > sets } }
        if let slot = accessories.last(where: over(fewestSets)) ?? main.last(where: over(mainSets)) { return .set(slot.id) }
        if let slot = main.first(where: { $0.fastSets != nil }) { return .fast(slot.id) }
        if let slot = accessories.last(where: { !kept.contains($0.id) && $0.supersetGroup == nil }) { return .lift(slot.id) }
        return main.last(where: over(fewestSets)).map { .set($0.id) }
    }

    static func applying(_ cut: Cut, to day: PlannedDay, week: Int) -> PlannedDay {
        var day = day
        for b in day.blocks.indices {
            guard let s = day.blocks[b].slots.firstIndex(where: { $0.id == cut.id }) else { continue }
            switch cut {
            case .lift: day.blocks[b].slots.remove(at: s)
            case .fast: day.blocks[b].slots[s].fastSets = nil
            case .set:
                let sets = day.blocks[b].slots[s].sets
                // A slot with one count for the whole block, or none, spelled out so one week can differ.
                var weeks = (0...max(week, sets.count - 1)).map { day.blocks[b].slots[s].sets(week: $0) }
                weeks[week] -= 1
                day.blocks[b].slots[s].sets = weeks
            }
        }
        day.blocks.removeAll { $0.kind == .accessory && $0.slots.isEmpty }
        return day
    }

    /// Why today has less than the block planned, in a sentence for the session's notes.
    static func note(_ cuts: [Cut], day: PlannedDay, minutes: Int, catalog: ExerciseCatalog) -> String? {
        let name = { (id: UUID) in day.slots.first { $0.id == id }.map { catalog.resolve($0.exerciseID).name } }
        let left = cuts.compactMap { if case .lift(let id) = $0 { id } else { nil } }
        var seen = Set<UUID>()
        let fewer = cuts.compactMap { cut in
            if case .set(let id) = cut, !left.contains(id), seen.insert(id).inserted { id } else { nil }
        }
        let parts = [
            fewer.isEmpty ? nil : "fewer sets on \(SessionPlanner.spoken(fewer.compactMap(name)))",
            cuts.contains { if case .fast = $0 { true } else { false } } ? "no fast sets" : nil,
            left.isEmpty ? nil : "no \(SessionPlanner.spoken(left.compactMap(name)))",
        ].compactMap(\.self)
        guard let last = parts.last else { return nil }
        let said = parts.count > 1 ? "\(parts.dropLast().joined(separator: ", ")), and \(last)" : last
        return "To fit your \(minutes) minutes with today's warm-ups and rests: \(said)."
    }

    /// The accessories that are the week's only work for a scored lift, so they lose sets and not
    /// their place: every scored lift is trained each week (`Builder.keepEveryScoredLift`).
    static func kept(in day: PlannedDay, of days: [PlannedDay], catalog: ExerciseCatalog) -> Set<UUID> {
        let category = { (slot: SlotPlan) in catalog.resolve(slot.exerciseID).strength?.category }
        let elsewhere = Set(days.filter { $0.id != day.id }.flatMap(\.strengthSlots).compactMap(category))
        var trained = elsewhere.union(day.strengthSlots.filter { $0.role == .main }.compactMap(category))
        return Set(
            day.strengthSlots.filter { $0.role != .main }.filter { slot in category(slot).map { trained.insert($0).inserted } ?? false }.map(\.id))
    }
}

extension Builder {
    /// The lifts' share of a day as `fitTime` counts it; a superset's lifts share their rests.
    func liftingSeconds(_ slots: [SlotPlan], week: Int = 0) -> Int {
        slots.map { slot in
            let seconds = Self.seconds(for: slot, exercise: input.catalog.resolve(slot.exerciseID), week: week)
            return slot.supersetGroup != nil ? seconds - slot.sets(week: week) * slot.restSeconds / 2 : seconds
        }.reduce(Self.fastSeconds(slots), +)
    }

    /// Every day of the block brought under `minutes`.
    func keepToLength(_ days: inout [PlannedDay], minutes: Int) {
        for d in days.indices {
            days[d] = keptToLength(days[d], minutes: minutes, kept: DayTrim.kept(in: days[d], of: days, catalog: input.catalog))
        }
    }

    /// The day with sets, then lifts, off it until its session fits `minutes`. Whatever can't fit
    /// even at its fewest sets goes first, so an early week doesn't lose sets to a lift that leaves.
    func keptToLength(_ day: PlannedDay, minutes: Int, kept: Set<UUID>) -> PlannedDay {
        guard SessionLength.isHardStop(minutes: minutes) else { return day }
        // Someone More mobile has the mobility block inside the time.
        let inside = input.settings.offersMobility(minutes: minutes, goals: input.profile.goals) ? day.mobilityMinutes : 0
        let length = minutes - inside
        let weeks = 0..<max(1, day.strengthSlots.map(\.sets.count).max() ?? 1)
        var day = day
        for week in weeks {
            var fewest = day
            while sessionMinutes(fewest, week: week) > length, let cut = DayTrim.next(fewest, week: week, kept: kept) {
                fewest = DayTrim.applying(cut, to: fewest, week: week)
                // A set goes from the week that's too long; the rest goes from the block.
                if case .set = cut { continue }
                day = DayTrim.applying(cut, to: day, week: week)
            }
        }
        for week in weeks {
            while sessionMinutes(day, week: week) > length, let cut = DayTrim.next(day, week: week, kept: kept) {
                day = DayTrim.applying(cut, to: day, week: week)
            }
        }
        for b in day.blocks.indices where [.main, .accessory].contains(day.blocks[b].kind) {
            day.blocks[b].minutes = Int((Double(liftingSeconds(day.blocks[b].slots)) / 60).rounded())
        }
        return day
    }

    /// The minutes the day's session will say in a week of the block, before today's weights are known.
    func sessionMinutes(_ day: PlannedDay, week: Int) -> Int {
        SessionPlan.minutes(
            of: day.blocks.filter { !$0.kind.isOptionalExtra }.flatMap { block in block.slots.map { timed($0, in: block.kind, week: week) } })
    }

    /// A slot as the planner would give it, warming up to a likely weight.
    private func timed(_ slot: SlotPlan, in block: SessionBlockKind, week: Int) -> PlannedItem {
        let exercise = input.catalog.resolve(slot.exerciseID)
        let reps = slot.repRange.middle
        var sets = Array(repeating: SetPrescription(kind: .working, loadKg: nil, targetReps: reps, targetRIR: 2), count: slot.sets(week: week))
        if slot.role == .main || slot.role == .accessory, let load = likelyLoad(exercise, reps: reps) {
            let increments = input.gym.increments(for: exercise)
            let warmups = Warmup.sets(
                to: increments.round(load, down: true), reps: reps, targetRIR: 2, exercise: exercise, role: slot.role, increments: increments)
            sets.insert(contentsOf: warmups, at: 0)
        }
        let fast = SetPrescription(kind: .fast, loadKg: nil, targetReps: FastSets.reps, targetRIR: FastSets.reserve)
        sets += Array(repeating: fast, count: slot.fastSets ?? 0)
        return PlannedItem(
            slotID: slot.id, block: block, exerciseID: slot.exerciseID, role: slot.role, sets: sets, repRange: slot.repRange,
            rest: Rest.plan(role: exercise.restRole, reps: reps, seconds: slot.startingRest(exercise), hrGuidance: false),
            seconds: slot.seconds, conditioning: slot.conditioning, supersetGroup: slot.supersetGroup)
    }

    /// The working weight a slot will warm up to: from the lift's score when it has one, else the
    /// guess its first session starts from.
    private func likelyLoad(_ exercise: Exercise, reps: Int) -> Double? {
        if let scored = exercise.strength, let score = input.strength?[scored.category] {
            return OneRepMax.loggedLoad(
                forEffective: OneRepMax.load(e1rm: score.oneRepMaxKg / scored.factor, reps: reps, rir: 2), basis: exercise.loadBasis,
                bodyweightKg: input.strength?.bodyweightKg)
        }
        return StartingLoad.estimate(
            exercise, reps: reps, bodyweightKg: input.strength?.bodyweightKg, sex: input.profile.sex, experience: input.profile.experience)
    }
}
