import ExerciseLibrary
import Foundation
import SystemCore

/// One exercise (or drill, or conditioning piece) in today's session, every set prescribed.
public struct PlannedItem: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var slotID: UUID?
    public var block: SessionBlockKind
    public var exerciseID: String
    public var role: SlotRole
    /// Warm-up sets first (`Warmup`), then the work.
    public var sets: [SetPrescription]
    public var repRange: RepRange
    public var rest: RestPlan
    public var seconds: Int?
    public var conditioning: ConditioningPlan?
    public var supersetGroup: Int?
    public var restFiller: String?
    /// Why the slot exists.
    public var reason: String?
    /// How today's numbers were chosen.
    public var note: String?
    public var mode: ProgressionMode?
    public var substitutedFor: String?
    /// A strength block's main lift, whose early sets are meant to feel easy (`SlotTarget.strength`); nil for the rest.
    public var strength: Bool?

    public init(
        id: UUID = UUID(), slotID: UUID?, block: SessionBlockKind, exerciseID: String, role: SlotRole, sets: [SetPrescription],
        repRange: RepRange, rest: RestPlan, seconds: Int? = nil, conditioning: ConditioningPlan? = nil, supersetGroup: Int? = nil,
        restFiller: String? = nil, reason: String? = nil, note: String? = nil, mode: ProgressionMode? = nil, substitutedFor: String? = nil,
        strength: Bool? = nil
    ) {
        self.id = id
        self.slotID = slotID
        self.block = block
        self.exerciseID = exerciseID
        self.role = role
        self.sets = sets
        self.repRange = repRange
        self.rest = rest
        self.seconds = seconds
        self.conditioning = conditioning
        self.supersetGroup = supersetGroup
        self.restFiller = restFiller
        self.reason = reason
        self.note = note
        self.mode = mode
        self.substitutedFor = substitutedFor
        self.strength = strength
    }

    public var isStrength: Bool { role == .main || role == .accessory }
    public var workSets: [SetPrescription] { sets.filter(\.kind.countsAsWork) }
}

// Saved inside a session in progress and the Watch's copy of today, and read back after an app
// update: anything added since decodes as absent (see LiveSession). A field added to one of these
// needs a line in its decoder.
extension PlannedItem {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        slotID = try c.decodeIfPresent(UUID.self, forKey: .slotID)
        block = try c.decode(SessionBlockKind.self, forKey: .block)
        exerciseID = try c.decode(String.self, forKey: .exerciseID)
        role = try c.decode(SlotRole.self, forKey: .role)
        sets = try c.decodeIfPresent([SetPrescription].self, forKey: .sets) ?? []
        repRange = try c.decode(RepRange.self, forKey: .repRange)
        rest = try c.decode(RestPlan.self, forKey: .rest)
        // Within a day, as the slot it's from is.
        seconds = try c.decodeIfPresent(Int.self, forKey: .seconds).map { clamp($0, 0, 86_400) }
        conditioning = try c.decodeIfPresent(ConditioningPlan.self, forKey: .conditioning)
        supersetGroup = try c.decodeIfPresent(Int.self, forKey: .supersetGroup)
        restFiller = try c.decodeIfPresent(String.self, forKey: .restFiller)
        reason = try c.decodeIfPresent(String.self, forKey: .reason)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        mode = try c.decodeIfPresent(ProgressionMode.self, forKey: .mode)
        substitutedFor = try c.decodeIfPresent(String.self, forKey: .substitutedFor)
        strength = try c.decodeIfPresent(Bool.self, forKey: .strength)
    }
}

/// Today's session, ready to start.
public struct SessionPlan: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var day: Day
    public var title: String
    public var mesocycleID: UUID?
    public var dayID: UUID?
    /// Zero-based loading week, nil in a deload.
    public var week: Int?
    public var deload: Bool
    /// The first week back after time off, when a cardio piece is easy as it is in a deload, whichever machine it's swapped
    /// to. Nil for plans saved before it was kept.
    public var reentry: Bool?
    public var checkIn: Bool
    public var assessment: Bool
    public var minimumEffectiveDose: Bool
    public var items: [PlannedItem]
    public var notes: [String]
    public var quests: [Quest]
    /// The minutes this session was planned to fit, before its optional mobility; nil for plans saved before it was kept.
    public var minutesBudget: Int?

    public init(
        id: UUID = UUID(), day: Day, title: String, mesocycleID: UUID?, dayID: UUID?, week: Int?, deload: Bool, checkIn: Bool,
        assessment: Bool, minimumEffectiveDose: Bool, items: [PlannedItem], notes: [String], quests: [Quest], minutesBudget: Int? = nil,
        reentry: Bool? = nil
    ) {
        self.id = id
        self.day = day
        self.title = title
        self.mesocycleID = mesocycleID
        self.dayID = dayID
        self.week = week
        self.deload = deload
        self.checkIn = checkIn
        self.assessment = assessment
        self.minimumEffectiveDose = minimumEffectiveDose
        self.items = items
        self.notes = notes
        self.quests = quests
        self.minutesBudget = minutesBudget
        self.reentry = reentry
    }

    /// A rough length in minutes, without the optional mobility block or sauna or steam room.
    public var estimatedMinutes: Int {
        Self.minutes(of: items.filter { !$0.block.isOptionalExtra })
    }

    /// The mobility block's rough length: what's offered once the session's time is up. The block's one
    /// estimate (`MobilityBlock`), so it's the minutes the Plan shows for the same day.
    public var mobilityMinutes: Int {
        MobilityBlock.minutes(
            items.filter { $0.block == .cooldown }.reduce(0) {
                $0 + MobilityBlock.seconds(sets: $1.sets.count, hold: $1.seconds, reps: $1.repRange.middle)
            })
    }

    /// What the session asks of a slot's own exercise. Nil when another stands in for it: that one's sets and load aren't the lift's.
    public func item(for slot: SlotPlan) -> PlannedItem? { items.first { $0.slotID == slot.id && $0.exerciseID == slot.exerciseID } }

    /// A superset runs as the live session runs it: the walk to the partner after each set it
    /// answers, the full rest after the pair, and one setup for the pair, as `SessionTimeline` counts.
    static func minutes(of items: [PlannedItem]) -> Int {
        var partnered = PlannedItem.partnered(items.map { ($0, $0.sets) })
        var pairsSetUp = Set<Int>()
        var seconds = 0
        for item in items {
            if let c = item.conditioning {
                seconds += c.minutes * 60
                continue
            }
            for set in item.sets {
                var (work, rest) = item.estimatedSeconds(of: set)
                if set.kind.countsAsWork, let left = partnered[item.id], left > 0 {
                    rest = min(rest, PlannedItem.partnerRestSeconds)
                    partnered[item.id] = left - 1
                }
                seconds += work + rest
            }
            let setUp = item.supersetGroup.map { !pairsSetUp.insert($0).inserted } ?? false
            if item.isStrength, !setUp { seconds += PlannedItem.setupSeconds }
        }
        return max(5, Int((Double(seconds) / 60).rounded()))
    }
}

extension SessionPlan {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        day = try c.decode(Day.self, forKey: .day)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        mesocycleID = try c.decodeIfPresent(UUID.self, forKey: .mesocycleID)
        dayID = try c.decodeIfPresent(UUID.self, forKey: .dayID)
        // Said counted from 1, which the most a whole number holds can't be.
        week = try c.decodeIfPresent(Int.self, forKey: .week).map { clamp($0, 0, 10_000) }
        deload = try c.decodeIfPresent(Bool.self, forKey: .deload) ?? false
        reentry = try c.decodeIfPresent(Bool.self, forKey: .reentry)
        checkIn = try c.decodeIfPresent(Bool.self, forKey: .checkIn) ?? false
        assessment = try c.decodeIfPresent(Bool.self, forKey: .assessment) ?? false
        minimumEffectiveDose = try c.decodeIfPresent(Bool.self, forKey: .minimumEffectiveDose) ?? false
        items = try c.decodeIfPresent([PlannedItem].self, forKey: .items) ?? []
        notes = try c.decodeIfPresent([String].self, forKey: .notes) ?? []
        quests = try c.decodeIfPresent([Quest].self, forKey: .quests) ?? []
        minutesBudget = try c.decodeIfPresent(Int.self, forKey: .minutesBudget).map { clamp($0, 0, 24 * 60) }
    }
}

/// What the planner needs to know about the person today.
public struct PlanningContext: Sendable {
    public var catalog: ExerciseCatalog
    public var gym: Gym
    public var profile: SharedProfile
    public var settings: LiftSettings
    public var trust: TrustState
    public var phase: NutritionPhase
    public var life: LifeModeEffects
    /// Every logged set by exercise, oldest first.
    public var history: [String: [LoggedSet]]
    public var bodyweightKg: Double?
    public var enduranceScore: Double?
    /// Planned sessions already done this week, to space rep-outs.
    public var sessionIndexInWeek: Int
    /// Past sauna and steam sessions, for today's time.
    public var heat: [HeatLog] = []
    /// Each cardio piece's logs, oldest first, for what it asks next.
    public var cardio: [String: [ConditioningLog]] = [:]
    /// Steps of sets the week's questions have earned (`VolumeSteps`): a work set more on that many of
    /// the session's lifts, as far as its minutes allow.
    public var volumeSteps = 0
    /// Lifts that have stalled, which get the extra sets first outside a cut.
    public var stalled: Set<String> = []
    /// The rest each lift has learned from how the person does on it (`RestHabits`): what's planned in
    /// place of the one it starts at.
    public var learnedRests: [String: LearnedRest] = [:]
    /// What today's mobility block is picked from; nil keeps the one the program stored.
    public var mobility: MobilityHistory?

    public init(
        catalog: ExerciseCatalog, gym: Gym, profile: SharedProfile, settings: LiftSettings, trust: TrustState, phase: NutritionPhase,
        life: LifeModeEffects, history: [String: [LoggedSet]], bodyweightKg: Double?, enduranceScore: Double?, sessionIndexInWeek: Int
    ) {
        self.catalog = catalog
        self.gym = gym
        self.profile = profile
        self.settings = settings
        self.trust = trust
        self.phase = phase
        self.life = life
        self.history = history
        self.bodyweightKg = bodyweightKg
        self.enduranceScore = enduranceScore
        self.sessionIndexInWeek = sessionIndexInWeek
    }

    /// Thermometers read in Fahrenheit where weights are in pounds, as the apps show them.
    public var fahrenheit: Bool { profile.units.weight == .lb }

    /// What the analysis knows that shapes a session beyond the block: past heat and cardio, the steps of sets
    /// the week's questions earned, the lifts that stalled, the rests the person takes, and where their
    /// mobility stands.
    public mutating func adopt(_ analysis: LiftAnalysis) {
        heat = analysis.heat
        cardio = analysis.cardio
        volumeSteps = analysis.volumeSteps
        // As the next block reads them: a stall that's a programming problem, not a cut's or a beat-up one's.
        stalled = Set(analysis.stalls.filter { $0.reading == .programming }.map(\.exerciseID))
        learnedRests = analysis.learnedRests
        mobility = analysis.mobilityHistory
    }

    /// The gym for today: crunch mode turns the equipment down. The same every time it's asked for
    /// (its id and date come from the person's gym), so the Watch's copy only changes when it does.
    public var todaysGym: Gym {
        guard let access = life.equipment, access != gym.access else { return gym }
        var temporary = Gym.preset(access, unit: gym.unit)
        // Never salted with 0, which would give back the gym's own id.
        temporary.id = UUID(gym.id, salt: (EquipmentAccess.allCases.firstIndex(of: access) ?? 0) + 1)
        temporary.updatedAt = gym.updatedAt
        temporary.name = "\(access.label) (crunch)"
        return temporary
    }
}

public enum SessionPlanner {
    /// `budgetMinutes` is the time this session is meant to fit when it isn't the block's usual (a shorter day).
    /// The sets the week's questions earned (`PlanningContext.volumeSteps`) are added one lift at a
    /// time, best first, and kept only while the session still fits its minutes.
    public static func plan(
        _ day: PlannedDay, of mesocycle: Mesocycle, on date: Day, context: PlanningContext, budgetMinutes: Int? = nil
    ) -> SessionPlan {
        var extra = max(0, context.volumeSteps)
        var plan = plan(day, of: mesocycle, on: date, context: context, budgetMinutes: budgetMinutes, extraSets: extra)
        let budget = budgetMinutes ?? mesocycle.minutesPerSession
        while extra > 0, plan.estimatedMinutes > budget {
            extra -= 1
            plan = Self.plan(day, of: mesocycle, on: date, context: context, budgetMinutes: budgetMinutes, extraSets: extra)
        }
        guard SessionLength.isHardStop(minutes: budget), plan.estimatedMinutes > budget else { return plan }
        let whole = day
        // Fast sets today doesn't have aren't something it can give up.
        var day = plan.items.contains { !$0.fastSets.isEmpty } ? day : day.withoutFastSets()
        var cuts: [DayTrim.Cut] = []
        let week = mesocycle.block.loadingWeek(of: date)
        // A day fitted to less time just today can go without a lift: that isn't a week without it.
        let kept = budget >= mesocycle.minutesPerSession ? DayTrim.kept(in: day, of: mesocycle.days, catalog: context.catalog) : []
        while plan.estimatedMinutes > budget, let cut = DayTrim.next(day, week: week, kept: kept) {
            day = DayTrim.applying(cut, to: day, week: week)
            cuts.append(cut)
            plan = Self.plan(day, of: mesocycle, on: date, context: context, budgetMinutes: budgetMinutes, extraSets: 0)
        }
        if let note = DayTrim.note(cuts, day: whole, minutes: budget, catalog: context.catalog) { plan.notes.append(note) }
        return plan
    }

    private static func plan(
        _ day: PlannedDay, of mesocycle: Mesocycle, on date: Day, context: PlanningContext, budgetMinutes: Int?, extraSets: Int
    ) -> SessionPlan {
        let minutesBudget = budgetMinutes ?? mesocycle.minutesPerSession
        // Days stored before the new order still carry a warm-up and limiter; they run lifts first now.
        // The mobility block and a cardio quest stay only where the session's length has them.
        let day = day.inSessionOrder(minutes: minutesBudget, context: context)
        let block = mesocycle.block
        let blockWeek = block.week(of: date)
        let assessment = block.kind == .assessment
        var deload = blockWeek == .deload
        let checkIn = deload && date.days(until: block.end) <= 2
        let life = context.life
        let med = life.minimumEffectiveDose || block.kind == .minimumEffective
        let light = life.lightOnly
        if light { deload = true }
        let week = block.loadingWeek(of: date)
        let firstWeek = !deload && (blockWeek == .loading(0) || blockWeek == .before)
        let gym = context.todaysGym
        let availability = gym.availability
        let catalog = context.catalog
        let experience = context.profile.experience

        var notes: [String] = []
        // An assessment's own note comes first: its page shows it, and Today's line is the one after it.
        if assessment, blockWeek == .deload {
            notes.append("Assessment week \(block.weekNumber(on: date)): a deload, so the sets are lighter and nowhere near failure.")
        } else if assessment {
            notes.append(
                week < 2
                    ? "Assessment week \(week + 1): for anything new, pick a weight you think you can do for the reps shown, and rate it. The next set adjusts."
                    : "Assessment week \(week + 1): progressive sets to check your ratings and spot imbalances.")
        }
        if blockWeek == .deload && !light {
            // What stays is what this session has: a 30-minute day has neither.
            let stays = [(SessionBlockKind.cooldown, "mobility"), (.conditioning, "easy cardio")].filter { kind, _ in
                day.blocks.contains { $0.kind == kind } && (kind != .conditioning || !med)
            }.map(\.1)
            let staying = stays.isEmpty ? "" : " \(stays.joined(separator: " and ").capitalizedFirst) stay\(stays.count == 1 ? "s" : "")."
            notes.append("Deload: fewer sets, lighter, nowhere near failure.\(staying)")
        }
        if checkIn { notes.append("Check-in: you're fresh, so rep-outs and tests land today.") }
        if med {
            // A day with no main lift has none of the big ones to keep.
            let kept = day.inPlaceOfMain.isEmpty ? "the big lifts" : "the day's first lifts"
            notes.append("Crunch mode: the minimum effective dose. Short, few sets, \(kept) kept.")
        }
        if light { notes.append("Head cold: light work only. Stop if you feel worse.") }
        if life.reentry { notes.append("First week back: easing in.") }
        for injury in life.injuries { notes.append("\(injury.summary): exercises that load it are swapped or skipped.") }
        for ramp in life.injuryRamps {
            notes.append(
                "Ramping \(ramp.injury.parts.map(\.label).joined(separator: ", ").lowercased()) work back in at \(Int(ramp.loadFactor * 100))% of normal load."
            )
        }

        var items: [PlannedItem] = []
        var quests: [Quest] = []
        let droppedConditioning = med && day.blocks.contains { $0.kind == .conditioning }
        let slots = resolveSlots(day, med: med, light: light, availability: availability, context: context, notes: &notes)
        let twoBars = supersetsNeedingTwoBars(slots, catalog: catalog)

        // Rep-outs: where and how many.
        let wantsRepOuts =
            (!deload || checkIn) && !med && !light && !life.reentry
            && FailurePolicy.wantsRepOut(
                trust: context.trust, assessment: assessment, checkIn: checkIn, sessionIndexInWeek: context.sessionIndexInWeek)
        let repOutCap = wantsRepOuts ? FailurePolicy.capPerSession(experience: experience, assessment: assessment || checkIn) : 0
        let repOutSlots = chooseRepOuts(slots, cap: repOutCap, checkIn: checkIn, hasSafeties: gym.hasSafeties, context: context)

        // The sets the week's questions earned: only in a block's loading, never while easing in.
        let deficit = context.phase.kind.energy == .deficit
        let climbs = [BlockKind.standard, .neutral].contains(block.kind) && !deload && !med && !light && !life.reentry
        let extra = Set(
            climbs
                ? VolumeSteps.chosen(
                    slots.map { resolved in
                        // The block's planned sets, which the caps are counted against.
                        VolumeSteps.Candidate(
                            slotID: resolved.slot.id, exerciseID: resolved.exercise.id, role: resolved.slot.role,
                            sets: resolved.slot.sets(week: week))
                    }, steps: extraSets, stalled: context.stalled, deficit: deficit) : [])
        var moreSets: [String] = []
        var shorterRests: [String] = []
        var longerRests: [String] = []

        // Styles go on after the extra sets: a slot's sets as the rule sees them include the one it
        // earned, so a styled set stands for the last two of those.
        let rir: Double = assessment ? (week < 2 ? 3 : 2) : (med ? 2 : Progression.targetRIR(week: week, of: block.loadingWeeks))
        // A strength block's main lifts stop further short, once its weeks are under way and nothing has eased the day.
        let strength = mesocycle.strengthEffort == true && !assessment && !med && !deload && !life.reentry
        let mainRIR = strength ? Progression.strengthRIR(week: week, of: block.loadingWeeks) : rir
        // Fast sets follow the first main lift's, for someone past new to lifting.
        let fastSlot = strength && experience != .novice ? slots.first { $0.slot.role == .main }?.slot.id : nil
        let styles = SetStyles.plan(
            styleCandidates(slots, week: week, med: med, life: life, history: context.history, repOuts: repOutSlots, extra: extra),
            SetStyles.Circumstances(
                targetRIR: rir, experience: experience, settings: context.settings, assessment: assessment, deload: deload, checkIn: checkIn,
                reentry: life.reentry, crunch: med, light: light, repOuts: repOutSlots.count))

        for resolved in slots {
            let slot = resolved.slot
            let exercise = resolved.exercise
            let substitutedFor = resolved.substitutedFor
            switch slot.role {
            case .main, .accessory:
                let sets = workSets(of: slot, week: week, med: med, reentry: life.reentry, extra: extra.contains(slot.id))
                if extra.contains(slot.id) { moreSets.append(exercise.name) }
                let main = slot.role == .main
                let target = SlotTarget(
                    sets: sets, repRange: slot.repRange, targetRIR: main ? mainRIR : rir, deload: deload,
                    repOut: repOutSlots.contains(slot.id), firstWeek: firstWeek, strength: main && strength)
                let progression = ProgressionContext(
                    exercise: exercise, increments: gym.increments(for: exercise), trust: context.trust,
                    phase: context.phase.effects, loadFactor: life.loadFactor(for: exercise) * (life.reentry ? 0.92 : 1),
                    bodyweightKg: context.bodyweightKg, history: context.history[exercise.id] ?? [])
                var prescription = Progression.prescribe(target, progression)
                let increments = gym.increments(for: exercise)
                // Styling changes only the last work sets, so the warm-ups below are the same either way.
                let style = styles[slot.id]
                if let style { prescription.sets = SetStyles.styled(prescription.sets, style: style, increments: increments) }
                var warmups: [SetPrescription] = []
                if let first = prescription.sets.first, first.kind != .findingWeight, let load = first.loadKg {
                    warmups = Warmup.sets(
                        to: load, reps: first.targetReps, targetRIR: first.targetRIR, exercise: exercise, role: slot.role,
                        increments: increments)
                } else if let first = prescription.sets.first, first.kind == .findingWeight,
                    let guess = StartingLoad.estimate(
                        exercise, reps: first.targetReps, bodyweightKg: context.bodyweightKg,
                        sex: context.profile.sex, experience: context.profile.experience)
                {
                    // No working weight yet: the lifts that climb still warm up, toward a guess at it, on the light side.
                    warmups = Warmup.sets(
                        to: increments.round(guess * 0.9, down: true), reps: first.targetReps, targetRIR: first.targetRIR,
                        exercise: exercise, role: slot.role, increments: increments, findingWeight: true)
                }
                // Not on a lift an injury touches, however lightly, nor in a superset.
                let sound = life.loadFactor(for: exercise) >= 1 && !life.injuries.contains { $0.affects(exercise) }
                let fast =
                    slot.id == fastSlot && slot.supersetGroup == nil && sound
                    ? FastSets.sets(
                        slot.fastSets ?? 0, after: prescription, exercise: exercise, increments: increments, bodyweightKg: context.bodyweightKg)
                    : []
                let all = warmups + prescription.sets + fast
                // The rest the person has taught for sets like these, from the first session on, else the lift's own.
                let reps = prescription.sets.first?.targetReps ?? slot.repRange.middle
                let start = slot.startingRest(exercise)
                let rest = Rest.plan(
                    role: exercise.restRole, reps: reps, seconds: context.learnedRests[exercise.id]?.seconds(reps: reps) ?? start,
                    hrGuidance: context.settings.heartRateGuidedRest)
                if rest.target < start { shorterRests.append(exercise.name) }
                if rest.target > start { longerRests.append(exercise.name) }
                var item = PlannedItem(
                    id: UUID(slot.id, salt: date.ordinal), slotID: slot.id, block: resolved.block, exerciseID: exercise.id, role: slot.role,
                    sets: all,
                    repRange: slot.repRange, rest: rest, seconds: slot.seconds,
                    supersetGroup: med || !context.settings.pairsSupersets ? nil : slot.supersetGroup.flatMap { twoBars.contains($0) ? nil : $0 },
                    restFiller: slot.restFiller, reason: slot.reason, note: prescription.reason, mode: prescription.mode,
                    substitutedFor: substitutedFor, strength: target.strength ? true : nil)
                // Only when the sets took it: a style the prescription couldn't hold says nothing.
                if let style, item.sets.contains(where: { $0.style != nil }) {
                    let seconds = { (sets: [SetPrescription]) in
                        sets.map { item.estimatedSeconds(of: $0) }.reduce(0) { $0 + $1.work + $1.rest }
                    }
                    let saved = seconds(SetStyles.straight(item.sets)) - seconds(item.sets)
                    let why = SetStyles.why(style: style, week: week + 1, savedSeconds: saved)
                    item.note = [item.note, why].compactMap { $0 }.joined(separator: " ")
                }
                items.append(item)
            case .mobility, .warmup, .stretch, .recovery:
                let count = max(1, slot.sets(week: week))
                let sets = (0..<count).map { _ in
                    SetPrescription(kind: .working, loadKg: nil, targetReps: slot.repRange.middle, targetRIR: 5, seconds: slot.seconds)
                }
                // Warm-ups, drills and stretches flow straight on: no rest timer.
                items.append(
                    PlannedItem(
                        id: UUID(slot.id, salt: date.ordinal), slotID: slot.id, block: resolved.block, exerciseID: exercise.id, role: slot.role,
                        sets: sets,
                        repRange: slot.repRange, rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false),
                        seconds: slot.seconds, reason: slot.reason))
            case .conditioning:
                let (exercise, plan) = conditioning(
                    slot, exercise: exercise, easy: deload || life.reentry, of: mesocycle, context: context)
                items.append(
                    PlannedItem(
                        id: UUID(slot.id, salt: date.ordinal), slotID: slot.id, block: .conditioning, exerciseID: exercise.id, role: .conditioning,
                        sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 3, seconds: plan.minutes * 60)],
                        repRange: RepRange(1, 1), rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false),
                        seconds: plan.minutes * 60, conditioning: plan, reason: slot.reason))
            }
        }

        if !moreSets.isEmpty {
            notes.append("One more set on \(spoken(moreSets)): you've been recovering well.")
        }
        if !shorterRests.isEmpty {
            notes.append("Shorter rests on \(spoken(shorterRests)): you've been ready before the timer with the reps there.")
        }
        if !longerRests.isEmpty {
            notes.append("Longer rests on \(spoken(longerRests)): your sets have been falling short after a full one.")
        }

        // Heat afterwards where the gym has it, from an hour: offered, never required, and not on a sick day.
        // From the last session's heat and how it felt, at its temperature; today's reading adjusts it.
        if !light, SessionLength.offersHeat(minutes: minutesBudget),
            let offer = HeatDose.offer(catalog: catalog.all, availability: availability, history: context.heat, fahrenheit: context.fahrenheit)
        {
            let room = offer.room
            let minutes = offer.minutes
            items.append(
                PlannedItem(
                    id: UUID(day.id, salt: date.ordinal + 7_000_000), slotID: nil, block: .recovery, exerciseID: room.id,
                    role: .recovery,
                    sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 5, seconds: minutes * 60)],
                    repRange: RepRange(1, 1), rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false),
                    seconds: minutes * 60,
                    reason: room.id == "sauna"
                        ? "Optional: a hot, dry wind-down. Read the thermometer and the time follows."
                        : "Optional: a warm, humid wind-down. Read the thermometer and the time follows."))
        }

        let questDay = date
        for overflow in day.overflow where !med || overflow.kind != .conditioning {
            quests.append(
                Quest(
                    id: "lift-\(questDay.iso)-\(overflow.kind.rawValue)", title: "\(overflow.title) this evening",
                    detail: "It didn't fit in today's session.", stat: overflow.stat, source: .liftTrack, minutes: overflow.minutes,
                    day: questDay, timeOfDay: .evening, priority: overflow.stat == .agility ? 2 : 1))
        }
        if droppedConditioning {
            quests.append(
                Quest(
                    id: "lift-\(questDay.iso)-conditioning", title: "A 20-minute walk", detail: "Conditioning is off the plan while things are busy.",
                    stat: .endurance, source: .liftTrack, minutes: 20, day: questDay, priority: 0.5))
        }

        // Shorter than the time set aside on purpose: say why, rather than leave an hour feeling short.
        let plannedSoFar = SessionPlan(
            id: UUID(), day: date, title: "", mesocycleID: nil, dayID: nil, week: nil, deload: deload, checkIn: false,
            assessment: assessment, minimumEffectiveDose: med,
            // The note blames the recovery budget, not the time a style saved, so it's judged as if the sets were straight.
            items: items.map { item in
                var item = item
                item.sets = SetStyles.straight(item.sets)
                return item
            }, notes: [], quests: []
        )
        // The mobility block comes after the hour, but it fills the time left over, so it counts here.
        let planned = plannedSoFar.estimatedMinutes
        // Against what the session aims for: past an hour the length set is the most it can run, not a
        // time to fill.
        let aim = SessionLength.aim(ceiling: minutesBudget)
        // Cardio counts at its slice: a target still climbing to it isn't the lifting's doing.
        if !med, !light, !deload, planned + cardioToCome(items) + plannedSoFar.mobilityMinutes <= aim - 10 {
            let outside = context.profile.recurring.isEmpty ? "" : " Your training outside the gym spends the same recovery."
            let under = aim < minutesBudget ? "under the hour sessions aim for" : "under your \(minutesBudget)"
            notes.append(
                "About \(planned) minutes today, \(under): the lifting is what you can recover from this week.\(outside) Spare time is good for an easy walk, stretching or the sauna."
            )
        }

        var title = day.name
        if med { title += " · minimum dose" } else if blockWeek == .deload { title += " · deload" }
        return SessionPlan(
            id: UUID(day.id, salt: date.ordinal), day: date, title: title, mesocycleID: mesocycle.id, dayID: day.id,
            week: blockWeek == .deload ? nil : week,
            deload: deload, checkIn: checkIn, assessment: assessment, minimumEffectiveDose: med, items: items, notes: notes, quests: quests,
            minutesBudget: minutesBudget, reentry: life.reentry)
    }

    /// The day's strength slots as the set-style rule sees them, in session order. One place for the
    /// plan and the Plan screens' view of it (`SetStyles.byWeek`), which knows no earned sets ahead.
    static func styleCandidates(
        _ slots: [ResolvedSlot], week: Int, med: Bool, life: LifeModeEffects, history: [String: [LoggedSet]], repOuts: Set<UUID>,
        extra: Set<UUID> = []
    ) -> [SetStyles.Candidate] {
        slots.filter { $0.slot.role == .main || $0.slot.role == .accessory }.map { resolved in
            SetStyles.Candidate(
                slotID: resolved.slot.id, block: resolved.block, role: resolved.slot.role, exercise: resolved.exercise,
                workSets: workSets(of: resolved.slot, week: week, med: med, reentry: life.reentry, extra: extra.contains(resolved.slot.id)),
                // Work to anchor a weight on: a lift only ever warmed up (then skipped or swapped away)
                // is still finding its weight, and has nothing to burst or drop from.
                hasHistory: !Progression.anchoringWork(history[resolved.exercise.id] ?? []).isEmpty,
                loadFactor: life.loadFactor(for: resolved.exercise), repOut: repOuts.contains(resolved.slot.id))
        }
    }

    /// The work sets a strength slot gets today, with the set the week's questions earned it (`extra`).
    /// One place for the plan and the rule that reads it.
    private static func workSets(of slot: SlotPlan, week: Int, med: Bool, reentry: Bool, extra: Bool) -> Int {
        var sets = slot.sets(week: week)
        if extra { sets += 1 }
        if med { sets = 2 }
        if reentry { sets = max(slot.role == .main ? 2 : 1, sets - 1) }
        return sets
    }

    /// Names as a sentence says them: "Bench Press", "Bench Press and Rows", "Bench Press, Rows and Curls".
    static func spoken(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }

    /// A slot and the exercise it gets today.
    struct ResolvedSlot {
        var block: SessionBlockKind
        var slot: SlotPlan
        var exercise: Exercise
        /// The planned exercise, when a stand-in replaced it.
        var substitutedFor: String?
    }

    /// Each slot's exercise for today, in order: the planned one, or the best stand-in when the gym,
    /// an injury or the avoid list rules it out (never one already used today). Blocks the day leaves
    /// out are skipped (all but the main lifts at the minimum dose; accessories and conditioning
    /// when ill), and so is a slot with nothing suitable, with a note saying so. A day with no main
    /// lift keeps its first two accessories then, or the first after them that can be done today when
    /// neither can.
    static func resolveSlots(
        _ day: PlannedDay, med: Bool, light: Bool, availability: Availability, context: PlanningContext,
        notes: inout [String]
    ) -> [ResolvedSlot] {
        let catalog = context.catalog
        let life = context.life
        var used = Set<String>()
        var resolved: [ResolvedSlot] = []
        let instead = med || light ? day.inPlaceOfMain : []
        for planBlock in day.blocks {
            if med, planBlock.kind != .main { continue }
            if light, planBlock.kind == .conditioning || planBlock.kind == .accessory { continue }
            let noMain = planBlock.kind == .main && !instead.isEmpty
            for (index, slot) in (noMain ? instead : med ? day.bigLifts(catalog: catalog) : planBlock.slots).enumerated() {
                if noMain, index >= PlannedDay.mostInPlaceOfMain, resolved.contains(where: { $0.block == .main }) { break }
                var exercise = catalog.resolve(slot.exerciseID)
                var substitutedFor: String?
                if !availability.allows(exercise) || life.excludes(exercise) || context.settings.avoid.contains(exercise.id) {
                    let options = Substitutions.candidates(
                        for: exercise, in: catalog.all, availability: availability, injuries: life.injuries,
                        avoid: context.settings.avoid.union(used))
                    guard let replacement = options.first else {
                        notes.append("\(exercise.name) skipped today: nothing suitable with this equipment.")
                        continue
                    }
                    substitutedFor = exercise.id
                    exercise = replacement
                }
                used.insert(exercise.id)
                resolved.append(ResolvedSlot(block: planBlock.kind, slot: slot, exercise: exercise, substitutedFor: substitutedFor))
            }
        }
        return resolved
    }

    /// Where today's rep-outs go, up to the cap: safe-to-fail anchors first, then scored lifts that
    /// have earned it (never deadlifts outside a check-in), and only on lifts with a history to test.
    /// Judged on the exercise actually done, so a stand-in that mustn't go to failure never gets one.
    static func chooseRepOuts(_ slots: [ResolvedSlot], cap: Int, checkIn: Bool, hasSafeties: Bool, context: PlanningContext) -> Set<UUID> {
        guard cap > 0 else { return [] }
        let ranked = slots.compactMap { resolved -> (UUID, Int)? in
            guard resolved.block == .main || resolved.block == .accessory else { return nil }
            let exercise = resolved.exercise
            guard FailurePolicy.allowsRepOut(exercise, trust: context.trust, experience: context.profile.experience, hasSafeties: hasSafeties),
                exercise.pattern != .hinge || checkIn, !exercise.timed, !(context.history[exercise.id] ?? []).isEmpty
            else { return nil }
            let rank = exercise.safetyTier == .safeToFail ? 0 : (resolved.block == .main ? 1 : 2)
            return (resolved.slot.id, rank)
        }.sorted { $0.1 < $1.1 }
        return Set(ranked.prefix(cap).map(\.0))
    }
}

extension UUID {
    /// A stable id derived from another and a number, so planning the same day twice gives the
    /// same ids (the Watch's copy only changes when the plan does).
    init(_ base: UUID, salt: Int) {
        var bytes = base.uuid
        withUnsafeMutableBytes(of: &bytes) { raw in
            var s = UInt64(bitPattern: Int64(salt)).littleEndian
            withUnsafeBytes(of: &s) { saltBytes in
                for i in 0..<8 { raw[8 + i] ^= saltBytes[i] }
            }
        }
        self.init(uuid: bytes)
    }
}
