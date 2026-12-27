import ExerciseLibrary
import Foundation
import SystemCore

// What a short day pairs. Two loaded bars at once are two racks in a busy gym, or the one bar at home
// loaded twice a round, so a pair never asks for them: the first main lift keeps its place and its
// partner comes from what the day already has, so a longer day cut short uses lifts the person has
// weights for, then from the generator's own choice for the second main lift's movement.

extension Builder {
    /// Where the partner of a short day's first main lift may come from, the first choice first. Each
    /// falls back to the ones after it.
    enum PartnerSource: CaseIterable {
        /// One of the day's other lifts.
        case day
        /// The second main lift's movement, without a bar.
        case standIn
        /// Nowhere: one lift after the other.
        case nobody
    }

    /// Whether two lifts tire the same muscles, so neither rests while the other works.
    func competes(_ a: Exercise, _ b: Exercise) -> Bool {
        a.pattern.isLowerBody == b.pattern.isLowerBody && region(of: a) == region(of: b)
    }

    /// Whether `exercise` can fill the rests of `first`: no second bar to load, other muscles, and no
    /// ab work, since the trunk braces every heavy lift.
    func canPartner(_ exercise: Exercise, _ first: Exercise) -> Bool {
        !(first.equipment.needsLoadedBar && exercise.equipment.needsLoadedBar) && region(of: exercise) != nil && !competes(first, exercise)
    }

    /// The lifts of a short day: the first main lift with its partner, and what's left for the time
    /// after them. The second main lift gives its place to a partner that isn't it: it goes first of
    /// what's left, as a secondary compound at hypertrophy reps and rests, like a longer day's third.
    func shortDay(main: [SlotPlan], accessory: [SlotPlan], from source: PartnerSource) -> (main: [SlotPlan], accessory: [SlotPlan]) {
        let main = Array(main.prefix(2))
        let resolve = { (slot: SlotPlan) in input.catalog.resolve(slot.exerciseID) }
        guard main.count == 2, input.settings.pairsSupersets, !competes(resolve(main[0]), resolve(main[1])) else { return (main, accessory) }
        let (first, second) = (main[0], main[1])
        let pair = { (partner: SlotPlan) in
            [first, partner].map { slot in
                var slot = slot
                slot.supersetGroup = 1
                return slot
            }
        }
        if canPartner(resolve(second), resolve(first)) { return (pair(second), accessory) }
        let partners = source == .day ? accessory.filter { canPartner(resolve($0), resolve(first)) } : []
        if var partner = partners.first(where: { resolve($0).isCompound }) ?? partners.first {
            // The rest after the pair is the partner's, and the first lift has had only its partner's set
            // to recover in: a small lift's short rest would cut a deadlift's three minutes.
            partner.restSeconds = max(partner.restSeconds, first.startingRest(resolve(first)) - Self.partnerSeconds)
            var displaced = second
            displaced.role = .accessory
            displaced.repRange = repRange(for: resolve(second), role: .accessory)
            displaced.restSeconds = rest(for: resolve(second), role: .accessory)
            return (pair(partner), [displaced] + accessory.filter { $0.id != partner.id })
        }
        if source != .nobody, let standIn = standIn(for: second, besides: first, dayUsed: Set((main + accessory).map(\.exerciseID))) {
            return (pair(standIn), accessory)
        }
        return (main, accessory)
    }

    /// A short day's accessories with the scored lifts among them that make three with `main`, the ones
    /// in `keeping` first. The week's only work for a scored lift loses sets but never its place
    /// (`DayTrim`), and a fourth one's warm-ups would take a strong lifter past the time.
    func withinThreeLifts(_ accessory: [SlotPlan], after main: [SlotPlan], keeping: Set<UUID>) -> [SlotPlan] {
        let scored = accessory.filter { input.catalog.resolve($0.exerciseID).strength != nil }.map(\.id)
        let ranked = scored.filter(keeping.contains) + scored.filter { !keeping.contains($0) }
        let left = Set(ranked.dropFirst(max(1, 3 - main.count)))
        return accessory.filter { !left.contains($0.id) }
    }

    /// About how long a partner's set takes, the walk over included.
    static let partnerSeconds = 60

    /// Which partner a short day does best with when some of its lifts must keep their place
    /// (`keeping`): the first choice whose day, brought under its length, trains the most of them,
    /// doesn't run over and leaves the first lift its sets, in that order. A fourth lift beside the pair
    /// can cost the first its third set, where a stand-in for the second main lift makes room for it.
    /// A longer day pairs nothing, so it has no choice to make.
    func partner(for day: PlannedDay, minutes: Int, ceiling: Int, allowance: Double, keeping: Set<UUID>) -> PartnerSource {
        guard !SessionLength.hasCardio(minutes: minutes) else { return .day }
        let categories = { (slots: [SlotPlan]) in Set(slots.compactMap { input.catalog.resolve($0.exerciseID).strength?.category }) }
        let wanted = categories(day.strengthSlots.filter { keeping.contains($0.id) })
        let worth = PartnerSource.allCases.map { source in
            let fitted = fitTime(day, minutes: minutes, ceiling: ceiling, allowance: allowance, keeping: keeping, partner: source)
            let trimmed = keptToLength(fitted, minutes: ceiling, kept: keeping)
            let trained = categories(trimmed.strengthSlots).intersection(wanted).count
            let sets = min(trimmed.strengthSlots.first?.sets(week: 0) ?? 0, DayTrim.mainSets)
            return (source: source, worth: trained * 100 + (overruns(trimmed, minutes: ceiling) ? 0 : 10) + sets)
        }
        let best = worth.map(\.worth).max()
        return worth.first { $0.worth == best }?.source ?? .day
    }

    /// Whether a short day still runs past `minutes` once everything that can go has gone, `days` being
    /// the week that says which lifts can't.
    func overruns(_ day: PlannedDay, of days: [PlannedDay], minutes: Int) -> Bool {
        guard !SessionLength.hasCardio(minutes: minutes) else { return false }
        return overruns(keptToLength(day, minutes: minutes, kept: DayTrim.kept(in: day, of: days, catalog: input.catalog)), minutes: minutes)
    }

    private func overruns(_ day: PlannedDay, minutes: Int) -> Bool {
        (0..<max(1, TrainingBlock.counted(input.loadingWeeks))).contains { sessionMinutes(day, week: $0) > minutes }
    }

    /// The generator's own choice for a main lift's movement among the ones that need no bar, in its
    /// place: the same sets, at the ranges and rests a main lift of this block has.
    private func standIn(for slot: SlotPlan, besides first: SlotPlan, dayUsed: Set<String>) -> SlotPlan? {
        let (planned, other) = (input.catalog.resolve(slot.exerciseID), input.catalog.resolve(first.exerciseID))
        let category = planned.strength?.category ?? StrengthCategory.allCases.first { $0.patterns.contains(planned.pattern) }
        let request =
            category.map { Templates.main($0) }
            ?? SlotRequest(role: .main, patterns: [planned.pattern], muscles: planned.primaryMuscles, sets: slot.sets(week: 0))
        let ranked = strengthCandidates.filter { !$0.equipment.needsLoadedBar && canPartner($0, other) }
            .compactMap { exercise in score(exercise, for: request, dayUsed: dayUsed).map { (exercise, $0) } }
        guard let pick = ranked.max(by: { $0.1 < $1.1 })?.0 else { return nil }
        var slot = slot
        slot.exerciseID = pick.id
        slot.repRange = repRange(for: pick, role: .main)
        slot.restSeconds = rest(for: pick, role: .main)
        slot.seconds = pick.timed ? (pick.seconds ?? 30) : nil
        slot.reason = "In for \(planned.name), so the superset needs one bar, not two."
        return slot
    }

    /// An accessory a short day paired with its first lift, back among the accessories with its own rest.
    func unpairedAccessories(_ main: [SlotPlan]) -> [SlotPlan] {
        main.filter { $0.role != .main }.map { slot in
            var slot = slot
            slot.restSeconds = rest(for: input.catalog.resolve(slot.exerciseID), role: .accessory)
            return slot
        }
    }

    /// The pair a short day was planned with. A block already running keeps it when the day is fitted
    /// to even less time.
    func plannedPair(_ day: PlannedDay) -> [SlotPlan]? {
        guard input.settings.pairsSupersets else { return nil }
        let pair = day.strengthSlots.filter { $0.supersetGroup != nil }
        return pair.count > 1 ? pair : nil
    }
}

extension PlannedDay {
    /// The lifts a minimum-dose day keeps: the main block's, and where a short day's first lift was
    /// paired with a small one, the big lift that comes after the pair instead. Nothing is paired at
    /// the minimum dose, so nothing is gained by the small one.
    func bigLifts(catalog: ExerciseCatalog) -> [SlotPlan] {
        let main = mainLifts
        guard let small = main.firstIndex(where: { $0.role != .main && catalog.resolve($0.exerciseID).strength == nil }),
            let big = blocks.filter({ $0.kind == .accessory }).flatMap(\.slots).first(where: { catalog.resolve($0.exerciseID).strength != nil })
        else { return main }
        var lifts = main
        lifts[small] = big
        return lifts
    }

    private var mainLifts: [SlotPlan] { blocks.filter { $0.kind == .main }.flatMap(\.slots) }

    /// What a day without a main lift has in place of one, in the day's order: its accessories. With body
    /// weight alone nothing is an incline press, a vertical pull or a pull from the floor, so a day built
    /// round one has accessories only, and a session that keeps just the main lifts would have nothing in it.
    var inPlaceOfMain: [SlotPlan] { mainLifts.isEmpty ? blocks.filter { $0.kind == .accessory }.flatMap(\.slots) : [] }

    /// How many of them a session keeps, as other days keep one or two main lifts.
    static let mostInPlaceOfMain = 2
}

extension SessionPlanner {
    /// Supersets that stand-ins (today's gym, an injury, a lift set aside) turned into two loaded bars:
    /// done one after the other today. A pair planned with two bars, in a block from before they were
    /// kept apart, stays as it is.
    static func supersetsNeedingTwoBars(_ slots: [ResolvedSlot], catalog: ExerciseCatalog) -> Set<Int> {
        let pairs = Dictionary(grouping: slots.filter { $0.slot.supersetGroup != nil }) { $0.slot.supersetGroup ?? 0 }
        return Set(
            pairs.filter { _, members in
                members.count { $0.exercise.equipment.needsLoadedBar } > 1
                    && members.count { catalog.resolve($0.slot.exerciseID).equipment.needsLoadedBar } < 2
            }.keys)
    }
}
