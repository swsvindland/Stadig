import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// What the iPhone keeps of a person's own foods, the ones they starred and their corrections, held before its code moved into the
/// packages: ids and stored bytes that every device of theirs has to go on finding.
@MainActor
struct OwnFoodsAppTests {
    /// A favourite's and a correction's id are made from the food's. Made another way, a star or a correction from before would be a second
    /// record for good, on every device. The ids are worked out apart from the app's code.
    @Test(arguments: [
        ("usda:173944", "49D29A54-14B9-5DF0-A270-965AA64B9CC7", "B1CCE027-8597-53C6-B016-B65FB1BE1952"),
        ("off:00012345678905", "66985A01-441E-55DC-999C-2176CEFA3139", "E619831F-BD47-5060-9501-746C78BBC85F"),
        ("custom:4F1C2A60-7B3E-4D59-9A0C-1D2E3F405162", "5A1DBCD0-56C1-5E54-8395-F15CC8F6BDC8", "57F9D3DB-FE6F-50F9-A298-B8B675F912BD"),
        ("off:caf\u{E9}-cr\u{E8}me", "D0A52213-3590-50FA-A93D-A44C95AB40A2", "39379A35-11F1-593F-BBDD-9ACAEBA2F8D6"),
        ("recipe:8A6B0C1D-2E3F-4051-9263-748596A7B8C9", "565672D4-3C67-57D4-9DC6-E4F22206574A", "AB5DB001-9F67-5252-B53C-D207F3E98F5D"),
        (
            "off:a food with a name so long that it takes the hash past its first block of 64 bytes", "806B8239-101B-57C0-9873-2766D652C3E7",
            "5437C5E3-7024-5758-A167-3D1622588717"
        ),
    ])
    func theIdsAreTheOnesPeopleHave(food: String, favorite: String, correction: String) {
        #expect(FavoriteRecord.id(for: food).uuidString == favorite)
        #expect(FavoriteRecord(foodID: food).id.uuidString == favorite)
        #expect(FoodCorrection.id(for: food).uuidString == correction)
    }

    @Test func anOwnFoodIsNamedByItsRecord() throws {
        let id = try #require(UUID(uuidString: "4F1C2A60-7B3E-4D59-9A0C-1D2E3F405162"))
        let typed = CustomFoodRecord(id: id, food: Self.granola(source: .usda), updatedAt: Self.stamp)
        #expect(typed.food.id == "custom:4F1C2A60-7B3E-4D59-9A0C-1D2E3F405162")
        #expect(typed.food.source == .custom, "whatever it was made from")
        #expect(CustomFoodRecord(id: id, food: Self.granola(source: .label), updatedAt: Self.stamp).food.source == .label)
        #expect(CustomFoodRecord.recordID(fromFoodID: typed.food.id) == id)
        for other in ["usda:173944", "4F1C2A60-7B3E-4D59-9A0C-1D2E3F405162", "custom:", "custom:granola", ""] {
            #expect(CustomFoodRecord.recordID(fromFoodID: other) == nil, "\(other)")
        }
    }

    @Test func theirStoredFormIsTheSame() throws {
        let id = try #require(UUID(uuidString: "4F1C2A60-7B3E-4D59-9A0C-1D2E3F405162"))
        let own = CustomFoodRecord(id: id, food: Self.granola(source: .label), updatedAt: Self.stamp)
        let correction = FoodCorrection(food: Self.granola(source: .off), updatedAt: Self.stamp)
        let favorite = FavoriteRecord(foodID: "usda:173944", updatedAt: Self.stamp)
        func food(_ id: String, _ source: String) -> String {
            #"{"barcode":"00012345678905","basis":"g","brand":"Corner Mill","extras":{"calcium":60},"id":"\#(id)","name":"Granola","#
                + #""nutrients":{"carbs":60,"fat":18,"fiber":7.5,"kcal":450,"protein":10,"sodium":120},"popularity":2.5,"#
                + #""portions":[{"amount":55,"label":"1 serving"}],"processing":4,"source":"\#(source)","sourceVersion":3}"#
        }
        try holds(
            own, #"{"food":\#(food("custom:\(id.uuidString)", "label")),"id":"\#(id.uuidString)","updatedAt":1774526400123}"#, "custom-food")
        try holds(
            correction, #"{"food":\#(food("off:granola", "off")),"id":"B0CCCBC4-857F-5E61-B673-D5C5305F47D9","updatedAt":1774526400123}"#,
            "food-correction")
        try holds(
            favorite, #"{"foodID":"usda:173944","id":"49D29A54-14B9-5DF0-A270-965AA64B9CC7","updatedAt":1774526400123}"#, "favorite")
    }

    private func holds<T: StoredRecord & Equatable>(_ record: T, _ stored: String, _ kind: String) throws {
        #expect(String(decoding: try SystemJSON.encoder().encode(record), as: UTF8.self) == stored)
        #expect(try SystemJSON.decoder().decode(T.self, from: Data(stored.utf8)) == record)
        #expect(T.kind == kind && T.schemaVersion == 1)
    }

    /// In the forms a code is scanned in: a package's 12 digits are in the store as 14.
    @Test func anOwnFoodsBarcodeComesFirst() throws {
        let model = TestEnvironment().model()
        model.onboard()
        model.save(customFood: Self.granola(source: .label))
        #expect(model.food(barcode: "012345678905")?.name == "Granola")
        #expect(model.food(barcode: "0012345678905")?.name == "Granola")
        #expect(model.food(barcode: "00012345678905")?.name == "Granola")
        #expect(model.food(barcode: "012345678912") == nil)
    }

    /// However there came to be two for one food, the one saved last is used.
    @Test func theNewestOfTwoCorrectionsIsUsed() throws {
        let environment = TestEnvironment()
        var older = FoodCorrection(food: Self.granola(source: .off, kcal: 400), updatedAt: Self.stamp)
        older.id = UUID()
        environment.store.save(older)
        environment.store.save(FoodCorrection(food: Self.granola(source: .off, kcal: 420), updatedAt: Self.stamp.addingTimeInterval(60)))
        #expect(environment.store.all(FoodCorrection.self).count == 2)
        let model = environment.model()
        #expect(model.corrections.count == 1)
        #expect(model.food(id: "off:granola")?.nutrients.kcal == 420)
    }

    /// The sheet's numbers are for the amount on screen, or for 100 g when that's counted in calories or is nothing.
    @Test func theSheetIsForTheAmountOnScreen() throws {
        let banana = try #require(Catalogs.food.food(id: Foods.bananaID))
        let units = FoodUnits.units(for: banana)
        let (grams, calories) = (try #require(units.first { $0.id == "g" }), try #require(units.first { $0.kind == .energy }))
        func sheet(_ count: Double, _ unit: PortionUnit) -> [String] {
            let editor = FoodEditor(food: banana, count: count, unit: unit) { _ in }
            return ["\(editor.numbers.count)", editor.numbers.unit.id]
        }
        #expect(sheet(150, grams) == ["150.0", "g"])
        #expect(sheet(300, calories) == ["100.0", "g"])
        #expect(sheet(0, grams) == ["100.0", "g"])
    }

    @Test func theSheetSaysWhoseNumbersTheyAre() throws {
        let banana = try #require(Catalogs.food.food(id: Foods.bananaID))
        let grams = try #require(FoodUnits.units(for: banana).first { $0.id == "g" })
        let own = CustomFoodRecord(food: banana).food
        #expect(FoodEditor(food: banana, count: 100, unit: grams) { _ in }.note.contains("kept as your numbers for this food"))
        #expect(FoodEditor(food: own, count: 100, unit: grams) { _ in }.note.hasSuffix("for this amount. Foods already logged keep their numbers."))
    }

    private static let stamp = Date(timeIntervalSince1970: 1_774_526_400.123)

    /// A made-up food with every kind of value.
    private static func granola(source: FoodSource, kcal: Double = 450) -> Food {
        Food(
            id: "off:granola", name: "Granola", brand: "Corner Mill", barcode: "00012345678905", basis: .g,
            nutrients: Nutrients(kcal: kcal, protein: 10, carbs: 60, fat: 18, fiber: 7.5, sodium: 120), extras: ["calcium": 60],
            portions: [Portion(label: "1 serving", amount: 55)], source: source, sourceVersion: 3, popularity: 2.5, processing: .ultraProcessed)
    }
}
