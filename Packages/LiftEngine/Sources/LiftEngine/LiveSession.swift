import ExerciseLibrary
import Foundation
import SystemCore

/// What the live session needs from outside to adjust sets: the same on the phone and the Watch.
public struct SessionEnvironment: Sendable {
    public var catalog: ExerciseCatalog
    public var gym: Gym
    public var trust: TrustState
    public var phase: PhaseEffects
    public var bodyweightKg: Double?
    public var history: [String: [LoggedSet]]
    public var enduranceScore: Double?
    public var heartRateGuidedRest: Bool
    /// Past sauna and steam sessions, for today's time.
    public var heat: [HeatLog] = []
    /// Each cardio piece's logs, oldest first, for what one swapped to asks.
    public var cardio: [String: [ConditioningLog]] = [:]

    public init(
        catalog: ExerciseCatalog, gym: Gym, trust: TrustState, phase: PhaseEffects, bodyweightKg: Double?,
        history: [String: [LoggedSet]], enduranceScore: Double?, heartRateGuidedRest: Bool
    ) {
        self.catalog = catalog
        self.gym = gym
        self.trust = trust
        self.phase = phase
        self.bodyweightKg = bodyweightKg
        self.history = history
        self.enduranceScore = enduranceScore
        self.heartRateGuidedRest = heartRateGuidedRest
    }

    public func increments(for exercise: Exercise) -> GymIncrements { gym.increments(for: exercise) }
}

public struct LiveSet: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var prescription: SetPrescription
    public var logged: LoggedSet?
    public var skipped: Bool
    /// The adjustment that produced this set's numbers, said plainly.
    public var note: String?
    /// The set as first prescribed, before any rating adjusted it: where a correction starts from.
    public var planned: SetPrescription?
    /// How its reps were worked out from the set before at the same weight, so a rest cut short can
    /// work them out again.
    public var fatigue: FatigueBasis?

    public init(id: UUID = UUID(), prescription: SetPrescription, logged: LoggedSet? = nil, skipped: Bool = false, note: String? = nil) {
        self.id = id
        self.prescription = prescription
        self.logged = logged
        self.skipped = skipped
        self.note = note
        planned = prescription
    }

    public var isOpen: Bool { logged == nil && !skipped }
}

// A session in progress is saved after every change and read back at the next launch, which may
// be an app update later: anything added since decodes as absent (nil, false, empty) rather than
// leaving the session unreadable. What a thing can't be without (its plan, its prescription, its
// id) stays required. A field added to one of these needs a line in its decoder.
extension LiveSet {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        prescription = try c.decode(SetPrescription.self, forKey: .prescription)
        logged = try c.decodeIfPresent(LoggedSet.self, forKey: .logged)
        skipped = try c.decodeIfPresent(Bool.self, forKey: .skipped) ?? false
        note = try c.decodeIfPresent(String.self, forKey: .note)
        planned = try c.decodeIfPresent(SetPrescription.self, forKey: .planned)
        fatigue = try c.decodeIfPresent(FatigueBasis.self, forKey: .fatigue)
    }
}

extension LoggedSet {
    /// The parts as the set keeps them: only on a rest-pause or drop set, since on a straight set (one
    /// straightened on the phone while the Watch logged it styled) they'd count it as two; and none
    /// rather than an empty list.
    fileprivate func styledParts(_ parts: [SetPart]?) -> [SetPart]? {
        guard style != nil, let parts, !parts.isEmpty else { return nil }
        return parts
    }

    /// What the parts took, by their estimate.
    fileprivate var partsSeconds: Int {
        guard let style, let parts, !parts.isEmpty else { return 0 }
        return SetStyles.seconds(of: parts, style: style)
    }
}

public struct LiveItem: Codable, Hashable, Sendable, Identifiable {
    /// Whether a set's row opens its correction: it is logged, and the exercise is strength work (a timed drill or conditioning
    /// has no weight or reps to correct).
    public func canCorrect(_ set: LiveSet) -> Bool { set.logged != nil && plan.isStrength }

    public var id: UUID
    public var plan: PlannedItem
    public var exerciseID: String
    public var sets: [LiveSet]
    public var skipped: Bool
    public var verified: Bool
    public var conditioning: ConditioningLog?
    /// When a cardio piece not logged yet was started and done (`startConditioning`, `endConditioning`), so its clock outlives
    /// the screen showing it. Nil before, after, and for anything else.
    public internal(set) var cardioStarted: Date?
    public internal(set) var cardioEnded: Date?
    /// The sauna or steam room, as it went.
    public var heat: HeatLog?
    /// The mobility test's result, once it's taken (`mobilityTest`).
    public var mobility: MobilityResult?

    public init(plan: PlannedItem) {
        id = plan.id
        self.plan = plan
        exerciseID = plan.exerciseID
        sets = plan.sets.map { LiveSet(prescription: $0) }
        skipped = false
        verified = false
    }

    public var isDone: Bool { skipped || sets.allSatisfy { !$0.isOpen } }
    public var nextSet: Int? { skipped ? nil : sets.firstIndex { $0.isOpen } }
    public var loggedSets: [LoggedSet] { sets.compactMap(\.logged) }

    /// Whether "Add a set" means anything: a conditioning piece, a sauna round or a mobility test is
    /// logged once, as a whole, so a second would write over the first.
    public var takesMoreSets: Bool {
        plan.conditioning == nil && plan.role != .conditioning && plan.role != .recovery && mobilityTest == nil
    }

    /// Adapts the exercise's open work sets to a rated set: the next one gets the adjustment and its
    /// message, and every later one the same weight, its reps falling on from the next one's as
    /// fatigue says; a rep-out keeps its kind, and a rest-pause or drop set its style, with its parts
    /// worked out again for the new weight and reps. Nil when no open work set is left after it.
    mutating func adjustOpenSets(after logged: LoggedSet, at index: Int, environment: SessionEnvironment) -> SetAdjustment? {
        guard let next = sets.indices.first(where: { $0 > index && sets[$0].isOpen && sets[$0].prescription.kind.countsAsWork }) else { return nil }
        let exercise = environment.catalog.resolve(exerciseID)
        let increments = environment.increments(for: exercise)
        let context = Autoregulation.Context(
            exercise: exercise, increments: increments, trust: environment.trust,
            repRange: plan.repRange, verifiedAlready: verified, hasSafeties: environment.gym.hasSafeties,
            restSeconds: plan.rest.target > 0 ? plan.rest.target : SetFatigue.typicalRest, strength: plan.strength == true)
        let result = Autoregulation.next(after: logged, planned: sets[next].prescription, context: context)
        if result.kind == .verify { verified = true }
        var updated = result.next
        var basis = result.fatigue
        for later in sets.indices where later >= next && sets[later].isOpen && sets[later].prescription.kind.countsAsWork {
            // Each later set as if the one before it comes out as aimed; they're worked out again
            // as each is logged, lighter by then if the reps would fall below the range.
            if later > next, let following = basis?.following {
                basis = following
                updated.targetReps = min(updated.targetReps, max(plan.repRange.lower, following.reps()))
            }
            var set = updated
            // Each keeps its own style: the next set's, which `updated` starts from, would make a
            // straight set after it styled, or a styled one after a straight set plain.
            set.style = sets[later].prescription.style
            set.parts = sets[later].prescription.parts
            if sets[later].prescription.kind == .repOut {
                set.kind = .repOut
                set.targetRIR = 0
                set.stopAtFormBreakdown = sets[later].prescription.stopAtFormBreakdown
            }
            if set.style != nil { set = SetStyles.withParts(set, increments: increments) }
            sets[later].prescription = set
            sets[later].note = later == next ? result.message : nil
            sets[later].fatigue = later == next ? result.fatigue : nil
        }
        return result
    }

    /// A rest cut short (skipped, or ended by a recovered heart rate) leaves less in the next set:
    /// its reps are worked out again for the rest taken, and the sets after it follow on.
    mutating func retarget(next index: Int, restTaken seconds: Int) {
        guard let basis = sets[index].fatigue, seconds < basis.restSeconds else { return }
        let reps = basis.reps(restSeconds: seconds)
        guard reps < sets[index].prescription.targetReps else { return }
        aim(set: index, at: reps)
        sets[index].note = "A shorter rest, so aim for \(reps)."
        var following = FatigueBasis(
            capacity: Double(reps) + basis.aim, reserve: basis.aim, aim: basis.aim, scale: basis.scale, restSeconds: basis.restSeconds)
        for later in sets.indices where later > index && sets[later].isOpen && sets[later].prescription.kind.countsAsWork {
            aim(set: later, at: min(sets[later].prescription.targetReps, max(plan.repRange.lower, following.reps())))
            following = following.following
        }
    }

    /// A new target for a set's reps. A styled set's bursts or drops follow its first set's reps; the
    /// gym isn't to hand here, so the drops keep their weights.
    private mutating func aim(set index: Int, at reps: Int) {
        guard reps != sets[index].prescription.targetReps else { return }
        sets[index].prescription.targetReps = reps
        if sets[index].prescription.style != nil { sets[index].prescription = SetStyles.withParts(sets[index].prescription, increments: nil) }
    }

    /// A finding-weight set with no load yet takes the weight just used.
    mutating func carryFindingWeight(of logged: LoggedSet, after index: Int) {
        for later in sets.indices where later > index && sets[later].isOpen && sets[later].prescription.loadKg == nil {
            sets[later].prescription.loadKg = logged.loadKg
        }
    }
}

extension LiveItem {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plan = try c.decode(PlannedItem.self, forKey: .plan)
        id = try c.decode(UUID.self, forKey: .id)
        exerciseID = try c.decodeIfPresent(String.self, forKey: .exerciseID) ?? plan.exerciseID
        sets = try c.decodeIfPresent([LiveSet].self, forKey: .sets) ?? plan.sets.map { LiveSet(prescription: $0) }
        skipped = try c.decodeIfPresent(Bool.self, forKey: .skipped) ?? false
        verified = try c.decodeIfPresent(Bool.self, forKey: .verified) ?? false
        conditioning = try c.decodeIfPresent(ConditioningLog.self, forKey: .conditioning)
        cardioStarted = try c.decodeIfPresent(Date.self, forKey: .cardioStarted)
        cardioEnded = try c.decodeIfPresent(Date.self, forKey: .cardioEnded)
        heat = try c.decodeIfPresent(HeatLog.self, forKey: .heat)
        // A test a later version adds, on a device without it: the session opens all the same.
        mobility = (try? c.decodeIfPresent(MobilityResult.self, forKey: .mobility)) ?? nil
    }
}

extension LiveItem {
    /// Each of its dates as `held` has it (`LiveSession.held`).
    fileprivate mutating func holdDates(_ held: (Date) -> Date) {
        for set in sets.indices {
            if let date = sets[set].logged?.date { sets[set].logged?.date = held(date) }
        }
        cardioStarted = cardioStarted.map(held)
        cardioEnded = cardioEnded.map(held)
        if let date = heat?.date { heat?.date = held(date) }
    }
}

public struct RestState: Codable, Hashable, Sendable {
    public var started: Date
    public var plan: RestPlan
    public var itemID: UUID
    /// When the rest is due to end; heart rate may end it early, the person may skip or extend it.
    public var endsAt: Date
    /// Heart rate when the set began, for recovery thresholds.
    public var preSetHeartRate: Double?
    public var filler: String?

    fileprivate mutating func holdDates(_ held: (Date) -> Date) {
        started = held(started)
        endsAt = held(endsAt)
    }

    /// The heart rate that ends this rest early once its minimum has passed ("go at 105"): the
    /// highest whole bpm `Rest.recovered` takes as recovered. Nil when heart rate doesn't guide it.
    public func recoveredAt(zones: HeartRateZones) -> Int? {
        guard plan.heartRateGuided else { return nil }
        let recovered = { (bpm: Int) in
            Rest.recovered(heartRate: Double(bpm), preSet: preSetHeartRate, zones: zones, elapsed: plan.minimum, plan: plan)
        }
        // Recovered is every reading at or under one threshold: find it by halving.
        var low = 0
        var high = 250
        guard recovered(low) else { return nil }
        while low < high {
            let middle = (low + high + 1) / 2
            if recovered(middle) { low = middle } else { high = middle - 1 }
        }
        return low
    }
}

extension RestState {
    /// As it was written, but for a heart rate nobody has: every reading would be recovered beside it, so it's as though it was never read.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        started = try c.decode(Date.self, forKey: .started)
        plan = try c.decode(RestPlan.self, forKey: .plan)
        itemID = try c.decode(UUID.self, forKey: .itemID)
        endsAt = try c.decode(Date.self, forKey: .endsAt)
        preSetHeartRate = try c.decodeIfPresent(Double.self, forKey: .preSetHeartRate).flatMap { (0...1_000).contains($0) ? $0 : nil }
        filler = try c.decodeIfPresent(String.self, forKey: .filler)
    }
}

/// The set just logged, and the session as it stood before: what Undo puts back. It's kept from a
/// set's log until the next set is logged or the exercises change some other way (a swap, a skip,
/// a set added, a correction, Do This Now), so Undo only ever takes back the last set, and only
/// while nothing has been built on it; the rest running after it can be skipped or changed meanwhile.
public struct LoggedSetUndo: Codable, Hashable, Sendable {
    public var itemID: UUID
    public var setID: UUID
    /// The exercise before the set was logged: the set open, and the later sets' targets and notes
    /// before its rating adjusted them (or a rest cut short after it lowered them).
    var item: LiveItem
    /// The rest before: the one the set followed, timed from, or none.
    var rest: RestState?
    var message: String?
    var lastAdjustment: AdjustmentKind?
    var mobilityDone: [String]
    /// The cardio clocks the set stopped, by item (`stopRunningCardio`).
    var cardioStarts: [UUID: Date]?
}

/// A session in progress: a pure state machine the phone and the Watch both run.
public struct LiveSession: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var plan: SessionPlan
    public var items: [LiveItem]
    public var startedAt: Date
    public var rest: RestState?
    public var message: String?
    public var lastAdjustment: AdjustmentKind?
    public var device: String
    public var mobilityDone: [String]
    public var heartRateSamples: [HeartRatePoint]
    public var updatedAt: Date
    /// How many of the Watch's changes this session has taken (`take`), in the Watch's numbering, so
    /// one that arrives twice or early isn't taken again, and the Watch can tell which have landed.
    public var takenChanges: Int
    /// What Undo takes back, while there's something to (`undoableSet`). Only a set logged on this
    /// device: one the Watch logged (`apply`) leaves none, and the copy the Watch is sent has none.
    public internal(set) var undo: LoggedSetUndo?

    public struct HeartRatePoint: Codable, Hashable, Sendable {
        public var date: Date
        public var bpm: Double

        public init(date: Date, bpm: Double) {
            self.date = date
            self.bpm = bpm
        }
    }

    public init(plan: SessionPlan, device: String, now: Date = Date()) {
        id = UUID()
        self.plan = plan
        items = plan.items.map(LiveItem.init)
        startedAt = now
        self.device = device
        mobilityDone = []
        heartRateSamples = []
        updatedAt = now
        takenChanges = 0
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        plan = try c.decode(SessionPlan.self, forKey: .plan)
        items = try c.decodeIfPresent([LiveItem].self, forKey: .items) ?? plan.items.map(LiveItem.init)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        // Only a timer: one that can't be read is dropped, and the session picks up without it.
        rest = try? c.decodeIfPresent(RestState.self, forKey: .rest)
        message = try c.decodeIfPresent(String.self, forKey: .message)
        lastAdjustment = try c.decodeIfPresent(AdjustmentKind.self, forKey: .lastAdjustment)
        device = try c.decodeIfPresent(String.self, forKey: .device) ?? "iPhone"
        mobilityDone = try c.decodeIfPresent([String].self, forKey: .mobilityDone) ?? []
        // One nobody has isn't a reading, and one of them would be the session's whole average.
        heartRateSamples = (try c.decodeIfPresent([HeartRatePoint].self, forKey: .heartRateSamples) ?? []).filter { (0...1_000).contains($0.bpm) }
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? startedAt
        // The next is one more than it, which the most a whole number holds has none after.
        takenChanges = clamp(try c.decodeIfPresent(Int.self, forKey: .takenChanges) ?? 0, 0, 1_000_000_000)
        // Only a convenience, like the rest: one that can't be read leaves nothing to undo.
        undo = try? c.decodeIfPresent(LoggedSetUndo.self, forKey: .undo)
        holdDates()
    }

    /// When anything can have been done: from 1970 to the year 3000.
    static let ages = Date(timeIntervalSince1970: 0)...Date(timeIntervalSince1970: 32_503_680_000)

    /// How far from a session's start anything in it can be, in seconds: over three years, so a clock put right part-way through
    /// and a session left open for months keep the dates they have. In 32 bits, as some phones' `Int` holds no more.
    static let longest = 100_000_000.0

    /// Whole seconds from `start` to `end`, within `longest` either way.
    static func seconds(from start: Date, to end: Date) -> Int { Int(clamp(end.timeIntervalSince(start), -longest, longest)) }

    private static func areNear(_ a: Date, _ b: Date) -> Bool { abs(a.timeIntervalSince(b)) <= longest }

    /// A date from this session, or one from another age taken for its start or its last change, whichever it's past.
    func held(_ date: Date) -> Date { Self.held(date, first: startedAt, last: updatedAt) }

    private static func held(_ date: Date, first: Date, last: Date) -> Date {
        areNear(date, first) || areNear(date, last) ? date : date < first ? first : last
    }

    /// Puts right the dates a damaged file has from another age, which rests were timed from and never ended by (`held`).
    private mutating func holdDates() {
        let (ages, isNear) = (Self.ages, Self.areNear)
        var done = doneDates.filter(ages.contains)
        func isDoneNear(_ date: Date) -> Bool { done.contains { isNear($0, date) } }
        if !ages.contains(startedAt) || !ages.contains(updatedAt) || !isNear(startedAt, updatedAt) || !(done.count < 2 || isDoneNear(startedAt)) {
            done.sort()
            // The one something else in the session was done near. Both are when the clock was put right by years part-way through, and the
            // later is right then: one that has lost its time begins again from years ago. It isn't when a clock jumps years ahead, or was
            // put right after the last set with only a skip or a swap since, but which it was takes knowing what time it is.
            let own = [startedAt, updatedAt].filter { ages.contains($0) && isDoneNear($0) }.max()
            let sound = own ?? (done.isEmpty ? nearestToThePlan : done[done.count / 2])
            // What was done first and last stand for the one that's lost, so the session is about as long as it was.
            if !ages.contains(startedAt) || !isNear(startedAt, sound) { startedAt = min(sound, done.first { isNear($0, sound) } ?? sound) }
            if !ages.contains(updatedAt) || !isNear(updatedAt, startedAt) { updatedAt = max(sound, done.last { isNear($0, startedAt) } ?? sound) }
        }
        let (first, last) = (startedAt, updatedAt)
        func held(_ date: Date) -> Date { Self.held(date, first: first, last: last) }
        for index in items.indices { items[index].holdDates(held) }
        rest?.holdDates(held)
        // A reading isn't moved: it would be another at the same moment.
        heartRateSamples.removeAll { held($0.date) != $0.date }
        undo?.item.holdDates(held)
        undo?.rest?.holdDates(held)
        if let starts = undo?.cardioStarts { undo?.cardioStarts = starts.mapValues(held) }
    }

    /// When anything in it was done, in no order.
    private var doneDates: [Date] {
        items.flatMap { item in item.sets.compactMap { $0.logged?.date } + [item.cardioStarted, item.cardioEnded, item.heat?.date].compactMap(\.self)
        }
            + [rest?.started].compactMap(\.self) + heartRateSamples.map(\.date)
    }

    /// With nothing done in it: whichever of its two dates is nearer the day it was planned for, or that day when it has neither.
    private var nearestToThePlan: Date {
        let planned = clamp(plan.day.date(timeZone: .gmt), Self.ages.lowerBound, Self.ages.upperBound)
        return [startedAt, updatedAt].filter(Self.ages.contains).min { abs($0.timeIntervalSince(planned)) < abs($1.timeIntervalSince(planned)) }
            ?? planned
    }

    // MARK: Where we are

    /// The next thing to do: the first open item, alternating within a superset. A superset pairs
    /// work sets: each member's warm-ups run straight through first, in order, so the partner's work
    /// never lands between a lift's warm-ups; then the member with the fewest work sets done goes
    /// next, the first of them on a tie.
    public var current: (item: Int, set: Int)? {
        guard let first = items.firstIndex(where: { !$0.isDone }) else { return nil }
        if let group = items[first].plan.supersetGroup {
            let members = items.indices.filter { items[$0].plan.supersetGroup == group && !items[$0].isDone }
            for member in members {
                if let set = items[member].nextSet, items[member].sets[set].prescription.kind == .warmup { return (member, set) }
            }
            if let pick = members.min(by: { workDone($0) < workDone($1) }), let set = items[pick].nextSet {
                return (pick, set)
            }
        }
        guard let set = items[first].nextSet else { return nil }
        return (first, set)
    }

    /// An exercise's work sets out of the way, which is how a superset's members take turns.
    private func workDone(_ index: Int) -> Int { items[index].sets.count { !$0.isOpen && $0.prescription.kind.countsAsWork } }

    public var isComplete: Bool { items.allSatisfy(\.isDone) }

    // MARK: Logging

    /// Logs a set and adapts the rest of the exercise to its rating. Returns the adjustment. A
    /// rest-pause or drop set is logged once, at its end, with the bursts or drops done (`parts`);
    /// without them (a Watch a version behind) it's its first set alone.
    @discardableResult
    public mutating func log(
        item index: Int, set setIndex: Int, reps: Int, loadKg: Double?, rating: SetRating?, seconds: Int? = nil,
        heartRatePeak: Double? = nil, parts: [SetPart]? = nil, environment: SessionEnvironment, now: Date = Date()
    ) -> SetAdjustment? {
        guard items.indices.contains(index), items[index].sets.indices.contains(setIndex) else { return nil }
        var item = items[index]
        undo = LoggedSetUndo(
            itemID: item.id, setID: item.sets[setIndex].id, item: item, rest: rest, message: message, lastAdjustment: lastAdjustment,
            mobilityDone: mobilityDone)
        let prescription = item.sets[setIndex].prescription
        // From the exercise's last set when there is one, so a skipped rest still counts, and in a
        // superset it's the time this exercise had, its partner's set included.
        let previous = item.sets.compactMap { $0.logged?.date }.max()
        let restBefore = (previous ?? rest?.started).map { Self.seconds(from: $0, to: now) }
        var logged = LoggedSet(
            exerciseID: item.exerciseID, date: now, kind: prescription.kind, loadKg: loadKg ?? prescription.loadKg ?? 0,
            reps: reps, targetReps: prescription.targetReps, rating: prescription.kind.countsAsWork ? rating : nil,
            bodyweightKg: environment.bodyweightKg, stoppedAtFormBreakdown: prescription.stopAtFormBreakdown,
            restBeforeSeconds: restBefore, heartRatePeak: heartRatePeak, seconds: seconds, style: prescription.style)
        logged.parts = logged.styledParts(parts)
        // Logged at its end: the time the parts took wasn't rest.
        logged.restBeforeSeconds = restBefore.map { max(0, $0 - logged.partsSeconds) }
        item.sets[setIndex].logged = logged
        var adjustment: SetAdjustment?
        if item.plan.isStrength, logged.rating != nil,
            let result = item.adjustOpenSets(after: logged, at: setIndex, environment: environment)
        {
            adjustment = result
            message = result.message
            lastAdjustment = result.kind
        } else {
            message = nil
        }
        if prescription.kind == .findingWeight { item.carryFindingWeight(of: logged, after: setIndex) }
        item.keepFastSetsLight(environment)
        items[index] = item
        if !item.plan.isStrength, item.isDone, item.mobilityTest == nil, !mobilityDone.contains(item.exerciseID) {
            mobilityDone.append(item.exerciseID)
        }
        let stopped = stopRunningCardio(besides: index, at: now)
        undo?.cardioStarts = stopped
        startRest(after: index, set: setIndex, now: now)
        updatedAt = now
        return adjustment
    }

    /// The rest being taken: nil once its time is up, though the session keeps it until the next set
    /// is logged (that set's rest is timed from it).
    public func activeRest(now: Date) -> RestState? {
        guard let rest, rest.endsAt > now else { return nil }
        return rest
    }

    /// The set Undo takes back: the last one logged on this device, while nothing has been built on it.
    public var undoableSet: (item: Int, set: Int, logged: LoggedSet)? {
        guard let undo, let index = item(undo.itemID), let set = items[index].sets.firstIndex(where: { $0.id == undo.setID }),
            let logged = items[index].sets[set].logged
        else { return nil }
        return (index, set, logged)
    }

    /// Takes back the last set logged: it's open again, and everything logging it did is undone, the
    /// rest it started (put back to the one before, which may well have run out), its rating's
    /// adjustment of the sets after it and its message, a finding weight carried on, a drill counted
    /// done. The set's numbers are gone from the session, so they count for nothing, the rating's
    /// evidence about how far it can be trusted included. Logging it again does exactly what logging
    /// it the first time would have. Returns false, changing nothing, when there's nothing to undo.
    @discardableResult
    public mutating func undoLastSet(now: Date = Date()) -> Bool {
        guard let undo, undoableSet != nil, let index = item(undo.itemID) else { return false }
        items[index] = undo.item
        // It's to do again, not something that's been going on since.
        items[index].putCardioClockAway()
        restartCardio(undo.cardioStarts)
        rest = undo.rest
        message = undo.message
        lastAdjustment = undo.lastAdjustment
        mobilityDone = undo.mobilityDone
        self.undo = nil
        updatedAt = now
        return true
    }

    /// Corrects a logged set (the wrong weight, a rating tapped too fast) and redoes what it set in
    /// motion: the sets still to come are worked out again from the plan and the corrected log. A
    /// styled set's `parts` replace the ones logged (empty: none were done); nil leaves them be.
    public mutating func edit(
        item index: Int, set setIndex: Int, reps: Int, loadKg: Double?, rating: SetRating?, parts: [SetPart]? = nil,
        environment: SessionEnvironment, now: Date = Date()
    ) {
        guard items.indices.contains(index), items[index].sets.indices.contains(setIndex),
            var logged = items[index].sets[setIndex].logged
        else { return }
        logged.reps = reps
        if let loadKg { logged.loadKg = loadKg }
        if logged.kind.countsAsWork { logged.rating = rating }
        if parts != nil {
            // The rest before was the time since the last set less what the parts took: as they were, then as they are.
            let took = logged.partsSeconds
            logged.parts = logged.styledParts(parts)
            logged.restBeforeSeconds = logged.restBeforeSeconds.map { max(0, $0 + took - logged.partsSeconds) }
        }
        items[index].sets[setIndex].logged = logged
        replay(item: index, environment: environment)
        undo = nil
        updatedAt = now
    }

    /// Works an exercise's open sets out again: back to how they were first prescribed, then each
    /// logged set's adjustment in order, as if it had been logged right the first time.
    mutating func replay(item index: Int, environment: SessionEnvironment) {
        var item = items[index]
        guard item.plan.isStrength else { return }
        for i in item.sets.indices where item.sets[i].isOpen {
            if let planned = item.sets[i].planned { item.sets[i].prescription = planned }
            item.sets[i].note = nil
            item.sets[i].fatigue = nil
        }
        item.verified = false
        var last: SetAdjustment?
        for k in item.sets.indices {
            // Sets logged before a swap belong to the exercise swapped out: they say nothing about this one's load.
            guard let logged = item.sets[k].logged, logged.kind.countsAsWork, logged.exerciseID == item.exerciseID else { continue }
            if logged.rating != nil, let result = item.adjustOpenSets(after: logged, at: k, environment: environment) { last = result }
            if logged.kind == .findingWeight { item.carryFindingWeight(of: logged, after: k) }
        }
        item.keepFastSetsLight(environment)
        items[index] = item
        message = last?.message
        lastAdjustment = last?.kind
    }

    // MARK: Order

    /// Does an exercise now, ahead of the plan's order (its rack or machine came free, or the next
    /// one is taken): it moves in front of whatever isn't done yet, with its superset partner.
    public mutating func doNext(item index: Int, now: Date = Date()) {
        guard items.indices.contains(index), !items[index].isDone else { return }
        let group = items[index].plan.supersetGroup
        let moving = items.indices.filter { $0 == index || (group != nil && items[$0].plan.supersetGroup == group && !items[$0].isDone) }
        let moved = moving.map { items[$0] }
        var others = items.indices.filter { !moving.contains($0) }.map { items[$0] }
        // In front of the first exercise not done yet; one half done picks up again straight after.
        let target = others.firstIndex { !$0.isDone } ?? others.count
        others.insert(contentsOf: moved, at: target)
        items = others
        if let rest, !items.contains(where: { $0.id == rest.itemID && !$0.isDone }) { self.rest = nil }
        undo = nil
        updatedAt = now
    }

    /// Whether an exercise is in a superset still under way: it and a partner both have sets to go.
    public func canSplitSuperset(item index: Int) -> Bool {
        guard items.indices.contains(index), let group = items[index].plan.supersetGroup, !items[index].isDone else { return false }
        return items.indices.contains { $0 != index && items[$0].plan.supersetGroup == group && !items[$0].isDone }
    }

    /// Breaks a superset up for the rest of the session (the gym's busy, and the partner's bench or
    /// bar won't stay free): its exercises are done one after the other, in the order they're in,
    /// each with its own rests. A quick switch to the partner that's running becomes the exercise's
    /// own rest, timed from the same set. The session runs longer than planned for it.
    public mutating func splitSuperset(item index: Int, now: Date = Date()) {
        guard items.indices.contains(index), let group = items[index].plan.supersetGroup else { return }
        let members = items.indices.filter { items[$0].plan.supersetGroup == group }
        for member in members { items[member].plan.supersetGroup = nil }
        if var state = rest, let resting = item(state.itemID), members.contains(resting),
            items[resting].sets.last(where: { $0.logged != nil })?.logged?.kind.countsAsWork == true,
            state.plan.target < items[resting].plan.rest.target
        {
            state.plan = items[resting].plan.rest
            state.endsAt = state.started.addingTimeInterval(TimeInterval(state.plan.target))
            state.filler = items[resting].plan.restFiller
            rest = state
        }
        // Undo would put back one half of the pair.
        undo = nil
        updatedAt = now
    }

    /// Whether an exercise has a rest-pause or drop set still to do, for "Straight sets instead".
    public func canStraightenSets(item index: Int) -> Bool {
        guard items.indices.contains(index), !items[index].isDone else { return false }
        return items[index].sets.contains { $0.isOpen && $0.prescription.style != nil }
    }

    /// Straight sets instead (the machine's wanted, or it's not a day to go to failure): the styled set
    /// becomes the two straight sets it stood in for, at its weight and reps, for the rest of the
    /// session. The first keeps what the last rating said and how its reps were worked out, so a rest
    /// cut short still counts. The next session plans as usual.
    public mutating func straightSets(item index: Int, now: Date = Date()) {
        guard canStraightenSets(item: index) else { return }
        var sets: [LiveSet] = []
        for set in items[index].sets {
            guard set.isOpen, set.prescription.style != nil else {
                sets.append(set)
                continue
            }
            var plain = SetStyles.straight([set.prescription]).map { LiveSet(prescription: $0) }
            plain[0].note = set.note
            plain[0].fatigue = set.fatigue
            sets += plain
        }
        items[index].sets = sets
        // Undo would bring the styled set back with the set it takes back.
        undo = nil
        updatedAt = now
    }

    /// Moves an exercise to another place in the order.
    public mutating func moveItem(from source: Int, to destination: Int, now: Date = Date()) {
        guard items.indices.contains(source), destination >= 0, destination <= items.count, source != destination else { return }
        let item = items.remove(at: source)
        items.insert(item, at: destination > source ? destination - 1 : destination)
        updatedAt = now
    }

    /// Moves exercises in the order the way a list's drag does: `destination` is a place in the order
    /// as it was before the move. A superset moves whole, its partners coming along in their order,
    /// and a move never lands between two partners of another superset. The rest running carries on:
    /// reordering what's next isn't starting it.
    public mutating func move(items source: IndexSet, to destination: Int, now: Date = Date()) {
        var moving = IndexSet(source.filter(items.indices.contains))
        guard !moving.isEmpty else { return }
        for index in Array(moving) {
            guard let group = items[index].plan.supersetGroup else { continue }
            for partner in items.indices where items[partner].plan.supersetGroup == group { moving.insert(partner) }
        }
        let moved = moving.map { items[$0] }
        var others = items.indices.filter { !moving.contains($0) }.map { items[$0] }
        var target = min(others.count, max(0, destination - moving.count(in: 0..<max(0, destination))))
        // Not between two halves of a superset: after the pair instead.
        while target > 0, target < others.count, let group = others[target].plan.supersetGroup, others[target - 1].plan.supersetGroup == group {
            target += 1
        }
        others.insert(contentsOf: moved, at: target)
        guard others.map(\.id) != items.map(\.id) else { return }
        items = others
        updatedAt = now
    }

    public mutating func skipSet(item index: Int, set setIndex: Int, now: Date = Date()) {
        guard items.indices.contains(index), items[index].sets.indices.contains(setIndex) else { return }
        items[index].sets[setIndex].skipped = true
        items[index].putCardioClockAway()
        undo = nil
        updatedAt = now
    }

    public mutating func skip(item index: Int, now: Date = Date()) {
        guard items.indices.contains(index) else { return }
        items[index].skipped = true
        items[index].putCardioClockAway()
        if rest?.itemID == items[index].id { rest = nil }
        undo = nil
        updatedAt = now
    }

    /// Whether to stop and ask before mobility: it's next, none of it is begun, and doing it would run
    /// past the time the person set aside. Plans saved before the budget was kept never ask. Asked at
    /// the moment mobility was reached (`mobilityReached(since:)`), so it's settled once: reached with
    /// time for it, it runs like any other block however long the rest before it, and the hour passing
    /// partway through a drill never interrupts it.
    public func mobilityAsks(now: Date) -> Bool {
        guard let budget = plan.minutesBudget, let current, items[current.item].plan.block == .cooldown else { return false }
        // Once begun it isn't interrupted.
        guard !mobilityBegun else { return false }
        return now.timeIntervalSince(startedAt) + mobilitySeconds > Double(budget * 60)
    }

    /// When the person reached the mobility block, the moment `mobilityAsks(now:)` is asked at: `earlier`
    /// while they're still there, else the time of the change that brought them (`updatedAt`); nil
    /// anywhere else, so coming back to it later (an undo, then the set again) is a new arrival. It isn't
    /// part of the session's record: each device keeps its own, as it does the answer.
    public func mobilityReached(since earlier: Date?) -> Date? {
        guard let current, items[current.item].plan.block == .cooldown else { return nil }
        return earlier ?? updatedAt
    }

    /// Whether mobility has begun: a drill logged or skipped, a set of one or the whole of it. Begun, it
    /// isn't interrupted by the question, and it counts in the timeline's Done by.
    public var mobilityBegun: Bool {
        items.contains { $0.plan.block == .cooldown && ($0.skipped || $0.sets.contains { $0.logged != nil || $0.skipped }) }
    }

    /// Whether any mobility was done: a set of it logged. A drill skipped, one set at a time or whole,
    /// took no time, so it doesn't count.
    public var loggedMobility: Bool {
        items.contains { $0.plan.block == .cooldown && $0.sets.contains { $0.logged != nil } }
    }

    /// "You're at 0:55. Mobility is about 10 more minutes." Never "0 more": a drill left is a minute at least.
    public func mobilityPromptText(now: Date) -> String {
        let elapsed = max(0, Int(now.timeIntervalSince(startedAt) / 60))
        let clock = "\(elapsed / 60):\(String(format: "%02d", elapsed % 60))"
        let more = max(1, MobilityBlock.minutes(Int(mobilitySeconds)))
        return "You're at \(clock). Mobility is about \(more) more \(more == 1 ? "minute" : "minutes")."
    }

    /// Skips what's left of mobility, each drill through `skip(item:now:)` so the other device gets the
    /// same per-item changes. Returns the ids it skipped.
    @discardableResult
    public mutating func skipMobility(now: Date = Date()) -> [UUID] {
        var skipped: [UUID] = []
        for index in items.indices where items[index].plan.block == .cooldown && !items[index].isDone {
            skipped.append(items[index].id)
            skip(item: index, now: now)
        }
        return skipped
    }

    /// What's left of mobility, by the block's one estimate (`MobilityBlock`).
    private var mobilitySeconds: TimeInterval {
        let open = items.filter { $0.plan.block == .cooldown && !$0.isDone }
        return TimeInterval(
            open.reduce(0) { total, item in
                total + MobilityBlock.seconds(sets: item.sets.filter(\.isOpen).count, hold: item.plan.seconds, reps: item.plan.repRange.middle)
            })
    }

    public mutating func addSet(item index: Int, now: Date = Date()) {
        guard items.indices.contains(index), items[index].takesMoreSets else { return }
        let last = items[index].sets.last { $0.prescription.kind.countsAsWork }
        var prescription =
            last?.prescription ?? SetPrescription(kind: .working, loadKg: nil, targetReps: items[index].plan.repRange.middle, targetRIR: 2)
        if prescription.kind == .repOut {
            prescription.kind = .working
            prescription.targetRIR = 1
        }
        // One more straight set: a rest-pause or drop set stood in for two sets, not a pattern to repeat.
        prescription.style = nil
        prescription.parts = nil
        if let logged = last?.logged { prescription.loadKg = logged.loadKg }
        items[index].sets.insert(LiveSet(prescription: prescription), at: items[index].placeForAnotherSet)
        items[index].skipped = false
        undo = nil
        updatedAt = now
    }

    /// Swaps an exercise for the rest of the session; open sets are prescribed afresh from its own history.
    /// A rest-pause or drop set still to do asks the rule again: the new exercise gets its own style, or
    /// straight sets when it isn't safe to take to failure or has no weight to work from.
    public mutating func swap(item index: Int, to exercise: Exercise, environment: SessionEnvironment, now: Date = Date()) {
        guard items.indices.contains(index), items[index].mobilityTest == nil else { return }
        if items[index].plan.conditioning != nil { return swapConditioning(item: index, to: exercise, environment: environment, now: now) }
        var item = items[index]
        let open = item.sets.filter { $0.isOpen && $0.prescription.kind.countsAsWork }
        let fast = item.sets.count { $0.isOpen && $0.prescription.kind == .fast }
        // A styled set stood in for two: the new exercise has as many sets to do as the old one had.
        let target = SlotTarget(
            sets: max(1, open.map(\.prescription.volumeSets).reduce(0, +)), repRange: item.plan.repRange,
            targetRIR: open.first?.prescription.targetRIR ?? 2, deload: open.first?.prescription.kind == .deload,
            strength: item.plan.strength == true)
        let history = environment.history[exercise.id] ?? []
        let increments = environment.increments(for: exercise)
        let context = ProgressionContext(
            exercise: exercise, increments: increments, trust: environment.trust, phase: environment.phase,
            bodyweightKg: environment.bodyweightKg, history: history)
        var prescription = Progression.prescribe(target, context)
        if open.contains(where: { $0.prescription.style != nil }), !history.isEmpty, let style = SetStyles.style(for: exercise) {
            prescription.sets = SetStyles.styled(prescription.sets, style: style, increments: increments)
        }
        let planned = item.plan.substitutedFor ?? item.exerciseID
        item.plan.substitutedFor = planned == exercise.id ? nil : planned
        item.exerciseID = exercise.id
        item.sets.removeAll { $0.isOpen }
        // Swapped before anything was done or skipped: the new exercise warms up its own way.
        var warmups: [SetPrescription] = []
        if item.sets.isEmpty, let first = prescription.sets.first, first.kind != .findingWeight, let load = first.loadKg {
            warmups = Warmup.sets(
                to: load, reps: first.targetReps, targetRIR: first.targetRIR, exercise: exercise, role: item.plan.role,
                increments: increments)
        }
        // Its own fast sets, if it takes them and the work it replaces had any.
        let fastSets =
            fast > 0
            ? FastSets.sets(fast, after: prescription, exercise: exercise, increments: increments, bodyweightKg: environment.bodyweightKg) : []
        // Swapped with only the fast sets left, the work is done: one more set of it would be a new exercise for nothing.
        let work = open.isEmpty && !fastSets.isEmpty ? [] : prescription.sets
        item.sets += (warmups + work + fastSets).map { LiveSet(prescription: $0) }
        item.plan.note = prescription.reason
        item.verified = false
        items[index] = item
        undo = nil
        updatedAt = now
    }

    /// Logs a cardio piece: its minutes, the numbers confirmed after it, and what it had asked for. Once: one already logged
    /// stays as it is (`correctConditioning` puts it right). `doneAt` is when it ended, where the numbers took a while to
    /// confirm after it: the session has only moved on `now`.
    public mutating func logConditioning(
        item index: Int, minutes: Int, averageHeartRate: Double?, zoneMinutes: [Int: Double], result: CardioResult? = nil, doneAt: Date? = nil,
        now: Date = Date()
    ) {
        guard items.indices.contains(index), items[index].conditioning == nil else { return }
        let zone = items[index].plan.conditioning?.zones.lowerBound ?? 2
        let target = items[index].plan.conditioning?.target
        items[index].conditioning = ConditioningLog(
            exerciseID: items[index].exerciseID, minutes: minutes,
            averageHeartRate: averageHeartRate, zoneMinutes: zoneMinutes, zone: zone, numbers: result?.numbers, setting: result?.setting,
            rating: result?.rating, seconds: result?.seconds, asked: target?.numbers, counts: target?.counts)
        for s in items[index].sets.indices where items[index].sets[s].isOpen {
            items[index].sets[s].logged = LoggedSet(
                exerciseID: items[index].exerciseID, date: doneAt ?? now, kind: .working, loadKg: 0, reps: 1,
                seconds: minutes * 60)
        }
        items[index].putCardioClockAway()
        _ = stopRunningCardio(besides: index, at: doneAt ?? now)
        rest = nil
        undo = nil
        updatedAt = now
    }

    /// Logs the sauna or steam room: minutes, the thermometer, and how it felt.
    public mutating func logHeat(item index: Int, minutes: Double, temperatureC: Double?, rating: SetRating?, now: Date = Date()) {
        guard items.indices.contains(index) else { return }
        let start = now.addingTimeInterval(-minutes * 60)
        let readings = heartRateSamples.filter { $0.date >= start && $0.date <= now }.map(\.bpm)
        items[index].heat = HeatLog(
            exerciseID: items[index].exerciseID, date: now, minutes: minutes, temperatureC: temperatureC,
            rating: rating, averageHeartRate: readings.isEmpty ? nil : readings.reduce(0, +) / Double(readings.count),
            peakHeartRate: readings.max())
        for s in items[index].sets.indices where items[index].sets[s].isOpen {
            items[index].sets[s].logged = LoggedSet(
                exerciseID: items[index].exerciseID, date: now, kind: .working, loadKg: 0, reps: 1,
                rating: nil, seconds: Int(minutes * 60))
        }
        _ = stopRunningCardio(besides: index, at: now)
        rest = nil
        undo = nil
        updatedAt = now
    }

    // MARK: Rest

    /// The rest after one of an item's sets, just done: a warm-up's is a breather, and so is a fast set's.
    mutating func startRest(after index: Int, set setIndex: Int, now: Date) {
        let item = items[index]
        let kind = item.sets[setIndex].prescription.kind
        let warmup = kind == .warmup
        startRest(after: index, warmup: warmup, now: now)
        // A fast set doesn't need the work's rest: it took little out of anyone.
        if kind == .fast, var state = rest, state.plan.target > FastSets.restSeconds {
            state.plan = RestPlan(target: FastSets.restSeconds, minimum: 0, heartRateGuided: false)
            state.endsAt = now.addingTimeInterval(TimeInterval(FastSets.restSeconds))
            // Not a full rest, so no drill in it.
            state.filler = nil
            rest = state
        }
        // Warm-ups need only a short breather. The last one, at or near the working weight, gets
        // half the work's rest, so the first work set doesn't start tired from it.
        guard warmup, var state = rest else { return }
        let next = item.sets.indices.first { $0 > setIndex && item.sets[$0].isOpen }
        let beforeWork = next.map { item.sets[$0].prescription.kind != .warmup } ?? false
        let breather = beforeWork ? max(45, item.plan.rest.target / 2) : 45
        if state.plan.target > breather {
            state.plan = RestPlan(target: breather, minimum: 0, heartRateGuided: false)
            state.endsAt = now.addingTimeInterval(TimeInterval(breather))
            rest = state
        }
    }

    /// The rest after a set of the item at `index`; `warmup` when the set was a warm-up.
    public mutating func startRest(after index: Int, warmup: Bool = false, environment: SessionEnvironment, now: Date = Date()) {
        startRest(after: index, warmup: warmup, now: now)
    }

    private mutating func startRest(after index: Int, warmup: Bool, now: Date) {
        let item = items[index]
        // Within a superset, move straight to the partner: on to its warm-ups, or to the work set that
        // answers this one. The last warm-up before the pairing starts keeps its breather (`log`), so
        // the first work set isn't done straight off it, and the pair's last lift in a round is
        // followed by its full rest: the first lift has had only its partner's set to recover in.
        if let group = item.plan.supersetGroup, let current, current.item != index, items[current.item].plan.supersetGroup == group,
            warmup ? items[current.item].sets[current.set].prescription.kind == .warmup : workDone(current.item) < workDone(index)
        {
            rest = RestState(
                started: now, plan: RestPlan(target: PlannedItem.partnerRestSeconds, minimum: 0, heartRateGuided: false), itemID: item.id,
                endsAt: now.addingTimeInterval(TimeInterval(PlannedItem.partnerRestSeconds)), preSetHeartRate: nil, filler: nil)
            return
        }
        let plan = item.plan.rest
        guard plan.target > 0, !isComplete else {
            rest = nil
            return
        }
        let preSet = heartRateSamples.last { $0.date <= now.addingTimeInterval(-30) }?.bpm
        // A warm-up's breather is barely time to change the weight.
        rest = RestState(
            started: now, plan: plan, itemID: item.id, endsAt: now.addingTimeInterval(TimeInterval(plan.target)),
            preSetHeartRate: preSet, filler: warmup ? nil : restFiller(for: index))
    }

    /// The drill for an exercise's full rests: its own, or in a superset its partner's, since the
    /// pair has one full rest between them.
    private func restFiller(for index: Int) -> String? {
        let plan = items[index].plan
        guard plan.restFiller == nil, let group = plan.supersetGroup else { return plan.restFiller }
        return items.lazy.filter { $0.plan.supersetGroup == group }.compactMap(\.plan.restFiller).first
    }

    /// Ends the rest: skipped, recovered, or the next exercise taken first. When the next set is the
    /// same exercise's and the rest was shorter than its reps assumed, they're worked out again.
    public mutating func endRest(now: Date = Date()) {
        if let rest, let current, items[current.item].id == rest.itemID, items[current.item].plan.supersetGroup == nil {
            items[current.item].retarget(next: current.set, restTaken: Self.seconds(from: rest.started, to: now))
        }
        rest = nil
        updatedAt = now
    }

    public mutating func extendRest(by seconds: Int, now: Date = Date()) {
        guard var state = rest else { return }
        state.endsAt = max(now, state.endsAt).addingTimeInterval(TimeInterval(seconds))
        rest = state
        updatedAt = now
    }

    /// Feeds live heart rate (Watch). Returns true when a heart-rate-guided rest has recovered while
    /// it's still running: once its time is up the person is already on the next set, though the
    /// session keeps the rest until that set is logged (its rest is timed from it).
    @discardableResult
    public mutating func record(heartRate bpm: Double, zones: HeartRateZones, now: Date = Date()) -> Bool {
        heartRateSamples.append(HeartRatePoint(date: now, bpm: bpm))
        if heartRateSamples.count > 4000 { heartRateSamples.removeFirst(heartRateSamples.count - 4000) }
        guard let state = rest, now < state.endsAt else { return false }
        let elapsed = Self.seconds(from: state.started, to: now)
        return Rest.recovered(heartRate: bpm, preSet: state.preSetHeartRate, zones: zones, elapsed: elapsed, plan: state.plan)
    }

    /// Minutes in each heart-rate zone between two times: each reading counts until the next, and
    /// a gap over 15 s (the sensor dropping out) counts 15 s.
    public func zoneMinutes(from start: Date, to end: Date, zones: HeartRateZones) -> [Int: Double] {
        let samples = heartRateSamples.filter { $0.date >= start && $0.date <= end }
        var minutes: [Int: Double] = [:]
        for (index, sample) in samples.enumerated() {
            let next = index + 1 < samples.count ? samples[index + 1].date : end
            let seconds = min(max(0, next.timeIntervalSince(sample.date)), 15)
            minutes[zones.zone(for: sample.bpm), default: 0] += seconds / 60
        }
        return minutes
    }

    public func averageHeartRate(from start: Date, to end: Date) -> Double? {
        let samples = heartRateSamples.filter { $0.date >= start && $0.date <= end }
        return samples.isEmpty ? nil : samples.map(\.bpm).reduce(0, +) / Double(samples.count)
    }

    // MARK: Finish

    /// The finished session, its day kept in the time zone it was done in. Not for an app to call: what ends a session is
    /// `SessionEnding`, which first logs a cardio piece nobody rated.
    func record(feedback: SessionFeedback?, now: Date = Date(), timeZone: TimeZone = .current) -> SessionRecord {
        var exercises: [ExerciseLog] = []
        var conditioning: [ConditioningLog] = []
        let samples = heartRateSamples.map { (date: $0.date, bpm: $0.bpm) }
        for item in items {
            if let c = item.conditioning { conditioning.append(c) }
            guard item.plan.isStrength else { continue }
            var sets = item.loggedSets
            guard !sets.isEmpty else { continue }
            if !samples.isEmpty {
                for i in sets.indices where sets[i].kind.countsAsWork {
                    if let hrr = HeartRateRecovery.drop(samples: samples, setEnd: sets[i].date) {
                        sets[i].heartRatePeak = hrr.peak
                        sets[i].heartRateDrop60 = hrr.drop
                    }
                }
            }
            // A swap partway through leaves the first exercise's sets in the item: each exercise
            // keeps its own log, so its history and progression never see the other's loads. With nothing to
            // stand in for, the item is on the planned one, which it may have come back to from a stand-in.
            let planned = item.plan.substitutedFor ?? item.exerciseID
            for group in sets.groupedByExercise() {
                exercises.append(
                    ExerciseLog(
                        slotID: item.plan.slotID, exerciseID: group.exerciseID, sets: group.sets,
                        substitutedFor: group.exerciseID == planned ? nil : planned))
            }
        }
        let average = samples.isEmpty ? nil : samples.map(\.bpm).reduce(0, +) / Double(samples.count)
        // Heat is kept apart from lifting: it isn't a set, and its rating isn't a rating of strength.
        let heat = items.filter { $0.plan.role == .recovery }.compactMap { item -> HeatLog? in
            if let heat = item.heat { return heat }
            // Timed on the Watch, without a thermometer reading.
            guard let done = item.loggedSets.last, let seconds = done.seconds, seconds > 0 else { return nil }
            return HeatLog(exerciseID: item.exerciseID, date: done.date, minutes: Double(seconds) / 60, temperatureC: nil, rating: nil)
        }
        var record = SessionRecord(
            id: id, start: startedAt, end: now, title: plan.title, mesocycleID: plan.mesocycleID, dayID: plan.dayID,
            planned: plan.mesocycleID != nil, deload: plan.deload, exercises: exercises, conditioning: conditioning,
            mobility: mobilityDone.filter { id in !items.contains { $0.exerciseID == id && $0.plan.role == .recovery } },
            feedback: feedback, device: device, averageHeartRate: average, heat: heat.isEmpty ? nil : heat,
            timeZoneID: timeZone.identifier, updatedAt: now)
        record.mobilityTests = tests(on: record.day)
        return record
    }
}

extension LiveItem {
    /// The style of a rest-pause or drop set still to do: the pill or eyebrow that names the exercise's set says it.
    public var openStyle: SetStyle? { sets.first { $0.isOpen && $0.prescription.style != nil }?.prescription.style }
}
