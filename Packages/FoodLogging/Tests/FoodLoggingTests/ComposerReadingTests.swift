import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// What a line typed comes to, from the answers known so far.
@Suite("The composer's reading")
struct ComposerReadingTests {
    /// 72 kcal each: "eggs" is their own food, eaten often.
    static let egg = Foods.plain("Egg", kcal: 144, portions: [Portion(label: "1 large", amount: 50)])
    static let toast = Foods.plain("Toast", kcal: 300)
    static let personal = [PersonalFood(food: egg, score: 3)]

    func read(_ text: String, answers: [String: [FoodMatch]] = [:], personal: [PersonalFood] = personal) -> ComposerReading {
        ComposerReading(text, answers: answers, personal: personal, date: noon)
    }

    // MARK: Before the catalogs answer, and after

    @Test func theirOwnFoodsAnswerAtOnce() throws {
        let first = read("2 eggs, toast")
        #expect(first.parts.map(\.query) == ["eggs", "toast"])
        let eggs = try #require(first.earlier.first?.entry)
        #expect(eggs.name == "Egg" && eggs.count == 2 && eggs.nutrients.isAbout(kcal: 144) && eggs.source == .search && eggs.date == noon)
        #expect(first.earlier.map(\.id) == [0] && first.earlier.first?.unmatched == nil)
        #expect(first.matches.isEmpty, "not found yet, which isn't the same as not there")
        #expect(first.unanswered == ["eggs", "toast"])
        #expect(first.adding?.isAbout(kcal: 144) == true)

        let then = read("2 eggs, toast", answers: ["eggs": found(Self.egg), "toast": []])
        #expect(then.matches.map(\.kind) == [.unmatched("toast")])
        #expect(then.matches.map(\.id) == ["unmatched"] && then.matches.first?.food == nil)
        #expect(then.unanswered.isEmpty)
        #expect(then.adding?.isAbout(kcal: 144) == true, "words nothing matched add nothing")
        #expect(read("toast", answers: ["toast": []]).adding == nil, "not even a 0")
    }

    @Test func wordsNothingMatchedStayBehindTheNextFood() {
        #expect(read("toast, 2 eggs").earlier.map(\.unmatched) == [nil], "not looked for yet")
        let after = read("toast, 2 eggs", answers: ["toast": []])
        #expect(after.earlier.map(\.unmatched) == ["toast"] && after.earlier.first?.entry == nil)
        #expect(after.unanswered == ["eggs"])
    }

    @Test func theFoodsFoundAreOfferedAtTheAmountTyped() throws {
        let brown = Foods.plain("Brown toast", kcal: 250)
        let french = Foods.plain("French toast", kcal: 230)
        let burnt = Foods.plain("Burnt toast", kcal: 310)
        let reading = read("eggs, toast 50", answers: ["toast": found(Self.toast, brown, french, burnt)])
        #expect(reading.matches.map(\.id) == ["own:Toast", "own:Brown toast", "own:French toast"], "three at most, best first")
        #expect(reading.matches.map { $0.entry.nutrients.kcal } == [150, 125, 115])
        #expect(reading.matches.allSatisfy { $0.kind == .food && $0.food?.id == $0.id })
        #expect(reading.adding?.isAbout(kcal: 72 + 150) == true, "the eggs, and the best of the toast")
    }

    @Test func threeOfTheirOwnAtMostTheMostEatenFirst() {
        let own = [("Egg roll", 1.0), ("Egg salad", 4), ("Eggnog", 2), ("Toast", 9), ("Egg", 3)].map {
            PersonalFood(food: Foods.plain($0.0), score: $0.1)
        }
        #expect(read("egg", personal: own).matches.map(\.entry.name) == ["Egg salad", "Egg", "Eggnog"])
    }

    @Test func aFoodStartsFromTheAmountLastHad() {
        let last = [PersonalFood(food: Foods.banana, score: 1, lastCount: 2, lastUnitID: "portion:1", lastAmount: 450)]
        #expect(read("banana", personal: last).matches.first?.entry.grams == 450)
        #expect(read("banana x2", personal: last).matches.first?.entry.grams == 900)
        #expect(read("banana 120", personal: last).matches.first?.entry.grams == 120)
        #expect(read("banana", answers: ["banana": found(Foods.banana)], personal: []).matches.first?.entry.grams == 118, "its own portion")
    }

    // MARK: Calories, and what isn't a food yet

    @Test func caloriesTypedAreAQuickAdd() throws {
        let coffee = read("eggs, coffee 120 cal")
        let match = try #require(coffee.matches.first)
        #expect(coffee.matches.count == 1 && match.id == "quickAdd" && match.kind == .quickAdd && match.food == nil)
        #expect(match.entry.name == "Coffee" && match.entry.nutrients == Nutrients(kcal: 120, protein: 0, carbs: 0, fat: 0))
        #expect(match.entry.amountLabel == "1 serving" && match.entry.source == .quickAdd && match.entry.date == noon)
        #expect(coffee.adding?.isAbout(kcal: 72 + 120) == true)
        #expect(coffee.unanswered == ["eggs"], "a number isn't searched for")
        #expect(read("500 kcal").matches.first?.entry.name == "Quick add")
        #expect(read("500 kcal, eggs").earlier.first?.entry?.nutrients.kcal == 500)
    }

    @Test func theNextFoodStillToComeKeepsTheOnesBefore() {
        let reading = read("2 eggs, ")
        #expect(reading.parts.last?.kind == .typing && reading.matches.isEmpty)
        #expect(reading.earlier.count == 1 && reading.adding?.isAbout(kcal: 144) == true)
        let nothing = read("")
        #expect(nothing.parts.isEmpty && nothing.matches.isEmpty && nothing.earlier.isEmpty && nothing.adding == nil && nothing.unanswered.isEmpty)
        #expect(read("200").matches.isEmpty, "an amount of nothing")
    }

    /// The catalogs wait for a word's second letter, so one isn't yet a food that wasn't found.
    @Test func aLetterIsntAFoodThatWasntFound() {
        #expect(read("t").unanswered.isEmpty)
        #expect(read("t", answers: ["t": []]).matches.isEmpty)
        #expect(read("t, eggs", answers: ["t": []]).earlier.first?.unmatched == nil)
        #expect(!ComposerReading.searchable(read("special k").parts[0]) && ComposerReading.searchable(read("k special").parts[0]))
        #expect(!ComposerReading.searchable(read("120 cal soda").parts[0]))
    }

    // MARK: Words no food has

    /// A line pasted without its spaces. It isn't searched for, which would hold everything up, and it needn't be: nothing's found for it.
    static let endless = String(repeating: "\u{9BAD}\u{9C7C}\u{7096}\u{8C46}", count: 25)

    @Test func aWordLongerThanAnyFoodsIsntSearchedFor() throws {
        let endless = Self.endless
        let read = read("eggs, \(endless)")
        #expect(!ComposerReading.searchable(read.parts[1]) && read.unanswered == ["eggs"])
        #expect(read.matches.map(\.kind) == [.unmatched(endless)], "known at once not to be there")
        #expect(self.read("\(endless), eggs").earlier.map(\.unmatched) == [endless])
        #expect(FoodCatalog.standard().search(endless).isEmpty, "and it isn't: a search finds nothing for it")
        // Their own food by that name is still theirs.
        let own = [PersonalFood(food: Foods.plain(endless), score: 1)]
        #expect(self.read(endless, personal: own).matches.map(\.kind) == [.food])
    }

    /// With other words it's searched for, as any word no food has is.
    @Test func withOtherWordsItIs() {
        let typed = "banana \(Self.endless)"
        #expect(read(typed).matches.isEmpty && read(typed).unanswered == [typed])
        #expect(read(typed, answers: [typed: []]).matches.map(\.kind) == [.unmatched(typed)])
        #expect(read("\(Self.endless) t").unanswered.isEmpty && read("\(Self.endless) t").matches.isEmpty, "a letter still being typed")
    }

    // MARK: Searching

    @Test func theirOwnFoodsLeadTheCatalogs() throws {
        let catalog = FoodCatalog.standard()
        let mine = Foods.plain("Banana")
        let often = Foods.plain("Banana split")
        let results = ComposerReading.search(
            "banana", in: catalog, personal: [PersonalFood(food: mine, score: 1), PersonalFood(food: often, score: 5)])
        #expect(results.prefix(2).map(\.food.name) == ["Banana split", "Banana"], "the most eaten, though the other is just what's typed")
        #expect(results.count == 12)
        #expect(results.dropFirst(2).contains { $0.food.id == Foods.banana.id })
    }
}

/// An amount as typed, in one of a food's units.
@Suite("Amounts typed")
struct TypedPortionTests {
    func portion(_ typed: String, of food: Food, usual: (unit: PortionUnit, count: Double)? = nil) throws -> (id: String, count: Double) {
        let amount = try #require(AddFoodText.parse(typed).first?.amount, "\(typed) has no amount")
        let portion = ComposerReading.portion(amount, food: food, usual: usual ?? FoodUnits.suggested(for: food))
        return (portion.unit.id, portion.count)
    }

    @Test func aNumberIsGramsOrSoManyOfItsOwnPortion() throws {
        let chicken = Foods.plain("Chicken")
        #expect(try portion("chick 200", of: chicken) == ("g", 200))
        #expect(try portion("chicken 2", of: chicken) == ("g", 200), "too few to be grams: twice the usual 100")
        let medium = FoodUnits.suggested(for: Foods.banana).unit.id
        #expect(try portion("2 bananas", of: Foods.banana) == (medium, 2))
        #expect(try portion("banana 120", of: Foods.banana) == ("g", 120))
        #expect(try portion("0.3 kg banana", of: Foods.banana) == ("g", 300))
        #expect(try portion("latte 330", of: Foods.latte) == ("ml", 330))
    }

    @Test func aMultipleIsOfTheUsualAmount() throws {
        let grams = try Foods.unit("g", of: Foods.banana)
        #expect(try portion("banana x2", of: Foods.banana, usual: (grams, 150)) == ("g", 300))
        #expect(try portion("half a banana", of: Foods.banana) == (FoodUnits.suggested(for: Foods.banana).unit.id, 0.5))
    }

    @Test func aMeasureIsTheFoodsOwnWhereItHasOne() throws {
        #expect(try portion("8 oz latte", of: Foods.latte) == ("floz", 8), "a drink's ounces are fluid ounces")
        #expect(try portion("4 oz banana", of: Foods.banana) == ("oz", 4))
        #expect(try portion("2 cups banana", of: Foods.banana).count == 480, "mashed is its own unit, so a plain cup is 240 g")
        #expect(try portion("2 cups latte", of: Foods.latte) == ("cup", 2))
        #expect(try portion("2 cups chicken", of: Foods.plain("Chicken")) == ("g", 480))
        #expect(try portion("2 tbsp chicken", of: Foods.plain("Chicken")) == ("g", 30))
    }

    @Test func aFoodCountedInServingsTakesNoWeight() throws {
        let bar = Foods.plain("Bar", basis: .serving)
        #expect(try portion("300 g bar", of: bar) == ("serving", 1), "never 300 servings")
        #expect(try portion("2 bars", of: bar) == ("serving", 2))
        #expect(try portion("50 cups bar", of: bar) == ("serving", 1))
        #expect(try portion("2 cups bar", of: bar) == ("serving", 2))
        let weighed = Foods.plain("Bar", basis: .serving, portions: [Portion(label: "1 serving (30 g)", amount: 1)])
        #expect(try portion("60 g bar", of: weighed) == ("g", 60))
    }

    @Test func aPieceIsThePortionNamedForIt() throws {
        let bread = Foods.plain("Bread", portions: [Portion(label: "1 loaf", amount: 500), Portion(label: "1 slice", amount: 30)])
        let slice = try #require(FoodUnits.units(for: bread).first { $0.label == "slice" }).id
        let loaf = try #require(FoodUnits.units(for: bread).first { $0.label == "loaf" }).id
        #expect(try portion("2 slices bread", of: bread) == (slice, 2))
        #expect(try portion("2 scoops bread", of: bread, usual: (Foods.unit(slice, of: bread), 1)) == (slice, 2), "no scoop: its usual portion")
        #expect(try portion("2 scoops bread", of: bread, usual: (Foods.unit("g", of: bread), 60)) == (loaf, 2), "usually weighed: its first portion")
        #expect(try portion("2 pieces chicken", of: Foods.plain("Chicken")) == ("g", 200), "none to count: twice the usual")
        #expect(try portion("20 pieces chicken", of: Foods.plain("Chicken")) == ("g", 100), "too many to be the usual so many times")
    }
}
