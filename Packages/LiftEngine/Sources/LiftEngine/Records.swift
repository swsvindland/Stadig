import ExerciseLibrary
import Foundation
import SystemCore

// Stadig Lift's own records. Each is stored whole (one payload per record) and synced; derived
// things like trust, scores and fatigue are recomputed from them rather than stored, so two
// devices can never disagree about them.

/// Stadig Lift's settings. Shared setup answers live in ``SharedProfile``; these are the app's own.
public struct LiftSettings: Codable, Hashable, Sendable, Identifiable {
    /// One settings record per person, under one id on every device, so two devices that each set
    /// up the app converge on the newest rather than keeping two. Settings saved before it have an
    /// id of their own until they're saved under this one.
    public static let singletonID = UUID(uuidString: "00000000-0000-0000-0000-00000000F17E")!

    public var id: UUID
    public var gymID: UUID?
    /// The one-tap phase answer, used only when Stadig Macro hasn't published a phase.
    public var selfReportedPhase: SelfReportedPhase?
    /// When that answer last changed: the step aim's usual count is from the weeks before.
    public var selfReportedPhaseSince: Day?
    /// Strength and physique imbalances set the next block's priorities. Can be switched off.
    public var autoPrioritise: Bool
    /// Areas the person wants brought up, whatever the analysis says: extra volume every block.
    public var focus: Set<PhysiqueRegion>
    /// More than two and a focus stops meaning anything.
    public static let focusLimit = 2
    /// Which proportions the program works toward; nil follows "Standards for".
    public var proportionTargets: ProportionTargets?
    /// Rest can end early on a recovered heart rate (Watch) for accessories.
    public var heartRateGuidedRest: Bool
    public var includeConditioning: Bool
    /// Unused since mobility moved after training (see `mobilityAfterTraining`); kept so older builds
    /// still read the record.
    public var includeCooldown: Bool
    /// Offer a mobility block after the session's time. nil (every record saved before this) reads as on.
    public var mobilityAfterTraining: Bool?
    /// Pair exercises as supersets on short days. nil (every record saved before this) reads as on.
    public var supersetsOnShortDays: Bool?
    /// Plan rest-pause and drop sets in place of an accessory's last two sets. nil reads as on.
    public var setStyles: Bool?
    public var benchmark: EnduranceBenchmark
    /// Exercises the person never wants programmed.
    public var avoid: Set<String>
    /// Whether earlier versions saved to Health, one switch for every device. Each device now has its own
    /// (HealthBridge's `HealthChoice`), and this stands only until it's used there. No longer written.
    public var saveToHealth: Bool
    public var onboardedAt: Date?
    public var assessmentStart: Day?
    public var updatedAt: Date

    public init(
        id: UUID = UUID(), gymID: UUID? = nil, selfReportedPhase: SelfReportedPhase? = nil, autoPrioritise: Bool = true,
        focus: Set<PhysiqueRegion> = [], proportionTargets: ProportionTargets? = nil, heartRateGuidedRest: Bool = true,
        includeConditioning: Bool = true, includeCooldown: Bool = false, benchmark: EnduranceBenchmark = .stairs10min,
        avoid: Set<String> = [], saveToHealth: Bool = true, onboardedAt: Date? = nil, assessmentStart: Day? = nil,
        selfReportedPhaseSince: Day? = nil, mobilityAfterTraining: Bool? = nil,
        supersetsOnShortDays: Bool? = nil, setStyles: Bool? = nil, updatedAt: Date = Date()
    ) {
        self.id = id
        self.gymID = gymID
        self.selfReportedPhase = selfReportedPhase
        self.selfReportedPhaseSince = selfReportedPhaseSince
        self.autoPrioritise = autoPrioritise
        self.focus = focus
        self.proportionTargets = proportionTargets
        self.heartRateGuidedRest = heartRateGuidedRest
        self.includeConditioning = includeConditioning
        self.includeCooldown = includeCooldown
        self.mobilityAfterTraining = mobilityAfterTraining
        self.supersetsOnShortDays = supersetsOnShortDays
        self.setStyles = setStyles
        self.benchmark = benchmark
        self.avoid = avoid
        self.saveToHealth = saveToHealth
        self.onboardedAt = onboardedAt
        self.assessmentStart = assessmentStart
        self.updatedAt = updatedAt
    }

    /// Whether to offer the mobility block after training: on unless the person turned it off.
    public var offersMobility: Bool {
        get { mobilityAfterTraining ?? true }
        set { mobilityAfterTraining = newValue }
    }

    /// Whether short days pair exercises as supersets: on unless the person turned it off.
    public var pairsSupersets: Bool {
        get { supersetsOnShortDays ?? true }
        set { supersetsOnShortDays = newValue }
    }

    /// Whether the plan may finish an accessory with rest-pause or a drop set: on unless turned off.
    public var plansSetStyles: Bool {
        get { setStyles ?? true }
        set { setStyles = newValue }
    }

    /// As saved over `stored`: stamped, and the phase answer's day moved to today when the answer changed.
    public func saved(over stored: LiftSettings, today: Day, now: Date) -> LiftSettings {
        var settings = self
        if settings.selfReportedPhase != stored.selfReportedPhase { settings.selfReportedPhaseSince = today }
        settings.updatedAt = now
        return settings
    }

    /// With an exercise set aside, or allowed back. Nil when that changes nothing. One set aside is never
    /// programmed in a new block, and today's session swaps it out of the block it's in.
    public func settingAside(_ exerciseID: String, _ aside: Bool) -> LiftSettings? {
        var s = self
        if aside { s.avoid.insert(exerciseID) } else { s.avoid.remove(exerciseID) }
        return s.avoid == avoid ? nil : s
    }
}

// MARK: - Programs

public enum SessionBlockKind: String, Codable, Sendable, CaseIterable, Comparable {
    case warmup, limiter, main, accessory, conditioning
    /// The mobility block after training. It keeps the old cool-down's case so saved programs and
    /// older builds still read it; it's optional and outside the session's time.
    case cooldown
    /// Sauna or steam room after training, where the gym has one: optional, outside the session's time.
    case recovery

    public var label: String {
        switch self {
        case .warmup: "Warm-up"
        // Legacy: new plans fold the limiter's drills into the mobility block; old saved items still say this.
        case .limiter: "Mobility drills"
        case .main: "Main lifts"
        case .accessory: "Accessories"
        case .conditioning: "Conditioning"
        case .cooldown: "Mobility"
        case .recovery: "Recovery"
        }
    }

    public var symbol: String {
        switch self {
        case .warmup: "flame"
        case .limiter: "figure.flexibility"
        case .main: "figure.strengthtraining.traditional"
        case .accessory: "dumbbell"
        case .conditioning: "heart.circle"
        case .cooldown: "figure.flexibility"
        case .recovery: "heat.waves"
        }
    }

    /// The block's name for one exercise in it: "Main lift", "Accessory".
    public var singular: String {
        switch self {
        case .main: "Main lift"
        case .accessory: "Accessory"
        default: label
        }
    }

    /// Offered after the session and not part of its time: mobility, and the sauna or steam room.
    public var isOptionalExtra: Bool { self == .cooldown || self == .recovery }

    public static func < (a: SessionBlockKind, b: SessionBlockKind) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

public enum SlotRole: String, Codable, Sendable, CaseIterable {
    case main, accessory, mobility, warmup, conditioning, stretch, recovery
}

public struct ConditioningPlan: Codable, Hashable, Sendable {
    public var minutes: Int
    public var zones: ClosedRange<Int>
    public var style: ConditioningSpec.Style
    public var workSeconds: Int?
    public var restSeconds: Int?
    /// What the piece asks for today, in numbers; nil when there's nothing to go on or the plan is from before.
    public var target: CardioTarget?

    public init(
        minutes: Int, zones: ClosedRange<Int>, style: ConditioningSpec.Style, workSeconds: Int? = nil, restSeconds: Int? = nil,
        target: CardioTarget? = nil
    ) {
        self.minutes = minutes
        self.zones = zones
        self.style = style
        self.workSeconds = workSeconds
        self.restSeconds = restSeconds
        self.target = target
    }
}

extension ConditioningPlan {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Within a day: the sessions count it in seconds, and more is from a damaged backup.
        minutes = clamp(try c.decode(Int.self, forKey: .minutes), 0, 24 * 60)
        zones = try c.decode(ClosedRange<Int>.self, forKey: .zones)
        style = try c.decode(ConditioningSpec.Style.self, forKey: .style)
        // As a set's are: a round is the two together.
        workSeconds = try c.decodeIfPresent(Int.self, forKey: .workSeconds).map { clamp($0, 0, 100_000_000) }
        restSeconds = try c.decodeIfPresent(Int.self, forKey: .restSeconds).map { clamp($0, 0, 100_000_000) }
        // A kind or a unit a later version adds, on a device without it: the piece is for its minutes, and the session opens.
        target = (try? c.decodeIfPresent(CardioTarget.self, forKey: .target)) ?? nil
    }
}

/// One exercise in a planned day.
public struct SlotPlan: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var exerciseID: String
    public var role: SlotRole
    /// Working sets for each loading week.
    public var sets: [Int]
    public var repRange: RepRange
    public var restSeconds: Int
    /// Timed work: seconds per set.
    public var seconds: Int?
    /// Paired with another slot as a superset (short sessions).
    public var supersetGroup: Int?
    /// A mobility drill done in this slot's rests (short sessions fold the limiter in here).
    public var restFiller: String?
    public var conditioning: ConditioningPlan?
    /// Why this slot is here, when it isn't obvious.
    public var reason: String?
    /// Fast sets after the work (`FastSets`): a strength block's day's first main lift. Not counted in
    /// `sets`, which are the hard ones.
    public var fastSets: Int?

    public init(
        id: UUID = UUID(), exerciseID: String, role: SlotRole, sets: [Int], repRange: RepRange, restSeconds: Int,
        seconds: Int? = nil, supersetGroup: Int? = nil, restFiller: String? = nil, conditioning: ConditioningPlan? = nil,
        reason: String? = nil, fastSets: Int? = nil
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.role = role
        self.sets = sets
        self.repRange = repRange
        self.restSeconds = restSeconds
        self.seconds = seconds
        self.supersetGroup = supersetGroup
        self.restFiller = restFiller
        self.conditioning = conditioning
        self.reason = reason
        self.fastSets = fastSets
    }

    public func sets(week: Int) -> Int { sets.isEmpty ? 3 : sets[min(max(0, week), sets.count - 1)] }

    /// Where the rest starts with `exercise` in the slot: a compound's is its own, whichever block the
    /// slot was planned in (a block stored before the rests changed still has the old ones); isolation
    /// work keeps the slot's, which follows the block's focus.
    public func startingRest(_ exercise: Exercise) -> Int {
        exercise.kind == .strength && exercise.restRole != .accessory ? exercise.rest.hypertrophy : restSeconds
    }
}

extension SlotPlan {
    /// As it was written, within a hundred sets and a day of seconds. A plan has each of its sets in it, and a day's time is worked
    /// out from all of them, so what a damaged backup holds past those took all the memory there is, or stopped the app.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        exerciseID = try c.decode(String.self, forKey: .exerciseID)
        role = try c.decode(SlotRole.self, forKey: .role)
        sets = try c.decode([Int].self, forKey: .sets).map { clamp($0, 0, 100) }
        repRange = try c.decode(RepRange.self, forKey: .repRange)
        restSeconds = clamp(try c.decode(Int.self, forKey: .restSeconds), 0, 86_400)
        seconds = try c.decodeIfPresent(Int.self, forKey: .seconds).map { clamp($0, 0, 86_400) }
        supersetGroup = try c.decodeIfPresent(Int.self, forKey: .supersetGroup)
        restFiller = try c.decodeIfPresent(String.self, forKey: .restFiller)
        conditioning = try c.decodeIfPresent(ConditioningPlan.self, forKey: .conditioning)
        reason = try c.decodeIfPresent(String.self, forKey: .reason)
        fastSets = try c.decodeIfPresent(Int.self, forKey: .fastSets).map { clamp($0, 0, 100) }
    }
}

public struct SessionBlockPlan: Codable, Hashable, Sendable, Identifiable {
    public var kind: SessionBlockKind
    public var minutes: Int
    public var slots: [SlotPlan]

    public var id: SessionBlockKind { kind }

    public init(kind: SessionBlockKind, minutes: Int, slots: [SlotPlan]) {
        self.kind = kind
        self.minutes = minutes
        self.slots = slots
    }
}

extension SessionBlockPlan {
    /// As it was written, within a day: a day's blocks are added up, and more is from a damaged backup.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(SessionBlockKind.self, forKey: .kind)
        minutes = clamp(try c.decode(Int.self, forKey: .minutes), 0, 24 * 60)
        slots = try c.decode([SlotPlan].self, forKey: .slots)
    }
}

public enum DayFocus: String, Codable, Sendable, CaseIterable {
    case full, upper, lower, push, pull, legs

    public var lowerBody: Bool { self == .lower || self == .legs }
}

/// Work that didn't fit the session's time, offered as a quest for a free block instead.
public struct OverflowItem: Codable, Hashable, Sendable {
    public var kind: SessionBlockKind
    public var title: String
    public var minutes: Int
    public var stat: StatKind

    public init(kind: SessionBlockKind, title: String, minutes: Int, stat: StatKind) {
        self.kind = kind
        self.title = title
        self.minutes = minutes
        self.stat = stat
    }
}

extension OverflowItem {
    // A block built before cardio was asked for in numbers keeps "20 min Zone 2" in its days until it ends.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(SessionBlockKind.self, forKey: .kind)
        title = try c.decode(String.self, forKey: .title).replacingOccurrences(of: "Zone 2", with: "easy cardio")
        // Within a day, as the day's own blocks are: Android reads it as a 32-bit number.
        minutes = clamp(try c.decode(Int.self, forKey: .minutes), 0, 24 * 60)
        stat = try c.decode(StatKind.self, forKey: .stat)
    }
}

public struct PlannedDay: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var focus: DayFocus
    public var blocks: [SessionBlockPlan]
    public var overflow: [OverflowItem]

    public init(id: UUID = UUID(), name: String, focus: DayFocus, blocks: [SessionBlockPlan], overflow: [OverflowItem] = []) {
        self.id = id
        self.name = name
        self.focus = focus
        self.blocks = blocks
        self.overflow = overflow
    }

    /// The session's time. The mobility block is offered after it, so it isn't counted.
    public var minutes: Int { blocks.filter { $0.kind != .cooldown }.map(\.minutes).reduce(0, +) }
    public var mobilityMinutes: Int { blocks.filter { $0.kind == .cooldown }.map(\.minutes).reduce(0, +) }
    public var slots: [SlotPlan] { blocks.flatMap(\.slots) }
    /// This day as a screen shows it: with supersets off, no lift is paired, whatever the stored plan says.
    public func showingSupersets(_ on: Bool) -> PlannedDay {
        if on { return self }
        var day = self
        for b in day.blocks.indices {
            for s in day.blocks[b].slots.indices { day.blocks[b].slots[s].supersetGroup = nil }
        }
        return day
    }

    public var strengthSlots: [SlotPlan] { blocks.filter { $0.kind == .main || $0.kind == .accessory }.flatMap(\.slots) }

    /// This day in the order a session runs: lifts, cardio, then mobility. Days planned before that
    /// start with a warm-up and a mobility-drills limiter; those go, and the limiter's drills lead
    /// the one mobility block, ahead of the old cool-down's stretches (slot ids kept). Without
    /// `offeringMobility` the mobility block goes too. Everything that shows a stored day shows it
    /// this way, so it says what the session will do.
    public func inSessionOrder(offeringMobility: Bool) -> PlannedDay {
        var day = self
        let drills = blocks.filter { $0.kind == .limiter || $0.kind == .cooldown }
        day.blocks = blocks.filter { $0.kind != .warmup && $0.kind != .limiter && $0.kind != .cooldown }
        if offeringMobility, !drills.isEmpty {
            // Its minutes as the session will give them (`MobilityBlock`), not the old blocks' own estimates.
            let slots = drills.flatMap(\.slots)
            let mobility = SessionBlockPlan(kind: .cooldown, minutes: MobilityBlock.minutes(of: slots), slots: slots)
            // Recovery (sauna) stays last, after the mobility it follows.
            let at = day.blocks.firstIndex { $0.kind == .recovery } ?? day.blocks.endIndex
            day.blocks.insert(mobility, at: at)
        }
        return day
    }
}

public enum SplitKind: String, Codable, Sendable, CaseIterable {
    case fullBody, upperLower, upperLowerPushPullLegs, pushPullLegs

    public var label: String {
        switch self {
        case .fullBody: "Full body"
        case .upperLower: "Upper / lower"
        case .upperLowerPushPullLegs: "Upper / lower / push / pull / legs"
        case .pushPullLegs: "Push / pull / legs"
        }
    }
}

/// The single plan, in plain words, with the detail behind an expandable "Why?".
public struct Rationale: Codable, Hashable, Sendable {
    public var headline: String
    public var reasons: [String]
    /// Said honestly when data is thin.
    public var confidence: String?

    public init(headline: String, reasons: [String] = [], confidence: String? = nil) {
        self.headline = headline
        self.reasons = reasons
        self.confidence = confidence
    }
}

/// What a block's main lifts train for, which sets their rep ranges and rests. Accessories use
/// hypertrophy ranges whatever the focus.
public enum BlockFocus: String, Codable, Sendable, CaseIterable {
    /// Heavier, with fewer reps and longer rests: bench 3–6.
    case strength
    /// More reps: bench 6–10.
    case hypertrophy
    /// In between (bench 5–8): the assessment's, when goals want both, so either focus can start from its weights.
    case mixed
}

/// A mesocycle: a block on the calendar and the days that fill it.
public struct Mesocycle: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var block: TrainingBlock
    public var split: SplitKind
    public var days: [PlannedDay]
    public var priorities: [TrainingPriority]
    public var rationale: Rationale
    public var minutesPerSession: Int
    public var phase: NutritionPhase
    /// Nil for blocks planned before blocks had one; those used the in-between ranges.
    public var focus: BlockFocus?
    /// The main lifts stop further from failure (`Progression.strengthRIR`): a strength block's. Nil for
    /// every other, and for a strength block planned before they did, which finishes the way it started.
    public var strengthEffort: Bool?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(), block: TrainingBlock, split: SplitKind, days: [PlannedDay], priorities: [TrainingPriority],
        rationale: Rationale, minutesPerSession: Int, phase: NutritionPhase, focus: BlockFocus? = nil, strengthEffort: Bool? = nil,
        createdAt: Date = Date(), updatedAt: Date = Date()
    ) {
        self.id = id
        self.block = block
        self.split = split
        self.days = days
        self.priorities = priorities
        self.rationale = rationale
        self.minutesPerSession = minutesPerSession
        self.phase = phase
        self.focus = focus
        self.strengthEffort = strengthEffort
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var exerciseIDs: Set<String> { Set(days.flatMap { $0.strengthSlots.map(\.exerciseID) }) }

    /// One slot of one day swapped for another exercise for the rest of the block, saying why on the slot.
    /// Nil when the day or slot isn't there, or it's the exercise already.
    public func swapping(slot slotID: UUID, day dayID: UUID, to exerciseID: String, catalog: ExerciseCatalog) -> Mesocycle? {
        guard let d = days.firstIndex(where: { $0.id == dayID }) else { return nil }
        var m = self
        for b in m.days[d].blocks.indices {
            guard let s = m.days[d].blocks[b].slots.firstIndex(where: { $0.id == slotID }) else { continue }
            let current = catalog.resolve(m.days[d].blocks[b].slots[s].exerciseID)
            guard current.id != exerciseID else { return nil }
            m.days[d].blocks[b].slots[s].exerciseID = exerciseID
            m.days[d].blocks[b].slots[s].reason = "You swapped this in for \(current.name)."
            return m
        }
        return nil
    }
}

extension Mesocycle {
    /// As it was written, with a session of a day at most: the minutes are counted in seconds, and more is from a damaged backup.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        block = try c.decode(TrainingBlock.self, forKey: .block)
        split = try c.decode(SplitKind.self, forKey: .split)
        days = try c.decode([PlannedDay].self, forKey: .days)
        priorities = try c.decode([TrainingPriority].self, forKey: .priorities)
        rationale = try c.decode(Rationale.self, forKey: .rationale)
        minutesPerSession = clamp(try c.decode(Int.self, forKey: .minutesPerSession), 0, 24 * 60)
        phase = try c.decode(NutritionPhase.self, forKey: .phase)
        focus = try c.decodeIfPresent(BlockFocus.self, forKey: .focus)
        strengthEffort = try c.decodeIfPresent(Bool.self, forKey: .strengthEffort)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }
}

// MARK: - Sessions

public struct ExerciseLog: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var slotID: UUID?
    public var exerciseID: String
    public var sets: [LoggedSet]
    /// Replaced the planned exercise (by the person, or for an injury or the gym).
    public var substitutedFor: String?

    public init(id: UUID = UUID(), slotID: UUID? = nil, exerciseID: String, sets: [LoggedSet] = [], substitutedFor: String? = nil) {
        self.id = id
        self.slotID = slotID
        self.exerciseID = exerciseID
        self.sets = sets
        self.substitutedFor = substitutedFor
    }
}

extension [LoggedSet] {
    /// Each exercise's sets, exercises in the order they first appear and sets in their own order.
    func groupedByExercise() -> [(exerciseID: String, sets: [LoggedSet])] {
        var order: [String] = []
        var sets: [String: [LoggedSet]] = [:]
        for set in self {
            if sets[set.exerciseID] == nil { order.append(set.exerciseID) }
            sets[set.exerciseID, default: []].append(set)
        }
        return order.map { ($0, sets[$0] ?? []) }
    }
}

public struct ConditioningLog: Codable, Hashable, Sendable {
    public var exerciseID: String
    public var minutes: Int
    public var averageHeartRate: Double?
    /// Minutes in each zone 1–5, when a watch recorded heart rate.
    public var zoneMinutes: [Int: Double]
    public var zone: Int
    /// What was done, as confirmed after the piece; nil for a log from before, or one without numbers.
    public var numbers: CardioNumbers?
    /// The incline or easy interval's level it was done at.
    public var setting: Double?
    public var rating: SetRating?
    /// The time it took, when the clock ran or it was corrected.
    public var seconds: Int?
    /// What it asked for, kept so a miss can be told from a held piece.
    public var asked: CardioNumbers?
    /// Whether it counts toward the next target (a baseline or a progress step); nil from before.
    public var counts: Bool?

    public init(
        exerciseID: String, minutes: Int, averageHeartRate: Double? = nil, zoneMinutes: [Int: Double] = [:], zone: Int,
        numbers: CardioNumbers? = nil, setting: Double? = nil, rating: SetRating? = nil, seconds: Int? = nil, asked: CardioNumbers? = nil,
        counts: Bool? = nil
    ) {
        self.numbers = numbers
        self.setting = setting
        self.rating = rating
        self.seconds = seconds
        self.asked = asked
        self.counts = counts
        self.exerciseID = exerciseID
        self.minutes = minutes
        self.averageHeartRate = averageHeartRate
        self.zoneMinutes = zoneMinutes
        self.zone = zone
    }
}

extension ConditioningLog {
    // Kept in a session in progress as well as a finished one (see LiveSession): minutes in each
    // zone decode as none when absent, and so do numbers or a rating a later version says another way.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exerciseID = try c.decode(String.self, forKey: .exerciseID)
        // A month's are added up, and one from a damaged backup mustn't take the sum past what a whole number holds.
        minutes = clamp(try c.decode(Int.self, forKey: .minutes), 0, 1_000_000)
        // Said as a whole number, which one nobody has needn't be: that's as though it was never read.
        averageHeartRate = try c.decodeIfPresent(Double.self, forKey: .averageHeartRate).flatMap { (0...1_000).contains($0) ? $0 : nil }
        zoneMinutes = (try c.decodeIfPresent([Int: Double].self, forKey: .zoneMinutes) ?? [:]).mapValues { clamp($0, 0, 1_000_000) }
        zone = try c.decode(Int.self, forKey: .zone)
        numbers = (try? c.decodeIfPresent(CardioNumbers.self, forKey: .numbers)) ?? nil
        setting = try c.decodeIfPresent(Double.self, forKey: .setting).map(CardioNumbers.held)
        rating = (try? c.decodeIfPresent(SetRating.self, forKey: .rating)) ?? nil
        // As a set's are.
        seconds = try c.decodeIfPresent(Int.self, forKey: .seconds).map { clamp($0, 0, 100_000_000) }
        asked = (try? c.decodeIfPresent(CardioNumbers.self, forKey: .asked)) ?? nil
        counts = try c.decodeIfPresent(Bool.self, forKey: .counts)
    }
}

/// A sauna or steam room after a session: how hot, how long, and how it felt. Rooms vary, so the
/// temperature is what makes one session comparable with the next.
public struct HeatLog: Codable, Hashable, Sendable {
    /// "sauna" or "steam-room".
    public var exerciseID: String
    public var date: Date
    public var minutes: Double
    /// The room's thermometer, when it was read.
    public var temperatureC: Double?
    /// Easy, just right, or too much.
    public var rating: SetRating?
    public var averageHeartRate: Double?
    public var peakHeartRate: Double?

    public init(
        exerciseID: String, date: Date, minutes: Double, temperatureC: Double?, rating: SetRating?,
        averageHeartRate: Double? = nil, peakHeartRate: Double? = nil
    ) {
        self.exerciseID = exerciseID
        self.date = date
        self.minutes = minutes
        self.temperatureC = temperatureC
        self.rating = rating
        self.averageHeartRate = averageHeartRate
        self.peakHeartRate = peakHeartRate
    }
}

extension HeatLog {
    /// As it was written, within what a room and its clock could say. The next session's minutes are worked out from both, two to
    /// the power of the temperature, and what a damaged backup holds made them no number at all. A reading no thermometer gives
    /// is as though it was never read.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exerciseID = try c.decode(String.self, forKey: .exerciseID)
        date = try c.decode(Date.self, forKey: .date)
        minutes = clamp(try c.decode(Double.self, forKey: .minutes), 0, 1_000_000)
        temperatureC = try c.decodeIfPresent(Double.self, forKey: .temperatureC).flatMap { (-1_000...1_000).contains($0) ? $0 : nil }
        rating = try c.decodeIfPresent(SetRating.self, forKey: .rating)
        averageHeartRate = try c.decodeIfPresent(Double.self, forKey: .averageHeartRate).flatMap { (0...1_000).contains($0) ? $0 : nil }
        peakHeartRate = try c.decodeIfPresent(Double.self, forKey: .peakHeartRate).flatMap { (0...1_000).contains($0) ? $0 : nil }
    }
}

/// A finished Stadig Lift session.
public struct SessionRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var title: String
    public var mesocycleID: UUID?
    public var dayID: UUID?
    /// Part of the plan, as opposed to an extra.
    public var planned: Bool
    public var deload: Bool
    public var exercises: [ExerciseLog]
    public var conditioning: [ConditioningLog]
    /// Mobility drills and stretches done, by exercise id.
    public var mobility: [String]
    public var feedback: SessionFeedback?
    public var device: String
    public var averageHeartRate: Double?
    /// The sauna or steam room afterwards (nil in sessions saved before it was kept).
    public var heat: [HeatLog]?
    /// The mobility test taken (nil with none, and in sessions saved before they had one); `tests` reads it.
    public var mobilityTests: MobilityTestResults?
    /// The time zone the session was done in, so its day stays put when the phone travels (nil in
    /// sessions saved before it was kept, which read in the phone's zone).
    public var timeZoneID: String?
    public var updatedAt: Date

    public init(
        id: UUID = UUID(), start: Date, end: Date, title: String, mesocycleID: UUID? = nil, dayID: UUID? = nil, planned: Bool = true,
        deload: Bool = false, exercises: [ExerciseLog] = [], conditioning: [ConditioningLog] = [], mobility: [String] = [],
        feedback: SessionFeedback? = nil, device: String = "iPhone", averageHeartRate: Double? = nil, heat: [HeatLog]? = nil,
        timeZoneID: String? = TimeZone.current.identifier, updatedAt: Date = Date()
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.title = title
        self.mesocycleID = mesocycleID
        self.dayID = dayID
        self.planned = planned
        self.deload = deload
        self.exercises = exercises
        self.conditioning = conditioning
        self.mobility = mobility
        self.feedback = feedback
        self.device = device
        self.averageHeartRate = averageHeartRate
        self.heat = heat
        self.timeZoneID = timeZoneID
        self.updatedAt = updatedAt
    }

    /// The day the session was done, where it was done: a late session stays on its day after a flight.
    public var day: Day { Day(start, timeZone: timeZoneID.flatMap(TimeZone.init(identifier:)) ?? .current) }
    /// A minute at least, and a million at most, nearly two years: a damaged backup can hold a start or an end further off than a
    /// whole number goes, and turning that into one stops the app. Its seconds fit one too, on a 32-bit phone as well.
    public var minutes: Int { Int(clamp(end.timeIntervalSince(start) / 60, 1, 1e6)) }
    public var sets: [LoggedSet] { exercises.flatMap(\.sets) }
    public var workSets: [LoggedSet] { sets.filter { $0.kind.countsAsWork } }
    /// Work sets as they count toward volume: a rest-pause or drop set done with its parts is two.
    public var workSetCount: Int { sets.reduce(0) { $0 + $1.volumeSets } }

    /// Whether there's anything to keep: lifting, conditioning, mobility, a mobility test or heat. A
    /// session ended with none of them is thrown away rather than saved.
    public var hasContent: Bool {
        !exercises.isEmpty || !conditioning.isEmpty || !mobility.isEmpty || !tests.isEmpty || !(heat ?? []).isEmpty
    }
}

/// An outside activity, as Stadig Lift stores it.
public struct ActivityRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var log: ActivityLog
    public var updatedAt: Date

    public init(log: ActivityLog, updatedAt: Date = Date()) {
        id = log.id
        self.log = log
        self.updatedAt = updatedAt
    }
}

public struct MeasurementRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var measurements: BodyMeasurements
    public var updatedAt: Date

    public init(_ measurements: BodyMeasurements, updatedAt: Date = Date()) {
        id = measurements.id
        self.measurements = measurements
        self.updatedAt = updatedAt
    }
}

/// A progress photo, for the person's own comparison. Never analysed for body fat.
public struct ProgressPhoto: Codable, Hashable, Sendable, Identifiable {
    public enum Pose: String, Codable, Sendable, CaseIterable { case front, side, back }

    public var id: UUID
    public var day: Day
    public var pose: Pose
    /// JPEG, already downscaled.
    public var jpeg: Data
    public var updatedAt: Date

    public init(id: UUID = UUID(), day: Day, pose: Pose, jpeg: Data, updatedAt: Date = Date()) {
        self.id = id
        self.day = day
        self.pose = pose
        self.jpeg = jpeg
        self.updatedAt = updatedAt
    }
}

public struct MobilityRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var result: MobilityResult
    public var updatedAt: Date

    public init(_ result: MobilityResult, updatedAt: Date = Date()) {
        id = result.id
        self.result = result
        self.updatedAt = updatedAt
    }
}

public struct BenchmarkRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var result: BenchmarkResult
    public var updatedAt: Date

    public init(_ result: BenchmarkResult, updatedAt: Date = Date()) {
        id = result.id
        self.result = result
        self.updatedAt = updatedAt
    }
}
