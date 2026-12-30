import ExerciseLibrary
import Foundation
import SystemCore

/// Everything a new mesocycle is built from.
public struct GeneratorInput: Sendable {
    public var profile: SharedProfile
    public var settings: LiftSettings
    public var gym: Gym
    public var catalog: ExerciseCatalog
    public var kind: BlockKind
    public var start: Day
    public var loadingWeeks: Int
    public var phase: NutritionPhase
    /// Set when the length comes from Stadig Macro's plan (`BlockScheduler.fit`): its reason goes in
    /// the Why?.
    public var fit: PhaseFit?
    public var strength: StrengthProfile?
    public var physique: PhysiqueAnalysis?
    public var agility: AgilityAnalysis?
    public var endurance: EnduranceAnalysis?
    public var fatigue: FatigueAssessment?
    public var injuries: [Injury]
    public var previous: Mesocycle?
    /// A replan's: the focus of the block it rebuilds, kept, so rebuilding a block doesn't move
    /// size and strength on a turn (`Replan`).
    public var keepFocus: BlockFocus?
    /// Exercises stalled long enough to rotate out.
    public var stalled: Set<String>
    public var trust: TrustState

    public init(
        profile: SharedProfile, settings: LiftSettings, gym: Gym, catalog: ExerciseCatalog, kind: BlockKind, start: Day,
        loadingWeeks: Int, phase: NutritionPhase, fit: PhaseFit? = nil, strength: StrengthProfile? = nil, physique: PhysiqueAnalysis? = nil,
        agility: AgilityAnalysis? = nil, endurance: EnduranceAnalysis? = nil, fatigue: FatigueAssessment? = nil,
        injuries: [Injury] = [], previous: Mesocycle? = nil, stalled: Set<String> = [],
        trust: TrustState
    ) {
        self.profile = profile
        self.settings = settings
        self.gym = gym
        self.catalog = catalog
        self.kind = kind
        self.start = start
        self.loadingWeeks = loadingWeeks
        self.phase = phase
        self.fit = fit
        self.strength = strength
        self.physique = physique
        self.agility = agility
        self.endurance = endurance
        self.fatigue = fatigue
        self.injuries = injuries
        self.previous = previous
        self.stalled = stalled
        self.trust = trust
    }
}

/// What a day's slot asks for before an exercise is chosen.
struct SlotRequest {
    var role: SlotRole
    var patterns: [MovementPattern]
    var category: StrengthCategory?
    var muscles: [Muscle]
    var sets: Int
    /// A machine or cable that can be taken to failure: the calibration anchor.
    var anchor = false
}

enum Templates {
    static func main(_ category: StrengthCategory, sets: Int = 3) -> SlotRequest {
        let muscles: [Muscle] =
            switch category {
            case .squat: [.quads, .glutes]
            case .floorPull: [.hamstrings, .glutes, .lowerBack]
            case .horizontalPress: [.chest, .triceps]
            case .inclinePress: [.chest, .frontDelts]
            case .verticalPress: [.frontDelts, .sideDelts, .triceps]
            case .verticalPull: [.lats, .biceps]
            case .horizontalPull: [.upperBack, .lats]
            }
        return SlotRequest(role: .main, patterns: category.patterns, category: category, muscles: muscles, sets: sets)
    }

    static func accessory(_ patterns: [MovementPattern], _ muscles: [Muscle], sets: Int = 3, anchor: Bool = false) -> SlotRequest {
        SlotRequest(role: .accessory, patterns: patterns, muscles: muscles, sets: sets, anchor: anchor)
    }

    static let quadAnchor = accessory([.legPress, .legExtension, .squat], [.quads], anchor: true)
    static let hamCurl = accessory([.legCurl], [.hamstrings], anchor: true)
    // Hamstrings only: counting glutes here picks a trap bar deadlift or pull-through over the RDL.
    // The hip thrust slot covers glutes.
    static let rdl = accessory([.hinge, .hipThrust], [.hamstrings])
    /// Glutes at short length, where the squat trains them long.
    static let hipThrust = accessory([.hipThrust], [.glutes], anchor: true)
    /// The side glutes, which squats, hinges and lunges barely reach.
    static let abduction = accessory([.hipAbduction, .hipThrust], [.glutes], sets: 2, anchor: true)
    static let lunge = accessory([.lunge, .legPress], [.quads, .glutes])
    static let legExtension = accessory([.legExtension], [.quads], sets: 2, anchor: true)
    static let calves = accessory([.calfRaise], [.calves], sets: 2, anchor: true)
    static let abs = accessory([.crunch, .legRaise, .core], [.abs], sets: 2)
    static let pressAnchor = accessory([.horizontalPress, .inclinePress, .chestFly], [.chest], anchor: true)
    static let fly = accessory([.chestFly, .dip], [.chest], sets: 2, anchor: true)
    static let rowAnchor = accessory([.horizontalRow], [.upperBack, .lats], anchor: true)
    static let pulldown = accessory([.verticalPull, .pullover], [.lats], anchor: true)
    static let lateral = accessory([.lateralRaise], [.sideDelts], sets: 3, anchor: true)
    static let rearDelt = accessory([.rearDeltFly, .facePull], [.rearDelts], sets: 2, anchor: true)
    static let curl = accessory([.curl], [.biceps], sets: 2, anchor: true)
    static let triceps = accessory([.tricepsExtension, .dip], [.triceps], sets: 2, anchor: true)
    static let overhead = accessory([.verticalPress], [.frontDelts, .sideDelts])

    static func split(days: Int) -> SplitKind {
        switch days {
        case ...3: .fullBody
        case 4: .upperLower
        case 5: .upperLowerPushPullLegs
        default: .pushPullLegs
        }
    }

    struct DayTemplate {
        var name: String
        var focus: DayFocus
        var requests: [SlotRequest]

        init(_ name: String, _ focus: DayFocus, _ requests: [SlotRequest]) {
            self.name = name
            self.focus = focus
            self.requests = requests
        }
    }

    /// The days of a split, each a name, a focus and its slot requests in order of importance.
    /// Every lower and legs day has direct glute work high enough to survive an hour: a hip
    /// thrust after a squat, abduction after a deadlift, which already loads the glutes heavily.
    static func days(_ split: SplitKind, count: Int) -> [DayTemplate] {
        let upperA = DayTemplate(
            "Upper A", .upper, [main(.horizontalPress), main(.horizontalPull), main(.verticalPress), pulldown, lateral, triceps, curl])
        let lowerA = DayTemplate("Lower A", .lower, [main(.squat), rdl, hipThrust, quadAnchor, hamCurl, calves, abs])
        let upperB = DayTemplate("Upper B", .upper, [main(.inclinePress), main(.verticalPull), rowAnchor, fly, rearDelt, curl, triceps])
        let lowerB = DayTemplate("Lower B", .lower, [main(.floorPull), lunge, hamCurl, abduction, legExtension, calves, abs])
        switch split {
        case .fullBody:
            // Two days carry all seven scored lifts between them.
            if count == 2 {
                return [
                    DayTemplate(
                        "Full body A", .full,
                        [main(.squat), main(.horizontalPress), main(.verticalPull), main(.inclinePress), hamCurl, lateral, curl]),
                    DayTemplate(
                        "Full body B", .full, [main(.floorPull), main(.verticalPress), main(.horizontalPull), quadAnchor, fly, triceps, abs]),
                ]
            }
            let all = [
                DayTemplate("Full body A", .full, [main(.squat), main(.horizontalPress), main(.verticalPull), rdl, lateral, curl, abs]),
                DayTemplate("Full body B", .full, [main(.floorPull), main(.verticalPress), main(.horizontalPull), quadAnchor, fly, triceps, calves]),
                DayTemplate("Full body C", .full, [main(.inclinePress), lunge, pulldown, hamCurl, rowAnchor, rearDelt, abs]),
            ]
            return Array(all.prefix(max(1, count)))
        case .upperLower:
            return [upperA, lowerA, upperB, lowerB]
        case .upperLowerPushPullLegs:
            return [
                upperA, lowerA,
                DayTemplate("Push", .push, [main(.inclinePress), overhead, pressAnchor, lateral, triceps]),
                DayTemplate("Pull", .pull, [main(.verticalPull), main(.horizontalPull), rowAnchor, rearDelt, curl]),
                DayTemplate("Legs", .legs, [main(.floorPull), lunge, hamCurl, abduction, quadAnchor, calves, abs]),
            ]
        case .pushPullLegs:
            return [
                DayTemplate("Push A", .push, [main(.horizontalPress), main(.verticalPress), fly, lateral, triceps]),
                DayTemplate("Pull A", .pull, [main(.horizontalPull), main(.verticalPull), rearDelt, curl, abs]),
                DayTemplate("Legs A", .legs, [main(.squat), rdl, hipThrust, legExtension, hamCurl, calves]),
                DayTemplate("Push B", .push, [main(.inclinePress), overhead, pressAnchor, lateral, triceps]),
                DayTemplate("Pull B", .pull, [main(.verticalPull), rowAnchor, rearDelt, curl, abs]),
                DayTemplate("Legs B", .legs, [main(.floorPull), lunge, hamCurl, abduction, quadAnchor, calves]),
            ]
        }
    }
}

/// Builds mesocycles: the split, the exercises, the volume, the Fatigue Budget's trade-offs and an
/// elastic time budget for every day.
public enum ProgramGenerator {
    public static func generate(_ input: GeneratorInput) -> Mesocycle {
        var builder = Builder(input: input)
        return builder.build()
    }

    /// How many different days a block planned for `schedule` has: one for each day a week, but
    /// six at most, which seven days a week go round.
    public static func dayCount(for schedule: TrainingSchedule) -> Int {
        let days = max(1, schedule.daysPerWeek)
        return min(days, Templates.days(Templates.split(days: days), count: days).count)
    }

    /// The same day fitted to a different amount of time ("I've only got 30 minutes today").
    /// Lifting keeps its exercises in order of importance; cardio's slice follows the time.
    public static func refit(_ day: PlannedDay, minutes: Int, input: GeneratorInput) -> PlannedDay {
        // The day keeps the ranges its block trains, whatever comes into it: `previous` is that block.
        var input = input
        input.keepFocus = input.keepFocus ?? input.previous?.focus
        var builder = Builder(input: input)
        builder.gatherPriorities()
        builder.givesFastSets = input.previous?.strengthEffort == true
        var lifting = day
        lifting.blocks = day.blocks.filter { $0.kind == .main || $0.kind == .accessory }
        lifting.overflow = []
        // A longer day today adds only what a day's share of the recovery budget has room for.
        let budget = builder.weeklyBudget(outside: .zero)
        let cost = lifting.strengthSlots.map { Double($0.sets(week: 0)) * input.catalog.resolve($0.exerciseID).fatigue.systemic }.reduce(0, +)
        let allowance = max(0, budget / Double(max(1, input.profile.schedule.daysPerWeek)) - cost)
        let fitted = builder.fitTime(lifting, minutes: SessionLength.aim(ceiling: minutes), ceiling: minutes, allowance: allowance)
        // Nothing has to keep its place: one day without a lift isn't a week without it.
        let short = builder.keptToLength(fitted, minutes: minutes, kept: [])
        // But some lift stays. The lifts' share of the time is in whole minutes, so a day's only lift can miss it
        // by seconds, and a session with nothing in it can't be done: the program would stand still on it.
        guard minutes > 0, short.strengthSlots.isEmpty, let first = lifting.strengthSlots.first else { return short }
        return builder.keptToLength(builder.adding(first, to: short), minutes: minutes, kept: [first.id])
    }

    /// Cardio's minutes in a session this long: at least the bottom, and the top is its slice of the
    /// time. Fitter, or a lagging aerobic base, raises the slice five minutes. In 35 minutes or less
    /// the session is the lifts alone; past an hour it aims for the hour (`SessionLength`), and
    /// cardio has the hour's slice: the weeks that run longer give the time to sets.
    public static func cardioWindow(minutes: Int, raised: Bool) -> ClosedRange<Int>? {
        guard SessionLength.hasCardio(minutes: minutes) else { return nil }
        let window = SessionLength.aim(ceiling: minutes) <= 55 ? 8...12 : 10...20
        return raised ? window.lowerBound...(window.upperBound + 5) : window
    }
}

struct Builder {
    let input: GeneratorInput
    let emphasis: GoalEmphasis
    /// The new block's, or the one a refitted day belongs to (`ProgramGenerator.refit`).
    let focus: BlockFocus
    let availability: Availability
    var reasons: [String] = []
    var priorities: [TrainingPriority] = []
    var used: [String: Int] = [:]
    /// Weekly recovery budget left after the plan, for sets added to fill spare time.
    var fatigueHeadroom: Double = .infinity
    /// The block's days end their first main lift in fast sets (`FastSets`).
    var givesFastSets = false

    init(input: GeneratorInput) {
        self.input = input
        emphasis = GoalEmphasis.combined(input.profile.goals)
        focus = Self.focus(for: emphasis, kind: input.kind, after: input.previous?.focus, keeping: input.keepFocus)
        availability = input.gym.availability
    }

    /// Goals that lean one way get that focus every block. Goals that want both alternate, a size
    /// block and then a strength block, so each block trains one well and the next builds on it.
    /// The assessment sits in between, so either can start from the weights it finds. A replanned
    /// block keeps the turn of the block it rebuilds.
    static func focus(for emphasis: GoalEmphasis, kind: BlockKind, after previous: BlockFocus?, keeping kept: BlockFocus? = nil) -> BlockFocus {
        if let leaning = leaning(emphasis) { return leaning }
        if kind == .assessment { return .mixed }
        if let kept, kept != .mixed { return kept }
        return previous == .hypertrophy ? .strength : .hypertrophy
    }

    /// The focus goals lean to, if they lean one way.
    static func leaning(_ emphasis: GoalEmphasis) -> BlockFocus? {
        if emphasis.strength > emphasis.hypertrophy + 0.1 { return .strength }
        if emphasis.hypertrophy > emphasis.strength + 0.1 { return .hypertrophy }
        return nil
    }

    // MARK: Priorities

    mutating func gatherPriorities() {
        // The person's own focus comes first, in every block and whatever auto-prioritisation says.
        var list = PhysiqueRegion.allCases.filter(input.settings.focus.contains).map { region in
            TrainingPriority(target: .physique(region), emphasis: 1, reason: "You chose \(region.label.lowercased()) as a focus.", source: .person)
        }
        if input.settings.autoPrioritise, input.kind == .standard {
            list += input.strength?.priorities ?? []
            for gap in input.physique?.gaps.prefix(2) ?? [] where gap.magnitude > 0.15 {
                list.append(
                    TrainingPriority(
                        target: .physique(gap.region), emphasis: min(1, 0.5 + gap.magnitude),
                        reason: "\(gap.finding) \(gap.action)", source: .physique))
            }
        }
        if let limiter = input.agility?.limiter {
            // With mobility after training off, or sessions too short to offer it, no block after the
            // session works on it. A 30-minute day still has its first drill in a main lift's rests.
            let minutes = input.profile.schedule.minutesPerSession
            let reason =
                if !SessionLength.offersMobility(minutes: minutes, goals: input.profile.goals) {
                    SessionLength.hasCardio(minutes: minutes)
                        ? "\(limiter.label) is your weakest mobility test. Sessions of an hour or more end with a few minutes there."
                        : "\(limiter.label) is your weakest mobility test, so a drill for it goes in a main lift's rests."
                } else if input.settings.offersMobility {
                    "\(limiter.label) is your weakest mobility test, so every session ends with a few minutes there."
                } else {
                    "\(limiter.label) is your weakest mobility test. Turn on Mobility after training to work on it after each session."
                }
            list.append(TrainingPriority(target: .mobility(limiter), emphasis: 0.5, reason: reason, source: .agility))
        }
        if let endurance = input.endurance, endurance.engineLagging || endurance.benchmarkLagging {
            // A lagging base raises cardio's slice (`fitTime`); a stalled benchmark only changes its style.
            // A session too short for cardio has neither, so it says where cardio would work on it.
            let reason =
                switch (endurance.benchmarkLagging, endurance.engineLagging) {
                case _ where !SessionLength.hasCardio(minutes: input.profile.schedule.minutesPerSession):
                    endurance.engineLagging
                        ? "Your aerobic base is light. Sessions of 45 minutes or more give cardio time for it."
                        : "Your conditioning benchmark hasn't moved. Sessions of 45 minutes or more give cardio time for it."
                case (true, true):
                    "Your conditioning benchmark hasn't moved and your aerobic base is light, so cardio uses intervals and can run five minutes longer."
                case (true, false): "Your conditioning benchmark hasn't moved, so the post-lift block uses intervals."
                default: "Your aerobic base is light, so cardio can run five minutes longer."
                }
            list.append(TrainingPriority(target: .conditioning, emphasis: 0.5, reason: reason, source: .endurance))
        }
        // Should one source name a target twice, it's one priority, so lists keyed by id never
        // repeat one.
        priorities = list.mergedByID()
    }

    /// −1…+1: how much this slot's work is wanted this block.
    func emphasis(for exercise: Exercise, request: SlotRequest) -> Double {
        var total = 0.0
        for priority in priorities {
            switch priority.target {
            case .category(let c):
                if exercise.strength?.category == c || (request.category == c) || c.patterns.contains(exercise.pattern) { total += priority.emphasis }
            case .region(let r):
                if region(of: exercise) == r { total += priority.emphasis }
            case .physique(let p):
                let share = exercise.muscles.filter { $0.muscle.physiqueRegion == p }.map(\.weight).reduce(0, +)
                if share >= 1 { total += priority.emphasis }
            case .mobility, .conditioning:
                break
            }
        }
        return clamp(total, -1, 1.5)
    }

    func region(of exercise: Exercise) -> StrengthCategory.Region? {
        let primary = exercise.primaryMuscles.first ?? exercise.muscles.first?.muscle
        guard let muscle = primary else { return nil }
        switch muscle.region {
        case .legs: return .lower
        case .push: return .upperPush
        case .pull: return .upperPull
        case .core: return muscle == .lowerBack ? .lower : nil
        }
    }

    // MARK: Choosing exercises

    var strengthCandidates: [Exercise] {
        input.catalog.of(kind: .strength).filter { exercise in
            availability.allows(exercise) && !input.settings.avoid.contains(exercise.id)
                && !input.injuries.contains { $0.excludes(exercise) }
        }
    }

    /// The classic lift for each scored category: the default for a main slot.
    static let canonical: [StrengthCategory: String] = [
        .squat: "barbell-back-squat", .floorPull: "conventional-deadlift", .horizontalPress: "barbell-bench-press",
        .inclinePress: "barbell-incline-bench-press", .verticalPress: "barbell-overhead-press", .verticalPull: "pull-up",
        .horizontalPull: "barbell-row",
    ]

    func score(_ exercise: Exercise, for request: SlotRequest, dayUsed: Set<String>) -> Double? {
        guard request.patterns.contains(exercise.pattern) else { return nil }
        if dayUsed.contains(exercise.id) { return nil }
        var score = 0.0
        if let index = request.patterns.firstIndex(of: exercise.pattern) { score -= Double(index) * 1.2 }
        if let category = request.category {
            // Scored slots want the scored lift: the reference itself first, then close variants.
            if exercise.strength?.category == category { score += 4 } else { score -= 2 }
            if exercise.strength?.factor == 1 { score += 1.5 }
            if Self.canonical[category] == exercise.id { score += 1.5 }
            if exercise.pattern == .hinge, category == .floorPull, exercise.strength == nil { score -= 3 }
        }
        // Calibration anchors want something that can be taken to failure safely; doubly so in
        // the assessment, where machines come first.
        if request.anchor {
            if exercise.safetyTier == .safeToFail { score += input.kind == .assessment ? 2.5 : 1.5 }
            if exercise.equipment.isMachine { score += 1 }
        }
        if input.profile.experience == .novice, request.category == nil, exercise.safetyTier == .safeToFail { score += 0.5 }
        // Stimulus first; then stimulus for the fatigue it costs, on a log scale so cheap isolation
        // doesn't crowd out everything else.
        score += exercise.fatigue.stimulus * 2 + log(max(0.5, exercise.fatigue.sfr)) * 0.6
        let overlap = request.muscles.map { exercise.weight(of: $0) }.reduce(0, +) / Double(max(1, request.muscles.count))
        score += overlap * 2
        // One side at a time doubles the time.
        if exercise.unilateral { score -= 0.8 }
        if exercise.isCompound, exercise.equipment.isFreeWeight { score += 0.3 }
        // Continuity: keep what's working; rotate what stalled.
        if let previous = input.previous?.exerciseIDs, previous.contains(exercise.id) {
            score += input.stalled.contains(exercise.id) ? -5 : 1.5
        } else if input.stalled.contains(exercise.id) {
            score -= 5
        }
        score -= Double(used[exercise.id, default: 0]) * 2.5
        if input.fatigue?.action == .reduceSystemic, request.category == nil { score -= exercise.fatigue.systemic * 4 }
        // Plain names first among equals.
        score -= Double(exercise.name.count) * 0.02
        return score
    }

    mutating func choose(_ request: SlotRequest, dayUsed: Set<String>) -> Exercise? {
        let ranked = strengthCandidates.compactMap { e in score(e, for: request, dayUsed: dayUsed).map { (e, $0) } }
            .sorted { $0.1 > $1.1 }
        guard let best = ranked.first?.0 else { return nil }
        used[best.id, default: 0] += 1
        return best
    }

    // MARK: Volume

    /// Main lifts follow the block's focus: strength ranges, hypertrophy ranges, or in between.
    func repRange(for exercise: Exercise, role: SlotRole) -> RepRange {
        guard role == .main else { return exercise.reps.hypertrophy }
        switch focus {
        case .strength: return exercise.reps.strength
        case .hypertrophy: return exercise.reps.hypertrophy
        case .mixed:
            let lower = max(exercise.reps.strength.lower, min(5, exercise.reps.hypertrophy.lower))
            return RepRange(lower, max(lower + 2, min(exercise.reps.hypertrophy.upper, lower + 3)))
        }
    }

    func rest(for exercise: Exercise, role: SlotRole) -> Int {
        role == .main && focus == .strength ? exercise.rest.strength : exercise.rest.hypertrophy
    }

    func weeklySets(base: Int, emphasis e: Double, role: SlotRole) -> [Int] {
        var sets = Double(base)
        switch input.profile.experience {
        case .novice: break
        case .intermediate: if role == .accessory { sets += 0.3 }
        case .experienced: sets += 0.5
        }
        if input.kind == .standard { sets *= input.phase.effects.volumeTolerance }
        if e > 0.3 { sets += 1 } else if e < -0.3 { sets -= 1 }
        // Two sets at least: one set of a lift is rarely worth walking over to the equipment for.
        let start = max(2, Int(sets.rounded()))
        let weeks = TrainingBlock.counted(input.loadingWeeks)
        // Volume ramps across a standard block for wanted work: a set more from the middle on.
        return (0..<max(1, weeks)).map { week in
            if input.kind == .standard, e > 0, week >= weeks / 2 { return start + 1 }
            return start
        }
    }

    // MARK: Build

    mutating func build() -> Mesocycle {
        gatherPriorities()
        givesFastSets = trainsStrength
        let schedule = input.profile.schedule
        let split = Templates.split(days: schedule.daysPerWeek)
        let templates = Templates.days(split, count: schedule.daysPerWeek)
        // The length set is the longest a session can run: days are fitted to the aim (`SessionLength`),
        // and only the weeks a block builds to run longer.
        let ceiling = input.profile.schedule.minutesPerSession
        let minutes = SessionLength.aim(ceiling: ceiling)

        var days: [PlannedDay] = []
        for template in templates.prefix(max(1, schedule.daysPerWeek)) {
            var dayUsed: Set<String> = []
            var main: [SlotPlan] = []
            var accessory: [SlotPlan] = []
            for request in template.requests {
                guard let exercise = choose(request, dayUsed: dayUsed) else { continue }
                dayUsed.insert(exercise.id)
                let e = emphasis(for: exercise, request: request)
                // Two main lifts a day; a third scored lift is a secondary compound in the
                // accessory block, at hypertrophy reps and rests.
                let role: SlotRole = request.role == .main && main.count >= 2 ? .accessory : request.role
                let slot = SlotPlan(
                    exerciseID: exercise.id, role: role, sets: weeklySets(base: request.sets, emphasis: e, role: request.role),
                    repRange: repRange(for: exercise, role: role), restSeconds: rest(for: exercise, role: role),
                    seconds: exercise.timed ? (exercise.seconds ?? 30) : nil,
                    reason: slotReason(exercise, emphasis: e, request: request))
                if role == .main { main.append(slot) } else { accessory.append(slot) }
            }
            days.append(
                PlannedDay(
                    name: template.name, focus: template.focus,
                    blocks: [
                        SessionBlockPlan(kind: .main, minutes: 0, slots: main),
                        SessionBlockPlan(kind: .accessory, minutes: 0, slots: accessory),
                    ]))
        }
        addPhysiqueVolume(&days)
        applyAsymmetries(&days)
        applyFatigueBudget(&days)
        // Spare time can only add sets the recovery budget has room for, shared across the week.
        let allowance = fatigueHeadroom / Double(max(1, days.count))
        let unfitted = days
        days = days.map { fitTime($0, minutes: minutes, ceiling: ceiling, allowance: allowance) }
        keepEveryScoredLift(&days, unfitted: unfitted, minutes: minutes, ceiling: ceiling, allowance: allowance)
        keepToLength(&days, minutes: ceiling)

        let block = BlockScheduler.aligned(
            TrainingBlock(
                kind: input.kind, start: input.start, loadingWeeks: input.loadingWeeks,
                deloadWeeks: input.kind == .assessment ? 0 : 1))
        return Mesocycle(
            block: block, split: split, days: days, priorities: priorities, rationale: rationale(split: split, days: days),
            minutesPerSession: ceiling, phase: input.phase, focus: focus, strengthEffort: trainsStrength ? true : nil)
    }

    func slotReason(_ exercise: Exercise, emphasis e: Double, request: SlotRequest) -> String? {
        if input.stalled.contains(where: { id in input.catalog[id]?.pattern == exercise.pattern })
            && !(input.previous?.exerciseIDs.contains(exercise.id) ?? true)
        {
            return "Rotated in for a stalled lift with the same movement."
        }
        if e > 0.3, let p = priorities.first(where: { $0.emphasis > 0 && matches($0, exercise, request) }) { return p.reason }
        if e < -0.3 { return "Held at maintenance volume this block." }
        if input.kind == .assessment, request.anchor, exercise.safetyTier == .safeToFail {
            return "A safe exercise to rep out on: it calibrates your ratings."
        }
        return nil
    }

    func matches(_ priority: TrainingPriority, _ exercise: Exercise, _ request: SlotRequest) -> Bool {
        switch priority.target {
        case .category(let c): exercise.strength?.category == c || request.category == c
        case .region(let r): region(of: exercise) == r
        case .physique(let p): exercise.muscles.contains { $0.muscle.physiqueRegion == p && $0.weight >= 1 }
        default: false
        }
    }

    /// Lagging physique areas get cheap, local volume where it fits: lateral raises for shoulders,
    /// arm work for arms, a hip thrust on the lower day that lacks one. It barely touches recovery.
    mutating func addPhysiqueVolume(_ days: inout [PlannedDay]) {
        // Once per region, with the first reason: a focus and a measured gap don't add it twice.
        var seen: Set<PhysiqueRegion> = []
        let wanted = priorities.filter { $0.emphasis > 0 }.compactMap { p -> (PhysiqueRegion, String)? in
            if case .physique(let region) = p.target { return (region, p.reason) }
            return nil
        }.filter { seen.insert($0.0).inserted }
        for (region, reason) in wanted {
            let request: SlotRequest =
                switch region {
                case .shoulders: Templates.lateral
                case .arms: Templates.curl
                case .chest: Templates.fly
                case .back: Templates.rowAnchor
                case .thighs: Templates.hamCurl
                case .calves: Templates.calves
                case .glutes: Templates.hipThrust
                case .core: Templates.abs
                }
            for index in days.indices {
                let day = days[index]
                let fits =
                    switch region {
                    case .shoulders, .arms, .chest, .back: day.focus != .lower && day.focus != .legs
                    default: day.focus != .upper && day.focus != .push && day.focus != .pull
                    }
                guard fits, !day.slots.contains(where: { request.patterns.contains(input.catalog.resolve($0.exerciseID).pattern) }) else { continue }
                let dayUsed = Set(day.slots.map(\.exerciseID))
                guard let exercise = choose(request, dayUsed: dayUsed) else { continue }
                let slot = SlotPlan(
                    exerciseID: exercise.id, role: .accessory, sets: weeklySets(base: 2, emphasis: 0.5, role: .accessory),
                    repRange: exercise.reps.hypertrophy, restSeconds: exercise.rest.hypertrophy, reason: reason)
                if let accessory = days[index].blocks.firstIndex(where: { $0.kind == .accessory }) {
                    days[index].blocks[accessory].slots.insert(slot, at: 0)
                }
                break
            }
        }
    }

    /// A side that measures smaller trains one side at a time, smaller side first so it sets the
    /// reps. On each day the first accessory for that area (one already one-sided, if there is one)
    /// becomes its one-sided version and moves to the front, like any priority, so a short session
    /// keeps it.
    mutating func applyAsymmetries(_ days: inout [PlannedDay]) {
        guard input.settings.autoPrioritise, input.kind == .standard else { return }
        for asymmetry in input.physique?.asymmetries ?? [] {
            var applied = false
            for d in days.indices {
                guard let b = days[d].blocks.firstIndex(where: { $0.kind == .accessory }) else { continue }
                let slots = days[d].blocks[b].slots
                let trains = slots.indices.filter { i in
                    input.catalog.resolve(slots[i].exerciseID).muscles
                        .filter { $0.muscle.physiqueRegion == asymmetry.limb.region }.map(\.weight).reduce(0, +) >= 1
                }
                guard let s = trains.first(where: { input.catalog.resolve(slots[$0].exerciseID).unilateral }) ?? trains.first else { continue }
                var slot = slots[s]
                let current = input.catalog.resolve(slot.exerciseID)
                if !current.unilateral {
                    let dayUsed = Set(days[d].slots.map(\.exerciseID))
                    let request = SlotRequest(
                        role: .accessory, patterns: [current.pattern], muscles: current.primaryMuscles,
                        sets: slot.sets(week: 0))
                    let options = strengthCandidates.filter { $0.unilateral && $0.pattern == current.pattern }
                        .compactMap { e in score(e, for: request, dayUsed: dayUsed).map { (e, $0) } }
                    guard let pick = options.max(by: { $0.1 < $1.1 })?.0 else { continue }
                    slot.exerciseID = pick.id
                    slot.repRange = pick.reps.hypertrophy
                    slot.restSeconds = pick.rest.hypertrophy
                }
                slot.reason = asymmetry.action
                days[d].blocks[b].slots.remove(at: s)
                days[d].blocks[b].slots.insert(slot, at: 0)
                applied = true
            }
            if applied { reasons.append("\(asymmetry.finding) \(asymmetry.action)") }
        }
    }

    /// The week's systemic recovery budget after training outside the gym. Only a standard block
    /// follows the nutrition phase.
    func weeklyBudget(outside: FatigueLoad) -> Double {
        FatigueBudget.weeklySystemicBudget(
            experience: input.profile.experience, daysPerWeek: input.profile.schedule.daysPerWeek,
            phase: input.kind == .standard ? input.phase.effects : NutritionPhase.assumedMaintenance.effects,
            assessment: input.fatigue, outside: outside)
    }

    /// Lifts costing at least this much whole-body fatigue are the ones worth swapping for cheaper work.
    static let costlySystemic = 0.6

    /// Spend the systemic budget on the highest-SFR options, trim before cutting total work, and
    /// fill cheap local volume freely.
    mutating func applyFatigueBudget(_ days: inout [PlannedDay]) {
        let outside = input.profile.recurring.map { recurring -> FatigueLoad in
            let log = ActivityLog(type: recurring.activity, start: Date(), minutes: recurring.minutes, intensity: recurring.intensity)
            return log.fatigue.scaled(Double(recurring.weekdays.count))
        }.reduce(FatigueLoad.zero, +)
        if !input.profile.recurring.isEmpty {
            reasons.append("Planned around \(input.profile.recurring.map(\.summary).joined(separator: "; ")): it spends the same recovery.")
        }
        let budget = weeklyBudget(outside: outside)
        func cost() -> Double {
            days.flatMap(\.strengthSlots).map { Double($0.sets(week: 0)) * input.catalog.resolve($0.exerciseID).fatigue.systemic }.reduce(0, +)
        }

        // Beat up and stalled, or simply over budget: swap the costliest lifts for cheaper ones first.
        let swapFirst = input.fatigue?.action == .reduceSystemic || cost() > budget * 1.1
        if swapFirst {
            var swapped: [String] = []
            // Scored lifts stay unless the person is beat up and stalled; the assessment needs them all.
            let protectScored = input.fatigue?.action != .reduceSystemic || input.kind == .assessment
            let slots = days.enumerated().flatMap { d, day in day.blocks.enumerated().flatMap { b, block in block.slots.indices.map { (d, b, $0) } } }
            // The costliest of the lifts that may be swapped: a protected squat and deadlift at the top
            // mustn't use up the turns of the RDL and rack pull behind them.
            let ranked = slots.filter { d, b, s in
                let exercise = input.catalog.resolve(days[d].blocks[b].slots[s].exerciseID)
                return exercise.fatigue.systemic >= Self.costlySystemic && !(exercise.strength != nil && protectScored)
            }.sorted {
                input.catalog.resolve(days[$0.0].blocks[$0.1].slots[$0.2].exerciseID).fatigue.systemic
                    > input.catalog.resolve(days[$1.0].blocks[$1.1].slots[$1.2].exerciseID).fatigue.systemic
            }
            for (d, b, s) in ranked where swapped.count < 2 {
                let slot = days[d].blocks[b].slots[s]
                let exercise = input.catalog.resolve(slot.exerciseID)
                let dayUsed = Set(days[d].slots.map(\.exerciseID))
                // The cheaper options, ranked the same way slots are chosen: stimulus and the same muscles first.
                let request = SlotRequest(
                    role: .accessory, patterns: MovementPattern.allCases, muscles: exercise.primaryMuscles, sets: slot.sets(week: 0))
                let options = Substitutions.lowerSystemicCost(
                    for: exercise, in: strengthCandidates, availability: availability, injuries: input.injuries
                )
                .prefix(8).filter { !dayUsed.contains($0.id) }
                guard
                    let cheaper = options.max(by: {
                        (score($0, for: request, dayUsed: dayUsed) ?? -99) < (score($1, for: request, dayUsed: dayUsed) ?? -99)
                    })
                else { continue }
                days[d].blocks[b].slots[s].exerciseID = cheaper.id
                days[d].blocks[b].slots[s].repRange = cheaper.reps.hypertrophy
                days[d].blocks[b].slots[s].restSeconds = cheaper.rest.hypertrophy
                days[d].blocks[b].slots[s].reason = "Swapped in for \(exercise.name): same muscles, less whole-body fatigue."
                swapped.append("\(exercise.name) → \(cheaper.name)")
                if cost() <= budget { break }
            }
            if !swapped.isEmpty {
                reasons.append(
                    input.fatigue?.action == .reduceSystemic
                        ? "You've been beat up and stalled, so the costliest lifts are swapped before any work is cut (\(swapped.joined(separator: ", ")))."
                        : "To fit your recovery budget, the costliest lifts are swapped (\(swapped.joined(separator: ", "))).")
            }
        }

        // Still over: trim a set from the costliest accessories, protecting heavy compounds in a cut.
        var trimmed = 0
        while cost() > budget, trimmed < 40 {
            var best: (Int, Int, Int, Double)?
            for d in days.indices {
                for b in days[d].blocks.indices {
                    for s in days[d].blocks[b].slots.indices {
                        let slot = days[d].blocks[b].slots[s]
                        // Two sets at least: a lone set isn't worth walking over to the equipment for.
                        guard slot.sets(week: 0) > 2 else { continue }
                        if slot.role == .main, input.phase.effects.protectCompounds { continue }
                        let c = input.catalog.resolve(slot.exerciseID).fatigue.systemic * (slot.role == .main ? 0.7 : 1)
                        if c > (best?.3 ?? 0) { best = (d, b, s, c) }
                    }
                }
            }
            guard let (d, b, s, _) = best else { break }
            days[d].blocks[b].slots[s].sets = days[d].blocks[b].slots[s].sets.map { max(2, $0 - 1) }
            trimmed += 1
        }
        // Everything at two sets and still over: the costliest accessory goes, rather than lifts at one set.
        var dropped: [String] = []
        while cost() > budget, dropped.count < 6 {
            var best: (Int, Int, Int, Double)?
            for d in days.indices {
                for b in days[d].blocks.indices where days[d].blocks[b].kind == .accessory {
                    for s in days[d].blocks[b].slots.indices {
                        let c = input.catalog.resolve(days[d].blocks[b].slots[s].exerciseID).fatigue.systemic
                        if c > (best?.3 ?? 0) { best = (d, b, s, c) }
                    }
                }
            }
            guard let (d, b, s, _) = best else { break }
            dropped.append(input.catalog.resolve(days[d].blocks[b].slots[s].exerciseID).name)
            days[d].blocks[b].slots.remove(at: s)
        }
        if trimmed > 0 || !dropped.isEmpty {
            reasons.append(
                "Some sets trimmed\(dropped.isEmpty ? "" : " (and \(dropped.joined(separator: ", ")) left out)") to stay within your recovery budget, so sessions can come in under your time."
            )
        }
        fatigueHeadroom = max(0, budget - cost())
    }

    // MARK: Time

    /// A day fitted down to no lift at all, with `lift` in it on its own.
    func adding(_ lift: SlotPlan, to day: PlannedDay) -> PlannedDay {
        var lift = lift
        lift.supersetGroup = nil
        lift.restFiller = nil
        var day = day
        let minutes = Int((Double(liftingSeconds([lift])) / 60).rounded())
        day.blocks = (day.blocks + [SessionBlockPlan(kind: .accessory, minutes: minutes, slots: [lift])]).sorted { $0.kind < $1.kind }
        return day
    }

    struct BlockSpec {
        var kind: SessionBlockKind
        var minimum: Int
        var desired: Int
        var priority: Double
    }

    static func seconds(for slot: SlotPlan, exercise: Exercise, week: Int = 0) -> Int {
        let sets = slot.sets(week: week)
        let work = slot.seconds ?? (slot.repRange.middle * 3 + 15)
        let ramp = slot.role == .main && exercise.isCompound ? 150 : 0
        return sets * (work + slot.restSeconds) + 60 + ramp
    }

    /// Fits a day into the time available: the main lifts, then cardio's slice, then accessories.
    /// Every block has a minimum, a desired length and a priority. Blocks that don't fit become
    /// quests for a free block. The mobility block comes after the time, outside it, except for
    /// someone more mobile, whose time keeps room for it. `keeping` names accessory slots the week
    /// would otherwise go without (`keepEveryScoredLift`). `minutes` is what the day aims for; a
    /// `ceiling` past it is time the weeks a standard block builds to may grow their sets into.
    func fitTime(
        _ day: PlannedDay, minutes: Int, ceiling: Int? = nil, allowance: Double = .infinity, keeping: Set<UUID> = [], partner: PartnerSource = .day
    ) -> PlannedDay {
        var day = day
        let short = minutes <= 35
        // Supersets and a drill in the rests are a short session's, decided again for this length: a
        // day stored at 30 minutes and given an hour today gets its full rests back.
        let unpaired = { (slot: SlotPlan) -> SlotPlan in
            var slot = slot
            slot.supersetGroup = nil
            slot.restFiller = nil
            return slot
        }
        let pair = short ? plannedPair(day) : nil
        var main = (day.blocks.first { $0.kind == .main }?.slots ?? []).map(unpaired)
        var accessory = (day.blocks.first { $0.kind == .accessory }?.slots ?? []).map(unpaired)
        if pair == nil {
            accessory = unpairedAccessories(main) + accessory
            main.removeAll { $0.role != .main }
        }
        main = withFastSets(main, short: short)
        let resolve = { (slot: SlotPlan) in input.catalog.resolve(slot.exerciseID) }
        let mainSeconds = main.map { Self.seconds(for: $0, exercise: resolve($0)) }.reduce(Self.fastSeconds(main), +)
        let accessorySeconds = accessory.map { Self.seconds(for: $0, exercise: resolve($0)) }.reduce(0, +)

        // The mobility block after the session: the weakest area's drills, stretches for the lifts
        // given, and light work after upper-body ones. Each session works its own out as it's planned
        // (`MobilityBlock.slots(for:context:)`), with a test; this is the room for it, and what runs
        // without a history to go by.
        let lowerBody = day.focus.lowerBody
        let limiterTarget = input.agility?.limiter ?? (lowerBody ? .hips : .shoulders)
        let moreMobile = input.profile.goals.contains(.moreMobile)
        // Built whatever the setting says: it's the session plan that leaves it out when mobility is off
        // (`PlannedDay.inSessionOrder(offeringMobility:)`), so turning it back on brings it back mid-block.
        let mobilitySlots = { (lifts: [SlotPlan]) -> [SlotPlan] in
            return MobilityBlock.slots(
                area: limiterTarget, drills: moreMobile ? 3 : 2, lifts: lifts.map(resolve), catalog: input.catalog.all, availability: availability,
                drillReason: input.agility?.limiter.map(MobilityBlock.weakestReason))
        }

        // The ramp-up sets are the warm-up, so the lifts start the session. Cardio's slice comes
        // ahead of accessories, from the bottom of its window up to its top.
        var specs: [BlockSpec] = [
            BlockSpec(kind: .main, minimum: 15, desired: mainSeconds / 60, priority: 10),
            BlockSpec(kind: .accessory, minimum: 8, desired: accessorySeconds / 60, priority: 6 + emphasis.hypertrophy - 0.5),
        ]
        // Fitter, or a lagging aerobic base. A stalled benchmark gets intervals (below), not more minutes.
        let raised = input.profile.goals.contains(.fitter) || input.endurance?.engineLagging == true
        let window = ProgramGenerator.cardioWindow(minutes: minutes, raised: raised)
        if input.settings.includeConditioning, input.kind != .minimumEffective, let window {
            specs.append(BlockSpec(kind: .conditioning, minimum: window.lowerBound, desired: window.upperBound, priority: 9))
        }
        // Someone more mobile has the mobility block's time kept inside the session, sized from the day
        // as planned, before the fit. A session too short for cardio keeps none, and offers none after
        // (`SessionLength`): lifting would lose half its time. Nor does one with mobility off. At about 36 minutes a long block (hips drills on an upper day) can find no room and none
        // is kept either; no length on offer (30, 45, 60, 75 or 90) is that tight.
        let planned = moreMobile && window != nil && input.settings.offersMobility ? mobilitySlots(main + accessory) : []
        if !planned.isEmpty {
            // With the session's test, which the program doesn't store.
            let kept = MobilityBlock.minutes(MobilityBlock.seconds(of: planned) + MobilityBlock.testSeconds)
            specs.append(BlockSpec(kind: .cooldown, minimum: kept, desired: kept, priority: 8.5))
        }

        var allocation: [SessionBlockKind: Int] = [:]
        var remaining = minutes
        for spec in specs.sorted(by: { $0.priority > $1.priority }) where spec.minimum <= remaining && spec.desired > 0 {
            allocation[spec.kind] = spec.minimum
            remaining -= spec.minimum
        }
        for spec in specs.sorted(by: { $0.priority > $1.priority }) where allocation[spec.kind] != nil {
            let extra = min(remaining, max(0, spec.desired - spec.minimum))
            allocation[spec.kind, default: 0] += extra
            remaining -= extra
        }

        // Fit the lifting into its share: two lifts (a superset when they don't compete, unless supersets are off: `shortDay`) in
        // a short session; otherwise the main lifts, then accessories in order while they fit.
        if let pair {
            main = pair
        } else if short {
            (main, accessory) = shortDay(main: main, accessory: accessory, from: partner)
        }
        if short { accessory = withinThreeLifts(accessory, after: main, keeping: keeping) }
        var liftingBudget = ((allocation[.main] ?? 0) + (allocation[.accessory] ?? 0)) * 60
        let seconds = { (slots: [SlotPlan]) in liftingSeconds(slots) }
        let unthinned = main
        var thinning = 0
        while seconds(main) > liftingBudget, thinning < 20 {
            thinning += 1
            if main.first?.fastSets != nil {
                main[0].fastSets = nil
            } else if let i = main.indices.last(where: { main[$0].sets(week: 0) > 2 }) {
                main[i].sets = main[i].sets.map { max(2, $0 - 1) }
            } else if main.count > 1 {
                main.removeLast()
                if main.count == 1 { main[0].supersetGroup = nil }
            } else {
                break
            }
        }
        // A lift the week would otherwise go without keeps its place in the order, ahead of the
        // cheaper accessories after it (a priority put first stays first): at its sets if
        // conditioning's minutes above the bottom of its window make room, else at two sets.
        // Failing that, conditioning leaves the day for a quest and the lift has two sets, so the
        // time it frees gives the main lifts their sets back first.
        var kept: [SlotPlan] = []
        let conditioningFloor = specs.first { $0.kind == .conditioning }?.minimum ?? 0
        for slot in accessory {
            guard keeping.contains(slot.id) else {
                if seconds(main + kept + [slot]) <= liftingBudget { kept.append(slot) }
                continue
            }
            var twoSets = slot
            twoSets.sets = slot.sets.map { min(2, $0) }
            // Whole minutes the lifting would run over its share.
            let over = { (slot: SlotPlan) in max(0, (seconds(main + kept + [slot]) - liftingBudget + 59) / 60) }
            let conditioning = allocation[.conditioning] ?? 0
            if let pick = [slot, twoSets].first(where: { over($0) <= max(0, conditioning - conditioningFloor) }) {
                let borrowed = over(pick)
                if borrowed > 0 { allocation[.conditioning] = conditioning - borrowed }
                liftingBudget += borrowed * 60
                kept.append(pick)
            } else if conditioning > 0, over(twoSets) <= conditioning {
                allocation[.conditioning] = nil
                liftingBudget += conditioning * 60
                kept.append(twoSets)
                // The main lifts get back the sets the shorter share cut, before other accessories.
                for i in main.indices {
                    guard let whole = unthinned.first(where: { $0.id == main[i].id }) else { continue }
                    var restored = main
                    restored[i].sets = whole.sets
                    if seconds(restored + kept) <= liftingBudget { main = restored }
                }
            }
        }
        accessory = kept
        // Time the lifting doesn't use goes to more sets: the main lifts up to four work sets, then
        // accessories up to three, in order of importance, while the session still fits. A plan with
        // a spare quarter of an hour shouldn't stop at two sets. Cardio stays at its slice: what's
        // still left leaves the session short, with room for the mobility block inside it.
        let otherMinutes = allocation.filter { $0.key != .main && $0.key != .accessory }.values.reduce(0, +)
        var spareSeconds = minutes * 60 - otherMinutes * 60 - seconds(main + accessory)
        var growing = true
        var recovery = allowance
        while growing, spareSeconds > 0, !short {
            growing = false
            for (list, cap) in [(0, 4), (1, 3)] {
                var slots = list == 0 ? main : accessory
                for i in slots.indices where slots[i].sets(week: 0) < cap {
                    let cost = Self.seconds(for: slots[i], exercise: resolve(slots[i])) / max(1, slots[i].sets(week: 0))
                    let fatigue = resolve(slots[i]).fatigue.systemic
                    guard cost <= spareSeconds, fatigue <= recovery else { continue }
                    slots[i].sets = slots[i].sets.map { min(cap, $0 + 1) }
                    spareSeconds -= cost
                    recovery -= fatigue
                    growing = true
                    break
                }
                if list == 0 { main = slots } else { accessory = slots }
                if growing { break }
            }
        }
        // The weeks a standard block builds to (its second half, where wanted work already gains a
        // set) may run past the aim to the longest session the person has: more sets on the lifts
        // the day has, never more lifts, while the recovery the aim left over has room. The rest of
        // the block stays near the aim. The day's minutes are its first week's.
        if let ceiling, ceiling > minutes, input.kind == .standard, input.loadingWeeks > 1 {
            let building = input.loadingWeeks / 2
            var spare = (ceiling - otherMinutes) * 60 - liftingSeconds(main + accessory, week: building)
            growing = true
            while growing, spare > 0 {
                growing = false
                for (list, cap) in [(0, 4), (1, 3)] {
                    var slots = list == 0 ? main : accessory
                    for i in slots.indices where slots[i].sets(week: building) < cap {
                        let sets = slots[i].sets(week: building)
                        let cost = Self.seconds(for: slots[i], exercise: resolve(slots[i]), week: building) / max(1, sets)
                        let fatigue = resolve(slots[i]).fatigue.systemic
                        guard cost <= spare, fatigue <= recovery else { continue }
                        slots[i].sets = slots[i].sets.enumerated().map { week, n in week >= building ? min(cap, n + 1) : n }
                        spare -= cost
                        recovery -= fatigue
                        growing = true
                        break
                    }
                    if list == 0 { main = slots } else { accessory = slots }
                    if growing { break }
                }
            }
        }
        allocation[.main] = Int((Double(seconds(main)) / 60).rounded())
        allocation[.accessory] = accessory.isEmpty ? nil : Int((Double(seconds(accessory)) / 60).rounded())

        var blocks: [SessionBlockPlan] = []
        var overflow: [OverflowItem] = []
        // A short session's weakest area gets its first drill in a main lift's rests too.
        let limiterDrills = Drills.mobility(for: limiterTarget, in: input.catalog.all, availability: availability)
        if short, let drill = limiterDrills.first, !main.isEmpty {
            main[0].restFiller = drill.id
        }
        blocks.append(SessionBlockPlan(kind: .main, minutes: allocation[.main] ?? 15, slots: main))
        if !accessory.isEmpty { blocks.append(SessionBlockPlan(kind: .accessory, minutes: allocation[.accessory] ?? 0, slots: accessory)) }

        // A session with no time for cardio is the lifts alone: no quest stands in for it either.
        if input.settings.includeConditioning, input.kind != .minimumEffective, SessionLength.hasCardio(minutes: minutes) {
            let style: ConditioningSpec.Style = input.endurance?.benchmarkLagging == true ? .intervals : .steady
            let options = Drills.conditioning(in: input.catalog.all, availability: availability, style: style)
            if let m = allocation[.conditioning], let pick = options.first {
                let spec = pick.conditioning ?? ConditioningSpec(style: style, zones: style == .steady ? 2...3 : 4...5)
                let plan = ConditioningPlan(
                    minutes: m, zones: spec.zones, style: spec.style, workSeconds: spec.workSeconds, restSeconds: spec.restSeconds)
                let slot = SlotPlan(
                    exerciseID: pick.id, role: .conditioning, sets: [1], repRange: RepRange(1, 1), restSeconds: 0, seconds: m * 60,
                    conditioning: plan, reason: priorities.first { $0.target == .conditioning }?.reason)
                blocks.append(SessionBlockPlan(kind: .conditioning, minutes: m, slots: Self.stableIDs([slot], in: day, block: .conditioning)))
            } else {
                overflow.append(
                    OverflowItem(
                        kind: .conditioning, title: style == .steady ? "20 min easy cardio" : "15 min intervals", minutes: 20, stat: .endurance))
            }
        }
        // Stretches for what the fit kept, within any time kept for the block.
        let mobility = MobilityBlock.fitted(mobilitySlots(main + accessory), reserved: allocation[.cooldown], sizedFrom: planned)
        if !mobility.isEmpty {
            blocks.append(
                SessionBlockPlan(
                    kind: .cooldown, minutes: allocation[.cooldown] ?? MobilityBlock.minutes(of: mobility),
                    slots: Self.stableIDs(mobility, in: day, block: .cooldown)))
        }
        day.blocks = blocks.sorted { $0.kind < $1.kind }
        day.overflow = overflow
        return day
    }

    /// A scored lift the time budget leaves out of the whole week (the third on a day, behind two
    /// main lifts at strength rests, or a second main lift whose place in a short day's pair went to
    /// one that needs no bar) is fitted again on the first day that had it, ahead of the cheaper
    /// accessories that took its place. Plans that train every scored lift don't change, and a refit
    /// for a short day doesn't do this: one day without it isn't a week.
    mutating func keepEveryScoredLift(_ days: inout [PlannedDay], unfitted: [PlannedDay], minutes: Int, ceiling: Int, allowance: Double) {
        let catalog = input.catalog
        let category = { (slot: SlotPlan) in catalog.resolve(slot.exerciseID).strength?.category }
        let accessories = { (day: PlannedDay) in day.blocks.first { $0.kind == .accessory }?.slots ?? [] }
        var trained = Set(days.flatMap(\.strengthSlots).compactMap(category))
        var missing: [Int: Set<UUID>] = [:]
        for lift in StrengthCategory.allCases where !trained.contains(lift) {
            guard
                let d = unfitted.indices.first(where: { accessories(unfitted[$0]).contains { category($0) == lift } })
                    ?? unfitted.indices.first(where: { unfitted[$0].strengthSlots.contains { category($0) == lift } }),
                let slot = accessories(unfitted[d]).first(where: { category($0) == lift })
                    ?? unfitted[d].strengthSlots.first(where: { category($0) == lift })
            else { continue }
            missing[d, default: []].insert(slot.id)
        }
        // Nothing missing, but the week's only lifts don't fit beside the pair the day has: it's fitted again too.
        for d in days.indices where missing[d] == nil && overruns(days[d], of: days, minutes: ceiling) { missing[d] = [] }
        for (d, ids) in missing.sorted(by: { $0.key < $1.key }) {
            // The day's scored lifts that are the week's only one of their kind keep their place too,
            // so making room for one doesn't push out another.
            let elsewhere = Set(days.indices.filter { $0 != d }.flatMap { days[$0].strengthSlots }.compactMap(category))
            let sole = days[d].strengthSlots.filter { $0.role != .main && category($0).map { !elsewhere.contains($0) } ?? false }.map(\.id)
            let keeping = ids.union(sole)
            var day = fitTimeKeeping(
                unfitted[d], minutes: minutes, ceiling: ceiling, allowance: allowance, keeping: keeping,
                partner: partner(for: unfitted[d], minutes: minutes, ceiling: ceiling, allowance: allowance, keeping: keeping))
            let now = elsewhere.union(day.strengthSlots.compactMap(category))
            guard ids.isEmpty ? now.isSuperset(of: trained) : now.isStrictSuperset(of: trained) else { continue }
            trained = now
            var names: [String] = []
            var cut: [String] = []
            for b in day.blocks.indices where day.blocks[b].kind == .accessory {
                for s in day.blocks[b].slots.indices where keeping.contains(day.blocks[b].slots[s].id) {
                    let slot = day.blocks[b].slots[s]
                    let name = catalog.resolve(slot.exerciseID).name
                    let planned = unfitted[d].strengthSlots.first { $0.id == slot.id }?.sets(week: 0) ?? 0
                    if slot.sets(week: 0) < planned {
                        cut.append(name)
                        day.blocks[b].slots[s].reason = "Two sets, so every scored lift is trained each week."
                    } else if ids.contains(slot.id) {
                        day.blocks[b].slots[s].reason = "Kept so every scored lift is trained each week."
                    }
                    if ids.contains(slot.id) { names.append(name) }
                }
            }
            let quest = { (day: PlannedDay) in day.overflow.contains { $0.kind == .conditioning } }
            if quest(day), !quest(days[d]) {
                reasons.append(
                    "\(day.name)'s conditioning is a quest for a free block, to make room for \(names.joined(separator: " and ")): every scored lift is trained each week."
                )
            } else if !cut.isEmpty {
                reasons.append(
                    "\(cut.joined(separator: " and ")) \(cut.count == 1 ? "has" : "have") two sets on \(day.name), so every scored lift is trained each week."
                )
            }
            days[d] = day
        }
    }

    /// The slots fitting adds (warm-up, mobility, conditioning, cool-down) take ids from the day, so
    /// fitting the same day again gives the same ids, as planning it twice does. The salt's high bit
    /// keeps them clear of the ids SessionPlanner derives from the day.
    static func stableIDs(_ slots: [SlotPlan], in day: PlannedDay, block: SessionBlockKind) -> [SlotPlan] {
        let kind = SessionBlockKind.allCases.firstIndex(of: block) ?? 0
        return slots.enumerated().map { index, slot in
            var slot = slot
            slot.id = UUID(day.id, salt: (1 << 40) + kind * 1_000 + index)
            return slot
        }
    }

    // MARK: Why

    /// Why the main lifts use the ranges they do, when the goals want both and the blocks take turns.
    var focusReason: String? {
        guard input.kind != .assessment, Self.leaning(emphasis) == nil else { return nil }
        return switch focus {
        case .strength: "A strength block: the main lifts go heavier for fewer reps. The next block turns to size."
        case .hypertrophy: "A size block: the main lifts use higher reps, for muscle. The next block turns to strength."
        case .mixed: nil
        }
    }

    /// How long the block's sessions run: "about 45 minutes each", or past an hour "about an hour
    /// each, running up to 90 minutes as the block builds".
    var lengthLine: String {
        let ceiling = input.profile.schedule.minutesPerSession
        let aim = SessionLength.aim(ceiling: ceiling)
        guard ceiling > aim else { return "about \(ceiling) minutes each" }
        return input.kind == .standard && input.loadingWeeks > 1
            ? "about an hour each, running up to \(ceiling) minutes as the block builds" : "about an hour each, within your \(ceiling) minutes"
    }

    func rationale(split: SplitKind, days: [PlannedDay]) -> Rationale {
        var list: [String] = []
        let headline: String
        switch input.kind {
        case .assessment:
            headline = "The first \(input.loadingWeeks) weeks find your working weights and how well your ratings match what you can do."
            list.append("Machines and cables come first: they're safer to take to failure, so they calibrate your ratings.")
            list.append("Every scored lift appears each week, so imbalances show up by the end.")
        case .neutral:
            headline = "General strength and size at normal volume while your nutrition phase is decided. It works in any phase."
        case .minimumEffective:
            headline = "The minimum effective dose: short sessions that keep strength and muscle."
        case .standard:
            let lead = priorities.filter { $0.emphasis > 0 && [.person, .strength, .physique].contains($0.source) }
            if let first = lead.first {
                let plural = if case .physique(let p) = first.target { [.shoulders, .arms, .glutes, .thighs, .calves].contains(p) } else { false }
                let weeks = "\(input.loadingWeeks) week\(input.loadingWeeks == 1 ? "" : "s")"
                headline = "\(first.label) \(plural ? "come" : "comes") first this block. \(weeks) of loading, then a deload."
            } else {
                headline = "A balanced \(input.loadingWeeks)-week block across every lift, then a deload."
            }
        }
        list.append("\(split.label), \(days.count) day\(days.count == 1 ? "" : "s") a week, \(lengthLine).")
        if input.kind != .assessment, let fit = input.fit { list.append(fit.reason) }
        if let reason = focusReason { list.append(reason) }
        list += strengthReasons(days)
        for priority in priorities where priority.emphasis != 0 { list.append(priority.reason) }
        // Gaps the waist drives get no extra volume; say why.
        if input.settings.autoPrioritise, input.kind == .standard {
            for reading in input.physique?.proportions ?? [] where reading.cause == .fat {
                list.append([reading.finding, reading.action].compactMap { $0 }.joined(separator: " "))
            }
        }
        if input.kind == .standard {
            switch input.phase.kind.energy {
            case .deficit:
                // A block fitted to Stadig Macro's phase has the length that says, not a cut's.
                let shorter = input.fit == nil ? " the block is shorter," : ""
                list.append(
                    "You're in a \(input.phase.kind.label.lowercased()), so\(shorter) heavy compounds are protected, and a stall on its own isn't a problem."
                )
            case .surplus: list.append("You're in a \(input.phase.kind.label.lowercased()), so volume and progression targets run a little higher.")
            case .maintenance: break
            }
            if input.phase.source != .macroTrack {
                list.append(
                    "Phase: \(input.phase.source == .selfReported ? "your answer (\(input.phase.kind.label.lowercased()))" : "not known, so maintenance is assumed"). Stadig Macro would make this more precise."
                )
            }
        }
        for injury in input.injuries { list.append("\(injury.summary): exercises that load it are swapped out; everything else keeps progressing.") }
        list += reasons
        let scored = input.strength?.categories.count ?? 0
        let confidence: String? =
            switch input.kind {
            case .assessment: nil
            default: scored < 4 ? "Early read: \(scored) of 7 lifts scored so far, so this block stays conservative." : nil
            }
        return Rationale(headline: headline, reasons: list, confidence: confidence)
    }
}
