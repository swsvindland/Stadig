import Foundation
import SystemCore
import Testing

/// Numbers no control sets, which a damaged or hand-edited backup can hold, are held to what there can be where they're read,
/// so nothing that multiplies or adds them has to look. What there really is comes back as it was written.
@Suite("Values held where they're read")
struct HeldValuesTests {
    // MARK: What there is

    /// Every adult there has been measured is inside these.
    @Test(arguments: [50, 54.6, 142, 171.5, 180, 251, 272, 300]) func aHeightIsKept(cm: Double) throws {
        #expect(try read(profile, "heightCm", cm).heightCm == cm)
    }

    /// Stadig Macro's stepper goes from no days to seven, and Stadig Lift's choices of minutes from 20 to 150.
    @Test func aScheduleIsKept() throws {
        for days in 0...7 { #expect(try read(profile.schedule, "daysPerWeek", days).daysPerWeek == days) }
        for minutes in 0...1_440 { #expect(try read(profile.schedule, "minutesPerSession", minutes).minutesPerSession == minutes) }
    }

    /// The free minutes of a busy week, from none; its most is a day's, and an Android phone reads them as a 32-bit number.
    @Test func aBusyWeeksMinutesAreHeldToADay() throws {
        for minutes in 0...1_440 { #expect(try read(dials, "minutesAvailable", minutes).minutesAvailable == minutes) }
        for (damaged, held) in [(-1, 0), (1_441, 1_440), (2_000_000_000, 1_440)] {
            #expect(try read(dials, "minutesAvailable", damaged).minutesAvailable == held)
        }
    }

    @Test func aClassIsKept() throws {
        for minutes in 0...1_440 { #expect(try read(bjj, "minutes", minutes).minutes == minutes) }
        for effort in 1...10 { #expect(try read(bjj, "intensity", effort).intensity == effort) }
    }

    /// A walk of days is one workout in Health.
    @Test(arguments: [0, 1, 5, 47, 60, 300, 1_440, 20_160, 1_000_000]) func anActivityIsKept(minutes: Int) throws {
        #expect(try read(log, "minutes", minutes).minutes == minutes)
    }

    @Test func anActivitysEffortIsKept() throws {
        for effort in 1...10 { #expect(try read(log, "intensity", effort).intensity == effort) }
    }

    @Test(arguments: [0, 38.5, 139.9, 220, 1_000]) func aHeartRateIsKept(beats: Double) throws {
        #expect(try read(log, "averageHeartRate", beats).averageHeartRate == beats)
    }

    @Test func repsAreKept() throws {
        for reps in 0...1_000 {
            #expect(try read(RepRange(0, 1_000), "lower", reps).lower == reps && read(RepRange(0, 1_000), "upper", reps).upper == reps)
        }
    }

    /// The most the logger takes is 1,500 kg, and an assisted pull-up can take none.
    @Test func aSetIsKept() throws {
        for kg in [0, 0.25, 1.25, 2.5, 62.5, 140, 1_500, 10_000] {
            #expect(try read(set, "loadKg", kg).loadKg == kg && read(part, "loadKg", kg).loadKg == kg)
        }
        for reps in 0...1_000 {
            let read = try (read(set, "reps", reps), read(set, "targetReps", reps), read(part, "reps", reps))
            #expect(read.0.reps == reps && read.1.targetReps == reps && read.2.reps == reps)
        }
        // A plank of hours, and a rest till the next day.
        for seconds in [0, 1, 20, 90, 34_200, 86_400, 2_592_000] {
            #expect(try read(set, "seconds", seconds).seconds == seconds)
            #expect(try read(set, "restBeforeSeconds", seconds).restBeforeSeconds == seconds)
        }
        for kg in [2.1, 24, 82.4, 635, 1_000] { #expect(try read(set, "bodyweightKg", kg).bodyweightKg == kg) }
        for beats in [0, 38.5, 171, 1_000] { #expect(try read(set, "heartRatePeak", beats).heartRatePeak == beats) }
        for beats in [-12, 0, 41.5] { #expect(try read(set, "heartRateDrop60", beats).heartRateDrop60 == beats) }
    }

    @Test func aBlockIsKept() throws {
        for weeks in 1...60 { #expect(try read(block, "loadingWeeks", weeks).loadingWeeks == weeks) }
        for weeks in 0...60 { #expect(try read(block, "deloadWeeks", weeks).deloadWeeks == weeks) }
        for weeks in 1...60 { #expect(try read(phase, "plannedWeeks", weeks).plannedWeeks == weeks) }
    }

    /// Five kilometres in twelve minutes, forty minutes for the row, and a reach twenty centimetres short of the toes.
    @Test func aTestsResultIsKept() throws {
        for value in [0, 1, 52, 480.5, 2_400, 5_120] { #expect(try read(benchmark, "value", value).value == value) }
        for value in [-20, 0, 2, 3, 11.5, 60, 240] { #expect(try read(mobility, "value", value).value == value) }
    }

    @Test func aTapeAndAWeighInAreKept() throws {
        for key in sizes.keys {
            for cm in [1, 18.5, 96, 210.25, 1_000] { #expect(try read(tape, key, cm).size(key) == cm, "\(key)") }
        }
        for kg in [2.1, 24, 82.4, 635, 1_000] { #expect(try read(tape, "weightKg", kg).weightKg == kg) }
        for percent in [1, 3.5, 22, 70, 100] { #expect(try read(tape, "bodyFatPercent", percent).bodyFatPercent == percent) }
    }

    /// A lift past every standard scores a little over a hundred.
    @Test(arguments: [0, 0.4, 61.5, 100, 118.3, 1_000]) func aScoreIsKept(score: Double) throws {
        #expect(try read(reading, "score", score).score == score && read(point, "score", score).score == score)
    }

    @Test(arguments: [0, 1, 75, 7_412, 90_000, 1_000_000]) func whatAnAppPublishesIsKept(amount: Int) throws {
        #expect(try read(steps, "steps", amount).steps == amount && read(session, "minutes", amount).minutes == amount)
    }

    /// Down to the least a food has of a vitamin, and to a correction logged under nothing.
    @Test(arguments: [0, 0.0004, 0.5, 52, 650, 2_300, 12_500, 1_000_000, -120]) func aNutrientIsKept(amount: Double) throws {
        #expect(try read(nutrients, "kcal", amount).kcal == amount && read(nutrients, "protein", amount).protein == amount)
        #expect(try read(nutrients, "carbs", amount).carbs == amount && read(nutrients, "fat", amount).fat == amount)
        #expect(try read(nutrients, "fiber", amount).fiber == amount && read(nutrients, "sugar", amount).sugar == amount)
        #expect(try read(nutrients, "saturatedFat", amount).saturatedFat == amount && read(nutrients, "sodium", amount).sodium == amount)
        #expect(try read(ingredient, "value", amount).value == amount)
    }

    /// A probiotic's fifty billion are printed on its label, and counted as nothing.
    @Test func aLabelIsKept() throws {
        for count in [0.001, 0.25, 1, 2, 30, 1_000_000] { #expect(try read(label, "servingCount", count).servingCount == count) }
        #expect(try read(ingredient, "amount", 50e9).amount == 50e9)
    }

    // MARK: What there isn't

    /// 5,000,000,000,000,000,000 reps stopped Stadig Lift at every launch, on both platforms.
    @Test func aSetNobodyDidIsHeld() throws {
        for (damaged, held) in [(2_000_000_000, 10_000), (-1, 0), (-2_000_000_000, 0)] {
            #expect(try read(set, "reps", damaged).reps == held && read(set, "targetReps", damaged).targetReps == held)
            #expect(try read(part, "reps", damaged).reps == held)
        }
        for (damaged, held) in [(1e300, 10_000), (10_001, 10_000), (-1e300, 0), (-1, 0), (1e-300, 0)] as [(Double, Double)] {
            #expect(try read(set, "loadKg", damaged).loadKg == held && read(part, "loadKg", damaged).loadKg == held)
        }
        for (damaged, held) in [(2_000_000_000, 100_000_000), (-1, 0)] {
            #expect(try read(set, "seconds", damaged).seconds == held && read(set, "restBeforeSeconds", damaged).restBeforeSeconds == held)
        }
        for damaged in [1e300, -1e300, 0, 1e-300, 1_001] { #expect(try read(set, "bodyweightKg", damaged).bodyweightKg == nil) }
        for damaged in [1e300, -1e300, -1, 1_001] { #expect(try read(set, "heartRatePeak", damaged).heartRatePeak == nil) }
        for damaged in [1e300, -1e300, 1_001, -1_001] { #expect(try read(set, "heartRateDrop60", damaged).heartRateDrop60 == nil) }
    }

    @Test func aBlockOfNoSuchLengthIsHeld() throws {
        for (damaged, held) in [(2_000_000_000, 1_000), (0, 1), (-1, 1), (-2_000_000_000, 1)] {
            #expect(try read(block, "loadingWeeks", damaged).loadingWeeks == held && read(phase, "plannedWeeks", damaged).plannedWeeks == held)
        }
        for (damaged, held) in [(2_000_000_000, 1_000), (-1, 0), (-2_000_000_000, 0)] {
            #expect(try read(block, "deloadWeeks", damaged).deloadWeeks == held)
        }
    }

    /// The iPhone says a time in whole seconds, and a rating by its place in a list.
    @Test func aTestsResultNobodyHadIsHeld() throws {
        for (damaged, held) in [(1e300, 1_000_000), (-1e300, 0), (-1, 0), (1e-300, 0)] as [(Double, Double)] {
            #expect(try read(benchmark, "value", damaged).value == held)
        }
        for damaged in [1e300, -1e300, -1, 1_001] { #expect(try read(benchmark, "averageHeartRate", damaged).averageHeartRate == nil) }
        for (damaged, held) in [(1e300, 1_000_000), (-1e300, -1_000_000)] as [(Double, Double)] {
            #expect(try read(mobility, "value", damaged).value == held)
        }
    }

    /// As though the tape had never gone round.
    @Test(arguments: [1e300, -1e300, 0, 0.9, 1e-300, 1_001]) func aSizeNobodyHasIsNone(damaged: Double) throws {
        for key in sizes.keys { #expect(try read(tape, key, damaged).size(key) == nil, "\(key)") }
        #expect(try read(tape, "weightKg", damaged).weightKg == nil)
        #expect(BodyMeasurements.plausibleWeight(damaged) == nil && BodyMeasurements.plausibleWeight(nil) == nil)
    }

    /// A 0 was read as somebody at the lean floor, and 18.5 % kept as the share it is as next to nothing.
    @Test(arguments: [1e300, -1e300, -1, 0, 0.185, 0.9, 101]) func aBodyFatNobodyHasIsNone(damaged: Double) throws {
        #expect(try read(tape, "bodyFatPercent", damaged).bodyFatPercent == nil)
    }

    /// What one app reads of the other's file: a damaged backup restored in Stadig Lift stopped Stadig Macro too.
    @Test func whatAnAppPublishesIsHeld() throws {
        for (damaged, held) in [(1e300, 1_000), (-1e300, 0), (-1, 0)] as [(Double, Double)] {
            #expect(try read(reading, "score", damaged).score == held && read(point, "score", damaged).score == held)
        }
        for (damaged, held) in [(2_000_000_000, 1_000_000), (-1, 0)] {
            #expect(try read(steps, "steps", damaged).steps == held && read(session, "minutes", damaged).minutes == held)
        }
    }

    @Test(arguments: [(1e300, 1_000_000), (-1e300, -1_000_000), (1_000_001, 1_000_000)])
    func aNutrientPastAnyFoodIsHeld(damaged: Double, held: Double) throws {
        #expect(try read(nutrients, "kcal", damaged).kcal == held && read(nutrients, "protein", damaged).protein == held)
        #expect(try read(nutrients, "carbs", damaged).carbs == held && read(nutrients, "fat", damaged).fat == held)
        #expect(try read(nutrients, "fiber", damaged).fiber == held && read(nutrients, "sugar", damaged).sugar == held)
        #expect(try read(nutrients, "saturatedFat", damaged).saturatedFat == held && read(nutrients, "sodium", damaged).sodium == held)
        #expect(try read(ingredient, "value", damaged).value == held)
        #expect(Nutrients.held(damaged) == held && Nutrients.heldAmount(damaged) == held)
    }

    @Test func anAmountOfNextToNothingIsNone() {
        for damaged in [1e-300, -1e-300, 0.0009] { #expect(Nutrients.heldAmount(damaged) == 0) }
        for amount in [0.001, 0.25, 180, -250] { #expect(Nutrients.heldAmount(amount) == amount) }
    }

    /// Everything on the label is divided by it.
    @Test(arguments: [0, -2, 1e-300, 1e300, 1_000_001]) func aServingOfNothingIsOfOne(damaged: Double) throws {
        #expect(try read(label, "servingCount", damaged).servingCount == 1)
    }

    /// As though none was given. A height in metres, or none at all as 0, gave an 82 kg man 950 kcal a day; 1e300 cm made an energy
    /// need that no whole number holds, and next to nothing a muscle mass for the height that no file does.
    @Test(arguments: [0, 1.8, 18, 49.9, 300.1, 1e300, -1e300, -180, 1e-300]) func aHeightNobodyHasIsNone(cm: Double) throws {
        #expect(try read(profile, "heightCm", cm).heightCm == nil)
    }

    /// Stadig Lift says it as a whole number, which 1e300 isn't one of.
    @Test(arguments: [1e300, -1e300, -1, 1_001]) func aHeartRateNobodyHasIsNone(beats: Double) throws {
        var unread = log
        unread.averageHeartRate = nil
        #expect(try read(log, "averageHeartRate", beats) == unread)
    }

    @Test(arguments: [(-1, 0), (-2_000_000_000, 0), (2_000_000_000, 1)]) func aNumberPastItsRangeIsTheNearest(damaged: Int, end: Int) throws {
        #expect(try read(profile.schedule, "daysPerWeek", damaged).daysPerWeek == [0, 7][end])
        #expect(try read(profile.schedule, "minutesPerSession", damaged).minutesPerSession == [0, 1_440][end])
        #expect(try read(bjj, "minutes", damaged).minutes == [0, 1_440][end])
        #expect(try read(bjj, "intensity", damaged).intensity == [1, 10][end])
        #expect(try read(log, "minutes", damaged).minutes == [0, 1_000_000][end])
        #expect(try read(log, "intensity", damaged).intensity == [1, 10][end])
        #expect(try read(RepRange(8, 12), "lower", damaged).lower == [0, 1_000][end])
        #expect(try read(RepRange(8, 12), "upper", damaged).upper == [0, 1_000][end])
    }

    // MARK: The rest of each

    /// They're read by hand for this: every field comes back, only those that can be missing may be, and what a later version
    /// adds is passed over. A field added here and left out of that would only be seen with a value: give it one.
    @Test func everyOtherFieldIsReadAsItWasWritten() throws {
        try readsBack(profile.schedule)
        try readsBack(dials)
        try readsBack(RepRange(8, 12))
        try readsBack(bjj)
        try readsBack(
            log,
            optionals: [
                "averageHeartRate": { $0.averageHeartRate = nil }, "distanceMeters": { $0.distanceMeters = nil },
                "martialArts": { $0.martialArts = nil },
            ])
    }

    @Test func everyFieldOfWhatIsLoggedIsRead() throws {
        // A fast set is the only one that writes `fast`; without it, it's the warm-up it's kept as.
        try readsBack(
            set,
            optionals: [
                "fast": { $0.kind = .warmup }, "targetReps": { $0.targetReps = nil }, "rating": { $0.rating = nil },
                "bodyweightKg": { $0.bodyweightKg = nil }, "restBeforeSeconds": { $0.restBeforeSeconds = nil },
                "heartRatePeak": { $0.heartRatePeak = nil }, "heartRateDrop60": { $0.heartRateDrop60 = nil },
                "seconds": { $0.seconds = nil }, "style": { $0.style = nil }, "parts": { $0.parts = nil },
            ])
        try readsBack(part)
        try readsBack(benchmark, optionals: ["averageHeartRate": { $0.averageHeartRate = nil }])
        try readsBack(mobility)
        try readsBack(
            block,
            optionals: [
                "deloadStart": { $0.deloadStart = nil }, "endOverride": { $0.endOverride = nil }, "deloadReason": { $0.deloadReason = nil },
            ])
        var optionals: [String: (inout BodyMeasurements) -> Void] = [
            "weightKg": { $0.weightKg = nil }, "bodyFatPercent": { $0.bodyFatPercent = nil },
        ]
        for (key, path) in sizes { optionals[key] = { $0[keyPath: path] = nil } }
        try readsBack(tape, optionals: optionals)
    }

    @Test func everyFieldOfWhatIsPublishedIsRead() throws {
        try readsBack(session, optionals: ["activity": { $0.activity = nil }])
        try readsBack(reading, optionals: ["score": { $0.score = nil }])
        try readsBack(point)
        try readsBack(steps)
        try readsBack(phase, optionals: ["plannedWeeks": { $0.plannedWeeks = nil }, "start": { $0.start = nil }])
    }

    @Test func everyFieldOfAFoodAndALabelIsRead() throws {
        try readsBack(
            nutrients,
            optionals: [
                "fiber": { $0.fiber = nil }, "sugar": { $0.sugar = nil }, "saturatedFat": { $0.saturatedFat = nil }, "sodium": { $0.sodium = nil },
            ])
        try readsBack(ingredient, optionals: ["amount": { $0.amount = nil }, "key": { $0.key = nil }, "value": { $0.value = nil }])
        try readsBack(label, optionals: ["brand": { $0.brand = nil }, "barcode": { $0.barcode = nil }])
    }

    private func readsBack<T: Codable & Equatable>(_ value: T, optionals: [String: (inout T) -> Void] = [:]) throws {
        let written = try json(value)
        #expect(Mirror(reflecting: value).children.count == written.count, "A field has no value here")
        #expect(try read(T.self, written) == value)
        #expect(try read(value, "addedLater", 1) == value)
        for key in written.keys {
            var gone = written
            gone[key] = nil
            if let clear = optionals[key] {
                var without = value
                clear(&without)
                #expect(try read(T.self, gone) == without && read(value, key, NSNull()) == without, "\(key)")
            } else {
                #expect(throws: DecodingError.self, "\(key)") { try read(T.self, gone) }
                #expect(throws: DecodingError.self, "\(key)") { try read(value, key, NSNull()) }
            }
        }
    }

    // MARK: Reading

    private let dials = CrunchDials(minutesAvailable: 25, equipment: .hotelGym, food: .eatingOut, exemptFromDiscipline: true)
    private let bjj = RecurringActivity(activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 75, intensity: 7, timeOfDay: .morning)
    private let log = ActivityLog(
        type: .bjj, start: Date(timeIntervalSince1970: 1_780_000_000.25), minutes: 75, intensity: 8, source: .declared(UUID()),
        averageHeartRate: 139, distanceMeters: 1_200.5, martialArts: MartialArtsDetails(classType: .sparring, sparringRounds: 5), note: "Hard")
    private let part = SetPart(loadKg: 40, reps: 6)
    private let set = LoggedSet(
        exerciseID: "bench", date: Date(timeIntervalSince1970: 1_780_000_000.25), kind: .fast, loadKg: 62.5, reps: 8, targetReps: 10,
        rating: .orange, bodyweightKg: 82.4, stoppedAtFormBreakdown: true, restBeforeSeconds: 120, heartRatePeak: 151, heartRateDrop60: 32,
        seconds: 41, style: .dropSet, parts: [SetPart(loadKg: 40, reps: 6)])
    private let benchmark = BenchmarkResult(
        benchmark: .row2k, day: Day(year: 2026, month: 10, day: 20), value: 480.5, averageHeartRate: 171)
    private let mobility = MobilityResult(test: .toeTouch, day: Day(year: 2026, month: 10, day: 20), value: 2, painful: true)
    private let point = ScorePoint(day: Day(year: 2026, month: 10, day: 20), score: 61.5)
    private let steps = StepDay(day: Day(year: 2026, month: 10, day: 20), steps: 7_412)
    private let reading = StatReading(
        stat: .strength, score: 61.5, label: "Upper body", trend: .ahead, updated: Date(timeIntervalSince1970: 1_780_000_000.25))
    private let session = SessionSummary(
        id: UUID(), app: .liftTrack, kind: .activity, activity: .bjj, start: Date(timeIntervalSince1970: 1_780_000_000.25), minutes: 75,
        metrics: ["sets": 18], fatigue: FatigueLoad(systemic: 0.4), statCredit: [.endurance: 0.5], planned: true)
    private let nutrients = Nutrients(kcal: 612, protein: 41, carbs: 58.5, fat: 22, fiber: 7.5, sugar: 9, saturatedFat: 6, sodium: 840)
    private let ingredient = SupplementIngredient(name: "Vitamin D", amount: 1_000, unit: "IU")
    private var label: SupplementFacts {
        SupplementFacts(
            id: "custom:1", name: "Fish oil", brand: "Own", barcode: "00012345678905", servingCount: 2, unit: "softgel",
            ingredients: [ingredient], source: .custom)
    }
    private var block: TrainingBlock {
        var block = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 10, day: 19), loadingWeeks: 5, deloadWeeks: 1)
        block.deloadStart = Day(year: 2026, month: 11, day: 16)
        block.endOverride = Day(year: 2026, month: 11, day: 29)
        block.deloadReason = "Tired"
        return block
    }
    private let phase = NutritionPhase(
        kind: .cut, ratePerWeek: -0.0065, plannedWeeks: 11, start: Day(year: 2026, month: 11, day: 30), source: .macroTrack)
    private var tape: BodyMeasurements {
        var tape = BodyMeasurements(day: Day(year: 2026, month: 10, day: 20), weightKg: 82.4, bodyFatPercent: 18.5, note: "Morning")
        for (i, path) in sizes.values.enumerated() { tape[keyPath: path] = 30 + Double(i) * 4.5 }
        return tape
    }
    private var sizes: [String: WritableKeyPath<BodyMeasurements, Double?>] { BodyMeasurements.sizes }
    private var profile: SharedProfile {
        SharedProfile(
            goals: [.leaner], schedule: TrainingSchedule(daysPerWeek: 2, minutesPerSession: 75, preferredDays: [.monday, .friday]),
            recurring: [bjj], sex: .female, birthYear: 1988, heightCm: 171.5, createdBy: .macroTrack)
    }

    /// `value` as it's written, with `damaged` at `key`, and read again.
    private func read<T: Codable>(_ value: T, _ key: String, _ damaged: Any) throws -> T {
        var written = try json(value)
        written[key] = damaged
        return try read(T.self, written)
    }

    private func json(_ value: some Encodable) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
    }

    private func read<T: Decodable>(_ type: T.Type, _ object: [String: Any]) throws -> T {
        try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: object))
    }
}

extension BodyMeasurements {
    /// Everything a tape goes round, by the name it's written under.
    fileprivate static var sizes: [String: WritableKeyPath<BodyMeasurements, Double?>] {
        [
            "neckCm": \.neckCm, "shouldersCm": \.shouldersCm, "chestCm": \.chestCm, "waistCm": \.waistCm, "naturalWaistCm": \.naturalWaistCm,
            "hipsCm": \.hipsCm, "glutesCm": \.glutesCm, "armLeftCm": \.armLeftCm, "armRightCm": \.armRightCm, "thighLeftCm": \.thighLeftCm,
            "thighRightCm": \.thighRightCm, "calfLeftCm": \.calfLeftCm, "calfRightCm": \.calfRightCm, "armCm": \.armCm, "thighCm": \.thighCm,
            "calfCm": \.calfCm,
        ]
    }

    fileprivate func size(_ key: String) -> Double? { Self.sizes[key].flatMap { self[keyPath: $0] } }
}
