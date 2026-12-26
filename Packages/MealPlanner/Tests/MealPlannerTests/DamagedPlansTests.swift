import Foundation
import SystemCore
import Testing

@testable import MealPlanner

/// Numbers no plan has, which a damaged or hand-edited backup can hold, are held to what there can be where a meal plan is read, so
/// nothing that counts its containers, fills its trays or says what's in it has to look. A plan the app made comes back as it was.
@Suite("Damaged meal plans")
struct DamagedPlansTests {
    // MARK: What there is

    /// Every kind of dish the planner makes, bowls and one of each breakfast and snack, for the least and the most anybody is given.
    @Test func aPlanTheAppMadeComesBackAsItWas() throws {
        for targets in [
            cut, PlanTargets(kcal: 1_200, protein: 60, carbs: 120, fat: 40), PlanTargets(kcal: 6_000, protein: 350, carbs: 700, fat: 180),
        ] {
            for oneDish in [false, true] {
                var plan = planner.plan(
                    start: monday, targets: targets, preferences: PlanPreferences(slots: Set(MealSlot.allCases), oneDish: oneDish), now: prepMorning)
                plan.logged = [plan.meals[0].id: [UUID()]]
                plan.checked = ["rice-white"]
                #expect(try again(plan) == plan)
            }
        }
        for template in Library.templates {
            let dish = planner.make(template, target: cut, preferences: PlanPreferences(), servings: 7)
            #expect(try again(dish) == dish, "\(template.id)")
        }
    }

    @Test func whatAPartWeighsIsKept() throws {
        for grams in [0, 0.001, 1, 47.5, 182, 400, 1_600, 10_000] { #expect(try read(rice, "grams", grams).grams == grams) }
        for amount in [0, 0.00004, 2.5, 4_700, 1_000_000] { #expect(try read(rice, "micros", ["iron": amount]).micros == ["iron": amount]) }
    }

    @Test func aWeekOfOneDishIsKept() throws {
        for servings in 0...28 { #expect(try read(bowl, "servings", servings).servings == servings) }
        for keeps in 0...7 { #expect(try read(bowl, "keeps", keeps).keeps == keeps) }
    }

    @Test func whatItWasSizedToIsKept() throws {
        for amount in [0, 65.5, 2_300, 10_000, 1_000_000] {
            for key in ["kcal", "protein", "carbs", "fat"] { #expect(try number(read(cut, key, amount), key) == amount, "\(key)") }
        }
    }

    @Test func aDayAndADateAreKept() throws {
        for day in ["0000-01-01", "2026-10-19", "9999-12-31", "999999-12-25"] { #expect(try read(plan, "start", day).start.iso == day) }
        for ms in [0, -1_000, 1_792_519_200_123] as [Int64] {
            let date = Date(timeIntervalSince1970: Double(ms) / 1_000)
            #expect(try read(plan, "createdAt", ms).createdAt == date && read(plan, "updatedAt", ms).updatedAt == date)
        }
    }

    // MARK: What there isn't

    @Test(arguments: [(1e300, 10_000), (10_001, 10_000), (-1e300, 0), (-1, 0), (1e-300, 0), (-1e-300, 0)])
    func aPartIsHeldToWhatAContainerCanHold(damaged: Double, held: Double) throws {
        #expect(try read(rice, "grams", damaged).grams == held)
    }

    @Test(arguments: [(1e300, 1_000_000), (-1e300, -1_000_000)]) func aVitaminPastAnyIsHeld(damaged: Double, held: Double) throws {
        #expect(try read(rice, "micros", ["iron": damaged]).micros == ["iron": held])
    }

    /// The containers are counted, added up and drawn one by one.
    @Test(arguments: [("9223372036854775807", 28), ("29", 28), ("-1", 0), ("-9223372036854775808", 0)])
    func aDishIsInNoMoreContainersThanAWeekHasMeals(damaged: String, held: Int) throws {
        // A number that has no place in an Int of 32 bits is refused there, as Swift does of itself.
        guard Int(damaged) != nil else { return }
        #expect(try replaced(bowl, #""servings":14"#, #""servings":\#(damaged)"#).servings == held)
    }

    @Test(arguments: [("9223372036854775807", 1_000), ("-1", 0), ("-9223372036854775808", 0)])
    func aDishKeepsNoShorterThanTheDayItsMade(damaged: String, held: Int) throws {
        guard Int(damaged) != nil else { return }
        let dish = try replaced(bowl, #""keeps":3"#, #""keeps":\#(damaged)"#)
        #expect(dish.keeps == held && dish.madeOnTheDay == (held == 0))
    }

    @Test(arguments: [(1e300, 1_000_000), (-1e300, 0), (-1, 0)]) func whatItWasSizedToIsHeld(damaged: Double, held: Double) throws {
        for key in ["kcal", "protein", "carbs", "fat"] { #expect(try number(read(cut, key, damaged), key) == held, "\(key)") }
    }

    /// A swap writes the week's days again: past the last day there's text for, the plan couldn't be read back.
    @Test(arguments: ["999999-12-26", "999999-12-31"]) func aWeekEndsOnADayThatCanBeWritten(start: String) throws {
        let read = try read(plan, "start", start)
        #expect(read.start.iso == "999999-12-25" && read.end.iso == "999999-12-31")
        let rebuilt = planner.replan(read, preferences: read.preferences, now: prepMorning)
        #expect(try again(rebuilt) == rebuilt)
    }

    @Test(arguments: [1e300, -1e300]) func aDateThatCantBeWrittenIsTheOldest(damaged: Double) throws {
        let oldest = Date(timeIntervalSince1970: 0)
        #expect(try read(plan, "createdAt", damaged).createdAt == oldest && read(plan, "updatedAt", damaged).updatedAt == oldest)
    }

    // MARK: The rest of each

    /// They're read by hand for this: every field comes back, and only those that can be missing may be. A field added and left out
    /// would only be seen with a value: give it one.
    @Test func everyFieldIsRead() throws {
        try readsBack(cut)
        try readsBack(rice, optionals: ["processing": { $0.processing = nil }, "fermented": { $0.fermented = nil }])
        try readsBack(bowl, optionals: ["profileID": { $0.profileID = nil }, "templateID": { $0.templateID = nil }])
        try readsBack(plan)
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

    // MARK: Everything on them

    /// Two dishes with one id, two meals in one place and a part twice: the first of each is the one, and nothing stops.
    @Test func twoRowsWithOneID() throws {
        var twice = plan
        let first = try #require(twice.recipes.firstIndex { $0.kind == .bowl })
        let bowl = twice.recipes[first]
        var second = bowl
        second.title = "The same again"
        second.items += [rice, rice]
        twice.recipes.insert(second, at: first + 1)
        twice.meals += twice.meals
        #expect(twice.recipe(bowl.id)?.title == bowl.title)
        #expect(twice.meals(on: monday).count == 2 * plan.meals(on: monday).count)
        #expect(PrepGuide.make(for: twice).packing.map(\.id).filter { $0 == bowl.id }.count == 2)
        let (said, steps) = try everything(on: twice)
        #expect(said.allSatisfy { abs($0) < 2_147_483_648 } && steps < 100)
        let kept = planner.swap(bowl.id, in: twice, now: monday.adding(days: 3).date())
        #expect(kept.recipes.filter { $0.id == bowl.id }.allSatisfy { $0.servings <= 28 })
    }

    /// Each number a plan holds, in turn, as each of nine it never is: first every one of its kind, then the first alone. The app makes
    /// all it makes of a plan, nothing it says is past what a number has room for in 32 bits, and prep day stays a list a person could
    /// scroll. What isn't a whole number, where one is asked for, Swift refuses by itself, and a kind of food there isn't.
    @Test func noOddNumberStopsAPlan() throws {
        let odd: [Any] = [1e300, -1e300, 1e-300, -1e-300, 5e18, Int64.max, Int64.min, -1, 0]
        let written = try json(plan)
        let kinds = Set(Self.numbers(in: written)).sorted()
        #expect(
            kinds.count >= 18 && Set(kinds).isSuperset(of: ["recipes.servings", "recipes.keeps", "recipes.items.grams", "targets.kcal"]), "\(kinds)")
        var read = 0
        for kind in kinds {
            for (n, damaged) in odd.enumerated() {
                for onlyFirst in [false, true] {
                    var left = onlyFirst ? 1 : Int.max
                    let text = try JSONSerialization.data(withJSONObject: Self.put(damaged, at: kind[...], in: written, left: &left))
                    guard let plan = try? Self.decoder.decode(MealPlan.self, from: text) else {
                        #expect(
                            ["recipes.servings", "recipes.keeps", "recipes.items.processing"].contains(kind), "\(kind) with \(damaged) isn't read")
                        continue
                    }
                    read += 1
                    let (said, steps) = try everything(on: plan, planning: n < 2)
                    #expect(said.allSatisfy { $0.isFinite && abs($0) < 2_147_483_648 }, "\(kind) with \(damaged): \(said.map(abs).max() ?? 0)")
                    #expect(steps < 2_000, "\(kind) with \(damaged): \(steps) steps")
                }
            }
        }
        #expect(read > 300)
    }

    /// What the app makes of a plan, and the numbers it says of it; and how many steps prep day has.
    private func everything(on plan: MealPlan, planning: Bool = true) throws -> (said: [Double], steps: Int) {
        var said: [Double] = []
        func say(_ n: Nutrients) { said += [n.kcal, n.protein, n.carbs, n.fat, n.fiber ?? 0, n.sugar ?? 0, n.saturatedFat ?? 0, n.sodium ?? 0] }
        func say(_ plan: MealPlan) {
            for day in [plan.prepDay] + plan.days {
                say(plan.planned(on: day))
                for open in plan.unplanned(on: day) { say(open.room.nutrients) }
                #expect(plan.covers(day) == (day != plan.prepDay))
            }
            for recipe in plan.recipes {
                say(recipe.nutrients)
                said += [Double(recipe.servings), Double(recipe.keeps), recipe.items.map(\.grams).reduce(0, +)]
                for key in Set(recipe.items.flatMap(\.micros.keys)) { said.append(recipe.items.compactMap { $0.micros[key] }.reduce(0, +)) }
            }
            for item in Groceries.list(for: plan) { said += [item.grams, Double(item.count ?? 0)] }
        }
        say(plan)
        let guide = PrepGuide.make(for: plan)
        said += [Double(guide.minutes), Double(guide.containers), Double(guide.steps.count)]
        for step in guide.steps {
            said += [Double(step.minute), Double(step.minutes)]
            guard let weigh = step.weigh else { continue }
            said += [weigh.grams, Double(weigh.water(for: weigh.grams) ?? 0)]
            // The most the counter takes for this batch.
            let readings = PrepReadings(grams: [step.id: weigh.grams * 4])
            for change in readings.changes(for: step, in: plan.recipes, guide: guide) {
                said += [change.kcal, change.protein, Double(change.servings)]
            }
            for recipe in readings.apply(to: plan.recipes, guide: guide) { say(recipe.nutrients) }
        }
        _ = try Self.encoder.encode(plan)
        guard planning else { return (said, guide.steps.count) }
        let wednesday = plan.start.adding(days: 2)
        let now = wednesday.date().addingTimeInterval(12 * 3_600)
        for next in [
            planner.shuffle(plan, variation: 1, now: now), planner.replan(plan, preferences: plan.preferences, now: now),
            planner.swap(planner.swappable(plan, today: wednesday).first ?? "", in: plan, now: now),
        ] {
            say(next)
            said.append(Double(PrepGuide.make(for: next).steps.count))
            #expect(try again(next) == next)
        }
        return (said, guide.steps.count)
    }

    /// Where the numbers are, a vitamin's by its record and not its name: "recipes.items.grams".
    private static func numbers(in value: Any, at path: String = "") -> [String] {
        if let fields = value as? [String: Any] {
            if path.hasSuffix("micros") { return fields.isEmpty ? [] : [path] }
            return fields.flatMap { numbers(in: $1, at: path.isEmpty ? $0 : "\(path).\($0)") }
        }
        if let list = value as? [Any] { return list.flatMap { numbers(in: $0, at: path) } }
        return value is String || value is Bool && isTruth(path) ? [] : [path]
    }

    /// A yes or no is a number too, once read from JSON.
    private static func isTruth(_ path: String) -> Bool {
        ["cheaper", "quicker", "oneDish", "freezes", "onTheDay", "fermented"].contains(path.split(separator: ".").last.map(String.init) ?? "")
    }

    private static func put(_ number: Any, at path: Substring, in value: Any, left: inout Int) -> Any {
        if let list = value as? [Any] { return list.map { put(number, at: path, in: $0, left: &left) } }
        guard var fields = value as? [String: Any] else {
            guard left > 0 else { return value }
            left -= 1
            return number
        }
        if path.isEmpty {
            // A record's vitamins.
            for key in fields.keys.sorted() { fields[key] = put(number, at: "", in: fields[key] ?? 0, left: &left) }
            return fields
        }
        let key = path.prefix { $0 != "." }
        if let inner = fields[String(key)] { fields[String(key)] = put(number, at: path.dropFirst(key.count + 1), in: inner, left: &left) }
        return fields
    }

    // MARK: Reading

    /// A week with every kind of dish, a logged meal and one whose numbers are all there.
    private var plan: MealPlan {
        var plan = planner.plan(
            start: monday, targets: cut, preferences: PlanPreferences(slots: Set(MealSlot.allCases), oneDish: true), now: prepMorning)
        plan.recipes[0].items[0].nutrients.sugar = 1
        plan.recipes[0].items[0].nutrients.saturatedFat = 1
        plan.recipes[0].items[0].nutrients.sodium = 400
        plan.logged = [plan.meals[0].id: [UUID()]]
        plan.checked = ["rice-white"]
        plan.createdAt = prepMorning.addingTimeInterval(-60)
        return plan
    }

    private var rice: PlannedItem {
        PlannedItem(
            ingredientID: "rice-white", foodID: "usda:1", name: "White rice", grams: 180,
            nutrients: Nutrients(kcal: 234, protein: 4.8, carbs: 51, fat: 0.5),
            micros: ["iron": 2.2], processing: .processed, fermented: false, onTheDay: false)
    }
    private var bowl: PlannedRecipe {
        PlannedRecipe(
            id: "bowl:teriyaki:chicken-breast:rice-white:broccoli", kind: .bowl, title: "Teriyaki", slots: [.lunch, .dinner], items: [rice],
            servings: 14, keeps: 3, freezes: true, profileID: "teriyaki", templateID: "none")
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return encoder
    }()
    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return decoder
    }()

    /// A field by the name it's written under.
    private func number(_ value: some Encodable, _ key: String) throws -> Double? { try json(value)[key] as? Double }

    private func again<T: Codable>(_ value: T) throws -> T { try Self.decoder.decode(T.self, from: Self.encoder.encode(value)) }

    /// `value` as it's written, with `damaged` at `key`, or without it for nil, and read again.
    private func read<T: Codable>(_ value: T, _ key: String, _ damaged: Any?) throws -> T {
        var written = try json(value)
        written[key] = damaged
        return try Self.decoder.decode(T.self, from: JSONSerialization.data(withJSONObject: written))
    }

    /// `value` with `text` written as `damaged`, for a number past what the test's own Int could hold.
    private func replaced<T: Codable>(_ value: T, _ text: String, _ damaged: String) throws -> T {
        let written = String(decoding: try Self.encoder.encode(value), as: UTF8.self)
        #expect(written.contains(text))
        return try Self.decoder.decode(T.self, from: Data(written.replacingOccurrences(of: text, with: damaged).utf8))
    }

    private func json(_ value: some Encodable) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Self.encoder.encode(value)) as? [String: Any])
    }
}
