import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// Health Connect. Kotlin says what's on the phone and what's allowed (`healthJSON`), is told what to read and from when, and hands that over
// as it was read (`takeHealthJSON`). What a night is, what counts and what's new are `HealthMath`'s and LiftEngine's, as on iOS. The values are
// held in memory beside the records and go into the same analysis; other apps' workouts are saved as outside activities.
//
// The log hears of kinds, counts and errors, and never a value, a date or a workout's name.

extension LiftApp {
    typealias HealthKind = HealthStanding.Kind

    /// What this handle has of Health Connect.
    struct Health {
        var values = HealthValues()
        /// The person's, as Kotlin last sent it.
        var choice = HealthChoice()
        /// Whether a look has brought it, which one that couldn't tell of Health Connect has too.
        var knowsChoice = false
        /// Whether they've ever connected it, or allowed something without that (`KeptHealth.asked`).
        var isAsked = false
        /// How things stood at the last look that could tell; nil until there has been one.
        var standing: HealthStanding?
        /// What was allowed at that look, and none where Health Connect isn't used.
        var allowed: Set<HealthKind> = []
        /// When a reading was last asked for, and the kinds that were in it.
        var lastRead: Date?
        var planned: Set<HealthKind> = []
        /// The last reading that was asked for, and whether it's still to come. The number never goes back, so one that's late is known.
        var ticket = 0
        var isAwaited = false
        /// Whether steps have been read: until then there's no telling what they're waiting for.
        var stepsCame = false
        /// The workouts that aren't wanted, by the ids they came with: this app's own, and ones that can't be. Each is said to be known from
        /// then on, or it would use up one of the hundred that a reading looks into.
        var unwanted: Set<String> = []
        /// Those that came before the person was set up, until they are: how hard one was goes by their year of birth, and a workout is
        /// taken in once.
        var held: [HealthWorkout] = []
        /// What's to be saved there and deleted.
        var writing = HealthWriting()
        /// `-seedSampleData`: the sample lifter's steps stand in while there are none.
        var hasSampleSteps = false

        /// Keeps to what's allowed: what a kind gave goes with its permission, and allowed again it's one that hasn't been read. With none left,
        /// a reading that's still to come is of no use, and the next one is due at once.
        mutating func allow(_ kinds: Set<HealthKind>) {
            for kind in HealthKind.allCases where !kinds.contains(kind) { values.drop(kind) }
            allowed = kinds
            planned.formIntersection(kinds)
            if !kinds.contains(.steps) { stepsCame = false }
            // They aren't in the person's log yet.
            if !kinds.contains(.workouts) { held = [] }
            if !kinds.contains(where: \.isRead) { forgetReading() }
        }

        /// Lets go of all that was read, for a restore or an erase: it's read again at the next look, over the records there are then. What's
        /// still to be written goes by those too.
        mutating func forget() {
            writing.recordsChanged()
            values = HealthValues()
            stepsCame = false
            unwanted = []
            forgetReading()
        }

        private mutating func forgetReading() {
            held = []
            isAwaited = false
            lastRead = nil
            planned = []
        }

        /// Whether `allowed` is what the person allows: not before a look could tell, and not while Health Connect is missing, which it is for a
        /// moment whenever it's updated.
        var knowsAllowed: Bool { standing.map { $0.state != .missing } ?? false }

        func steps(on today: Day) -> [StepDay] {
            if values.steps.isEmpty, hasSampleSteps { return SampleLifter.steps(today: today) }
            return values.steps.map { StepDay(day: $0.key, steps: $0.value) }.sorted { $0.day < $1.day }
        }
    }

    /// What Kotlin keeps for the person between launches: in its preferences, since it's this phone's and no record. `asked` is whether Health
    /// Connect's sheet has been answered, or something allowed without it.
    private struct KeptHealth: Codable {
        var disconnected = false
        var saves: Bool?
        var asked = false

        init(disconnected: Bool = false) { self.disconnected = disconnected }

        /// What isn't in it is as before it was chosen: a line kept by a version that had less to keep still reads.
        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            disconnected = try c.decodeIfPresent(Bool.self, forKey: .disconnected) ?? false
            saves = try c.decodeIfPresent(Bool.self, forKey: .saves)
            asked = try c.decodeIfPresent(Bool.self, forKey: .asked) ?? false
        }

        /// One that can't be read is taken for a disconnect: reading less than the person wants is a tap to mend, and more isn't.
        static func read(_ text: String?) -> KeptHealth {
            guard let text else { return KeptHealth() }
            do {
                return try JSONDecoder().decode(KeptHealth.self, from: Data(text.utf8))
            } catch {
                LiftApp.log.error("Couldn't read what was chosen about Health Connect: \(LogWords.of(error), privacy: .public)")
                return KeptHealth(disconnected: true)
            }
        }

        var choice: HealthChoice {
            get { HealthChoice(isDisconnected: disconnected, saves: saves) }
            set { (disconnected, saves) = (newValue.isDisconnected, newValue.saves) }
        }
    }

    private enum HealthChange: String {
        case look, asked, disconnect, saves
    }

    // MARK: How things stand

    /// How things stand with Health Connect after a look, and what the person has chosen (a `HealthRequest`), as `BridgeJSON` of a
    /// `HealthAnswer`: with what to read when a reading is due. Each request says how things are to be, so one sent twice is as one.
    ///
    /// What a kind gave goes when it's no longer allowed, and all of it with a disconnect; the workouts that came in stay, being the
    /// person's log. A look that couldn't tell changes nothing.
    public func healthJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: HealthRequest = try Self.decode(requestJSON)
        let change: HealthChange = try Self.named(request.kind, "look at Health Connect")
        var availability: HealthStanding.Availability?
        if let said = request.availability { availability = try Self.named(said, "availability") }
        var granted: Set<HealthKind>?
        if let said = request.granted { granted = try Self.kinds(said) }
        var kept = KeptHealth.read(request.kept)
        switch change {
        case .look: break
        case .asked:
            // It turns saving on, as on iOS. Asked for more kinds, the switch stays as the person has it.
            if !kept.asked || kept.choice.saves == nil || kept.choice.isDisconnected { kept.choice.connect() }
            kept.asked = true
        case .disconnect: kept.choice.disconnect()
        case .saves:
            guard let on = request.on else { throw .invalidRequest("The switch is on or off") }
            kept.choice.setSaves(on)
        }
        // Allowed in Health Connect's own pages, or on a sheet this app didn't live to see answered. Taken back, it's been turned down.
        if granted?.isEmpty == false { kept.asked = true }
        try restoreLive(moment)
        let before = try healthShown(moment)
        try judgeWrites(moment)
        (health.choice, health.knowsChoice, health.isAsked) = (kept.choice, true, kept.asked)
        let standing = HealthStanding(availability: availability, granted: granted, asked: kept.asked, choice: kept.choice)
        if let standing {
            health.standing = standing
            health.allow(standing.state == .connected || standing.state == .savingOff ? granted ?? [] : [])
        } else if health.standing?.state == .disconnected {
            // They've just connected again, and how that went couldn't be told.
            health.standing = nil
        }
        // It's a no to what waits as well, on disk too.
        if kept.choice.isDisconnected { forgetWaiting() }
        try settle(since: before, moment)
        let state = try current(moment)
        let plan = standing == nil ? nil : try healthPlan(force: request.force, state, moment)
        let link = health.standing.map {
            HealthLinkView(
                state: $0.state.rawValue, saves: health.choice.savingIsOn(synced: state.settings.saveToHealth),
                notAllowed: $0.notAllowed.map(\.rawValue))
        }
        return BridgeJSON.string(HealthAnswer(status: status(moment), link: link, keep: BridgeJSON.string(kept), read: plan))
    }

    /// Why Today has no aim for the steps, where there's something to say of it: nothing where Health Connect isn't, or before it's known.
    func stepsWaiting(_ state: ReadState, _ moment: Moment) -> StepsWaiting? {
        guard let analysis = state.analysis, analysis.steps == nil else { return nil }
        if !health.steps(on: moment.today).isEmpty { return .week }
        switch health.standing?.state {
        case nil, .unavailable, .missing: return nil
        case .disconnected, .notAsked: return .connect
        case .refused: return .notAllowed
        case .connected, .savingOff:
            guard health.allowed.contains(.steps) else { return .notAllowed }
            return health.stepsCame ? .week : nil
        }
    }

    /// Whether the steps, or why there are none, are still to come. A look that couldn't tell and a reading that failed are over all the same.
    func stepsPending(_ state: ReadState, _ moment: Moment) -> Bool {
        guard state.analysis?.steps == nil, stepsWaiting(state, moment) == nil else { return false }
        guard health.standing != nil else { return !health.knowsChoice }
        return readsFromHealth(.steps) && (health.isAwaited || health.lastRead == nil)
    }

    /// Whether the kind comes from Health Connect as things stand.
    func readsFromHealth(_ kind: HealthKind) -> Bool {
        switch health.standing?.state {
        case .connected, .savingOff: health.allowed.contains(kind)
        case nil, .unavailable, .missing, .disconnected, .notAsked, .refused: false
        }
    }

    /// What a screen shows by Health Connect.
    private struct HealthShown {
        var values: HealthValues
        var waiting: StepsWaiting?
        var pending: Bool
    }

    private func healthShown(_ moment: Moment) throws(LiftCoreError) -> HealthShown {
        let state = try current(moment)
        return HealthShown(values: health.values, waiting: stepsWaiting(state, moment), pending: stepsPending(state, moment))
    }

    /// The analysis again if there's news in the values, and the revision on if a screen shows something else for it.
    private func settle(since before: HealthShown, _ moment: Moment) throws(LiftCoreError) {
        let hasNews = health.values != before.values
        if hasNews { try analyseAgain(moment) }
        let shown = try healthShown(moment)
        if hasNews || shown.waiting != before.waiting || shown.pending != before.pending { revision += 1 }
    }

    private static func kinds(_ names: some Sequence<String>) throws(LiftCoreError) -> Set<HealthKind> {
        var kinds: Set<HealthKind> = []
        for name in names { kinds.insert(try named(name, "kind")) }
        return kinds
    }

    // MARK: What to read

    /// What to read of what's allowed, with a ticket of its own: when it's asked for (`force`), ten minutes after the last, or at once where
    /// a kind is allowed that wasn't in that, since the person has just been to allow it.
    ///
    /// The ten minutes are by the phone's clock, as on iOS: set back, the next reading waits until it has come round again.
    private func healthPlan(force: Bool, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) -> HealthPlan? {
        let kinds = health.allowed.filter(\.isRead)
        guard force || HealthWindows.isDue(last: health.lastRead, now: moment.now) || !kinds.isSubset(of: health.planned) else { return nil }
        let newest = [HealthKind.weight, .bodyFat, .vo2Max, .restingHeartRate].filter(kinds.contains)
        guard !newest.isEmpty || !kinds.isDisjoint(with: [.sleep, .hrv, .steps, .workouts]) else { return nil }
        let first = moment.today.adding(days: -HealthWindows.recoveryDays)
        // The first night starts at noon the day before. One day more, for a sleep across that noon: it's by its start that it's found.
        let sleepFrom = first.adding(days: -2).at(hour: 12, minute: 0, timeZone: moment.zone)
        let workoutsFrom = moment.calendar.date(byAdding: .day, value: -HealthWindows.workoutDays, to: moment.now) ?? moment.now
        let input = state.profile.map { liftState(state, profile: $0, moment) }
        health.ticket += 1
        health.isAwaited = true
        health.lastRead = moment.now
        health.planned = kinds
        return HealthPlan(
            ticket: health.ticket, newest: newest.map(\.rawValue), sleepFromMillis: kinds.contains(.sleep) ? sleepFrom.wholeMilliseconds : nil,
            daysFromMillis: kinds.isDisjoint(with: [.hrv, .restingHeartRate]) ? nil : first.date(timeZone: moment.zone).wholeMilliseconds,
            workoutsFromMillis: kinds.contains(.workouts) ? workoutsFrom.wholeMilliseconds : nil,
            stepsFrom: kinds.contains(.steps) ? HealthWindows.stepsSince(input, today: moment.today).iso : nil,
            known: kinds.contains(.workouts) ? try knownWorkouts(state, since: workoutsFrom) : [])
    }

    /// The workouts not to be looked into, as Health Connect writes its ids. A little further back than is read, for a clock in between.
    private func knownWorkouts(_ state: ReadState, since: Date) throws(LiftCoreError) -> [String] {
        let recent = state.activities.filter { $0.start > since.addingTimeInterval(-86_400) }.compactMap(HealthWorkouts.healthID)
        let ids = try deletedActivities().union(recent).map { $0.uuidString.lowercased() }
        return health.unwanted.union(ids).sorted()
    }

    /// Among them the workouts that came in and that the person deleted here.
    private func deletedActivities() throws(LiftCoreError) -> Set<UUID> {
        do {
            return try database.deletedIDs(ActivityRecord.self)
        } catch {
            throw LiftCoreError(error)
        }
    }

    // MARK: What was read

    /// Takes what was read (a `HealthReading`), as `BridgeJSON` of the `AppStatus` after it: its revision is one on where a screen shows
    /// anything else for it. A reading that isn't the last one asked for, or has been taken, is let go of: the person may have disconnected
    /// meanwhile, or restored a backup.
    ///
    /// What couldn't be read, or was cut short, is no news: what was known of it stands. Workouts that can't be saved are `.storage`, with
    /// the rest taken, and come again with the next reading.
    public func takeHealthJSON(readingJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let reading: HealthReading = try Self.decode(readingJSON)
        let failed = try Self.kinds(reading.failed)
        var wholeFrom: [HealthKind: Date] = [:]
        for (name, millis) in reading.wholeFromMillis { wholeFrom[try Self.named(name, "kind")] = Date(millis: millis) }
        try restoreLive(moment)
        try refresh(moment)
        guard health.isAwaited, reading.ticket == health.ticket else { return BridgeJSON.string(status(moment)) }
        let before = try healthShown(moment)
        health.isAwaited = false
        // Allowed when it was asked for and at the last look since. One that failed can be among those cut short too: it has nothing here.
        let kinds = health.planned.subtracting(failed)
        let odd = health.values.take(reading, of: kinds, wholeFrom: wholeFrom, calendar: moment.calendar)
        for (kind, count) in odd { Self.log.notice("Health Connect: left out \(count) of \(kind.rawValue, privacy: .public), which can't be") }
        if kinds.contains(.steps) { health.stepsCame = true }
        var refusal: LiftCoreError?
        if kinds.contains(.workouts) {
            do {
                try takeWorkouts(reading.workouts, moment)
            } catch {
                refusal = error
            }
        }
        try settle(since: before, moment)
        if let refusal { throw refusal }
        return BridgeJSON.string(status(moment))
    }

    /// Saves the workouts that are new, as iOS's `importOutside` does. This app's own are left alone, and so is one the person has deleted
    /// here: its record is stamped with when it happened, so the store has the newer copy of it.
    private func takeWorkouts(_ workouts: [HealthWorkout], _ moment: Moment) throws(LiftCoreError) {
        let state = try current(moment)
        guard state.profile != nil else {
            let newer = Set(workouts.map(\.id))
            health.held = workouts + health.held.filter { !newer.contains($0.id) }
            return
        }
        health.held = []
        var outside: [ActivityLog] = []
        var odd = 0
        for workout in workouts {
            if workout.source.hasPrefix(Self.ownPackage) {
                health.unwanted.insert(workout.id)
            } else if let log = ActivityLog(workout, profile: state.profile, zone: moment.zone) {
                outside.append(log)
            } else {
                health.unwanted.insert(workout.id)
                odd += 1
            }
        }
        if odd > 0 { Self.log.notice("Health Connect: left out \(odd) of workouts, which can't be") }
        let new = HealthWorkouts.newWorkouts(outside, known: state.activities)
        guard !new.isEmpty else { return }
        let deleted = try deletedActivities()
        let refused = try take(new.filter { !deleted.contains($0.id) })
        health.unwanted.formUnion(refused.map { $0.uuidString.lowercased() })
    }

    /// The workouts that came before the person was set up, now that they are. Setting up doesn't fail for them: they're read again.
    func takeHeldWorkouts(_ moment: Moment) {
        guard !health.held.isEmpty else { return }
        do {
            try takeWorkouts(health.held, moment)
        } catch {
            Self.log.error("Couldn't save the workouts read during setup: \(LogWords.of(error), privacy: .public)")
        }
    }

    /// What the ids of this app's installs begin with. What it saved itself isn't another app's.
    static let ownPackage = "dev.svindland.stadig.lift"
}

extension LiftApp.Moment {
    /// Where every day of it is read.
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }
}
