import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

/// Which food an id or a barcode is when the person has numbers of their own for it.
struct OwnFoodsTests {
    private let granola = Food(
        id: "label", name: "Granola", barcode: "00012345678905", basis: .g, nutrients: Nutrients(kcal: 450, protein: 10, carbs: 60, fat: 18),
        source: .label)

    private func record(_ food: Food, _ id: Int, minute: Double = 0) throws -> CustomFoodRecord {
        CustomFoodRecord(id: try uuid(id), food: food, updatedAt: noon.addingTimeInterval(minute * 60))
    }

    private func uuid(_ id: Int) throws -> UUID { try #require(UUID(uuidString: "00000000-0000-4000-8000-00000000000\(id)")) }

    /// The ids an iPhone has given: another here would make a second star, or a second correction, for good.
    @Test func theIdsAreTheOnesPeopleHave() {
        for (food, favorite, correction) in [
            ("usda:173944", "49D29A54-14B9-5DF0-A270-965AA64B9CC7", "B1CCE027-8597-53C6-B016-B65FB1BE1952"),
            ("off:00012345678905", "66985A01-441E-55DC-999C-2176CEFA3139", "E619831F-BD47-5060-9501-746C78BBC85F"),
            ("off:caf\u{E9}-cr\u{E8}me", "D0A52213-3590-50FA-A93D-A44C95AB40A2", "39379A35-11F1-593F-BBDD-9ACAEBA2F8D6"),
        ] {
            #expect(FavoriteRecord(foodID: food, updatedAt: noon).id.uuidString == favorite, "\(food)")
            #expect(FoodCorrection.id(for: food).uuidString == correction, "\(food)")
        }
        #expect(FoodCorrection(food: Foods.banana, updatedAt: noon).id == FoodCorrection.id(for: Foods.banana.id))
    }

    /// The bytes an iPhone stores: read as the record they were, and written the same.
    @Test func theirStoredFormIsTheSame() throws {
        let food =
            #"{"barcode":"00012345678905","basis":"g","extras":{"calcium":60},"id":"%","name":"Granola","nutrients":{"carbs":60,"fat":18,"#
            + #""fiber":7.5,"kcal":450,"protein":10},"popularity":2.5,"portions":[{"amount":55,"label":"1 serving"}],"processing":4,"#
            + #""source":"label","sourceVersion":3}"#
        let id = "4F1C2A60-7B3E-4D59-9A0C-1D2E3F405162"
        func stored<T: StoredRecord & Equatable>(_ text: String, _ type: T.Type, _ kind: String) throws -> T {
            let record = try SystemJSON.decoder().decode(T.self, from: Data(text.utf8))
            #expect(String(decoding: try SystemJSON.encoder().encode(record), as: UTF8.self) == text)
            #expect(T.kind == kind && T.schemaVersion == 1)
            return record
        }
        let own = try stored(
            #"{"food":\#(food.replacing("%", with: "custom:\(id)")),"id":"\#(id)","updatedAt":1774526400123}"#, CustomFoodRecord.self, "custom-food")
        #expect(own == CustomFoodRecord(id: own.id, food: own.food, updatedAt: own.updatedAt))
        #expect(own.food.portions == [Portion(label: "1 serving", amount: 55)] && own.food.nutrients.fiber == 7.5 && own.food.sourceVersion == 3)
        let correction = try stored(
            #"{"food":\#(food.replacing("%", with: "off:granola")),"id":"B0CCCBC4-857F-5E61-B673-D5C5305F47D9","updatedAt":1774526400123}"#,
            FoodCorrection.self, "food-correction")
        #expect(correction == FoodCorrection(food: correction.food, updatedAt: correction.updatedAt))
        let favorite = try stored(
            #"{"foodID":"usda:173944","id":"49D29A54-14B9-5DF0-A270-965AA64B9CC7","updatedAt":1774526400123}"#, FavoriteRecord.self, "favorite")
        #expect(favorite == FavoriteRecord(foodID: "usda:173944", updatedAt: favorite.updatedAt))
    }

    @Test func anOwnFoodIsNamedByItsRecord() throws {
        let made = CustomFoodRecord(id: try uuid(1), food: Foods.banana, updatedAt: noon)
        #expect(made.food.id == "custom:00000000-0000-4000-8000-000000000001" && made.food.source == .custom)
        #expect(try record(granola, 1).food.source == .label, "one off a label stays one")
        #expect(CustomFoodRecord.recordID(fromFoodID: made.food.id) == made.id)
        for other in [Foods.banana.id, made.id.uuidString, "custom:", "custom:granola", ""] {
            #expect(CustomFoodRecord.recordID(fromFoodID: other) == nil, "\(other)")
        }
    }

    @Test func anIDIsTheirCorrectionOrTheirOwnFood() throws {
        let own = try record(granola, 1)
        let foods = OwnFoods(
            foods: [own], corrections: [FoodCorrection(food: try Foods.banana(kcal: 120), updatedAt: noon)],
            favorites: [FavoriteRecord(foodID: Foods.latte.id, updatedAt: noon)])
        #expect(foods.food(Foods.banana.id)?.nutrients.kcal == 120)
        #expect(foods.food(own.food.id) == own.food)
        #expect(foods.food(Foods.latte.id) == nil, "a starred one is still the catalog's")
        #expect(foods.favorites == [Foods.latte.id])
        #expect(foods.isCorrected(Foods.banana.id) && !foods.isCorrected(own.food.id) && !foods.isCorrected(Foods.latte.id))
        #expect(foods.corrected(Foods.banana).nutrients.kcal == 120)
        #expect(foods.corrected(Foods.latte) == Foods.latte)
    }

    @Test func aCorrectionComesBeforeTheirOwn() throws {
        let own = try record(granola, 1)
        var corrected = own.food
        corrected.nutrients.kcal = 400
        let foods = OwnFoods(foods: [own], corrections: [FoodCorrection(food: corrected, updatedAt: noon)])
        #expect(foods.food(own.food.id)?.nutrients.kcal == 400)
    }

    /// Two devices can have kept one food twice, and a damaged record can have another's id: the newest is the one, and nothing stops.
    @Test func twoOwnFoodsWithOneID() throws {
        var renamed = granola
        renamed.name = "Granola, maple"
        let foods = OwnFoods(foods: [try record(renamed, 1, minute: 1), try record(granola, 1)])
        #expect(foods.food(CustomFoodRecord.foodID(try uuid(1)))?.name == "Granola, maple")
        #expect(foods.food(barcode: "00012345678905")?.name == "Granola, maple")
    }

    @Test func theNewestOfTwoCorrectionsStands() throws {
        let corrections = [
            FoodCorrection(food: try Foods.banana(kcal: 120), updatedAt: noon),
            FoodCorrection(food: try Foods.banana(kcal: 95), updatedAt: noon.addingTimeInterval(-60)),
        ]
        #expect(OwnFoods(corrections: corrections).food(Foods.banana.id)?.nutrients.kcal == 120)
    }

    @Test func aBarcodeIsReadInAnyOfItsForms() throws {
        var can = granola
        (can.name, can.barcode) = ("Cola", "04252614")
        let foods = OwnFoods(foods: [try record(granola, 1), try record(can, 2)])
        for code in ["012345678905", "0012345678905", "00012345678905"] { #expect(foods.food(barcode: code)?.name == "Granola", "\(code)") }
        // A can's eight digits, and the twelve they're short for.
        #expect(foods.food(barcode: "04252614", symbology: .upcE)?.name == "Cola")
        #expect(foods.food(barcode: "042100005264")?.name == "Cola")
        // Kept under the twelve, the eight are its own only when that's how the can was read.
        can.barcode = "042100005264"
        let twelve = OwnFoods(foods: [try record(can, 2)])
        #expect(twelve.food(barcode: "04252614", symbology: .upcE)?.name == "Cola" && twelve.food(barcode: "04252614", symbology: .ean8) == nil)
        // One made at home has no code, and isn't what any code finds.
        var homemade = granola
        homemade.barcode = nil
        #expect(OwnFoods(foods: [try record(homemade, 3)]).food(barcode: "012345678905") == nil)
        for code in ["012345678912", "", "granola"] { #expect(foods.food(barcode: code) == nil, "\(code)") }
        #expect(OwnFoods(corrections: [FoodCorrection(food: granola, updatedAt: noon)]).food(barcode: "012345678905") == nil, "the catalog finds it")
        // One kept under a code no catalog could have is found by just that.
        var loose = granola
        (loose.name, loose.barcode) = ("Loose oats", "123456")
        let kept = OwnFoods(foods: [try record(granola, 1), try record(loose, 2)])
        #expect(Barcode.keys(for: "123456").isEmpty && kept.food(barcode: "123456")?.name == "Loose oats" && kept.food(barcode: "0123456") == nil)
    }

    @Test func suggestionsReadTheirNumbers() throws {
        let banana = FoodEntries.entry(for: Foods.banana, count: 150, unit: try Foods.unit("g", of: Foods.banana), source: .search, date: noon)
        let latte = FoodEntries.entry(for: Foods.latte, count: 1, unit: try Foods.unit("ml", of: Foods.latte), source: .search, date: noon)
        #expect(OwnFoods(foods: [try record(granola, 1)]).asSuggested([banana, latte]) == [banana, latte])
        let read = OwnFoods(corrections: [FoodCorrection(food: try Foods.banana(kcal: 120), updatedAt: noon)]).asSuggested([banana, latte])
        #expect(read.map(\.id) == [banana.id, latte.id])
        #expect(read[0].nutrients.isAbout(kcal: 180) && read[0].grams == 150)
        #expect(read[1] == latte)
    }

    @Test func whatASaveWrites() throws {
        let own = try record(granola, 1)
        let stamp = noon.addingTimeInterval(60)
        guard case .own(let record) = FoodSave(own.food, at: stamp) else {
            Issue.record("one's own is changed in place")
            return
        }
        #expect(record == CustomFoodRecord(id: own.id, food: own.food, updatedAt: stamp))
        let corrected = try Foods.banana(kcal: 120)
        #expect(FoodSave(corrected, at: stamp) == .correction(FoodCorrection(food: corrected, updatedAt: stamp)))
        #expect(FoodSave(corrected, at: stamp).food == corrected)
        #expect(FoodSave(own.food, at: stamp).food == own.food)
    }
}
