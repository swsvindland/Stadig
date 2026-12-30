import Foundation

public enum BlockKind: String, Codable, Sendable, CaseIterable {
    /// The first weeks: find working weights, calibrate trust, establish baseline scores.
    case assessment
    /// General strength and hypertrophy at normal volume, valid in any nutrition phase: used while
    /// the phase is still undecided.
    case neutral
    case standard
    /// Crunch mode's minimum effective dose.
    case minimumEffective

    public var label: String {
        switch self {
        case .assessment: "Assessment"
        case .neutral: "General block"
        case .standard: "Training block"
        case .minimumEffective: "Minimum effective dose"
        }
    }
}

public enum BlockWeek: Hashable, Sendable {
    case before
    /// Zero-based loading week.
    case loading(Int)
    case deload
    case after

    public var isDeload: Bool { self == .deload }
    /// Before the block starts or after it ends.
    public var isOutside: Bool { self == .before || self == .after }
}

/// A mesocycle on the calendar: loading weeks, then a deload. Vacations and early deloads move
/// the deload and the end; the loading plan itself doesn't change.
public struct TrainingBlock: Hashable, Codable, Sendable, Identifiable {
    public var id: UUID
    public var kind: BlockKind
    public var start: Day
    public var loadingWeeks: Int
    public var deloadWeeks: Int
    /// When the deload actually starts, if not after the planned loading weeks.
    public var deloadStart: Day?
    /// When the block actually ends, if not after the planned deload.
    public var endOverride: Day?
    public var deloadReason: String?

    public init(
        id: UUID = UUID(), kind: BlockKind, start: Day, loadingWeeks: Int, deloadWeeks: Int = 1, deloadStart: Day? = nil,
        endOverride: Day? = nil, deloadReason: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.start = start
        self.loadingWeeks = max(1, loadingWeeks)
        self.deloadWeeks = max(0, deloadWeeks)
        self.deloadStart = deloadStart
        self.endOverride = endOverride
        self.deloadReason = deloadReason
    }

    /// As it was written, within a thousand weeks of each: what counts them, or the sets over them, would stop the app on more, which
    /// is from a damaged backup.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decode(BlockKind.self, forKey: .kind)
        start = try c.decode(Day.self, forKey: .start)
        loadingWeeks = clamp(try c.decode(Int.self, forKey: .loadingWeeks), 1, 1_000)
        deloadWeeks = clamp(try c.decode(Int.self, forKey: .deloadWeeks), 0, 1_000)
        deloadStart = try c.decodeIfPresent(Day.self, forKey: .deloadStart)
        endOverride = try c.decodeIfPresent(Day.self, forKey: .endOverride)
        deloadReason = try c.decodeIfPresent(String.self, forKey: .deloadReason)
    }

    /// The most weeks gone through one by one, ten years of them. The scheduler makes blocks of four to eight; one from a damaged
    /// backup can have a thousand, or a day thousands of years off for the deload or the end, and a page that went through
    /// those would never be drawn.
    public static let mostWeeks = 520
    public static func counted(_ weeks: Int) -> Int { clamp(weeks, 0, mostWeeks) }
    /// `loadingWeeks` to go through one by one.
    public var countedLoadingWeeks: Int { Self.counted(loadingWeeks) }

    public var plannedDeloadStart: Day { start.adding(weeks: loadingWeeks) }
    public var effectiveDeloadStart: Day { deloadStart ?? plannedDeloadStart }
    public var end: Day { endOverride ?? effectiveDeloadStart.adding(weeks: deloadWeeks).adding(days: -1) }
    public var range: DayRange { DayRange(start, end) }

    public var deloadRange: DayRange? {
        let s = effectiveDeloadStart
        guard s <= end, deloadWeeks > 0 || deloadStart != nil else { return nil }
        return DayRange(s, end)
    }

    public func week(of day: Day) -> BlockWeek {
        if day < start { return .before }
        if day > end { return .after }
        if day >= effectiveDeloadStart, deloadRange != nil { return .deload }
        return .loading(min(max(1, countedLoadingWeeks) - 1, start.days(until: day) / 7))
    }

    /// The day benchmark tests and check-ins land: the end of the deload, when fresh.
    public var checkInDay: Day? { deloadRange?.end }

    /// One of a block's weeks: the run of days `week(of:)` gives one name.
    public struct Week: Hashable, Sendable {
        public var week: BlockWeek
        public var range: DayRange

        public init(week: BlockWeek, range: DayRange) {
            self.week = week
            self.range = range
        }
    }

    /// The block's weeks in order, each once: the loading weeks, the last with the days the block gained
    /// (`BlockScheduler.aligned`) or cut short by an early deload or a trip, then the deload, one week
    /// however long: what `week(of:)` says of each day, so what's shown is what's trained. A loading week
    /// the block never got to isn't one of them, and a block that ends before it starts has none. Worked
    /// out from the block's dates, never a day at a time, and `mostWeeks` loading weeks at most, the last
    /// with every day that's left: a damaged one could be thousands of years off.
    public var weeks: [Week] {
        guard start <= end else { return [] }
        let deload = deloadRange.map { DayRange(max($0.start, start), $0.end) }
        let lastLoading = deload.map { $0.start.adding(days: -1) } ?? end
        var weeks: [Week] = []
        if start <= lastLoading {
            let count = min(max(1, countedLoadingWeeks), start.days(until: lastLoading) / 7 + 1)
            weeks = (0..<count).map { index in
                let first = start.adding(weeks: index)
                return Week(week: .loading(index), range: DayRange(first, index == count - 1 ? lastLoading : first.adding(days: 6)))
            }
        }
        if let deload { weeks.append(Week(week: .deload, range: deload)) }
        return weeks
    }

    /// Which of `weeks` a day is in, counted from 1: the first before the block, the last after it.
    public func weekNumber(on day: Day) -> Int { max(1, weeks.count { $0.range.start <= day }) }

    public var weeksTotal: Int { weeks.count }
}

/// A block's length from Stadig Macro's plan (`BlockScheduler.fit`), and the phase it's planned for.
public struct PhaseFit: Hashable, Sendable {
    /// Before the one deload week: 3 to 7, so a block is 4 to 8 weeks.
    public var loadingWeeks: Int
    /// The phase the block runs in, whose effects shape it: the one after today's when today's ends
    /// within days of the block's start.
    public var phase: NutritionPhase
    /// How many blocks the rest of the phase is split into, this one the first.
    public var blocks: Int
    /// Why it's this long, for the block's Why?.
    public var reason: String

    public init(loadingWeeks: Int, phase: NutritionPhase, blocks: Int, reason: String) {
        self.loadingWeeks = loadingWeeks
        self.phase = phase
        self.blocks = blocks
        self.reason = reason
    }
}

public enum BlockScheduler {
    public static let defaultLoadingWeeks = 5
    public static let loadingRange = 3...7
    /// Vacations shorter than this don't reshape a block; their days are exempt anyway.
    public static let minimumReflowDays = 4

    /// Loading weeks: 5 by default, shorter in a cut, longer in a bulk and for beginners who
    /// recover quickly.
    public static func loadingWeeks(phase: PhaseEffects, experience: TrainingExperience) -> Int {
        var weeks = defaultLoadingWeeks + phase.blockLengthAdjustment
        if experience == .novice { weeks += 1 }
        return clamp(weeks, loadingRange.lowerBound, loadingRange.upperBound)
    }

    /// Fewer days than this left in Stadig Macro's phase are too few for a block of their own (a block
    /// is four weeks at the least): the block runs on into the next phase and is planned for that one.
    public static let shortestRemainder = 28

    /// A span of Stadig Macro's plan shorter than this, a mini-cut or a diet break, is too short to
    /// change a block that runs through it.
    public static let shortestPhase = 28

    /// The block starting on `start` fitted to Stadig Macro's plan (`NutritionSummary.plan`): it ends
    /// when the phase it runs in does, four weeks at the least, and a phase with longer to run than a
    /// block is split into even blocks of 4 to 8 weeks, each near the usual length for that phase. A
    /// phase with under four weeks left is planned with the one after it. Nil when no phase of Stadig
    /// Macro's runs that day, or the plan ends within four weeks: Stadig Lift chooses.
    public static func fit(start: Day, phases: [NutritionPhase], experience: TrainingExperience) -> PhaseFit? {
        let planned = spans(phases)
        let ends = planned.map(\.end)
        guard var index = planned.indices.first(where: { planned[$0].start <= start && start <= ends[$0] }) else { return nil }
        let first = index
        while start.days(until: ends[index]) + 1 < shortestRemainder {
            guard index + 1 < planned.count else { return nil }
            index += 1
        }
        var lead = ""
        if index > first {
            let left = start.days(until: ends[first]) + 1
            lead =
                "Stadig Macro's \(planned[first].phase.kind.label.lowercased()) ends \(left) day\(left == 1 ? "" : "s") after this block starts, so it's planned for the \(planned[index].phase.kind.label.lowercased()) after it. "
        }
        let phase = planned[index].phase
        let name = phase.kind.label.lowercased()
        let weeks = Int((Double(start.days(until: ends[index]) + 1) / 7).rounded())
        let usual = loadingWeeks(phase: phase.effects, experience: experience) + 1
        let longest = loadingRange.upperBound + 1
        let blocks = min(max(1, Int((Double(weeks) / Double(usual)).rounded()), (weeks + longest - 1) / longest), max(1, weeks / 4))
        let total = (weeks + blocks - 1) / blocks
        let loading = total - 1
        let reason =
            blocks == 1
            ? "This block ends with Stadig Macro's \(name), \(weeks) weeks from its start: \(loading) week\(loading == 1 ? "" : "s") of loading, then the deload."
            : "Stadig Macro's \(name) runs \(weeks) weeks from this block's start, so it's split into \(blocks) blocks of about \(total) weeks, this one first, and the last ends with it."
        return PhaseFit(loadingWeeks: loading, phase: phase, blocks: blocks, reason: lead + reason)
    }

    /// Stadig Macro's own phases with their days, in order. A phase ends where the next begins, if
    /// that's sooner: a review can end one early.
    static func spans(_ phases: [NutritionPhase]) -> [(phase: NutritionPhase, start: Day, end: Day)] {
        let planned = phases.compactMap { phase -> (phase: NutritionPhase, start: Day, end: Day)? in
            guard phase.source == .macroTrack, let start = phase.start, let end = phase.end else { return nil }
            return (phase, start, end)
        }
        .sorted { $0.start < $1.start }
        return planned.indices.map { i in
            var span = planned[i]
            if i + 1 < planned.count { span.end = min(span.end, planned[i + 1].start.adding(days: -1)) }
            return span
        }
    }

    /// Stadig Macro's phase on `day`, by its plan: nil on a day the plan doesn't reach.
    public static func plannedPhase(on day: Day, phases: [NutritionPhase]) -> NutritionPhase? {
        spans(phases).first { $0.start <= day && day <= $0.end }?.phase
    }

    /// Loading left after a phase ends that's too little to rebuild a block for: a phase ending in
    /// the last week of loading or the deload barely changes the block.
    public static let lateChangeDays = 7

    /// The first phase of Stadig Macro's plan that ends partway through `block`, which was planned
    /// before the plan said so: a week or more of loading is still to come after its last day. A
    /// phase ending in the block's first four weeks isn't one, as `fit` plans such a block for the
    /// phase after it (and `Replan.drift` checks a block planned for the wrong phase); nor is one
    /// ending later than `lateChangeDays` before the deload, or one that, or the one after it, runs
    /// under `shortestPhase` days: a mini-cut or a diet break doesn't reshape the block. Nil while
    /// the block still fits the plan.
    public static func phaseChange(in block: TrainingBlock, phases: [NutritionPhase]) -> (phase: NutritionPhase, end: Day)? {
        let joined = block.start.adding(days: shortestRemainder - 1)
        let latest = block.effectiveDeloadStart.adding(days: -lateChangeDays - 1)
        let all = spans(phases)
        let found = all.indices.first { i in
            let span = all[i]
            guard span.end >= joined && span.end <= latest else { return false }
            if span.start.days(until: span.end) + 1 < shortestPhase { return false }
            if i + 1 < all.count, all[i + 1].start.days(until: all[i + 1].end) + 1 < shortestPhase { return false }
            return true
        }
        guard let found else { return nil }
        return (all[found].phase, all[found].end)
    }

    /// The block with its end moved to the nearest Sunday, so the next one starts on a Monday. A
    /// block with a deload keeps its length: the deload becomes the last Monday-to-Sunday week. An
    /// assessment has none, so only its end moves, and the days it gains or loses stay loading.
    public static func aligned(_ block: TrainingBlock) -> TrainingBlock {
        let end = block.end
        guard end.weekday != .sunday else { return block }
        var block = block
        let sunday = end.nearestSunday
        block.endOverride = sunday
        if block.deloadWeeks > 0 || block.deloadStart != nil {
            block.deloadStart = sunday.adding(weeks: -max(1, block.deloadWeeks)).adding(days: 1)
        }
        if block.deloadReason == nil {
            let off = abs(end.days(until: sunday))
            let by = off == 1 ? "a day" : off == 2 ? "two days" : "three days"
            block.deloadReason =
                "This block ends on Sunday, \(monthAndDay(sunday)), \(by) \(sunday > end ? "late" : "early"), so the next starts on a Monday."
        }
        return block
    }

    /// "January 10", read off the day's own components: the same wherever the phone is.
    private static func monthAndDay(_ day: Day) -> String {
        let gmt = TimeZone(identifier: "GMT") ?? .gmt
        // A fixed locale: the note is stored, so every device must write the same words.
        return day.date(timeZone: gmt).formatted(Date.FormatStyle(locale: Locale(identifier: "en_US_POSIX"), timeZone: gmt).month(.wide).day())
    }

    /// Fits a block around vacations. Near the planned deload, the vacation becomes the deload.
    /// Early in the block, the block is cut short, the vacation counts as the deload, and a fresh
    /// block starts afterwards. In the first few days, the block simply starts after it. One that
    /// starts during the deload keeps it and stretches it over the trip.
    public static func reflow(_ block: TrainingBlock, vacations: [DayRange]) -> TrainingBlock {
        var block = block
        for vacation in vacations.sorted(by: { $0.start < $1.start }) where vacation.count >= minimumReflowDays {
            guard vacation.overlaps(block.range) else { continue }
            let loadingDone = block.start.days(until: vacation.start)
            if loadingDone < 5 {
                let shift = block.start.days(until: vacation.end.adding(days: 1))
                block.start = vacation.end.adding(days: 1)
                if let d = block.deloadStart { block.deloadStart = d.adding(days: shift) }
                if let e = block.endOverride { block.endOverride = e.adding(days: shift) }
                block = aligned(block)
                continue
            }
            if vacation.start >= block.effectiveDeloadStart {
                // Already deloading when the trip starts: the deload days stay deload days (moving
                // the start would turn them back into the hardest loading week), and the deload runs
                // on through the trip.
                // It ends on the Sunday the trip's last day falls in, so the next block starts on a Monday.
                if vacation.end.endOfWeek > block.end {
                    block.endOverride = vacation.end.endOfWeek
                    block.deloadReason =
                        "Your vacation starts during the deload, so the deload runs through the trip, to the Sunday so the next block starts on a Monday."
                }
                continue
            }
            block.deloadStart = vacation.start
            block.endOverride = vacation.end.endOfWeek
            let nearDeload = vacation.start >= block.plannedDeloadStart.adding(days: -14)
            block.deloadReason =
                nearDeload
                ? "Your vacation lands near the planned deload, so it becomes the deload, running to the Sunday so the next block starts on a Monday."
                : "Your vacation comes early in the block, so the block ends there and the trip counts as the deload, running to the Sunday. A fresh block starts after, on a Monday."
        }
        return block
    }

    /// Moves the deload to now when the Fatigue Budget says so, after at least two loading weeks.
    public static func deloadEarly(_ block: TrainingBlock, today: Day, fatigue: FatigueAssessment) -> TrainingBlock? {
        guard fatigue.action == .deloadEarly, case .loading(let week) = block.week(of: today), week >= 2 else { return nil }
        var block = block
        block.deloadStart = today
        block.endOverride = today.adding(days: 6).nearestSunday
        block.deloadReason =
            "Signs of accumulated fatigue (\(fatigue.signals.prefix(2).joined(separator: " ").lowercased())), so the deload comes early."
        return block
    }

    /// The system-wide calendar every app aligns to.
    public static func calendar(blocks: [TrainingBlock], today: Day, publishedBy: AppID = .liftTrack) -> SystemCalendar {
        let current = blocks.first { $0.range.contains(today) }
        return SystemCalendar(
            currentBlock: current?.range, deloads: blocks.compactMap(\.deloadRange).filter { $0.end >= today },
            checkIns: blocks.compactMap(\.checkInDay).filter { $0 >= today }, publishedBy: publishedBy)
    }
}
