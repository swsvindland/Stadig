import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

/// Numbers no food has, which a damaged or hand-edited backup can hold, are held to what there can be where a person's own foods and
/// corrections are read, so nothing that divides by a portion, adds one up or ranks by them has to look. A food the app saved comes back
/// as it was.
@Suite("Damaged foods")
struct DamagedFoodsTests {
    // MARK: What there is

    /// Down to a pinch, and up to a tonne.
    @Test(arguments: [0.005, 0.25, 1, 28.35, 240, 1_500, 1_000_000]) func aPortionIsKept(amount: Double) throws {
        #expect(try read(cup, "amount", amount).amount == amount)
    }

    @Test func whatAFoodIsMadeOfIsKept() throws {
        for amount in [0, 0.00004, 2.5, 4_700, 1_000_000] { #expect(try read(oats, "extras", ["iron": amount]).extras == ["iron": amount]) }
        for scans in [0, 1, 40, 250_000, 8_000_000_000] as [Double] {
            let popularity = log(1 + scans)
            #expect(try read(oats, "popularity", popularity).popularity == popularity)
        }
        for version in [0, 1, 3, 2_000_000_000] { #expect(try read(oats, "sourceVersion", version).sourceVersion == version) }
    }

    @Test func whatTheAppSavedComesBackAsItWas() throws {
        for food in [Foods.banana, Foods.latte, Foods.oil, Foods.plain("Bar", basis: .serving), oats] {
            #expect(try again(food) == food)
            #expect(try again(CustomFoodRecord(food: food, updatedAt: noon)).food.portions == food.portions)
            let correction = FoodCorrection(food: food, updatedAt: noon)
            #expect(try again(correction) == correction)
        }
        for source in [FoodSource.label, .custom, .usda] {
            var food = oats
            food.source = source
            let record = CustomFoodRecord(food: food, updatedAt: noon)
            #expect(try again(record) == record, "\(source)")
        }
    }

    // MARK: What there isn't

    /// It says nothing, as in a catalog's row: held at a million grams it would be offered.
    @Test(arguments: [1e300, 5e18, 1_000_001, 1e-300, 0.0049, -1e300, -28]) func aPortionPastAnySaysNothing(damaged: Double) throws {
        #expect(try read(cup, "amount", damaged).amount == 0)
    }

    @Test(arguments: [(1e300, 1_000_000), (-1e300, -1_000_000)]) func aVitaminPastAnyIsHeld(damaged: Double, held: Double) throws {
        #expect(try read(oats, "extras", ["iron": damaged]).extras == ["iron": held])
    }

    /// It's a logarithm: with a hundred, more people scanned the food than there have ever been.
    @Test(arguments: [(1e300, 100), (-1e300, 0), (-1, 0)]) func aPopularityPastAnyIsHeld(damaged: Double, held: Double) throws {
        #expect(try read(oats, "popularity", damaged).popularity == held)
    }

    /// Past what a phone of 32 bits has room for, the version is the most there is there, and the food is still read.
    @Test func aVersionWithNoRoomForItDoesntLoseTheFood() throws {
        for version in [5_000_000_000, -5_000_000_000] as [Int64] {
            let text = String(decoding: try SystemJSON.encoder().encode(oats), as: UTF8.self)
            #expect(text.contains(#""sourceVersion":3"#))
            let read = try SystemJSON.decoder().decode(
                Food.self, from: Data(text.replacing(#""sourceVersion":3"#, with: #""sourceVersion":\#(version)"#).utf8))
            #expect(read.sourceVersion == Int(clamping: version) && read.name == oats.name)
        }
    }

    @Test func aPortionOfNothingIsntOffered() throws {
        for damaged in [0, 1e-300, -1e300, -240, 1e300] {
            var written = try json(oats)
            written["portions"] = [["label": "1 cup", "amount": damaged], ["label": "1 bowl", "amount": 50]]
            let food = try SystemJSON.decoder().decode(Food.self, from: JSONSerialization.data(withJSONObject: written))
            let units = FoodUnits.units(for: food)
            #expect(!units.contains { $0.label == "cup" } && units.contains { $0.label == "bowl" && $0.amount == 50 }, "\(damaged)")
            #expect(units.allSatisfy { $0.amount.isFinite && $0.amount > 0 })
            // It starts at the first that says something.
            let start = FoodUnits.suggested(for: food)
            #expect(start.unit.label == "bowl" && start.count == 1)
        }
    }

    /// A calorie of it would be more than a hundred kilos.
    @Test func aFoodWithNextToNoCaloriesIsntCountedInThem() throws {
        for (kcal, counted) in [(1e-300, false), (0.0009, false), (0.001, true), (0.4, true), (89, true)] {
            let food = Foods.plain("Broth", kcal: kcal)
            #expect(FoodUnits.units(for: food).contains { $0.kind == .energy } == counted, "\(kcal)")
        }
    }

    /// The numbers for a few atoms of it make some for 100 g that are past any food's, or past what can be written at all.
    @Test func aCorrectionThatCantBeWrittenIsRefused() throws {
        let grams = try Foods.unit("g", of: oats)
        func corrected(_ kcal: Double, _ count: Double) -> Food? {
            oats.correcting(kcal: kcal, protein: 1, carbs: 1, fat: 1, count: count, unit: grams)
        }
        for count in [1e-320, 1e-300, 1e-12, 0.001] { #expect(corrected(389, count) == nil, "\(count)") }
        #expect(corrected(1e300, 100) == nil)
        for (kcal, count) in [(389, 100), (4, 1), (0, 5), (1_000_000, 100), (9, 0.1)] as [(Double, Double)] {
            let food = try #require(corrected(kcal, count), "\(kcal) in \(count) g")
            #expect(try again(food) == food)
        }
    }

    /// The person's own go by their record's id. One that had a catalog food's would be read in its place, and two with one would be one
    /// row twice.
    @Test func aFoodWhoseIDIsAnotherFoods() throws {
        let ids = [try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000001")), UUID()]
        let records = try ids.map { id in
            var written = try json(CustomFoodRecord(id: id, food: oats, updatedAt: noon))
            var food = try #require(written["food"] as? [String: Any])
            food["id"] = Foods.banana.id
            food["source"] = "usda"
            written["food"] = food
            return try SystemJSON.decoder().decode(CustomFoodRecord.self, from: JSONSerialization.data(withJSONObject: written))
        }
        #expect(records.map(\.food.id) == ids.map(CustomFoodRecord.foodID) && records.allSatisfy { $0.food.source == .custom })
        #expect(OwnFoods(foods: records).food(Foods.banana.id) == nil)
    }

    /// As the store reads a record, whatever its row says.
    @Test(arguments: [1e300, -1e300]) func anUnwritableStampIsTheOldest(damaged: Double) throws {
        let oldest = Date(timeIntervalSince1970: 0)
        #expect(try stored(CustomFoodRecord(food: oats, updatedAt: noon), damaged).updatedAt == oldest)
        #expect(try stored(FavoriteRecord(foodID: Foods.latte.id, updatedAt: noon), damaged).updatedAt == oldest)
        #expect(try stored(FoodCorrection(food: oats, updatedAt: noon), damaged).updatedAt == oldest)
    }

    private func stored<T: StoredRecord>(_ record: T, _ stamp: Double) throws -> T {
        var written = try json(record)
        written["updatedAt"] = stamp
        return try RecordCoding.decode(
            T.self, payload: JSONSerialization.data(withJSONObject: written), schemaVersion: T.schemaVersion, decoder: SystemJSON.decoder())
    }

    // MARK: The rest of each

    /// They're read by hand for this: every field comes back, and only those that can be missing may be. A field added and left out
    /// would only be seen with a value: give it one.
    @Test func everyFieldIsRead() throws {
        try readsBack(cup)
        try readsBack(
            oats,
            optionals: [
                "brand": { $0.brand = nil }, "barcode": { $0.barcode = nil }, "processing": { $0.processing = nil },
                "fermented": { $0.fermented = nil },
            ])
        try readsBack(CustomFoodRecord(food: oats, updatedAt: noon))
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

    /// Each number a food of the person's own holds, in turn, as each of nine it never is: first every one of its kind, then the first
    /// alone. The logger makes all it makes of a food, and nothing it says is past what a number has room for in 32 bits, or can't be
    /// written. A version that isn't whole and a kind of food there isn't, Swift refuses by itself.
    @Test func noOddNumberStopsAFood() throws {
        let odd: [Any] = [1e300, -1e300, 1e-300, -1e-300, 5e18, Int64.max, Int64.min, -1, 0]
        var read = 0
        for (name, food) in [("oats", oats), ("latte", Foods.latte), ("bar", bar)] {
            let written = try json(food)
            let kinds = Set(Self.numbers(in: written)).sorted()
            #expect(Set(kinds).isSuperset(of: ["portions.amount", "nutrients.kcal", "extras", "popularity", "sourceVersion"]), "\(kinds)")
            for kind in kinds {
                for damaged in odd {
                    for onlyFirst in [false, true] {
                        var left = onlyFirst ? 1 : Int.max
                        let text = try JSONSerialization.data(withJSONObject: Self.put(damaged, at: kind[...], in: written, left: &left))
                        guard let food = try? SystemJSON.decoder().decode(Food.self, from: text) else {
                            #expect(["sourceVersion", "processing"].contains(kind), "\(name)'s \(kind) with \(damaged) isn't read")
                            continue
                        }
                        read += 1
                        let said = try everything(on: food)
                        let most = said.map(abs).max() ?? 0
                        #expect(said.allSatisfy(\.isFinite) && most < 2_147_483_648, "\(name)'s \(kind) with \(damaged): \(most)")
                    }
                }
            }
        }
        #expect(read > 300)
    }

    /// What the logger makes of a food of the person's own, starred and logged twice, and the numbers it says.
    private func everything(on food: Food) throws -> [Double] {
        var said: [Double] = [food.popularity]
        func say(_ n: Nutrients) { said += [n.kcal, n.protein, n.carbs, n.fat, n.fiber ?? 0, n.sugar ?? 0, n.saturatedFat ?? 0, n.sodium ?? 0] }
        func say(_ entry: FoodEntry) throws {
            say(entry.nutrients)
            said += [entry.grams ?? 0, entry.count ?? 0, entry.fluid ?? 0] + (entry.micros ?? [:]).values
            // Saved, it's read, and from then on it's the same: one of a food held at a million can come to more, and is held as it's read.
            let read = try again(entry)
            #expect(try again(read) == read)
        }
        func text(_ value: Double, _ digits: Int) -> String {
            value.formatted(.number.grouping(.never).precision(.fractionLength(0...digits)).locale(Locale(identifier: "en_US_POSIX")))
        }
        let own = CustomFoodRecord(food: food, updatedAt: noon)
        let foods = OwnFoods(
            foods: [own], corrections: [FoodCorrection(food: food, updatedAt: noon)],
            favorites: [FavoriteRecord(foodID: own.food.id, updatedAt: noon)])
        let units = FoodUnits.units(for: own.food)
        let offered = FoodUnits.suggested(for: own.food)
        var entries: [FoodEntry] = []
        for unit in units {
            // There's always an amount to start from, in every unit.
            let count = FoodUnits.convert(offered.count, from: offered.unit, to: unit)
            #expect(count.isFinite && count > 0, "\(offered.count) \(offered.unit.id) in \(unit.id)")
            for count in AmountChoices.quick(base: count, unit: unit) {
                said += [count, FoodUnits.amount(count, unit)]
                _ = [FoodUnits.entryLabel(for: own.food, count: count, unit: unit), AmountChoices.label(count, unit: unit)]
            }
            let entry = FoodEntries.entry(for: own.food, count: count, unit: unit, source: .search, date: noon)
            try say(entry)
            entries.append(entry)
            try say(FoodEntries.rescaled(entry, food: own.food, unit: offered.unit, count: offered.count))
            try say(FoodEntries.withCorrection(entry, from: [own.food.id: own.food]))
            let numbers = FoodNumbers(food: own.food, count: count, unit: unit)
            let opened = numbers.opened(text)
            _ = [numbers.per, "\(numbers.refused(opened, number: FoodUnits.parseCount).count)"]
            if let corrected = numbers.corrected(opened, number: FoodUnits.parseCount) {
                say(corrected.nutrients)
                #expect(try again(corrected) == corrected)
                var draft = AmountDraft(editing: entry, food: own.food)
                draft.use(corrected)
                say(draft.nutrients)
            }
            var draft = AmountDraft(editing: entry, food: own.food)
            said += [draft.ruler?.most ?? 0, draft.ruler?.step ?? 0, draft.foldAmount?.count ?? 0]
            draft.amount.nudge(up: true)
            say(draft.nutrients)
            if let edited = draft.edited(at: noon, now: noon) { try say(edited) }
            for row in PortionNutrients(own.food, count: count, unit: unit, sex: .male, age: 40, kcal: 2_000).rows {
                said += [row.value, row.share ?? 0]
            }
        }
        let personal = try #require(
            PersonalFoods.ranked(
                entries + foods.asSuggested(entries), favorites: foods.favorites, own: foods.foods, corrections: foods.corrections, known: [:],
                now: noon.addingTimeInterval(3_600), food: { _ in nil })
        ).foods
        for food in personal {
            said += [food.score, food.lastCount ?? 0, food.lastAmount ?? 0, PersonalFoods.portion(of: food.food, in: personal).count]
        }
        let catalog = FoodCatalog(usda: nil, off: nil, region: "us")
        for query in ["\(food.name) 200", "2 cups \(food.name)", food.name] {
            let words = LoggerWords(query)
            let portion = words.portion(of: own.food, personal: personal)
            said += [portion.count, portion.unit.amount]
            if let adding = words.adding(own.food, personal: personal) { say(adding) }
            for match in catalog.search(food.name, personal: personal) { said.append(match.score) }
        }
        for nutrient in Micronutrients.all {
            if let fix = MicroFix.find(for: nutrient, target: 10, personal: personal, catalog: catalog) { said += [fix.amount, fix.kcal, fix.count] }
        }
        if let fix = FermentedFix.find(personal: personal, catalog: catalog) { said += [fix.kcal, fix.count] }
        let drink = QuickDrink.standard[0].entry(for: own.food, at: noon, calendar: try calendar(in: "UTC"))
        try say(drink)
        return said
    }

    /// Where the numbers are, a vitamin's by the list it's in and not its name: "nutrients.kcal", "extras".
    private static func numbers(in value: Any, at path: String = "") -> [String] {
        if let fields = value as? [String: Any] {
            if path.hasSuffix("extras") { return fields.isEmpty ? [] : [path] }
            return fields.flatMap { numbers(in: $1, at: path.isEmpty ? $0 : "\(path).\($0)") }
        }
        if let list = value as? [Any] { return list.flatMap { numbers(in: $0, at: path) } }
        // A yes or no is a number too, once read from JSON.
        return value is String || path == "fermented" ? [] : [path]
    }

    private static func put(_ number: Any, at path: Substring, in value: Any, left: inout Int) -> Any {
        if let list = value as? [Any] { return list.map { put(number, at: path, in: $0, left: &left) } }
        guard var fields = value as? [String: Any] else {
            guard left > 0 else { return value }
            left -= 1
            return number
        }
        if path.isEmpty {
            // A food's vitamins.
            for key in fields.keys.sorted() { fields[key] = put(number, at: "", in: fields[key] ?? 0, left: &left) }
            return fields
        }
        let key = path.prefix { $0 != "." }
        if let inner = fields[String(key)] { fields[String(key)] = put(number, at: path.dropFirst(key.count + 1), in: inner, left: &left) }
        return fields
    }

    // MARK: Reading

    private let cup = Portion(label: "1 cup", amount: 80)

    /// Every field has a value, and it's one the person fixes a gap with: iron and fiber, and live cultures.
    private let oats = Food(
        id: "off:oats", name: "Oats", brand: "Mill", barcode: "00012345678905", basis: .g,
        nutrients: Nutrients(kcal: 370, protein: 13, carbs: 60, fat: 7, fiber: 10, sugar: 1, saturatedFat: 1.2, sodium: 5),
        extras: ["iron": 4.5, "magnesium": 130], portions: [Portion(label: "1 cup", amount: 80), Portion(label: "1 bowl", amount: 50)], source: .off,
        sourceVersion: 3, popularity: 2.5, processing: .whole, fermented: true)

    /// By the serving, whose weight and volume are worked out from what its label says.
    private let bar = Food(
        id: "own:bar", name: "Oat drink", basis: .serving, nutrients: Nutrients(kcal: 180, protein: 5, carbs: 22, fat: 6), extras: ["caffeine": 40],
        portions: [Portion(label: "1 serving (30 g)", amount: 1), Portion(label: "1 bottle (250 ml)", amount: 2)], source: .label)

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
