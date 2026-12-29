import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import NutritionEngine

/// Numbers no control sets, which a damaged or hand-edited backup can hold, are held to what there can be where Stadig Macro reads its
/// own records, so nothing that divides, adds up or says them has to look. What there really is comes back as it was written.
@Suite("Stadig Macro's damaged records")
struct DamagedRecordsTests {
    private let today = Day(year: 2026, month: 10, day: 20)
    private let now = Date(timeIntervalSince1970: 1_792_519_200)

    // MARK: What there is

    @Test(arguments: [0, 0.001, 0.25, 1, 2.5, 150, 2_000, 1_000_000, -250]) func anAmountIsKept(amount: Double) throws {
        #expect(try read(food, "grams", amount).grams == amount && read(food, "count", amount).count == amount)
        #expect(try read(food, "fluid", amount).fluid == amount && read(water, "ml", amount).ml == amount)
        // Nobody takes less than none.
        #expect(try read(dose, "count", amount).count == max(0, amount) && read(taken, "count", amount).count == max(0, amount))
    }

    /// Down to the least a food has of a vitamin.
    @Test(arguments: [0, 0.00004, 0.5, 90, 4_700, 1_000_000]) func aVitaminIsKept(amount: Double) throws {
        #expect(try read(food, "micros", ["vitaminD": amount]).micros == ["vitaminD": amount])
        #expect(try read(taken, "amounts", ["vitaminD": amount]).amounts == ["vitaminD": amount])
    }

    @Test func aWeightAndATapeAreKept() throws {
        for kg in [0, 20.5, 68, 82.45, 399.9, 635, 1_000] { #expect(try read(weighIn, "kg", kg).kg == kg) }
        for cm in [1, 61, 96.5, 180, 1_000] {
            #expect(try taped(cm, checkIn).waist?.cm == cm && read(settings, "finishWaistCm", cm).finishWaistCm == cm)
        }
    }

    @Test func aPhaseIsKept() throws {
        for weeks in 1...104 { #expect(try read(phase, "weeks", weeks).weeks == weeks) }
        for rate in [-0.01, -0.005, 0, 0.0025, 0.01] { #expect(try read(phase, "ratePerWeek", rate).ratePerWeek == rate) }
    }

    @Test(arguments: [0, 60, 154.5, 1_200, 2_570, 10_000, 1_000_000]) func aTargetIsKept(amount: Double) throws {
        for key in ["kcal", "protein", "carbs", "fat"] {
            #expect(try number(read(targets, key, amount), key) == amount && number(read(checkIn, key, amount), key) == amount, "\(key)")
        }
        #expect(try read(checkIn, "expenditure", amount).expenditure == amount)
    }

    @Test func limitsTimesAndGoalsAreKept() throws {
        for limit in [0, 25, 400, 600, 975, 1_000] as [Double] { #expect(try read(settings, "caffeineLimit", limit).caffeineLimit == limit) }
        for target in [0, 25, 400, 2_500.5, 1_000_000] { #expect(try read(settings, "waterTarget", target).waterTarget == target) }
        for amount in [200, 350, 1_200.5, 1_000_000] { #expect(try read(cutBack, "from", amount).from == amount) }
        for goal in [0, 100, 300.5, 500] { #expect(try read(cutBack, "goal", goal).goal == goal) }
        for hour in 0...23 {
            #expect(try read(settings, "logFirstHour", hour).logFirstHour == hour && read(settings, "logLastHour", hour).logLastHour == hour)
        }
        for hours in [0.02, 12, 16, 72, 240, 10_000] { #expect(try read(fast, "goalHours", hours).goalHours == hours) }
        for weeks in 0...60 { #expect(try read(checkIn, "graceWeeks", weeks).graceWeeks == weeks) }
        for minutes in 0..<1_440 {
            var settings = settings
            settings.doseTimes = [.morning: minutes]
            #expect(try again(settings).doseTimes == [.morning: minutes])
        }
    }

    // MARK: What there isn't

    @Test(arguments: [(1e300, 1_000_000), (-1e300, -1_000_000), (1e-300, 0), (-1e-300, 0)])
    func anAmountPastAnyIsHeld(damaged: Double, held: Double) throws {
        #expect(try read(food, "grams", damaged).grams == held && read(food, "count", damaged).count == held)
        #expect(try read(food, "fluid", damaged).fluid == held && read(water, "ml", damaged).ml == held)
        #expect(try read(dose, "count", damaged).count == max(0, held) && read(taken, "count", damaged).count == max(0, held))
    }

    @Test(arguments: [(1e300, 1_000_000), (-1e300, -1_000_000)]) func aVitaminPastAnyIsHeld(damaged: Double, held: Double) throws {
        #expect(try read(food, "micros", ["vitaminD": damaged]).micros == ["vitaminD": held])
        #expect(try read(taken, "amounts", ["vitaminD": damaged]).amounts == ["vitaminD": max(0, held)])
    }

    /// Five scoops fewer than none, logged as the app logs a dose of them, took their iron and their protein away from the day.
    @Test func aDoseOfLessThanNoneTakesNothingAway() throws {
        let whole = SupplementLog(supplement: powder, doseID: UUID(), date: now, day: today, count: 2, updatedAt: now)
        let damaged = try again(SupplementLog(supplement: powder, doseID: UUID(), date: now, day: today, count: -5, updatedAt: now))
        #expect(damaged.count == 0 && damaged.amounts == ["vitaminD": 0] && damaged.taken)
        #expect(damaged.nutrients == Nutrients(kcal: 0, protein: 0, carbs: 0, fat: 0))
        #expect(SupplementPlan.amounts([whole, damaged]) == SupplementPlan.amounts([whole]))
        var every = whole
        every.nutrients = Nutrients(kcal: -1, protein: -1, carbs: -1, fat: -1, fiber: -1, sugar: -1, saturatedFat: -1, sodium: -1)
        #expect(try again(every).nutrients == Nutrients(kcal: 0, protein: 0, carbs: 0, fat: 0, fiber: 0, sugar: 0, saturatedFat: 0, sodium: 0))
        // Nor is there a label with less than none on it.
        var label = powder
        label.facts.ingredients[0].value = -24
        #expect(label.nutrients(count: 1) == nil)
    }

    @Test(arguments: [(1e300, 1), (1.01, 1), (-1e300, 0)]) func aConfidenceIsAShare(damaged: Double, held: Double) throws {
        #expect(try read(food, "confidence", damaged).confidence == held)
        for share in [0, 0.35, 1] { #expect(try read(food, "confidence", share).confidence == share) }
    }

    @Test(arguments: [(1e300, 1_000), (-1e300, 0)]) func aWeightNobodyHasIsHeldAndNeverCounts(damaged: Double, held: Double) throws {
        let read = try read(weighIn, "kg", damaged)
        #expect(read.kg == held && !Weight.counts(read))
    }

    @Test(arguments: [1e300, -1e300, 0, 1e-300, 0.9, 1_001]) func aWaistNobodyHasIsNone(damaged: Double) throws {
        #expect(try read(settings, "finishWaistCm", damaged).finishWaistCm == nil)
        // The week's tape goes, and nothing else of its check-in.
        let whole = checkIn
        var untaped = whole
        untaped.waist = nil
        #expect(try taped(damaged, whole) == untaped)
    }

    /// The last weight kept is what a plan's first calories are worked out from while there's no trend.
    @Test(arguments: [1e300, -1e300, 0, 15, 500]) func aWeightNobodyHasIsNoPlaceToStartFrom(damaged: Double) throws {
        let real = weighIn
        let held = try read(weighIn, "kg", damaged)
        #expect(WeighInForm.latest([held]) == nil && WeighInForm.latest([real, held]) == real)
    }

    /// Plan counts a phase's weeks out one by one: a billion took all the memory there is, and fewer than none stopped the app.
    @Test func aPhaseOfNoSuchLengthIsHeld() throws {
        for (damaged, held) in [(2_000_000_000, 1_000), (0, 1), (-1, 1), (-2_000_000_000, 1)] {
            #expect(try read(phase, "weeks", damaged).weeks == held)
        }
        for (damaged, held) in [(1e300, 1), (-1e300, -1)] as [(Double, Double)] {
            #expect(try read(phase, "ratePerWeek", damaged).ratePerWeek == held)
        }
    }

    @Test(arguments: [(1e300, 1_000_000), (-1e300, 0), (-1, 0)]) func aTargetPastAnyIsHeld(damaged: Double, held: Double) throws {
        for key in ["kcal", "protein", "carbs", "fat"] {
            #expect(try number(read(targets, key, damaged), key) == held && number(read(checkIn, key, damaged), key) == held, "\(key)")
        }
        #expect(try read(checkIn, "expenditure", damaged).expenditure == held)
    }

    @Test func limitsTimesAndGoalsPastAnyAreHeld() throws {
        for (damaged, held) in [(1e300, 1_000_000), (-1e300, 0)] as [(Double, Double)] {
            #expect(try read(settings, "waterTarget", damaged).waterTarget == held)
            #expect(try read(cutBack, "goal", damaged).goal == held && read(cutBack, "goal", damaged).weeks == 1 + (held == 0 ? 4 : 0))
        }
        // A limit nobody could be over would say nothing about any day.
        for (damaged, held) in [(1e300, 1_000), (1_000_000, 1_000), (1_000.5, 1_000), (-1e300, 0)] as [(Double, Double)] {
            #expect(try read(settings, "caffeineLimit", damaged).caffeineLimit == held)
        }
        // It's never cut back up to its goal.
        for (damaged, held) in [(1e300, 1_000_000), (-1e300, cutBack.goal)] as [(Double, Double)] {
            #expect(try read(cutBack, "from", damaged).from == held)
        }
        for (damaged, held) in [(1e300, 10_000), (-1e300, 0)] as [(Double, Double)] {
            #expect(try read(fast, "goalHours", damaged).goalHours == held)
        }
        for (damaged, hour, minutes, weeks) in [(2_000_000_000, 23, 1_439, 1_000), (-1, 0, 0, 0), (-2_000_000_000, 0, 0, 0)] {
            #expect(try read(settings, "logFirstHour", damaged).logFirstHour == hour && read(settings, "logLastHour", damaged).logLastHour == hour)
            #expect(try read(checkIn, "graceWeeks", damaged).graceWeeks == weeks)
            var settings = settings
            settings.doseTimes = [.morning: damaged, .bedtime: 1_350]
            #expect(try again(settings).doseTimes == [.morning: minutes, .bedtime: 1_350])
        }
    }

    // MARK: The rest of each

    /// They're read by hand for this: every field comes back, and only those that can be missing may be. A field added and left out
    /// would only be seen with a value: give it one.
    @Test func everyFieldOfWhatIsLoggedIsRead() throws {
        try readsBack(
            food,
            optionals: [
                "brand": { $0.brand = nil }, "foodID": { $0.foodID = nil }, "grams": { $0.grams = nil }, "unitID": { $0.unitID = nil },
                "count": { $0.count = nil }, "micros": { $0.micros = nil }, "processing": { $0.processing = nil },
                "fermented": { $0.fermented = nil }, "fluid": { $0.fluid = nil }, "confidence": { $0.confidence = nil },
                "loggedAt": { $0.loggedAt = nil },
            ])
        try readsBack(water)
        try readsBack(weighIn)
        try readsBack(fast, optionals: ["end": { $0.end = nil }])
        try readsBack(dose)
        try readsBack(taken, optionals: ["doseID": { $0.doseID = nil }, "nutrients": { $0.nutrients = nil }])
    }

    @Test func everyFieldOfAPlanAndACheckInIsRead() throws {
        try readsBack(phase, optionals: ["endedEarly": { $0.endedEarly = nil }])
        try readsBack(targets)
        try readsBack(tape)
        try readsBack(
            checkIn,
            optionals: [
                "plan": { $0.plan = nil }, "planCheck": { $0.planCheck = nil }, "answers": { $0.answers = nil }, "waist": { $0.waist = nil },
                "madeFor": { $0.madeFor = nil }, "graceWeeks": { $0.graceWeeks = nil },
            ])
    }

    @Test func everySettingIsRead() throws {
        try readsBack(cutBack)
        try readsBack(
            settings,
            optionals: [
                "onboardedAt": { $0.onboardedAt = nil }, "assessmentStart": { $0.assessmentStart = nil }, "phaseOverride": { $0.phaseOverride = nil },
                "tracksDrinks": { $0.tracksDrinks = nil }, "caffeineLimit": { $0.caffeineLimit = nil },
                "caffeineCutBack": { $0.caffeineCutBack = nil }, "waterTarget": { $0.waterTarget = nil }, "doseTimes": { $0.doseTimes = nil },
                "supplementReminders": { $0.supplementReminders = nil }, "tracksMealTiming": { $0.tracksMealTiming = nil },
                "tracksSupplements": { $0.tracksSupplements = nil }, "fastAlerts": { $0.fastAlerts = nil },
                "fastingScreenSeen": { $0.fastingScreenSeen = nil }, "checkInPutAway": { $0.checkInPutAway = nil },
                "logFirstHour": { $0.logFirstHour = nil }, "logLastHour": { $0.logLastHour = nil }, "finishWaistCm": { $0.finishWaistCm = nil },
            ])
    }

    private func readsBack<T: Codable & Equatable>(_ value: T, optionals: [String: (inout T) -> Void] = [:]) throws {
        let written = try json(value)
        #expect(Mirror(reflecting: value).children.count == written.count, "A field has no value here")
        #expect(try again(value) == value && read(value, "addedLater", 1) == value)
        for key in written.keys {
            if let clear = optionals[key] {
                var without = value
                clear(&without)
                #expect(try read(value, key, nil) == without && read(value, key, NSNull()) == without, "\(key)")
            } else {
                #expect(throws: DecodingError.self, "\(key)") { try read(value, key, nil) }
                #expect(throws: DecodingError.self, "\(key)") { try read(value, key, NSNull()) }
            }
        }
    }

    // MARK: The app on them

    /// What the app has stored, restored from a backup with `damaged` in it, and read as at a launch and on Today, Plan and the Watch:
    /// nothing it says is past what a number on a screen can be, which on the Watch has 32 bits.
    @Test(arguments: [
        (#""kcal":149"#, #""kcal":1e300"#), (#""kcal":149"#, #""kcal":5000000000000000000"#), (#""protein":8.5"#, #""protein":-1e300"#),
        (#""grams":245"#, #""grams":1e-300"#), (#""fluid":60"#, #""fluid":1e300"#), (#""calcium":296"#, #""calcium":1e300"#),
        (#""ml":500"#, #""ml":1e300"#), (#""kg":82.4"#, #""kg":1e300"#), (#""kg":82.4"#, #""kg":1e-300"#),
        (#""goalHours":16"#, #""goalHours":1e300"#), (#""weeks":12"#, #""weeks":-1"#), (#""weeks":12"#, #""weeks":5000000000000000000"#),
        (#""ratePerWeek":-0.006"#, #""ratePerWeek":-1e300"#), (#""kcal":2100"#, #""kcal":1e300"#), (#""kcal":2050"#, #""kcal":1e300"#),
        (#""expenditure":2570"#, #""expenditure":1e300"#), (#""expenditure":2570"#, #""expenditure":5000000000000000000"#),
        (#""graceWeeks":2"#, #""graceWeeks":9223372036854775807"#), (#""cm":92.5"#, #""cm":1e300"#),
        (#""finishWaistCm":88"#, #""finishWaistCm":1e-300"#), (#""caffeineLimit":350"#, #""caffeineLimit":1e300"#),
        (#""waterTarget":2500"#, #""waterTarget":1e300"#), (#""from":500"#, #""from":1e300"#), (#""goal":200"#, #""goal":-1e300"#),
        (#""logFirstHour":6"#, #""logFirstHour":5000000000000000000"#), (#""servingCount":1"#, #""servingCount":1e-300"#),
        (#""count":2"#, #""count":1e300"#), (#""value":24"#, #""value":1e300"#),
    ]) func theAppOpensOnThem(value: String, damaged: String) throws {
        let text = String(decoding: try SystemJSON.encoder().encode(stored), as: UTF8.self)
        #expect(text.contains(value))
        let read = try SystemJSON.decoder().decode(Stored.self, from: Data(text.replacingOccurrences(of: value, with: damaged).utf8))
        for status in [CheckIn.Status.manual, .updated] {
            var checkIn = read.checkIn
            checkIn.status = status
            let state = MacroState(
                profile: SharedProfile(sex: .male, birthYear: 1990, heightCm: 182, createdBy: .macroTrack), settings: read.settings,
                entries: [read.food],
                weighIns: (0..<20).map { WeighIn(date: read.weighIn.date.addingTimeInterval(-86_400 * Double($0)), kg: 82.4) }
                    + [read.weighIn], plan: read.plan, checkIns: [checkIn], supplements: [read.supplement], supplementLogs: [read.taken],
                water: [read.water], fasts: [read.fast], today: today, now: now)
            let analysis = MacroAnalyst.analyse(state)
            _ = try SystemJSON.encoder().encode(MacroAnalyst.nutritionSummary(state, analysis))
            _ = try SystemJSON.encoder().encode(MacroAnalyst.appSummary(state, analysis))
            #expect((1_000...6_000).contains(analysis.maintenance.kcal) || analysis.maintenance.kcal == checkIn.expenditure)
            let wrist = WristToday(state: state, analysis: analysis)
            let snapshot = WristSnapshot(wrist, updated: now)
            _ = try snapshot.encoded()
            let said: [Double?] =
                [snapshot.kcal, snapshot.protein, snapshot.water].compactMap(\.self).flatMap { [$0.eaten, $0.target] }
                + [analysis.targets.kcal, analysis.targets.protein, analysis.targets.carbs, analysis.targets.fat, analysis.maintenance.high]
                + [snapshot.fastGoalHours, read.settings.caffeineLimit, read.settings.waterTarget, read.plan.phases[0].ratePerWeek * 100]
            #expect(said.compactMap(\.self).allSatisfy { abs($0) < 2_000_000_000 }, "\(said)")
            let phase = PhaseFacts(read.plan.phases[0], today: today, deliveredRate: analysis.deliveredRate)
            #expect((1...1_000).contains(phase.filled.count) && phase.weeks == phase.filled.count)
            _ = YearFacts(read.plan, today: today)
            for dose in read.supplement.doses {
                let held = read.supplement.amounts(count: dose.count).values.map { $0 } + [read.supplement.nutrients(count: dose.count)?.protein ?? 0]
                #expect(held.allSatisfy { $0.isFinite })
            }
        }
    }

    private struct Stored: Codable {
        var settings: MacroSettings
        var plan: PhasePlan
        var checkIn: CheckIn
        var food: FoodEntry
        var weighIn: WeighIn
        var water: WaterLog
        var fast: Fast
        var supplement: Supplement
        var taken: SupplementLog
    }

    private var stored: Stored {
        var phase = phase
        phase.endedEarly = nil
        var fast = fast
        fast.end = nil
        return Stored(
            settings: settings,
            plan: PhasePlan(phases: [phase], headline: "Cut", reasons: [], confidence: nil, arc: "", created: now, updatedAt: now), checkIn: checkIn,
            food: food, weighIn: weighIn, water: water, fast: fast, supplement: powder, taken: taken)
    }

    // MARK: Reading

    private var food: FoodEntry {
        FoodEntry(
            date: now, day: today, name: "Yogurt", brand: "Own", foodID: "usda:1", amountLabel: "1 cup", grams: 245, unitID: "cup", count: 1,
            nutrients: Nutrients(kcal: 149, protein: 8.5, carbs: 11.4, fat: 8), micros: ["calcium": 296], processing: .whole, fermented: true,
            fluid: 60, source: .search, confidence: 0.8, updatedAt: now, loggedAt: now.addingTimeInterval(-60))
    }
    private var water: WaterLog { WaterLog(date: now, day: today, ml: 500, updatedAt: now) }
    private var weighIn: WeighIn { WeighIn(date: now, kg: 82.4, updatedAt: now) }
    private var fast: Fast { Fast(start: now, goalHours: 16, end: now.addingTimeInterval(57_600), updatedAt: now) }
    private var dose: Dose { Dose(time: .evening, count: 2, days: .weekdays([.monday, .friday])) }
    private var powder: Supplement {
        let facts = SupplementFacts(
            id: "custom:1", name: "Protein powder", servingCount: 1, unit: "scoop",
            ingredients: [
                SupplementIngredient(name: "Protein", amount: 24, unit: "g"), SupplementIngredient(name: "Vitamin D", amount: 25, unit: "mcg"),
            ], source: .custom)
        return Supplement(facts: facts, doses: [dose], updatedAt: now)
    }
    private var taken: SupplementLog { SupplementLog(supplement: powder, doseID: UUID(), date: now, day: today, count: 2, updatedAt: now) }
    private var phase: PlannedPhase {
        PlannedPhase(kind: .cut, ratePerWeek: -0.006, weeks: 12, start: today.adding(days: -8), endedEarly: today.adding(days: 40))
    }
    private let targets = MacroTargets(kcal: 2_050, protein: 165, carbs: 190, fat: 70)
    private var tape: TapeReading { TapeReading(cm: 92.5, day: today) }
    private var checkIn: CheckIn {
        CheckIn(
            day: today, expenditure: 2_570, kcal: 2_100, protein: 160, carbs: 200, fat: 73, status: .manual, reason: "Yours", plan: targets,
            planCheck: "Hold", answers: WeekAnswers(hunger: .some, tiredness: .fine, keepGoing: .yes), waist: tape, graceWeeks: 2,
            madeFor: PhaseStamp(phase), updatedAt: now)
    }
    private var cutBack: CaffeineCutBack { CaffeineCutBack(start: today.adding(days: -10), from: 500, goal: 200) }
    private var settings: MacroSettings {
        var settings = MacroSettings(
            onboardedAt: now, assessmentStart: today.adding(days: -40), dietHistory: .recentCut, phaseOverride: .cut, showAllMacros: false,
            allowCloudAI: false, saveToHealth: false, tracksSupplements: true, updatedAt: now)
        settings.tracksDrinks = true
        settings.caffeineLimit = 350
        settings.caffeineCutBack = cutBack
        settings.waterTarget = 2_500
        settings.doseTimes = [.morning: 420, .bedtime: 1_350]
        settings.supplementReminders = true
        settings.tracksMealTiming = true
        settings.fastAlerts = false
        settings.fastingScreenSeen = now
        settings.checkInPutAway = today
        settings.logFirstHour = 6
        settings.logLastHour = 22
        settings.finishWaistCm = 88
        return settings
    }

    /// The check-in with this waist in it.
    private func taped(_ cm: Double, _ checkIn: CheckIn) throws -> CheckIn {
        try read(checkIn, "waist", ["cm": cm, "day": json(tape)["day"] as Any])
    }

    /// A field by the name it's written under.
    private func number(_ value: some Encodable, _ key: String) throws -> Double? { try json(value)[key] as? Double }

    private func again<T: Codable>(_ value: T) throws -> T { try SystemJSON.decoder().decode(T.self, from: SystemJSON.encoder().encode(value)) }

    /// `value` as it's written, with `damaged` at `key`, or without it for nil, and read again.
    private func read<T: Codable>(_ value: T, _ key: String, _ damaged: Any?) throws -> T {
        var written = try json(value)
        written[key] = damaged
        return try SystemJSON.decoder().decode(T.self, from: JSONSerialization.data(withJSONObject: written))
    }

    private func json(_ value: some Encodable) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(value)) as? [String: Any])
    }
}
