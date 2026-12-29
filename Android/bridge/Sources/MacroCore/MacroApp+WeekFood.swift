import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// The week's food: its numbers and the one fix it calls for on Today, the food that a tap on that logs, what "Not now" puts away, and every
// nutrient. What's called for and when it's done for the day are NutritionEngine's (`WeekFoodFacts`, `FoodAction`, `PutAway`), and which
// food, at what portion, FoodLogging's (`MicroFix`, `FermentedFix`).

extension MacroApp {
    // MARK: - Calls

    /// Every nutrient followed, as `BridgeJSON` of a `MacroNutrientsScreen`.
    public func nutrientsJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let (_, analysed) = try analysed(at: moment)
        return BridgeJSON.string(MacroNutrientsScreen(analysed.analysis?.micros, status: status(moment)))
    }

    /// This week's food on Today (a `MacroWeekFoodRequest`), as `BridgeJSON` of a `MacroWeekFood`. Without `search` it answers at once with
    /// the food found last, and says whether one is still to be looked for; that takes the catalog, and Kotlin asks again for it.
    public func weekFoodJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroWeekFoodRequest = try Self.decode(requestJSON)
        let (records, analysed) = try analysed(at: moment)
        let status = status(moment)
        var screen = MacroWeekFood(revision: status.revision, analysis: status.analysis, today: status.today, finding: false)
        guard let analysis = analysed.analysis else { return BridgeJSON.string(screen) }
        let isHidden = Self.isHidden(request.hidden, moment)
        let todays = records.entries(on: moment.today)
        search.follow(records.foodLog.eaten, own: records.own, now: moment.now)
        fixes.follow(search.personal)
        var facts = weekFood(analysis, todays, isHidden)
        var wanted = wanted(facts, analysis, todays, isHidden, moment.today)
        // With the nutrient's food in the log already, it's a fermented one's turn. Each is looked for once in a call at most, whatever is
        // still due after it: every other call waits for this one.
        var looked: Set<FixesOnOffer.Want> = []
        while request.search, let want = wanted, looked.insert(want).inserted {
            look(for: want, analysis, moment.today)
            facts = weekFood(analysis, todays, isHidden)
            wanted = self.wanted(facts, analysis, todays, isHidden, moment.today)
        }
        screen.numbers = facts?.numbers.map { MacroWeekNumbers($0) }
        screen.fix = facts?.fix.map { action in
            let food = Self.want(action, analysis).flatMap { fixes[$0] }.map { MacroFixFood($0, id: fixes.offer($0)) }
            return MacroWeekFix(action, food: food, swap: analysis.quality.ultraSources.first)
        }
        screen.finding = wanted != nil
        return BridgeJSON.string(screen)
    }

    /// Logs a fix's food (a `MacroFixRequest`) at the portion that was offered, now, with an Undo, and says so as `BridgeJSON` of a
    /// `MacroReceipt`. One that isn't held any more is "tooLate".
    public func logFixJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFixRequest = try Self.decode(requestJSON)
        let receipt = try once(request.action, moment) { _ throws(MacroCoreError) in
            guard let fix = fixes.offered(request.id) else { return tooLate(moment) }
            return try log(
                [FoodEntries.entry(for: fix.food, count: fix.count, unit: fix.unit, source: .search, date: moment.now)], as: .foods, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// "Not now" on something the week's food calls for, or on a nutrient past its safe limit (a `MacroPutAwayRequest`): the list to keep,
    /// as `BridgeJSON` of a `MacroPutAwayList`. The store isn't read and nothing is saved: it's kept on the phone, as on iOS.
    public func putAwayJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroPutAwayRequest = try Self.decode(requestJSON)
        let isKnown = Micronutrients.info(request.key) != nil || [QualityAction.ultra, .fermented].contains { $0.hideKey == request.key }
        // Which it was isn't said: this ends in the log.
        guard isKnown else { throw .invalidRequest("What was put away is neither a nutrient nor about food quality") }
        let away = Self.isHidden(request.hidden, moment)
        let until = PutAway.until(now: moment.now).wholeMilliseconds
        return BridgeJSON.string(
            MacroPutAwayList(
                hidden: request.hidden.filter { $0.key != request.key && away($0.key) } + [MacroPutAway(key: request.key, untilMillis: until)]))
    }

    // MARK: - What the week calls for

    /// Whether something is still put away at the moment, by its key.
    static func isHidden(_ hidden: [MacroPutAway], _ moment: Moment) -> (String) -> Bool {
        let until = Dictionary(hidden.map { ($0.key, Date(wholeMilliseconds: $0.untilMillis)) }, uniquingKeysWith: max)
        return { PutAway.isHidden(until: until[$0], now: moment.now) }
    }

    private func weekFood(_ analysis: MacroAnalysis, _ todays: [FoodEntry], _ isHidden: (String) -> Bool) -> WeekFoodFacts? {
        let short = analysis.micros.shortest?.nutrient.key
        let fix = short.flatMap { key in fixes[.nutrient(key)].map { (nutrient: key, food: $0.food.id) } }
        return WeekFoodFacts(analysis, todays: todays, fix: fix, isHidden: isHidden)
    }

    /// What a food is for: the shortest nutrient, or something fermented. Another nutrient has none (`MicroReport.shortest`).
    private static func want(_ action: FoodAction, _ analysis: MacroAnalysis) -> FixesOnOffer.Want? {
        switch action {
        case .nutrient(let reading):
            reading.nutrient.key == analysis.micros.shortest?.nutrient.key ? .nutrient(reading.nutrient.key) : nil
        case .quality(.fermented): .fermented
        case .quality(.ultra): nil
        }
    }

    /// The food that `facts` still hang on: the one for the nutrient whose turn it is, which says too whether that's done for today, and
    /// then the one for the fix there is.
    private func wanted(
        _ facts: WeekFoodFacts?, _ analysis: MacroAnalysis, _ todays: [FoodEntry], _ isHidden: (String) -> Bool, _ today: Day
    ) -> FixesOnOffer.Want? {
        let undone = FoodAction.week(analysis, todays: todays, fix: nil, isHidden: isHidden).first { !$0.isUrgent }
        return [undone, facts?.fix].compactMap { $0.flatMap { Self.want($0, analysis) } }.first { fixes.isDue($0, on: today) }
    }

    private func look(for want: FixesOnOffer.Want, _ analysis: MacroAnalysis, _ today: Day) {
        fixes.beforeLooking?(want)
        switch want {
        case .nutrient:
            let fix = analysis.micros.shortest.flatMap { short in
                short.target.flatMap { MicroFix.find(for: short.nutrient, target: $0, personal: search.personal, catalog: catalog) }
            }
            fixes.keep(
                fix.map {
                    FixesOnOffer.Fix(
                        food: $0.food, unit: $0.unit, count: $0.count, yours: $0.yours, adds: MacroQuantity($0.amount, $0.nutrient.unit))
                }, for: want, on: today)
        case .fermented:
            let fix = FermentedFix.find(personal: search.personal, catalog: catalog)
            fixes.keep(fix.map { FixesOnOffer.Fix(food: $0.food, unit: $0.unit, count: $0.count, yours: $0.yours) }, for: want, on: today)
        }
    }
}
