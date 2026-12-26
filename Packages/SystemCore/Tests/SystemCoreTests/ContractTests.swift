import Foundation
import Testing

@testable import SystemCore

/// The JSON settings of SystemStore's `SystemJSON`, which writes everything shared and synced:
/// dates as whole milliseconds since 1970, keys sorted.
enum ContractJSON {
    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Int64((date.timeIntervalSince1970 * 1000).rounded()))
        }
        return encoder
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            Date(timeIntervalSince1970: try decoder.singleValueContainer().decode(Double.self) / 1000)
        }
        return decoder
    }
}

/// The apps ship on their own schedules, so what one writes the others must still read. Each
/// payload below is in the shape the apps write today: if a change stops it decoding, it needs a
/// schema version bump and a migration (or an optional field) instead.
@Suite("Shared contracts")
struct ContractTests {
    let at = Date(timeIntervalSince1970: 1_780_000_000)

    func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try ContractJSON.decoder.decode(type, from: Data(json.utf8))
    }

    func roundTrips<T: Codable & Equatable>(_ value: T) throws -> Bool {
        try ContractJSON.decoder.decode(T.self, from: ContractJSON.encoder.encode(value)) == value
    }

    @Test func days() throws {
        #expect(try decode([Day].self, #"["2026-03-02","1969-12-31"]"#) == [Day(year: 2026, month: 3, day: 2), Day(ordinal: -1)])
        #expect(
            try decode(DayRange.self, #"{"end":"2026-03-08","start":"2026-03-02"}"#)
                == DayRange(
                    Day(year: 2026, month: 3, day: 2),
                    Day(year: 2026, month: 3, day: 8)))
        #expect(
            String(decoding: try ContractJSON.encoder.encode(DayRange(Day(ordinal: 0), Day(ordinal: 1))), as: UTF8.self)
                == #"{"end":"1970-01-02","start":"1970-01-01"}"#)
    }

    @Test func loggedSets() throws {
        let set = try decode(
            LoggedSet.self,
            #"""
            {"bodyweightKg":80,"date":1780000000000,"exerciseID":"pull-up","id":"5C0E3A77-1D2B-4E8F-9A6C-7B1D2E3F4A5B","kind":"repOut",
             "loadKg":10,"rating":"orange","reps":8,"stoppedAtFormBreakdown":false,"targetReps":8}
            """#)
        #expect(set.kind == .repOut && set.loadKg == 10 && set.reps == 8 && set.rating == .orange && set.bodyweightKg == 80 && set.date == at)
        #expect(set.restBeforeSeconds == nil && set.seconds == nil)
        #expect(try roundTrips(set))
    }

    @Test func trainingBlocks() throws {
        let block = try decode(
            TrainingBlock.self,
            #"""
            {"deloadReason":"Your vacation lands near the planned deload, so it becomes the deload.","deloadStart":"2026-04-01",
             "deloadWeeks":1,"endOverride":"2026-04-09","id":"0F4E8C1A-2B3D-4E5F-8091-A2B3C4D5E6F7","kind":"standard","loadingWeeks":5,
             "start":"2026-03-02"}
            """#)
        #expect(block.kind == .standard && block.loadingWeeks == 5 && block.effectiveDeloadStart == Day(year: 2026, month: 4, day: 1))
        #expect(block.end == Day(year: 2026, month: 4, day: 9))
        let plain = try decode(
            TrainingBlock.self,
            #"""
            {"deloadWeeks":1,"id":"0F4E8C1A-2B3D-4E5F-8091-A2B3C4D5E6F8","kind":"assessment","loadingWeeks":4,"start":"2026-03-02"}
            """#)
        #expect(plain.deloadStart == nil && plain.end == Day(year: 2026, month: 4, day: 5))
        #expect(try roundTrips(block))
    }

    @Test func systemCalendar() throws {
        let calendar = try decode(
            SystemCalendar.self,
            #"""
            {"checkIns":["2026-04-05"],"currentBlock":{"end":"2026-04-05","start":"2026-03-02"},
             "deloads":[{"end":"2026-04-05","start":"2026-03-30"}],"publishedBy":"liftTrack","updated":1780000000000}
            """#)
        #expect(calendar.isDeload(Day(year: 2026, month: 4, day: 1)) && !calendar.isDeload(Day(year: 2026, month: 3, day: 29)))
        #expect(calendar.publishedBy == .liftTrack && calendar.updated == at)
        #expect(try roundTrips(calendar))
    }

    @Test func sharedProfile() throws {
        let profile = try decode(
            SharedProfile.self,
            #"""
            {"birthYear":1990,"createdAt":1780000000000,"createdBy":"macroTrack","equipment":"homeGym","experience":"intermediate",
             "goals":["leaner","stronger"],"heightCm":180,"recurring":[],"schedule":{"daysPerWeek":4,"minutesPerSession":60,"preferredDays":[1,4]},
             "sex":"female","units":{"length":"cm","weight":"kg"},"updatedAt":1780000000000}
            """#)
        #expect(
            profile.goals == [.leaner, .stronger] && profile.schedule.daysPerWeek == 4 && profile.schedule.preferredDays == [.monday, .thursday])
        #expect(profile.sex == .female && profile.birthYear == 1990 && profile.units == UnitPreference(weight: .kg, length: .cm))
        #expect(profile.age(on: Day(year: 2026, month: 10, day: 18)) == 36)
        #expect(SharedProfile.schemaVersion == 1)
        #expect(try roundTrips(profile))
    }

    @Test func aBirthYearThatCantBeRightGivesNoAge() {
        let day = Day(year: 2026, month: 10, day: 18)
        #expect(SharedProfile.plausibleBirthYears(on: day) == 1926...2016)
        var profile = SharedProfile(createdBy: .liftTrack)
        #expect(profile.age(on: day) == nil)
        for (year, age) in [(1926, 100), (1990, 36), (2016, 10)] {
            profile.birthYear = year
            #expect(profile.age(on: day) == age, "\(year)")
        }
        // A typo, a cleared field stored as 0, a future year: the apps' default ages apply instead.
        for year in [0, 1925, 2017, 2027, 19_990, -5] {
            profile.birthYear = year
            #expect(profile.age(on: day) == nil, "\(year)")
        }
    }

    @Test func appSummaryWithEverythingFilledIn() throws {
        let day = Day(year: 2026, month: 3, day: 2)
        let summary = AppSummary(
            app: .liftTrack, updated: at,
            stats: [StatReading(stat: .strength, score: 61, label: "Intermediate", trend: .onPace, updated: at)],
            sessions: [
                SessionSummary(
                    id: UUID(), app: .liftTrack, kind: .activity, activity: .bjj, start: at, minutes: 60,
                    metrics: ["intensity": 7], fatigue: FatigueLoad(systemic: 4), statCredit: [.endurance: 0.5], planned: false)
            ],
            measurements: BodyMeasurements(day: day, weightKg: 80, neckCm: 39, waistCm: 84),
            mobility: MobilityTest.allCases.map { MobilityResult(test: $0, day: day, value: 2) },
            stalls: [
                StallReport(
                    exerciseID: "barbell-bench-press", weeks: 4, bestE1RM: 120, since: day, reading: .programming,
                    suggestion: SetPrescription(kind: .working, loadKg: 102.5, targetReps: 5, targetRIR: 1), suggestedSets: 3)
            ],
            phaseUsed: NutritionPhase(kind: .cut, source: .macroTrack),
            steps: StepSummary(days: [StepDay(day: day, steps: 9000)], aim: 10_000, baseline: 8000))
        #expect(try roundTrips(summary))
        // Stadig Lift's is at 2 for the mobility tests with no tape measure; Stadig Macro's carries none.
        #expect(AppSummary.schemaVersion(of: .liftTrack) == 2 && AppSummary.schemaVersion(of: .macroTrack) == 1)
        // The names results are stored and published under, which never change.
        #expect(
            MobilityTest.allCases.map(\.rawValue) == [
                "hip9090", "deepSquatHold", "kneeToWall", "sitAndReach", "overheadReach", "kneeToWallFist", "toeTouch", "openBook",
            ])
    }

    /// The regions in a summary's sessions are a list of name and cost by turns, whatever the order: that's how every version wrote it. It's
    /// written in one order now, however the dictionary was filled, or the same summary would be another file at every launch.
    @Test func aSessionsFatigueIsWrittenInOneOrder() throws {
        let costs: [(Muscle.Region, Double)] = [(.push, 1), (.pull, 2), (.legs, 3), (.core, 4)]
        let written = #"{"local":["core",4,"legs",3,"pull",2,"push",1],"systemic":5}"#
        for room in 0..<64 {
            var local = [Muscle.Region: Double](minimumCapacity: room * 4)
            for (region, cost) in room.isMultiple(of: 2) ? costs : costs.reversed() { local[region] = cost }
            #expect(String(decoding: try ContractJSON.encoder.encode(FatigueLoad(systemic: 5, local: local)), as: UTF8.self) == written)
        }
        let load = FatigueLoad(systemic: 5, local: Dictionary(uniqueKeysWithValues: costs))
        #expect(try decode(FatigueLoad.self, written) == load)
        #expect(try decode(FatigueLoad.self, #"{"local":["pull",2,"push",1,"core",4,"legs",3],"systemic":5}"#) == load)
        #expect(String(decoding: try ContractJSON.encoder.encode(FatigueLoad.zero), as: UTF8.self) == #"{"local":[],"systemic":0}"#)
    }

    /// A file is written again when its bytes differ, so all the apps share is written in one order, however its dictionaries were filled.
    /// One whose key is text to the encoder (`CodingKeyRepresentable`) becomes an object, whose keys are sorted. Any other becomes a list in
    /// the dictionary's own order, as a set does: a new field with one has to be written as `FatigueLoad` is. Every field is filled here.
    @Test func whatIsSharedIsWrittenInOneOrder() throws {
        let id = UUID()
        let first = everythingShared(id, room: 0)
        for (name, payload) in first { #expect(Self.unsettled(payload, name) == []) }
        for room in 1..<32 {
            for ((name, payload), (_, other)) in zip(first, everythingShared(id, room: room)) {
                #expect(try ContractJSON.encoder.encode(payload) == ContractJSON.encoder.encode(other), "\(name)")
            }
        }
    }

    /// Every payload, with nothing left out. The dictionaries have `room`, and are filled from one end or the other: their order turns on both.
    private func everythingShared(_ id: UUID, room: Int) -> [(name: String, payload: any Encodable)] {
        func filled<Key: Hashable, Value>(_ pairs: [(Key, Value)]) -> [Key: Value] {
            var dictionary = [Key: Value](minimumCapacity: room * 4)
            for (key, value) in room.isMultiple(of: 2) ? pairs : pairs.reversed() { dictionary[key] = value }
            return dictionary
        }
        let day = Day(year: 2026, month: 3, day: 2)
        let week = DayRange(day, day.adding(days: 6))
        let phase = NutritionPhase(kind: .cut, ratePerWeek: 0.5, plannedWeeks: 8, start: day, source: .macroTrack)
        let summary = AppSummary(
            app: .liftTrack, updated: at,
            stats: StatKind.allCases.map { StatReading(stat: $0, score: 61, label: "Intermediate", trend: .onPace, updated: at) },
            sessions: [
                SessionSummary(
                    id: id, app: .liftTrack, kind: .activity, activity: .bjj, start: at, minutes: 60,
                    metrics: filled([("sets", 18), ("volumeKg", 4_000), ("intensity", 7), ("nutritionKnown", 1)]),
                    fatigue: FatigueLoad(systemic: 4, local: filled([(.push, 1), (.pull, 2), (.legs, 3), (.core, 4)])),
                    statCredit: filled(StatKind.allCases.map { ($0, 0.5) }), planned: false)
            ],
            quests: [
                Quest(id: "a", title: "Walk", detail: "Outside", stat: .vitality, source: .liftTrack, minutes: 20, day: day, timeOfDay: .evening)
            ],
            strength: StrengthProfile(
                categories: StrengthCategory.allCases.map {
                    CategoryScore(category: $0, oneRepMaxKg: 100, score: 60, exerciseID: "barbell-bench-press", day: day)
                }, bodyweightKg: 80, sex: .male),
            fatigue: .productive,
            discipline: DisciplineScore(window: week, planned: 4, completed: 3, unknown: 1, exemptDays: 1, rate: 0.75),
            measurements: BodyMeasurements(
                id: id, day: day, weightKg: 80, bodyFatPercent: 15, neckCm: 39, shouldersCm: 120, chestCm: 100, waistCm: 84, naturalWaistCm: 80,
                hipsCm: 98, glutesCm: 100, armCm: 36, armLeftCm: 36, armRightCm: 36, thighCm: 58, thighLeftCm: 58, thighRightCm: 58, calfCm: 38,
                calfLeftCm: 38, calfRightCm: 38, note: "Morning"),
            physique: PhysiqueDirection(
                targets: .vTaper, fatLoss: 0.4, build: 0.6, buildRegions: [.shoulders, .back], atLeanFloor: false, waistToHeight: 0.46,
                bodyFatPercent: 15, normalizedFFMI: 21, ffmiBand: .someRoom, fatLossReasons: ["Waist"], buildReasons: ["Shoulders"]),
            mobility: MobilityTest.allCases.map { MobilityResult(id: id, test: $0, day: day, value: 2) },
            benchmarks: [BenchmarkResult(id: id, benchmark: .row2k, day: day, value: 420, averageHeartRate: 170)],
            stalls: [
                StallReport(
                    exerciseID: "barbell-bench-press", weeks: 4, bestE1RM: 120, since: day, reading: .programming,
                    suggestion: SetPrescription(
                        kind: .fast, loadKg: 102.5, targetReps: 5, targetRIR: 1, seconds: 30, style: .dropSet,
                        parts: [SetPart(loadKg: 80, reps: 5)]),
                    suggestedSets: 3)
            ],
            phaseUsed: phase, steps: StepSummary(days: [StepDay(day: day, steps: 9_000)], aim: 10_000, baseline: 8_000))
        let injury = Injury(
            parts: [InjuredPart(.shoulder, side: .left)], severity: .moderate, note: "Pressing", allowed: ["a"], removed: ["b"])
        let kinds: [LifeModeKind] = [.vacation, .crunch(CrunchDials()), .injury(injury), .illness(.systemic)]
        return [
            ("summary", summary),
            ("scores", ScoreHistory(app: .liftTrack, stats: filled(StatKind.allCases.map { ($0, [ScorePoint(day: day, score: 61)]) }))),
            ("calendar", SystemCalendar(currentBlock: week, deloads: [week], checkIns: [day], updated: at, publishedBy: .liftTrack)),
            (
                "nutrition",
                NutritionSummary(
                    phase: phase, upcoming: [phase], maintenanceKcal: 2_600,
                    days: [NutritionDay(day: day, logged: true, proteinHit: true, caloriesHit: false)], fast: PublishedFast(start: at, goalHours: 16),
                    updated: at)
            ),
            (
                "profile",
                SharedProfile(
                    goals: OutcomeGoal.allCases, schedule: TrainingSchedule(daysPerWeek: 3, preferredDays: [.monday, .friday]),
                    recurring: [RecurringActivity(id: id, activity: .bjj, weekdays: Weekday.allCases)], birthYear: 1990, heightCm: 180,
                    createdBy: .liftTrack, createdAt: at, updatedAt: at)
            ),
            ("life modes", kinds.map { LifeModePeriod(id: id, kind: $0, start: day, end: day, createdBy: .liftTrack, updatedAt: at, deletedAt: at) }),
        ]
    }

    /// Where in `value` something would be written in an order of its own, or isn't there to be looked at.
    private static func unsettled(_ value: Any, _ path: String) -> [String] {
        // Written in the regions' order by `FatigueLoad` itself.
        if value is [Muscle.Region: Double] { return [] }
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional, .collection, .dictionary: if mirror.children.isEmpty { return ["\(path) isn't filled"] }
        case .set: return ["\(path) is a set"]
        default: break
        }
        return mirror.children.flatMap { child -> [String] in
            let place = "\(path).\(child.label ?? "")"
            guard mirror.displayStyle == .dictionary else { return unsettled(child.value, place) }
            let pair = Mirror(reflecting: child.value).children.map(\.value)
            guard pair.first is any CodingKeyRepresentable else { return ["\(path) is a list in its own order"] }
            return pair.dropFirst().flatMap { unsettled($0, place) }
        }
    }

    /// Each app's score history, the file beside its summary: a reading a day for each stat.
    @Test func scoreHistory() throws {
        let json =
            #"{"app":"liftTrack","stats":{"discipline":[{"day":"2026-03-01","score":84}],"strength":[{"day":"2026-02-28","score":60.2},{"day":"2026-03-02","score":61.5}]}}"#
        let history = try decode(ScoreHistory.self, json)
        #expect(history.app == .liftTrack)
        #expect(
            history.points(.strength) == [
                ScorePoint(day: Day(year: 2026, month: 2, day: 28), score: 60.2), ScorePoint(day: Day(year: 2026, month: 3, day: 2), score: 61.5),
            ])
        #expect(history.points(.discipline) == [ScorePoint(day: Day(year: 2026, month: 3, day: 1), score: 84)])
        #expect(String(decoding: try ContractJSON.encoder.encode(history), as: UTF8.self) == json)
        #expect(ScoreHistory.schemaVersion == 1)
    }
}
