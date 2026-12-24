import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// What the composer makes of a line and what Return does with it, over the bundled catalog: the foods,
/// their order and their times, what's left in the field, and what else can happen while Return is
/// finding them. The rules are FoodLogging's; how they're put together here is the composer's.
@MainActor
struct ComposerAppTests {
    /// The model with it, since the composer doesn't keep it.
    func setUp(_ text: String = "", own: [Food] = []) async -> (AppModel, TodayComposer) {
        let model = TestEnvironment().model()
        model.onboard()
        for food in own {
            let saved = model.save(customFood: food)
            #expect(await eventually(timeout: .seconds(30)) { model.personalFood(saved.id) != nil })
        }
        let composer = TodayComposer()
        composer.attach(model)
        composer.text = text
        return (model, composer)
    }

    func own(_ name: String, kcal: Double) -> Food {
        Food(id: "own:\(name)", name: name, basis: .serving, nutrients: Nutrients(kcal: kcal, protein: 6, carbs: 1, fat: 5), source: .custom)
    }

    func logged(_ model: AppModel) -> [FoodEntry] { model.entries(on: model.today).sorted { $0.date < $1.date } }

    // MARK: Return

    @Test func returnLogsTheFoodsAsTypedASecondApart() async throws {
        let (model, composer) = await setUp("banana 150, qqxzv, 300 kcal, banana 40")

        await composer.submit()

        let foods = logged(model)
        #expect(foods.map(\.grams) == [150, nil, 40])
        #expect(foods.map(\.source) == [.search, .quickAdd, .search])
        for (earlier, later) in zip(foods, foods.dropFirst()) {
            #expect(abs(later.date.timeIntervalSince(earlier.date) - 1) < 0.002, "a second apart, the words nothing matched taking none")
        }
        #expect(foods.allSatisfy { $0.day == Day($0.date) })
        #expect(composer.text.isEmpty)
        #expect(model.takeLoggerText() == "qqxzv")
    }

    @Test func aLetterOfTheirOwnFoodsNameLogsIt() async throws {
        let (model, composer) = await setUp("special k, banana 100", own: [own("Special K", kcal: 114)])

        await composer.submit()

        #expect(logged(model).map { $0.nutrients.kcal.rounded() } == [114, 89])
        #expect(composer.text.isEmpty)
    }

    @Test func whatsStillBeingTypedStaysInTheField() async {
        let (model, composer) = await setUp("b, banana 100, c")

        await composer.submit()

        #expect(logged(model).count == 1)
        #expect(composer.text == "b, c")
    }

    @Test(arguments: ["", "  ", ", "])
    func returnOnNothingLeavesTheField(typed: String) async {
        let (model, composer) = await setUp(typed)

        await composer.submit()

        #expect(composer.text == typed)
        #expect(logged(model).isEmpty)
        #expect(model.logger == nil)
    }

    // MARK: While Return is finding them

    @Test func aSecondReturnWhileItsFindingThemDoesNothing() async throws {
        let (model, composer) = await setUp("banana 150, 300 kcal")
        let match = try #require(composer.matches.first)

        let returned = Task { await composer.submit() }
        await Task.yield()
        #expect(composer.submitting)
        await composer.submit()
        #expect(composer.submitting, "the second went at once")
        composer.log(match)
        #expect(logged(model).isEmpty)
        await returned.value

        #expect(logged(model).count == 2, "logged once")
        #expect(!composer.submitting)
    }

    /// A sync lands while Return looks: the answers kept so far are dropped, not the foods it found.
    @Test func theirFoodsChangingWhileItsFindingThemLosesNothing() async {
        let (model, composer) = await setUp("banana 150, coffee 200")

        let returned = Task { await composer.submit() }
        await Task.yield()
        #expect(composer.submitting)
        composer.attach(model)
        while composer.submitting {
            composer.attach(model)
            await Task.yield()
        }
        await returned.value

        #expect(logged(model).map(\.grams) == [150, 200])
        #expect(model.logger == nil, "none of them is a food that wasn't found")
    }

    @Test(arguments: [
        ("banana 150", "rice", "rice"), ("banana 150", "banana 15", "banana 15"), ("banana 150", "banana 150, , rice", "rice"),
        ("banana 150, b", "banana 150, b, 300 kcal", "b, 300 kcal"),
    ])
    func theFieldKeepsWhatsTypedMeanwhile(submitted: String, now: String, left: String) async {
        let (model, composer) = await setUp(submitted)

        let returned = Task { await composer.submit() }
        await Task.yield()
        #expect(composer.submitting)
        composer.text = now
        await returned.value

        #expect(composer.text == left)
        #expect(logged(model).map(\.grams) == [150])
    }

    // MARK: What the words come to

    @Test func theirOwnFoodsAnswerBeforeTheCatalogs() async throws {
        let (model, composer) = await setUp("2 qqegg, toast", own: [own("Qqegg", kcal: 78)])

        #expect(model.personal.count == 1)
        #expect(composer.parts.map(\.query) == ["qqegg", "toast"])
        #expect(composer.earlier.map(\.entry?.nutrients.kcal) == [156])
        #expect(composer.matches.isEmpty, "toast isn't found, or not found, yet")
        #expect(composer.adding?.kcal == 156)

        await composer.search()

        #expect(composer.matches.count == 3)
        #expect(composer.matches.allSatisfy { $0.kind == .food && $0.food?.id == $0.id })
        let toast = try #require(composer.matches.first?.entry.nutrients.kcal)
        #expect(composer.adding?.kcal == 156 + toast)

        composer.text = "qqxzv, 120 cal soda"
        await composer.search()
        #expect(composer.earlier.map(\.unmatched) == ["qqxzv"])
        #expect(composer.matches.map(\.kind) == [.quickAdd])
        #expect(composer.matches.first?.entry.name == "Soda")
        #expect(composer.adding?.kcal == 120)

        composer.text = "qqxzv"
        #expect(composer.matches.map(\.kind) == [.unmatched("qqxzv")], "its answer is kept")
        #expect(composer.adding == nil)
    }

    /// Amounts a food can't be counted in as typed.
    @Test func amountsTheFoodHasNoUnitFor() throws {
        func portion(_ typed: String, of food: Food) throws -> (id: String, count: Double) {
            let amount = try #require(AddFoodText.parse(typed).first?.amount)
            let portion = TodayComposer.portion(amount, food: food, usual: FoodUnits.suggested(for: food))
            return (portion.unit.id, portion.count)
        }
        func plain(_ basis: FoodBasis) -> Food {
            Food(id: "plain", name: "Plain", basis: basis, nutrients: Nutrients(kcal: 50, protein: 1, carbs: 1, fat: 1), source: .custom)
        }
        #expect(try portion("8 oz x", of: plain(.ml)) == ("floz", 8))
        #expect(try portion("300 g x", of: plain(.serving)) == ("serving", 1))
        #expect(try portion("2 slices x", of: plain(.serving)) == ("serving", 2))
    }

    // MARK: Tiles

    @Test func theTilesGoWithTheMealBeingEaten() async {
        let (model, composer) = await setUp()
        func entry(_ name: String, kcal: Double, at date: Date) -> FoodEntry {
            FoodEntry(date: date, name: name, amountLabel: "1", nutrients: Nutrients(kcal: kcal, protein: 1, carbs: 1, fat: 1), source: .search)
        }
        let noon = model.today.adding(days: -1).at(hour: 12, minute: 0)
        model.log([entry("Chicken", kcal: 300, at: noon), entry("Rice", kcal: 200, at: noon), entry("Coffee", kcal: 5, at: noon)])
        // To the millisecond, as the store keeps it: read back, a food logged now is never after now.
        let now = Date().roundedToMilliseconds
        model.log([entry("Chicken", kcal: 300, at: now), entry("Coffee", kcal: 5, at: now)])

        composer.refreshTiles(now: now)
        #expect(composer.tilesTitle == "Goes with chicken", "not with the coffee")
        #expect(composer.tiles.map(\.template.name) == ["Rice"])

        composer.refreshTiles(now: now.addingTimeInterval(46 * 60))
        #expect(composer.tilesTitle == "Usually around now")
        #expect(Set(composer.tiles.map(\.template.name)) == ["Chicken", "Rice", "Coffee"])
    }
}
