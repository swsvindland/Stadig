import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// The amount being set, apart from any screen: what it says is what saving stores, a correction
/// reaches the units it's counted in, and one put away part-way through comes back as it stood.
@Suite("The amount being set")
struct AmountDraftTests {
    /// A logged banana at a count of a unit.
    func logged(_ count: Double, _ unitID: String) throws -> FoodEntry {
        FoodEntries.entry(for: Foods.banana, count: count, unit: try Foods.unit(unitID, of: Foods.banana), source: .search, date: noon)
    }

    func unit(_ draft: AmountDraft, _ id: String) throws -> PortionUnit { try #require(draft.units.first { $0.id == id }) }

    func saved(_ draft: AmountDraft) -> FoodEntry? { draft.edited(at: noon, now: noon) }

    // MARK: How it opens

    @Test func anEntryOpensInTheUnitItWasLoggedIn() throws {
        let draft = AmountDraft(editing: try logged(4, "oz"), food: Foods.banana)
        #expect(draft.amount.unit?.id == "oz" && draft.amount.count == 4 && draft.amount.isSelected)
        #expect(draft.units.map(\.id) == ["oz"] + FoodUnits.units(for: Foods.banana).map(\.id).filter { $0 != "oz" })
        #expect(draft.isOpen && !draft.amountChanged)
        // A portion worth something else since the catalog was rebuilt: the amount logged, in the food's basis.
        var medium = try logged(1, "portion:0")
        medium.grams = 90
        let reopened = AmountDraft(editing: medium, food: Foods.banana)
        #expect(reopened.amount.unit?.id == "g" && reopened.amount.count == 90)
    }

    @Test func aFoodOpensAtTheLastPortionElseItsOwn() throws {
        let own = AmountDraft(adding: Foods.banana, last: nil)
        #expect(own.amount.unit?.id == "portion:0" && own.amount.count == 1 && own.nutrients.isAbout(kcal: 89 * 1.18))
        #expect(own.units.first?.id == "portion:0" && own.entry == nil && own.food == Foods.banana)
        let last = PersonalFood(food: Foods.banana, score: 1, lastCount: 85, lastUnitID: "g", lastAmount: 85)
        let again = AmountDraft(adding: Foods.banana, last: last)
        #expect(again.amount.unit?.id == "g" && again.amount.count == 85 && again.amount.base == 85)
        #expect(!AmountDraft().isOpen)
    }

    @Test func aFoodThatsGoneOpensAsAMultiple() throws {
        let entry = try logged(150, "g")
        var draft = AmountDraft(editing: entry, food: nil)
        #expect(draft.amount.unit == nil && draft.amount.count == 1 && draft.units.isEmpty && draft.foldAmount == nil && draft.ruler == nil)
        #expect(draft.nutrients == entry.nutrients)
        draft.amount.choose(2)
        #expect(draft.nutrients == entry.nutrients.scaled(2))
        #expect(saved(draft)?.amountLabel == "2 × 150 g")
    }

    // MARK: What it says is what it saves

    /// Foods already logged keep their numbers, so a correction made from one can't change what
    /// Save says: the yogurt logged at 150 stays 150, however the package reads now.
    @Test func aCorrectionLeavesAnEntrysNumbersAsLogged() throws {
        let entry = try logged(100, "g")
        var draft = AmountDraft(editing: entry, food: Foods.banana)

        draft.use(try Foods.banana(kcal: 200))

        #expect(draft.nutrients == entry.nutrients, "what the button reads")
        #expect(!draft.amountChanged)
        #expect(saved(draft)?.nutrients == entry.nutrients, "what Save stores")
    }

    @Test func anEntrysNewAmountIsAtTheCorrectedNumbers() throws {
        var draft = AmountDraft(editing: try logged(100, "g"), food: Foods.banana)
        draft.use(try Foods.banana(kcal: 200))

        draft.amount.choose(50)

        #expect(draft.nutrients.isAbout(kcal: 100))
        #expect(saved(draft)?.nutrients == draft.nutrients, "the same as the button")
    }

    /// Going back to the amount it opened on is no change at all.
    @Test func anAmountPutBackKeepsTheEntrysNumbers() throws {
        let entry = try logged(100, "g")
        var draft = AmountDraft(editing: entry, food: Foods.banana)
        draft.use(try Foods.banana(kcal: 200))

        draft.amount.choose(50)
        draft.amount.choose(100)

        #expect(draft.nutrients == entry.nutrients)
    }

    /// Calories are the one unit a correction changes the size of. Left as logged, the number stays
    /// beside the numbers it keeps, rather than 150 kcal over a Save of 120.
    @Test func anEntryCountedInCaloriesStaysAsLoggedThroughACorrection() throws {
        let entry = try logged(120, "kcal")
        var draft = AmountDraft(editing: entry, food: Foods.banana)

        draft.use(try Foods.banana(kcal: 200))

        #expect(draft.amount.count == 120)
        #expect(!draft.amountChanged)
        #expect(draft.nutrients == entry.nutrients)
        #expect(saved(draft)?.amountLabel == entry.amountLabel)
    }

    /// Calories hold a different amount once corrected, and the fold reads an amount: it stays on
    /// what was logged, as Save does, until the amount's changed.
    @Test func theFoldStaysOnWhatWasLoggedThroughACorrection() throws {
        let entry = try logged(120, "kcal")
        var draft = AmountDraft(editing: entry, food: Foods.banana)

        draft.use(try Foods.banana(kcal: 200))

        let fold = try #require(draft.foldAmount)
        let food = try #require(draft.food)
        #expect(FoodUnits.amount(fold.count, fold.unit) == entry.grams)
        #expect(FoodUnits.micros(food, count: fold.count, unit: fold.unit)["potassium"] == entry.micros?["potassium"])

        draft.amount.choose(60)
        #expect(FoodUnits.amount(draft.foldAmount?.count ?? 0, draft.foldAmount?.unit ?? fold.unit) != entry.grams, "a new amount reads as one")
    }

    @Test func aChangeOfTimeAloneKeepsTheEntrysNumbers() throws {
        var entry = try logged(100, "g")
        // As a catalog update might leave it: not what the food would give now.
        entry.nutrients.kcal = 1
        let later = noon.addingTimeInterval(600)

        let edited = try #require(AmountDraft(editing: entry, food: Foods.banana).edited(at: later, now: later))

        #expect(edited.nutrients.kcal == 1)
        #expect(edited.date == later && edited.day == entry.day && edited.id == entry.id, "its day follows when it's saved")
    }

    /// The one label with a number in it that isn't the unit's own to write.
    @Test func timesWhatWasLoggedIsWrittenInTheLocaleAsked() throws {
        let plate = QuickAdd.entry(name: "Pasta", nutrients: Nutrients(kcal: 800, protein: 30, carbs: 90, fat: 30), date: noon)
        var draft = AmountDraft(editing: plate, food: nil)
        draft.amount.choose(1.5)
        #expect(draft.edited(at: noon, now: noon, locale: Locale(identifier: "nb_NO"))?.amountLabel == "1,5 × 1 serving")
        #expect(draft.edited(at: noon, now: noon, locale: Locale(identifier: "en_US_POSIX"))?.amountLabel == "1.5 × 1 serving")
    }

    /// Saving an estimate's amount is saying what it was.
    @Test func anEstimateSavedIsConfirmed() throws {
        let grams = try Foods.unit("g", of: Foods.banana)
        let guess = FoodEntries.entry(for: Foods.banana, count: 120, unit: grams, source: .photo, confidence: 0.6, date: noon)
        var draft = AmountDraft(editing: guess, food: Foods.banana)
        let now = noon.addingTimeInterval(3600)
        #expect(draft.edited(at: noon, now: now) == guess.confirmed(at: now), "left at its amount")
        draft.amount.choose(60)
        let edited = try #require(draft.edited(at: noon, now: now))
        #expect(!edited.isEstimate && edited.amountLabel == "60 g" && edited.grams == 60)
    }

    @Test func nothingTypedSavesNothing() throws {
        var draft = AmountDraft(editing: try logged(100, "g"), food: Foods.banana)
        draft.amount.press(.delete)
        #expect(saved(draft) == nil)
        #expect(draft.nutrients == .zero && draft.amountChanged)
        #expect(saved(AmountDraft(adding: Foods.banana, last: nil)) == nil, "a food being added isn't an edit")
    }

    /// With no entry behind it there's nothing to keep, so the correction shows at once.
    @Test func aFoodBeingAddedTakesACorrectionAtOnce() throws {
        var draft = AmountDraft(adding: Foods.banana, last: nil)
        draft.amount.change(to: try unit(draft, "g"))
        draft.amount.choose(100)

        draft.use(try Foods.banana(kcal: 200))

        #expect(draft.nutrients.isAbout(kcal: 200))
    }

    // MARK: The units after a correction

    /// 60 g at 200 kcal per 100 g, corrected to 250: the chip holds the new calories, so the amount,
    /// the total and what's logged all say 150, not 120 over 150.
    @Test func theCalorieChipCountsTheCorrectedFood() throws {
        var draft = AmountDraft(adding: try Foods.banana(kcal: 200), last: nil)
        draft.amount.change(to: try unit(draft, "g"))
        draft.amount.choose(60)

        draft.use(try Foods.banana(kcal: 250))
        draft.amount.change(to: try unit(draft, "kcal"))

        #expect(draft.amount.count == 150)
        #expect(draft.nutrients.isAbout(kcal: 150))
    }

    @Test func theChipsKeepTheirPlaceThroughACorrection() throws {
        var draft = AmountDraft(adding: Foods.banana, last: nil)
        let before = draft.units.map(\.id)
        draft.amount.change(to: try unit(draft, "kcal"))

        draft.use(try Foods.banana(kcal: 200))

        #expect(draft.units.map(\.id) == before, "the chip tapped doesn't jump to the front")
    }

    /// A food with no calories can't be counted in them: it goes to its basis at the same amount.
    @Test func aFoodCorrectedToNoCaloriesLeavesTheCalorieUnit() throws {
        var draft = AmountDraft(adding: try Foods.banana(kcal: 200), last: nil)
        draft.amount.change(to: try unit(draft, "kcal"))
        draft.amount.choose(120)

        draft.use(try Foods.banana(kcal: 0))

        #expect(!draft.units.contains { $0.id == "kcal" })
        #expect(draft.amount.unit?.id == "g")
        #expect(draft.amount.count == 60)
    }

    /// An entry counted in them goes to grams too, and still saves as it was logged.
    @Test func anEntryLeavingTheCalorieUnitKeepsItsNumbers() throws {
        let entry = try logged(89, "kcal")
        var draft = AmountDraft(editing: entry, food: Foods.banana)

        draft.use(try Foods.banana(kcal: 0))

        #expect(draft.amount.unit?.id == "g" && draft.amount.count == 100)
        #expect(!draft.amountChanged)
        #expect(draft.nutrients == entry.nutrients && saved(draft)?.nutrients == entry.nutrients)
    }

    /// An amount picked for a row that has one: the row keeps its count, so the panel does.
    @Test func anAmountBeingPickedKeepsItsCount() throws {
        let kcal = try Foods.unit("kcal", of: Foods.banana)
        var draft = AmountDraft(entry: nil, food: Foods.banana, amount: AmountEntry(count: 120, unit: kcal), picking: true)

        draft.use(try Foods.banana(kcal: 200))

        #expect(draft.amount.count == 120 && draft.amount.unit?.id == "kcal")
        #expect(draft.nutrients.isAbout(kcal: 120))
        // In a unit the food doesn't list, it's offered beside the ones it does.
        let bunch = PortionUnit(id: "bunch", label: "bunch", kind: .portion, amount: 700)
        let odd = AmountDraft(entry: nil, food: Foods.banana, amount: AmountEntry(count: 1, unit: bunch), picking: true)
        #expect(odd.units == [bunch] + FoodUnits.units(for: Foods.banana))
    }

    // MARK: Put away and brought back

    /// The draft made again from its text, unit and flags: what a screen keeps while it's away.
    func rebuilt(_ draft: AmountDraft) throws -> AmountDraft {
        let amount = AmountEntry(
            text: draft.amount.text, unit: draft.amount.unit, isSelected: draft.amount.isSelected, isTyped: draft.amount.isTyped,
            base: draft.amount.base)
        return AmountDraft(entry: draft.entry, food: draft.food, amount: amount, original: try #require(draft.original))
    }

    func expectSame(_ a: AmountDraft, _ b: AmountDraft, _ step: String) {
        #expect(a.amount == b.amount && a.units == b.units && a.entry == b.entry && a.food == b.food, "\(step)")
        #expect(a.isOpen == b.isOpen && a.amountChanged == b.amountChanged && a.nutrients == b.nutrients, "\(step)")
        #expect(a.ruler?.most == b.ruler?.most && a.ruler?.step == b.ruler?.step && saved(a) == saved(b), "\(step)")
    }

    @Test func aDraftComesBackAsItStood() throws {
        let opened = [
            AmountDraft(editing: try logged(100, "g"), food: Foods.banana), AmountDraft(editing: try logged(2, "portion:0"), food: Foods.banana),
            AmountDraft(adding: Foods.latte, last: nil), AmountDraft(editing: try logged(100, "g"), food: nil),
        ]
        for draft in opened {
            var kept = draft
            var back = try rebuilt(draft)
            expectSame(kept, back, "as it opened")
            // Each step on the one that stayed and on one rebuilt just before it.
            func step(_ name: String, _ change: (inout AmountEntry) -> Void) throws {
                back = try rebuilt(kept)
                change(&back.amount)
                change(&kept.amount)
                expectSame(kept, back, name)
            }
            try step("the first key replaces") { $0.press(.digit(2)) }
            try step("the next adds") { $0.press(.digit(5)) }
            if let unit = kept.units.last {
                try step("a typed amount keeps its number in another unit") { $0.change(to: unit) }
                #expect(kept.units.first?.id == draft.amount.unit?.id, "the unit it opened in stays first")
            }
            try step("a choice") { $0.choose(3) }
            if let unit = kept.units.first { try step("an offered amount converts") { $0.change(to: unit) } }
            try step("a key over a choice") { $0.press(.digit(7)) }
            try step("delete") { $0.press(.delete) }
            try step("nothing typed") { $0.nudge(up: true) }
        }
    }

    // MARK: The ruler

    @Test func theRulerGoesPastTheUsualAmount() throws {
        var draft = AmountDraft(editing: try logged(100, "g"), food: Foods.banana)
        #expect(draft.ruler?.most == 250 && draft.ruler?.step == 10)
        draft.amount.choose(200)
        #expect(draft.ruler?.most == 250, "it doesn't stretch as it's dragged")
        // Ten steps at least, so a small amount has room.
        let slice = AmountDraft(editing: try logged(1, "portion:0"), food: Foods.banana)
        #expect(slice.ruler?.most == 5 && slice.ruler?.step == 0.5)
    }
}
