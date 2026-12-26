import ExerciseLibrary
import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine

/// The session in progress is read from its file at every launch, so a number in it that no session has stopped the app again each time it
/// was opened. Each is held to what there can be where it's read. One the app saved comes back as it was.
@Suite("Damaged session in progress")
struct DamagedSessionTests {
    // MARK: What there is

    @Test func whatTheAppSavedComesBackAsItWas() throws {
        for live in [try session(), SavedFixture.liveSession] { #expect(try again(live) == live) }
    }

    @Test func aRealSetIsKept() throws {
        for kg in [0, 0.5, 1.25, 80, 227.5, 10_000] { #expect(try read(set, "loadKg", .number(kg)).loadKg == kg) }
        for reps in [0, 1, 8, 100, 10_000] { #expect(try read(set, "targetReps", .whole(reps)).targetReps == reps) }
        for reserve in [0, 0.5, 2, 5, 100] { #expect(try read(set, "targetRIR", .number(reserve)).targetRIR == reserve) }
        for seconds in [0, 30, 900, 86_400] {
            #expect(try read(set, "seconds", .whole(seconds)).seconds == seconds)
            #expect(try read(item, "seconds", .whole(seconds)).seconds == seconds)
            #expect(try read(rest, "target", .whole(seconds)).target == seconds && read(rest, "minimum", .whole(seconds)).minimum == seconds)
            #expect(try read(fatigue, "restSeconds", .whole(seconds)).restSeconds == seconds)
        }
        for reps in [1, 8.5, 30, 10_100] { #expect(try read(fatigue, "capacity", .number(reps)).capacity == reps) }
        for reserve in [0, 1, 3.5, 100] {
            #expect(try read(fatigue, "reserve", .number(reserve)).reserve == reserve && read(fatigue, "aim", .number(reserve)).aim == reserve)
        }
        for scale in [0.6, 0.85, 1.1] { #expect(try read(fatigue, "scale", .number(scale)).scale == scale) }
    }

    @Test func aRealPlanIsKept() throws {
        let plan = try session().plan
        for week in [0, 1, 11, 519] { #expect(try read(plan, "week", .whole(week)).week == week) }
        for minutes in [0, 20, 60, 180, 1_440] { #expect(try read(plan, "minutesBudget", .whole(minutes)).minutesBudget == minutes) }
    }

    @Test func aRealPieceOfCardioIsKept() throws {
        for amount in [0, 0.5, 5.6, 150, 42_195, 1_000_000] {
            #expect(try read(CardioNumbers(intensity: 8, amount: 50), "amount", .number(amount)).amount == amount)
            #expect(try read(CardioNumbers(intensity: 8, amount: 50), "intensity", .number(amount)).intensity == amount)
            #expect(try read(done, "setting", .number(amount)).setting == amount)
            for field in ["intensity", "amount", "setting"] {
                #expect(try written(read(target, field, .number(amount)))[field] == written(CardioNumbers(intensity: amount, amount: 0))["intensity"])
            }
        }
        for seconds in [0, 59, 1_500, 100_000_000] { #expect(try read(done, "seconds", .whole(seconds)).seconds == seconds) }
        for exercise in ExerciseLibrary.bundled {
            guard let spec = exercise.conditioning?.progression else { continue }
            var piece = target
            piece.spec = spec
            #expect(try again(piece) == piece, "\(exercise.id)")
        }
    }

    /// A clock set right part-way through, or a session left open for months, leaves dates far apart. They're real.
    @Test func realDatesAreKept() throws {
        var live = try session()
        for days in [-400, -1, 1, 30, 1_000] as [Double] {
            live.items[0].sets[0].logged?.date = SavedFixture.start.addingTimeInterval(days * 86_400)
            live.items[3].cardioStarted = SavedFixture.start.addingTimeInterval(days * 86_400 + 60)
            live.rest?.endsAt = SavedFixture.start.addingTimeInterval(days * 86_400 + 90)
            live.updatedAt = SavedFixture.start.addingTimeInterval(days * 86_400 + 120)
            #expect(try again(live) == live, "\(days)")
        }
    }

    // MARK: What there isn't

    @Test func aSetPastAnyIsHeld() throws {
        for (damaged, held) in [(1e300, 10_000), (-1e300, 0), (1e-300, 0), (-1, 0)] as [(Double, Double)] {
            #expect(try read(set, "loadKg", .number(damaged)).loadKg == held)
        }
        for (damaged, held) in [(.max, 10_000), (.min, 0), (-1, 0)] as [(Int, Int)] {
            #expect(try read(set, "targetReps", .whole(damaged)).targetReps == held)
        }
        for (damaged, held) in [(1e300, 100), (-1e300, 0), (-1, 0)] as [(Double, Double)] {
            #expect(try read(set, "targetRIR", .number(damaged)).targetRIR == held)
            #expect(try read(fatigue, "reserve", .number(damaged)).reserve == held && read(fatigue, "aim", .number(damaged)).aim == held)
        }
        for (damaged, held) in [(1e300, 20_000), (-1e300, 0)] as [(Double, Double)] {
            #expect(try read(fatigue, "capacity", .number(damaged)).capacity == held)
        }
        for (damaged, held) in [(1e300, 10), (-1e300, 0)] as [(Double, Double)] {
            #expect(try read(fatigue, "scale", .number(damaged)).scale == held)
        }
        for (damaged, held) in [(.max, 86_400), (.min, 0), (-1, 0)] as [(Int, Int)] {
            #expect(try read(set, "seconds", .whole(damaged)).seconds == held && read(item, "seconds", .whole(damaged)).seconds == held)
            #expect(try read(rest, "target", .whole(damaged)).target == held && read(rest, "minimum", .whole(damaged)).minimum == held)
            #expect(try read(fatigue, "restSeconds", .whole(damaged)).restSeconds == held)
        }
    }

    @Test func aPlanPastAnyIsHeld() throws {
        let plan = try session().plan
        for (damaged, week, minutes) in [(.max, 10_000, 1_440), (.min, 0, 0), (-1, 0, 0)] as [(Int, Int, Int)] {
            #expect(try read(plan, "week", .whole(damaged)).week == week)
            #expect(try read(plan, "minutesBudget", .whole(damaged)).minutesBudget == minutes)
        }
    }

    @Test func aPieceOfCardioPastAnyIsHeld() throws {
        for (damaged, held) in [(1e300, 1_000_000), (-1e300, 0), (-1, 0)] as [(Double, Double)] {
            let numbers = try read(CardioNumbers(intensity: 8, amount: 50), "amount", .number(damaged))
            #expect(numbers == CardioNumbers(intensity: 8, amount: held))
            #expect(try read(CardioNumbers(intensity: 8, amount: 50), "intensity", .number(damaged)).intensity == held)
            #expect(try read(done, "setting", .number(damaged)).setting == held)
            let asks = try read(target, "amount", .number(damaged))
            #expect(asks.amount == held && asks.intensity == target.intensity)
            #expect(try read(target, "intensity", .number(damaged)).intensity == held && read(target, "setting", .number(damaged)).setting == held)
        }
        for (damaged, seconds, slice) in [(.max, 100_000_000, 1_440), (.min, 0, 0), (-1, 0, 0)] as [(Int, Int, Int)] {
            #expect(try read(done, "seconds", .whole(damaged)).seconds == seconds)
            #expect(try read(target, "slice", .whole(damaged)).slice == slice)
        }
        #expect(try read(target, "window", .list([.whole(10), .whole(.max)])).window == 10...1_440)
        #expect(try read(target, "window", .list([.whole(.min), .whole(20)])).window == 0...20)
        for (field, damaged) in [("averageHeartRate", 1e300), ("peakHeartRate", 1e300), ("averageHeartRate", -1), ("peakHeartRate", -1e300)] {
            let heat = try read(SavedFixture.liveSession.items[5].heat!, field, .number(damaged))
            #expect((field == "peakHeartRate" ? heat.peakHeartRate : heat.averageHeartRate) == nil)
        }
    }

    /// A machine whose steps or ends no machine has says nothing about the piece: it's for its minutes, as with a unit from a later version.
    @Test func aMachineThereIsntAsksForNothing() throws {
        let plan = try #require(try session().items[3].plan.conditioning)
        for part in ["intensity", "amount"] {
            for (field, damaged) in [
                ("step", .number(1e-300)), ("step", .number(1e300)), ("step", .whole(0)), ("step", .whole(-1)), ("mileStep", .whole(0)),
                ("start", .number(1e300)), ("start", .whole(-1)), ("range", .list([.whole(1), .number(1e300)])),
                ("range", .list([.number(-1e300), .whole(20)])),
            ] as [(String, Saved)] {
                let read = try decoded(ConditioningPlan.self, put(damaged, at: ["target", "spec", part, field], in: written(plan)))
                #expect(read.target == nil && read.minutes == plan.minutes, "\(part)'s \(field)")
            }
        }
    }

    /// A reading nobody has isn't one, so the session's average is of the others.
    @Test func aHeartRateNobodyHasIsLeftOut() throws {
        var live = try session()
        live.heartRateSamples = [100, 1e300, -1e300, 1_001, -1, 120].enumerated().map {
            LiveSession.HeartRatePoint(date: SavedFixture.at(minutes: Double($0.offset)), bpm: $0.element)
        }
        live = try again(live)
        #expect(live.heartRateSamples.map(\.bpm) == [100, 120])
        #expect(live.averageHeartRate(from: SavedFixture.start, to: SavedFixture.at(minutes: 60)) == 110)
        // Nor is one before a set: any at all would be recovered beside it, and end the rest.
        let rest = try #require(live.rest)
        for bpm in [0, 58, 104.5, 1_000] { #expect(try read(rest, "preSetHeartRate", .number(bpm)).preSetHeartRate == bpm) }
        for bpm in [1e300, -1e300, 1_001, -1] { #expect(try read(rest, "preSetHeartRate", .number(bpm)).preSetHeartRate == nil) }
    }

    /// A date from another age isn't when anything in this session was done: it's as though it was at the session's start, or its last change.
    @Test func aDateFromAnotherAgeIsTheSessionsOwn() throws {
        let live = try session()
        let (first, last) = (live.startedAt, live.updatedAt)
        for (damaged, held) in [(1e300, last), (9.2e18, last), (-1e300, first), (0, first)] as [(Double, Date)] {
            let stamp = damaged == 0 ? Saved.whole(0) : .number(damaged)
            for path in [
                ["items", "0", "sets", "0", "logged", "date"], ["items", "3", "cardioStarted"], ["items", "3", "cardioEnded"],
                ["items", "5", "heat", "date"],
                ["rest", "started"], ["rest", "endsAt"], ["undo", "rest", "endsAt"], ["undo", "item", "sets", "0", "logged", "date"],
            ] {
                let read = try decoded(LiveSession.self, put(stamp, at: path, in: written(live)))
                let dates: [String: Date?] = [
                    "items.0.sets.0.logged.date": read.items[0].sets[0].logged?.date, "items.3.cardioStarted": read.items[3].cardioStarted,
                    "items.3.cardioEnded": read.items[3].cardioEnded, "items.5.heat.date": read.items[5].heat?.date,
                    "rest.started": read.rest?.started, "rest.endsAt": read.rest?.endsAt, "undo.rest.endsAt": read.undo?.rest?.endsAt,
                    "undo.item.sets.0.logged.date": read.undo?.item.sets[0].logged?.date,
                ]
                #expect(try #require(dates[path.joined(separator: ".")]) == held, "\(path) with \(damaged)")
            }
            // A reading isn't moved: it would be another at the same moment.
            let read = try decoded(LiveSession.self, put(stamp, at: ["heartRateSamples", "0", "date"], in: written(live)))
            #expect(read.heartRateSamples == Array(live.heartRateSamples.dropFirst()))
        }
    }

    /// The one of its two dates that's nearer the day it was planned for stands for both.
    @Test func aSessionsOwnDatesPutEachOtherRight() throws {
        let live = try session()
        for damaged in [1e300, -1e300, 9.2e18, 0, 5e12] {
            let stamp = damaged == 0 ? Saved.whole(0) : .number(damaged)
            let start = try decoded(LiveSession.self, put(stamp, at: ["startedAt"], in: written(live)))
            #expect(start.startedAt == live.updatedAt && start.updatedAt == live.updatedAt, "\(damaged)")
            let last = try decoded(LiveSession.self, put(stamp, at: ["updatedAt"], in: written(live)))
            #expect(last.updatedAt == live.startedAt && last.startedAt == live.startedAt, "\(damaged)")
        }
        // With neither, it's from the oldest date there is, and what was logged in it is kept.
        var neither = try put(.number(1e300), at: ["startedAt"], in: written(live))
        neither = put(.number(-1e300), at: ["updatedAt"], in: neither)
        let read = try decoded(LiveSession.self, neither)
        #expect(read.startedAt == Date(timeIntervalSince1970: 0) && read.updatedAt == read.startedAt)
        #expect(read.items.flatMap(\.loggedSets).count == live.items.flatMap(\.loggedSets).count)
    }

    /// The Watch's next change is one past this, which the most there is has none after.
    @Test func theWatchsChangesCanBeCountedOn() throws {
        for (damaged, held) in [(.max, 1_000_000_000), (.min, 0), (7, 7), (0, 0)] as [(Int, Int)] {
            var live = try read(session(), "takenChanges", .whole(damaged))
            #expect(live.takenChanges == held)
            let taken = live.take(SessionChange(.endRest, session: live.id, sequence: held + 1, date: now), environment: environment())
            #expect(taken)
        }
    }

    // MARK: The rest of each

    /// They're read by hand for this: every field comes back, and only those that can be missing may be. A field added and left out would
    /// only be seen with a value: give it one.
    @Test func everyFieldIsRead() throws {
        try readsBack(fatigue)
        try readsBack(rest)
        var resting = try #require(try session().rest)
        (resting.preSetHeartRate, resting.filler) = (104, "Couch stretch")
        try readsBack(resting, optionals: ["preSetHeartRate", "filler"])
        try readsBack(CardioNumbers(intensity: 8, amount: 50))
        try readsBack(target, optionals: ["intensity", "amount", "setting"])
    }

    private func readsBack<T: Codable & Equatable>(_ value: T, optionals: Set<String> = []) throws {
        let fields = try written(value)
        #expect(Mirror(reflecting: value).children.count == fields.count, "A field has no value here")
        #expect(try again(value) == value && read(value, "addedLater", .whole(1)) == value)
        for key in fields.keys {
            if optionals.contains(key) {
                #expect(try written(read(value, key, nil))[key] == nil && written(read(value, key, Saved.none))[key] == nil, "\(key)")
            } else {
                #expect(throws: DecodingError.self, "\(key)") { try read(value, key, nil) }
                #expect(throws: DecodingError.self, "\(key)") { try read(value, key, Saved.none) }
            }
        }
    }

    // MARK: Everything in one

    /// Each number the file holds, in turn, as each of nine it never is: first every one of its kind, then the first alone. The file is
    /// opened, and a person does everything there is to do in the session, to its end and its summary. Nothing it says is past what a number
    /// has room for in 32 bits, or can't be written. A whole number that isn't whole Swift refuses by itself, and that file is set aside.
    @Test func noOddNumberStopsASession() throws {
        let odd: [Saved] = [
            .number(1e300), .number(-1e300), .number(1e-300), .number(-1e-300), .number(5e18), .whole(.max), .whole(.min), .whole(-1), .whole(0),
        ]
        let live = try session()
        let file = Saved.fields(try written(live))
        let kinds = Set(file.numbers()).sorted()
        #expect(
            Set(kinds).isSuperset(of: [
                "startedAt", "rest.endsAt", "items.sets.fatigue.capacity", "items.sets.logged.date", "items.plan.rest.target",
                "undo.item.sets.logged.loadKg",
                "undo.cardioStarts", "heartRateSamples.bpm", "items.plan.conditioning.target.spec.amount.step", "plan.week", "items.mobility.value",
            ]), "\(kinds)")
        var opened = 0
        var refused: Set<String> = []
        for kind in kinds {
            for damaged in odd {
                for onlyFirst in [false, true] {
                    var left = onlyFirst ? 1 : Int.max
                    guard
                        let read = try? SystemJSON.decoder().decode(
                            LiveSession.self, from: JSONEncoder().encode(file.put(damaged, at: kind[...], left: &left)))
                    else {
                        refused.insert(kind)
                        continue
                    }
                    opened += 1
                    let said = try everything(in: read)
                    let most = said.map(abs).max() ?? 0
                    #expect(said.allSatisfy(\.isFinite) && most < 2_147_483_648, "\(kind) with \(damaged): \(most)")
                }
            }
        }
        #expect(opened > 1_500)
        // Whole numbers, days, and the ends of a range.
        #expect(
            refused.isDisjoint(with: ["items.sets.logged.loadKg", "startedAt", "rest.endsAt", "items.sets.fatigue.scale"]), "\(refused.sorted())")
    }

    /// The file as the app opens it: a damaged one isn't set aside, so what was logged is there.
    @Test func aDamagedFileIsOpenedAndNotSetAside() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: LiveSessionFile.name)
        let file = Saved.fields(try written(session()))
        for path in ["items.sets.logged.date", "items.sets.fatigue.capacity", "items.plan.rest.target", "rest.endsAt", "startedAt"] {
            for damaged in [Saved.whole(.max), .whole(.min)] {
                var left = Int.max
                try JSONEncoder().encode(file.put(damaged, at: path[...], left: &left)).write(to: url)
                guard case .open(let live) = LiveSessionFile.read(url, now: now) else {
                    Issue.record("\(path) with \(damaged) isn't open")
                    continue
                }
                // Saved again it's the same, so what the app writes over the file is as good as what it read.
                try LiveSessionFile.write(live, to: url)
                #expect(LiveSessionFile.read(url, now: now) == .open(live), "\(path)")
            }
        }
    }

    /// What a person does and sees from a session opened again to its summary, and the numbers in it.
    private func everything(in opened: LiveSession) throws -> [Double] {
        var said: [Double] = []
        let zones = HeartRateZones(resting: 55, maximum: 185)
        let gym = Gym.preset(.fullGym, unit: .kg)
        func say(_ set: LoggedSet) {
            said += [set.loadKg, Double(set.reps), Double(set.targetReps ?? 0), Double(set.restBeforeSeconds ?? 0), Double(set.seconds ?? 0)]
            said += [set.heartRatePeak ?? 0, set.heartRateDrop60 ?? 0, set.liftedKg]
        }
        /// Every screen of it.
        func look(_ live: LiveSession, at now: Date) {
            let time = live.timeline(now: now)
            said += [time.doneBy.timeIntervalSince(now)] + time.starts.values.map { $0.timeIntervalSince(now) }
            said += [live.progress, Double(live.percentDone), Double(live.restAfterCurrentSet), Double(live.plan.estimatedMinutes)]
            said += [Double(live.plan.mobilityMinutes), Double(live.plan.week ?? 0) + 1, Double(live.takenChanges) + 1]
            _ = [live.mobilityPromptText(now: now), live.nextSetMessage ?? "", "\(live.mobilityAsks(now: now))"]
            if let rest = live.rest {
                said += [rest.endsAt.timeIntervalSince(rest.started), Double(rest.recoveredAt(zones: zones) ?? 0), rest.preSetHeartRate ?? 0]
                _ = NextSetFacts.after(rest, in: live, catalog: Fixture.catalog) { gym.increments(for: $0) }
                _ = JustLoggedFacts.after(rest, in: live)
            }
            for (index, item) in live.items.enumerated() {
                let exercise = Fixture.catalog.resolve(item.exerciseID)
                _ = SetListFacts.of(
                    item, exercise: exercise, catalog: Fixture.catalog, unit: .lb, current: item.nextSet, message: live.message, resting: true)
                _ = (ItemLine.of(item, exercise: exercise, unit: .kg), ItemProgress.of(item, distance: .mile), StripFacts.done(item))
                _ = (FocusFacts.of(item, exercise: exercise, catalog: Fixture.catalog, resting: false), item.mobility?.words)
                _ = ItemOptions.of(index, in: live, current: false, catalog: Fixture.catalog)
                if let set = item.nextSet {
                    var draft = SessionDraft()
                    draft.prepare(item.sets[set], startingLoad: item.sets[set].prescription.loadKg ?? 20, increments: gym.increments(for: exercise))
                    draft.setLoad(draft.loadKg + 2.5)
                    said += [draft.loadKg, Double(draft.reps)]
                    _ = LoggerHeader.of(
                        item, set: set, exercise: exercise, draftLoadKg: draft.loadKg, increments: gym.increments(for: exercise)
                    ) { _ in nil }
                }
                item.loggedSets.forEach(say)
            }
        }
        func cardio(_ draft: CardioDraft?) {
            guard let draft else { return }
            for field in draft.fields {
                said.append(draft.value(field) ?? 0)
                _ = [draft.number(field), draft.typedText(field), draft.accepts(field), draft.missingNumbers ?? ""]
                var stepped = draft
                stepped.step(field, by: 1)
                said.append(stepped.value(field) ?? 0)
            }
        }

        look(opened, at: now)
        // Undone, or put right.
        var undone = opened
        if undone.undoLastSet(now: now) { look(undone, at: now) }
        for (index, item) in opened.items.enumerated() {
            for (set, logged) in item.sets.enumerated().compactMap({ index, set in set.logged.map { (index, $0) } }) where item.plan.isStrength {
                var edited = opened
                edited.edit(
                    item: index, set: set, reps: logged.reps + 1, loadKg: nil, rating: .red, parts: logged.parts, environment: environment(), now: now
                )
                look(edited, at: now)
            }
        }
        // Gone on with, to the end.
        var live = opened
        var clock = now
        _ = live.record(heartRate: 101, zones: zones, now: clock)
        live.extendRest(by: 15, now: clock)
        live.endRest(now: clock.addingTimeInterval(20))
        for (index, item) in live.items.enumerated() where item.plan.conditioning != nil {
            let exercise = Fixture.catalog.resolve(item.exerciseID)
            var draft = CardioDraft(resuming: item, exercise: exercise, distance: .mile)
            cardio(draft)
            cardio(CardioDraft.correcting(item, exercise: exercise, distance: .km))
            draft?.finish(now: clock)
            let rated = draft?.rate(.red, now: clock.addingTimeInterval(1))
            if let done = rated ?? draft?.logHowFar(now: clock.addingTimeInterval(2)) {
                said += [Double(done.minutes), Double(done.result.seconds ?? 0), done.to.timeIntervalSince(done.from)]
                live.logConditioning(
                    item: index, minutes: done.minutes, averageHeartRate: live.averageHeartRate(from: done.from, to: done.to),
                    zoneMinutes: live.zoneMinutes(from: done.from, to: done.to, zones: zones), result: done.result, doneAt: done.to, now: clock)
            }
        }
        if let index = live.items.firstIndex(where: { $0.plan.isStrength && !$0.isDone }) { live.addSet(item: index, now: clock) }
        var turns = 0
        while let (index, set) = live.current, turns < 60 {
            turns += 1
            clock += 150
            let item = live.items[index]
            if item.mobilityTest != nil {
                live.logMobility(item: index, value: 2, painful: false, now: clock)
            } else if item.plan.role == .recovery {
                live.logHeat(item: index, minutes: 12, temperatureC: 85, rating: .orange, now: clock)
            } else {
                let rating: SetRating = [.green, .orange, .red][turns % 3]
                let reps = item.sets[set].prescription.targetReps
                let adjustment = live.log(
                    item: index, set: set, reps: rating == .red ? max(0, reps - 3) : reps, loadKg: nil, rating: rating,
                    seconds: item.sets[set].prescription.seconds,
                    parts: item.sets[set].prescription.parts, environment: environment(), now: clock)
                if let adjustment { said += [adjustment.next.loadKg ?? 0, Double(adjustment.next.targetReps)] }
                look(live, at: clock)
                live.endRest(now: clock.addingTimeInterval(45))
            }
        }
        #expect(live.isComplete)
        // Ended now, or found days later.
        for ending in [
            SessionEnding.finish(live, feedback: nil, now: clock, timeZone: .gmt, zones: zones, strength: nil),
            SessionEnding.closing(opened, timeZone: .gmt, zones: zones, strength: nil),
        ] {
            let record = ending.record
            said += [
                Double(record.minutes), record.averageHeartRate ?? 0, Double(ending.baseline.plannedMinutes), Double(ending.baseline.plannedSets),
            ]
            record.sets.forEach(say)
            for piece in record.conditioning {
                said +=
                    [Double(piece.minutes), Double(piece.seconds ?? 0), piece.numbers?.amount ?? 0, piece.averageHeartRate ?? 0]
                    + piece.zoneMinutes.values
                _ = piece.summary(ExerciseLibrary.byID[piece.exerciseID]?.conditioning?.progression, distance: .mile)
            }
            for heat in record.heat ?? [] { said += [heat.minutes, heat.averageHeartRate ?? 0, heat.peakHeartRate ?? 0] }
            for rest in RestReview(session: ending.session, zones: zones).rests { said += [Double(rest.planned), Double(rest.taken)] }
            _ = ending.lessons(state: nil, analysis: nil, zones: zones, catalog: Fixture.catalog, unit: .kg)
            for (_, rest) in RestHabits.learned(history: Dictionary(grouping: record.sets, by: \.exerciseID), catalog: Fixture.catalog) {
                said += [Double(rest.heavy ?? 0), Double(rest.lighter ?? 0)]
            }
            #expect(try SystemJSON.decoder().decode(SessionRecord.self, from: SystemJSON.encoder().encode(record)).sets.count == record.sets.count)
        }
        #expect(try again(opened) == opened)
        return said
    }

    // MARK: A session with everything in it

    private let now = SavedFixture.at(minutes: 30)

    private func environment() -> SessionEnvironment {
        SessionEnvironment(
            catalog: Fixture.catalog, gym: Gym.preset(.fullGym, unit: .kg), trust: TrustState(experience: .intermediate),
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 82, history: [:], enduranceScore: nil, heartRateGuidedRest: true)
    }

    /// Half an hour in, on the Watch: the bench under way with its next sets worked out from the last, a drop set to come, a cardio piece done and
    /// not rated and another logged, a mobility test, a sauna and Undo.
    private func session() throws -> LiveSession {
        var plan = SavedFixture.plan
        plan.minutesBudget = 60
        plan.items[0].rest = RestPlan(target: 180, minimum: 120, heartRateGuided: true)
        plan.items[1].sets[2].style = .dropSet
        plan.items[1].sets[2].parts = [SetPart(loadKg: 20, reps: 8), SetPart(loadKg: 16, reps: 8)]
        plan.items[1].supersetGroup = nil
        plan.items[2].supersetGroup = nil
        let cardio = ConditioningPlan(minutes: 15, zones: 2...3, style: .steady, workSeconds: 30, restSeconds: 30, target: target)
        plan.items[3] = PlannedItem(
            id: SavedFixture.id(104), slotID: SavedFixture.id(204), block: .conditioning, exerciseID: "bike-zone-2", role: .conditioning,
            sets: [SavedFixture.work(nil, 1, rir: 3, seconds: 900)], repRange: RepRange(1, 1),
            rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false),
            seconds: 900, conditioning: cardio)
        let test = PlannedItem(
            id: SavedFixture.id(107), slotID: nil, block: .cooldown, exerciseID: MobilityTest.deepSquatHold.exerciseID, role: .mobility,
            sets: [SavedFixture.work(nil, 1, rir: 5, seconds: 60)], repRange: RepRange(1, 1),
            rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false),
            seconds: 60)
        let stretch = PlannedItem(
            id: SavedFixture.id(108), slotID: nil, block: .cooldown, exerciseID: "couch-stretch", role: .stretch,
            sets: [SavedFixture.work(nil, 1, rir: 5, seconds: 45)], repRange: RepRange(1, 1),
            rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false),
            seconds: 45)
        plan.items += [test, stretch]
        var live = LiveSession(plan: plan, device: "Watch", now: SavedFixture.start)
        live.takenChanges = 4
        for minute in [3, 5, 9, 11] as [Double] {
            _ = live.record(heartRate: 90 + minute, zones: HeartRateZones(resting: 55, maximum: 185), now: SavedFixture.at(minutes: minute))
        }
        live.log(item: 0, set: 0, reps: 8, loadKg: 40, rating: nil, environment: environment(), now: SavedFixture.at(minutes: 4))
        live.logMobility(item: 6, value: 40, painful: false, now: SavedFixture.at(minutes: 5))
        live.logConditioning(
            item: 4, minutes: 15, averageHeartRate: 142, zoneMinutes: [2: 6.5, 3: 5, 4: 3.5],
            result: CardioResult(numbers: CardioNumbers(intensity: 8, amount: 12), setting: 1.5, rating: .orange, seconds: 905),
            now: SavedFixture.at(minutes: 6))
        live.logHeat(item: 5, minutes: 12, temperatureC: 85, rating: .orange, now: SavedFixture.at(minutes: 7))
        live.log(item: 0, set: 1, reps: 8, loadKg: 80, rating: .orange, environment: environment(), now: SavedFixture.at(minutes: 8))
        live.startConditioning(item: 3, now: SavedFixture.at(minutes: 9))
        live.log(item: 1, set: 0, reps: 10, loadKg: 26, rating: .orange, environment: environment(), now: SavedFixture.at(minutes: 10))
        live.log(item: 0, set: 2, reps: 8, loadKg: 80, rating: .orange, environment: environment(), now: SavedFixture.at(minutes: 12))
        live.startConditioning(item: 3, now: SavedFixture.at(minutes: 13))
        live.undo?.cardioStarts = [SavedFixture.id(104): SavedFixture.at(minutes: 11)]
        live.endConditioning(item: 3, now: SavedFixture.at(minutes: 28))
        #expect(live.undo != nil && live.rest != nil && live.items[0].sets.contains { $0.fatigue != nil })
        return try again(live)
    }

    private let set = SetPrescription(
        kind: .working, loadKg: 80, targetReps: 8, targetRIR: 2, seconds: 30, style: .dropSet, parts: [SetPart(loadKg: 60, reps: 8)])
    private let rest = RestPlan(target: 180, minimum: 0, heartRateGuided: true)
    private let fatigue = FatigueBasis(capacity: 10, reserve: 2, aim: 1, scale: 0.9, restSeconds: 150)
    private var item: PlannedItem { SavedFixture.plan.items[4] }
    private let done = ConditioningLog(
        exerciseID: "bike-zone-2", minutes: 20, zone: 2, numbers: CardioNumbers(intensity: 8, amount: 10), setting: 1, rating: .orange, seconds: 1_200
    )
    private var target: CardioTarget {
        CardioTarget(
            kind: .progress, spec: ExerciseLibrary.byID["bike-zone-2"]!.conditioning!.progression!, distance: .mile, intensity: 8, amount: 9_000,
            setting: 1.5, slice: 15, window: 10...20)
    }

    // MARK: Reading

    private func again<T: Codable>(_ value: T) throws -> T { try SystemJSON.decoder().decode(T.self, from: SystemJSON.encoder().encode(value)) }

    private func written(_ value: some Encodable) throws -> [String: Saved] {
        try JSONDecoder().decode([String: Saved].self, from: SystemJSON.encoder().encode(value))
    }

    private func decoded<T: Decodable>(_ type: T.Type, _ fields: [String: Saved]) throws -> T {
        try SystemJSON.decoder().decode(type, from: JSONEncoder().encode(fields))
    }

    /// `value` as it's written, with `damaged` at `key`, or without it for nil, and read again.
    private func read<T: Codable>(_ value: T, _ key: String, _ damaged: Saved?) throws -> T {
        var fields = try written(value)
        fields[key] = damaged
        return try decoded(T.self, fields)
    }

    /// `fields` with `damaged` at the place named, a list's by its number.
    private func put(_ damaged: Saved, at path: [String], in fields: [String: Saved]) -> [String: Saved] {
        guard case .fields(let changed) = Saved.fields(fields).put(damaged, at: path[...]) else { return fields }
        return changed
    }
}

/// JSON as it's saved, telling a yes or no from a number and a whole number from another, on every platform.
private indirect enum Saved: Codable, Equatable {
    case none
    case flag(Bool)
    case whole(Int)
    case number(Double)
    case text(String)
    case list([Saved])
    case fields([String: Saved])

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() {
            self = .none
        } else if let flag = try? value.decode(Bool.self) {
            self = .flag(flag)
        } else if let whole = try? value.decode(Int.self) {
            self = .whole(whole)
        } else if let number = try? value.decode(Double.self) {
            self = .number(number)
        } else if let text = try? value.decode(String.self) {
            self = .text(text)
        } else if let list = try? value.decode([Saved].self) {
            self = .list(list)
        } else {
            self = .fields(try value.decode([String: Saved].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .none: try value.encodeNil()
        case .flag(let flag): try value.encode(flag)
        case .whole(let whole): try value.encode(whole)
        case .number(let number): try value.encode(number)
        case .text(let text): try value.encode(text)
        case .list(let list): try value.encode(list)
        case .fields(let fields): try value.encode(fields)
        }
    }

    /// Where the numbers are, those of a list under one name: "items.sets.logged.loadKg".
    func numbers(at path: String = "") -> [String] {
        switch self {
        case .whole, .number: [path]
        case .list(let list): list.flatMap { $0.numbers(at: path) }
        case .fields(let fields): fields.flatMap { $1.numbers(at: path.isEmpty ? $0 : "\(path).\($0)") }
        default: []
        }
    }

    /// With `number` in the place of as many as are `left` of the numbers at `path`, in the order they're written.
    func put(_ number: Saved, at path: Substring, left: inout Int) -> Saved {
        switch self {
        case .whole, .number:
            guard left > 0, path.isEmpty else { return self }
            left -= 1
            return number
        case .list(let list): return .list(list.map { $0.put(number, at: path, left: &left) })
        case .fields(var fields):
            let key = String(path.prefix { $0 != "." })
            if let inner = fields[key] { fields[key] = inner.put(number, at: path.dropFirst(key.count + 1), left: &left) }
            return .fields(fields)
        default: return self
        }
    }

    /// With `value` at one place, whatever is there.
    func put(_ value: Saved, at path: ArraySlice<String>) -> Saved {
        guard let key = path.first else { return value }
        switch self {
        case .list(var list):
            guard let index = Int(key), list.indices.contains(index) else { return self }
            list[index] = list[index].put(value, at: path.dropFirst())
            return .list(list)
        case .fields(var fields):
            fields[key] = (fields[key] ?? Saved.none).put(value, at: path.dropFirst())
            return .fields(fields)
        default: return path.isEmpty ? value : self
        }
    }
}
