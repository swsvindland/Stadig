import Foundation
import SystemCore
import Testing

@testable import FoodDatabase

@Suite("Portion units")
struct UnitsTests {
    static let food = Food(
        id: "custom:test", name: "Test food", barcode: "00036000291452", basis: .g,
        nutrients: Nutrients(kcal: 180, protein: 10, carbs: 20, fat: 6, sodium: 125),
        portions: [Portion(label: "1 serving", amount: 30)], source: .custom)
    static let bread = Food(
        id: "custom:bread", name: "Sandwich bread", basis: .g,
        nutrients: Nutrients(kcal: 250, protein: 9, carbs: 47, fat: 3, fiber: 2.5),
        portions: [Portion(label: "2 SLICES (56 g)", amount: 56)], source: .custom)

    static func with(_ portions: [(String, Double)], basis: FoodBasis = .g, kcal: Double = 250) -> Food {
        var food = bread
        food.basis = basis
        food.nutrients.kcal = kcal
        food.portions = portions.map { Portion(label: $0.0, amount: $0.1) }
        return food
    }

    func labels(_ food: Food) -> [String] { FoodUnits.units(for: food).map(\.label) }
    func unit(_ food: Food, _ id: String) throws -> PortionUnit { try #require(FoodUnits.units(for: food).first { $0.id == id }) }
    func suggested(_ food: Food) -> [String] {
        let (unit, count) = FoodUnits.suggested(for: food)
        return [unit.id, FoodUnits.format(count, unit)]
    }

    @Test("portion units offer weights, volumes the food converts, its own portions and kcal")
    func offered() throws {
        let bread = Self.bread
        #expect(labels(bread) == ["g", "oz", "lb", "slice", "kcal"])
        #expect(try unit(bread, "portion:0").amount == 28)
        #expect(try unit(bread, "portion:0").kind == .portion)
        // A cup of the food gives its density, so every volume converts.
        let rice = Self.with([("1 cup", 158), ("1 serving (approximate serving size)", 186)])
        #expect(labels(rice) == ["g", "oz", "lb", "ml", "fl oz", "cup", "tbsp", "tsp", "serving", "kcal"])
        #expect(try unit(rice, "cup").amount == 158)
        #expect(try unit(rice, "tbsp").amount == 158 / 16)
        // A per-serving label with a weight and a measure converts both.
        let bar = Self.with([("1 serving (2/3 cup (40 g))", 1), ("1 bar", 1)], basis: .serving)
        #expect(labels(bar) == ["g", "oz", "lb", "ml", "fl oz", "cup", "tbsp", "tsp", "serving", "bar", "kcal"])
        #expect(try unit(bar, "g").amount == 1.0 / 40)
        #expect(try unit(bar, "cup").amount == 1.5)
        #expect(try unit(bar, "serving").kind == .serving)
        // A drink counts in volumes and its own fluid ounces, and has no grams without a weight.
        let drink = Self.with([("12 f oz (360 ml)", 360)], basis: .ml)
        #expect(labels(drink) == ["ml", "fl oz", "cup", "tbsp", "tsp", "kcal"])
        #expect(suggested(drink) == ["floz", "12"])
        #expect(suggested(bread) == ["portion:0", "2"])
        #expect(suggested(Self.with([])) == ["g", "100"])
        #expect(suggested(Self.with([], basis: .serving)) == ["serving", "1"])
        #expect(!labels(Self.with([("12 f oz (360 ml)", 360)], basis: .ml, kcal: 0)).contains("kcal"))
        // A packaged food's weight-only portion names no unit, so it opens at that weight.
        #expect(suggested(Self.with([("80g", 80)])) == ["g", "80"])
        #expect(suggested(Self.with([("30 g", 30)])) == ["g", "30"])
    }

    @Test("portion units keep exact weights and name qualified measures in full")
    func exact() throws {
        func units(_ food: Food) -> [[String]] { FoodUnits.units(for: food).map { [$0.id, $0.label, "\($0.amount)"] } }
        // "1 oz, dry, yields" is what an ounce of dry couscous makes, so an ounce stays 28.35 g.
        let couscous = Self.with([("1 cup, dry, yields", 528), ("1 cup, cooked", 157), ("1 oz, dry, yields", 86)])
        #expect(
            Array(units(couscous).prefix(6)) == [
                ["g", "g", "1.0"], ["oz", "oz", "28.3495"], ["lb", "lb", "453.592"],
                ["portion:0", "cup, dry, yields", "528.0"], ["portion:1", "cup, cooked", "157.0"], ["portion:2", "oz, dry, yields", "86.0"],
            ])
        #expect(FoodUnits.entryLabel(for: couscous, count: 4, unit: try unit(couscous, "oz")) == "4 oz · 113 g")
        #expect(suggested(couscous) == ["portion:0", "1"])
        #expect(FoodUnits.entryLabel(for: couscous, count: 1, unit: try unit(couscous, "portion:0")) == "1 cup, dry, yields · 528 g")
        // Each way of cutting a cup is offered; an unqualified cup gives the density for volumes.
        let strawberries = Self.with([("1 cup, pureed", 232), ("1 cup, sliced", 166), ("1 cup", 144), ("1 large (1-3/8\" dia)", 18)])
        #expect(labels(strawberries) == ["g", "oz", "lb", "ml", "fl oz", "cup", "tbsp", "tsp", "cup, pureed", "cup, sliced", "large", "kcal"])
        #expect(FoodUnits.entryLabel(for: strawberries, count: 2, unit: try unit(strawberries, "portion:1")) == "2 cups, sliced · 332 g")
        #expect(FoodUnits.entryLabel(for: strawberries, count: 1, unit: try unit(strawberries, "cup")) == "1 cup · 144 g")
        // A label whose count disagrees with its weight ("4 oz. (28.349 g)") is left out, so the
        // food opens at the weight and an ounce stays an ounce.
        let tenders = Self.with([("4 oz. (28.349 g)", 28.349)])
        #expect(units(tenders) == [["g", "g", "1.0"], ["oz", "oz", "28.3495"], ["lb", "lb", "453.592"], ["kcal", "kcal", "0.4"]])
        #expect(suggested(tenders) == ["g", "28.35"])
        // A label ounce of 28 g is still one ounce.
        #expect(suggested(Self.with([("1 oz (28 g)", 28)])) == ["oz", "1"])
        // USDA's "NLEA serving" is a serving: "1 serving · 126 g", not "1 nlea serving".
        let banana = Self.with([("1 NLEA serving", 126), ("1 medium (7\" to 7-7/8\" long)", 118), ("10 crackers (1 NLEA serving)", 32)])
        #expect(FoodUnits.entryLabel(for: banana, count: 1, unit: try unit(banana, "portion:0")) == "1 serving · 126 g")
        #expect(!labels(banana).contains { $0.contains("nlea") })
    }

    @Test("a packaged food can always be logged by the serving its label prints")
    func packagedServing() throws {
        func packaged(_ label: String, _ amount: Double) -> Food {
            var food = Self.with([(label, amount)])
            food.source = .off
            return food
        }
        // A serving given as a measure is also a serving, and still opens as the label says it.
        let yogurt = packaged("0.75 cup (170 g)", 170)
        #expect(labels(yogurt) == ["g", "oz", "lb", "ml", "fl oz", "cup", "tbsp", "tsp", "serving", "kcal"])
        let serving = try unit(yogurt, "serving")
        #expect(serving.amount == 170 && serving.kind == .serving)
        #expect(suggested(yogurt) == ["cup", "¾"])
        #expect(FoodUnits.convert(0.75, from: try unit(yogurt, "cup"), to: serving) == 1)
        #expect(FoodUnits.entryLabel(for: yogurt, count: 2, unit: serving) == "2 servings · 340 g")
        #expect(FoodUnits.logged(for: yogurt, unitID: "serving", count: 1, amount: 170).unit == serving)
        // So is a bare weight, a label ounce and a count of pieces.
        let chips = packaged("28g", 28)
        #expect(labels(chips) == ["g", "oz", "lb", "serving", "kcal"])
        #expect(suggested(chips) == ["g", "28"])
        #expect(labels(packaged("1 oz (28 g)", 28)) == ["g", "oz", "lb", "serving", "kcal"])
        let pieces = packaged("21 pieces (28 g)", 28)
        #expect(labels(pieces) == ["g", "oz", "lb", "serving", "piece", "kcal"])
        #expect(try unit(pieces, "serving").amount == 28)
        #expect(suggested(pieces) == ["portion:0", "21"])
        // A label that names the serving, or one container of it, already is one.
        #expect(labels(packaged("1 container (150 g)", 150)) == ["g", "oz", "lb", "container", "kcal"])
        #expect(labels(packaged("1 serving (42 g)", 42)) == ["g", "oz", "lb", "serving", "kcal"])
        #expect(try unit(packaged("1 serving (42 g)", 42), "portion:0").label == "serving")
        // A generic food's first portion is one measure among several, not a serving.
        #expect(!labels(Self.with([("1 cup", 158)])).contains("serving"))
    }

    @Test("amount labels count units, keep the estimate mark and never say serving(s)")
    func amountLabels() throws {
        let bread = Self.bread
        let slice = try unit(bread, "portion:0")
        #expect(FoodUnits.entryLabel(for: bread, count: 2, unit: slice) == "2 slices · 56 g")
        #expect(FoodUnits.entryLabel(for: bread, count: 0.5, unit: slice) == "½ slice · 14 g")
        #expect(FoodUnits.entryLabel(for: bread, count: 1.5, unit: slice) == "1½ slices · 42 g")
        #expect(FoodUnits.entryLabel(for: bread, count: 120, unit: try unit(bread, "g")) == "120 g")
        #expect(FoodUnits.entryLabel(for: bread, count: 2, unit: try unit(bread, "oz")) == "2 oz · 57 g")
        #expect(FoodUnits.entryLabel(for: bread, count: 300, unit: try unit(bread, "kcal"), estimate: true) == "≈ 300 kcal · 120 g")
        let serving = Self.with([], basis: .serving)
        #expect(FoodUnits.entryLabel(for: serving, count: 0.5, unit: try unit(serving, "serving")) == "½ serving")
        #expect(FoodUnits.entryLabel(for: serving, count: 2, unit: try unit(serving, "serving")) == "2 servings")
        #expect(FoodUnits.entryLabel(for: serving, count: 375, unit: try unit(serving, "kcal")) == "375 kcal · 1½ servings")
        // The short labels.
        let cup = PortionUnit(id: "cup", label: "cup", kind: .volume, amount: 240)
        #expect(FoodUnits.label(count: 1.5, unit: cup) == "1½ cups")
        #expect(FoodUnits.label(count: 150, unit: PortionUnit(id: "g", label: "g", kind: .mass, amount: 1)) == "150 g")
        #expect(FoodUnits.label(count: 2, unit: PortionUnit(id: "portion:0", label: "large", kind: .portion, amount: 50)) == "2 large")
        #expect(FoodUnits.label(count: 3, unit: PortionUnit(id: "portion:0", label: "patty", kind: .portion, amount: 50)) == "3 patties")
        #expect(FoodUnits.label(count: 2, unit: PortionUnit(id: "portion:0", label: "peach", kind: .portion, amount: 50)) == "2 peaches")
        #expect(FoodUnits.label(count: 2, unit: PortionUnit(id: "floz", label: "fl oz", kind: .volume, amount: 29.5735)) == "2 fl oz")
        // And their unit alone, for a screen that writes the count itself.
        #expect([0.5, 1, 1.5].map { FoodUnits.unitLabel(count: $0, unit: cup) } == ["cup", "cup", "cups"])
    }

    /// The amount's ruler stops at its unit's steps, and never short of the first.
    @Test func aPlaceOnTheRulerIsTheStepNearestIt() {
        #expect([0, 4, 14, 15, 128, 3_000].map { FoodUnits.snapped($0, to: 10) } == [10, 10, 10, 20, 130, 3_000])
        #expect([0, 0.6, 0.8].map { FoodUnits.snapped($0, to: 0.5) } == [0.5, 0.5, 1])
    }

    // USDA's portions name what they count and then describe it ("1 slice cooked", "1 thigh with
    // skin"), size it first ("1 small bagel"), or name a container and its contents ("1 cup penne").
    @Test(
        "amount labels count the portion's noun, not the words describing it",
        arguments: [
            ("slice cooked", "slices cooked"), ("slice, cooked", "slices, cooked"), ("piece fried", "pieces fried"),
            ("slice raw", "slices raw"), ("thigh with skin", "thighs with skin"),
            ("drumstick bone and skin removed", "drumsticks bone and skin removed"),
            ("potato small", "potatoes small"), ("leaf outer", "leaves outer"), ("small bagel", "small bagels"), ("thick slice", "thick slices"),
            ("hot dog", "hot dogs"), ("cubic inch", "cubic inches"), ("nlea serving", "nlea servings"), ("cup penne", "cups penne"),
            ("jar gerber second food", "jars gerber second food"), ("roast rump", "roasts rump"), ("can or bottle", "cans or bottles"),
            ("large roll or bun", "large rolls or buns"), ("cup chopped or diced", "cups chopped or diced"),
            // Measures, sizes and words already plural stay as they are, and so does a qualifier.
            ("oz cooked", "oz cooked"), ("tbsp chopped", "tbsp chopped"), ("large", "large"), ("extra large", "extra large"),
            ("small or frozen", "small or frozen"), ("fl oz", "fl oz"), ("oz", "oz"), ("cup, chopped", "cups, chopped"),
            ("slice (thin)", "slices (thin)"), ("cup slices", "cups slices"), ("chips", "chips"),
            ("slice", "slices"), ("patty", "patties"), ("peach", "peaches"), ("leaf", "leaves"), ("half", "halves"),
            ("potato", "potatoes"), ("goldfish", "goldfish"), ("shrimp", "shrimp"),
        ])
    func plurals(one: String, many: String) {
        #expect(plural(one) == many)
        #expect(FoodUnits.label(count: 2, unit: PortionUnit(id: "portion:0", label: one, kind: .portion, amount: 10)) == "2 \(many)")
    }

    @Test(
        "a catalog portion of several is that many of one, and its plural reads back",
        arguments: [
            ("slices cooked", "slice cooked"), ("SLICES", "slice"), ("thighs with skin", "thigh with skin"),
            ("potatoes small", "potato small"), ("cans or bottles", "can or bottle"), ("leaves outer", "leaf outer"),
            ("cups penne", "cup penne"), ("small bagels", "small bagel"), ("pieces pierogies", "piece pierogies"),
            ("oz cooked", "oz cooked"), ("large", "large"), ("patties", "patty"), ("cookies", "cookie"), ("pies", "pie"),
            ("anchovies", "anchovy"), ("halves", "half"), ("tomatoes", "tomato"), ("peaches", "peach"), ("olives", "olive"),
            ("cloves", "clove"), ("goldfish", "goldfish"),
        ])
    func singulars(many: String, one: String) throws {
        let parsed = try #require(parsePortion(Portion(label: "2 \(many) (50 g)", amount: 50)))
        #expect(parsed.name == one && parsed.count == 2 && parsed.perUnit == 25)
        #expect(plural(one) == many.lowercased())
    }

    @Test("the catalog's own portions read as the person would say them")
    func catalogPortions() throws {
        for (id, label, count, text) in [
            ("usda:167914", "slice cooked", 2.0, "2 slices cooked · 16 g"),  // Bacon, cooked, baked
            ("usda:168277", "slice raw", 3, "3 slices raw · 84 g"),  // Bacon, unprepared
            ("usda:170359", "thigh with skin", 2, "2 thighs with skin · 272 g"),  // Fried chicken thigh
            ("usda:168749", "can or bottle", 2, "2 cans or bottles · 708 g"),  // Light beer
            ("usda:170026", "potato small", 2, "2 potatoes small · 340 g"),
            ("usda:172664", "small bagel", 2, "2 small bagels · 138 g"),  // Cinnamon-raisin bagels
            ("usda:168910", "cup penne", 1.5, "1½ cups penne · 146 g"),  // Whole-wheat pasta
            ("usda:168431", "leaf outer", 3, "3 leaves outer · 51 g"),  // Red leaf lettuce
        ] {
            let food = try #require(Catalogs.usda.food(id: id), "\(id)")
            let unit = try #require(FoodUnits.units(for: food).first { $0.label == label }, "\(id) has \(labels(food))")
            #expect(FoodUnits.entryLabel(for: food, count: count, unit: unit) == text)
            #expect(FoodUnits.entryLabel(for: food, count: 1, unit: unit).hasPrefix("1 \(label) · "))
        }
    }

    /// What holds a damaged food's numbers changes none of the catalog's: each is read back as it was, and counted in calories as long as
    /// it has any.
    @Test("every food of the catalog is the same written and read again, and counted in the same units")
    func everyFoodOfTheCatalogIsTheSame() throws {
        let pool = try ConnectionPool(url: Catalogs.usdaURL, kept: 1)
        var ids: [String] = []
        try pool.with { connection in try connection.query("SELECT id FROM foods") { row in if let id = row.string(0) { ids.append(id) } } }
        #expect(ids.count == 11246)
        var different: [String] = []
        for id in ids {
            let food = try #require(Catalogs.usda.food(id: id))
            let again = try JSONDecoder().decode(Food.self, from: JSONEncoder().encode(food))
            let units = FoodUnits.units(for: food)
            let calorie = food.nutrients.kcal > 0 ? 100 / food.nutrients.kcal : nil
            if again != food || FoodUnits.units(for: again) != units || units.first(where: { $0.kind == .energy })?.amount != calorie {
                different.append(id)
            }
        }
        #expect(different.isEmpty)
    }

    @Test(
        "amounts take fractions and mixed numbers",
        arguments: [
            ("2", 2.0), (".5", 0.5), ("2,5", 2.5), ("1/2", 0.5), ("1 1/2", 1.5), ("½", 0.5), ("1½", 1.5), ("1 ¾", 1.75), (" 2. ", 2),
        ])
    func parse(text: String, value: Double) {
        #expect(FoodUnits.parseCount(text) == value)
    }

    @Test("text that isn't an amount isn't read as one", arguments: ["", "abc", "1/0", "1 1", "-2", "2/"])
    func reject(text: String) {
        #expect(FoodUnits.parseCount(text) == nil)
    }

    // A Japanese or Arabic keyboard, or a paste, types digits `Double` can't read.
    @Test(
        "amounts in other scripts' digits read as the same numbers",
        arguments: [
            ("１/２", 0.5), ("١/٢", 0.5), ("٣½", 3.5), ("٢", 2.0), ("١٢٠", 120), ("１ １/２", 1.5), ("١٫٥", 1.5), ("1⁄2", 0.5),
            // Full-width separators, as a Japanese keyboard types them.
            ("\u{FF11}\u{FF0F}\u{FF12}", 0.5), ("\u{FF11}\u{FF0E}\u{FF15}", 1.5), ("\u{FF12}\u{FF0C}\u{FF15}", 2.5),
            ("\u{FF11}\u{3000}\u{FF11}\u{FF0F}\u{FF12}", 1.5),
        ])
    func otherDigits(text: String, value: Double) {
        #expect(FoodUnits.parseCount(text) == value)
    }

    @Test("an amount too large to be one isn't read as one", arguments: ["99999999999999999999", "1000001", "1/0.5", "²"])
    func tooLarge(text: String) {
        #expect(FoodUnits.parseCount(text) == nil)
    }

    @Test("a huge amount still makes a label")
    func hugeLabel() throws {
        let water = Self.with([("1 cup", 240)], basis: .ml, kcal: 0)
        let cups = try unit(water, "cup")
        #expect(FoodUnits.entryLabel(for: water, count: 1e17, unit: cups) == "1e+17 cups · 2.4e+19 ml")
        // Whole ones past what 32 bits hold, which is all a whole number has on some phones.
        #expect(FoodUnits.entryLabel(for: water, count: 3e9, unit: cups) == "3000000000 cups · 720000000000 ml")
        #expect(FoodUnits.format(3e9 + 0.5, cups) == "3000000000½")
        #expect(FoodUnits.parseCount("1000000") == 1_000_000)
    }

    @Test("amounts convert between units, rounded for the unit")
    func convert() throws {
        let bread = Self.bread
        func convert(_ count: Double, _ from: String, _ to: String) throws -> Double {
            FoodUnits.convert(count, from: try unit(bread, from), to: try unit(bread, to))
        }
        #expect(try convert(120, "g", "oz") == 4.2)
        #expect(try convert(4.2, "oz", "g") == 119)
        #expect(try convert(84, "g", "portion:0") == 3)
        #expect(try convert(100, "g", "portion:0") == 3.5, "counts round to the nearest quarter")
        #expect(try convert(1.5, "portion:0", "g") == 42)
        #expect(try convert(2, "portion:0", "kcal") == 140)
        #expect(try convert(300, "kcal", "g") == 120)
        // "300 kcal" of a food is the weight that has 300 kcal.
        let food = Self.food
        let kcal = try unit(food, "kcal")
        #expect(abs(FoodUnits.amount(300, kcal) - 500.0 / 3) < 1e-9)
        #expect(abs(FoodUnits.nutrients(food, count: 300, unit: kcal).kcal - 300) < 1e-9)
        #expect(FoodUnits.entryLabel(for: food, count: 300, unit: kcal) == "300 kcal · 167 g")
        #expect(FoodUnits.step(for: try unit(bread, "g")) == 10)
        #expect(FoodUnits.step(for: try unit(bread, "portion:0")) == 0.5)
    }

    @Test("pounds convert to tenths, not whole pounds")
    func pounds() throws {
        let bread = Self.bread
        func convert(_ count: Double, _ from: String, _ to: String, in food: Food = Self.bread) throws -> Double {
            FoodUnits.convert(count, from: try unit(food, from), to: try unit(food, to))
        }
        // 200 g is 0.44 lb, not 1 lb (more than twice as much).
        #expect(try convert(200, "g", "lb") == 0.4)
        #expect(try convert(0.4, "lb", "g") == 181)
        #expect(try convert(1.5, "lb", "g") == 680)
        #expect(try convert(8, "oz", "lb") == 0.5)
        #expect(try convert(0.5, "lb", "oz") == 8)
        #expect(try convert(10, "g", "lb") == 0.1, "a crumb is still some")
        // Half a one-pound pack is half a pound, and so is the logger's "½×" of 1 lb.
        #expect(try convert(0.5, "lb", "lb") == 0.5)
        #expect(try convert(1.5, "lb", "lb") == 1.5)
        let pack = Self.with([("1 package (16 oz)", 453.6)])
        #expect(try unit(pack, "portion:0").label == "package")
        #expect(try convert(0.5, "portion:0", "lb", in: pack) == 0.5)
        #expect(try convert(0.5, "lb", "portion:0", in: pack) == 0.5)
        #expect(FoodUnits.format(try convert(200, "g", "lb"), try unit(bread, "lb")) == "0.4")
    }

    // "1 bar (40 g)" logged, then a catalog update rewords, reorders or drops the food's portions.
    @Test("a logged entry reopens in its unit only while that unit still holds the amount logged")
    func reopened() throws {
        let bar = Self.with([("1 bar (40 g)", 40)])
        let logged = FoodUnits.logged(for: bar, unitID: "portion:0", count: 1, amount: 40)
        #expect(logged.unit.label == "bar" && logged.count == 1)
        // The label became a weight alone, so there is no bar to count: the 40 g logged stays 40 g.
        let weighed = FoodUnits.logged(for: Self.with([("40 g", 40)]), unitID: "portion:0", count: 1, amount: 40)
        #expect(weighed.unit.id == "g" && weighed.count == 40)
        #expect(FoodUnits.logged(for: Self.with([]), unitID: "portion:0", count: 1, amount: 40).count == 40)
        // Another portion took its place, so the same id is a different amount.
        let moved = FoodUnits.logged(for: Self.with([("1 cup, chopped", 136), ("1 bar (40 g)", 40)]), unitID: "portion:0", count: 1, amount: 40)
        #expect(moved.unit.id == "g" && moved.count == 40)
        // A per-serving food's entry keeps its servings.
        let serving = Self.with([("1 bar (40 g)", 1)], basis: .serving)
        let servings = FoodUnits.logged(for: serving, unitID: "portion:9", count: 2, amount: 2)
        #expect(servings.unit.id == "serving" && servings.count == 2)
        // An entry from before amounts were kept trusts its unit while the food has it, and
        // otherwise opens at the food's own default, with the count that goes with it.
        #expect(FoodUnits.logged(for: bar, unitID: "portion:0", count: 2, amount: nil).count == 2)
        let unknown = FoodUnits.logged(for: Self.with([("40 g", 40)]), unitID: "portion:0", count: 1, amount: nil)
        #expect(unknown.unit.id == "g" && unknown.count == 40)
        // Grams are grams whatever happened to the portions.
        let grams = FoodUnits.logged(for: bar, unitID: "g", count: 55, amount: 55)
        #expect(grams.unit.id == "g" && grams.count == 55)
    }

    @Test("logging again doesn't offer the last count of a portion that has since changed")
    func rememberedPortionChanged() {
        let bar = Self.with([("1 bar (40 g)", 40)])
        let same = FoodUnits.suggested(for: bar, lastUnitID: "portion:0", lastCount: 2, lastAmount: 80)
        #expect(same.unit.label == "bar" && same.count == 2)
        let moved = Self.with([("1 cup, chopped", 136), ("1 bar (40 g)", 40)])
        let offered = FoodUnits.suggested(for: moved, lastUnitID: "portion:0", lastCount: 2, lastAmount: 80)
        #expect(offered.unit.label == "cup, chopped" && offered.count == 1, "the food's own default, not 2 cups")
    }

    @Test("logging again reopens at the last unit and count while the food still has that unit")
    func remembered() throws {
        let bread = Self.bread
        let last = FoodUnits.suggested(for: bread, lastUnitID: "g", lastCount: 56)
        #expect(last.unit.id == "g" && last.count == 56)
        let slices = FoodUnits.suggested(for: bread, lastUnitID: "portion:0", lastCount: 3)
        #expect(slices.unit.label == "slice" && slices.count == 3)
        // Without slices, the food's own default.
        let gone = FoodUnits.suggested(for: Self.with([]), lastUnitID: "portion:0", lastCount: 2)
        #expect(gone.unit.id == "g" && gone.count == 100)
        #expect(FoodUnits.suggested(for: bread, lastUnitID: "g", lastCount: 0).unit.id == "portion:0")
    }
}

@Suite("Fractions on the amount keypad")
struct FractionTests {
    func unit(_ food: Food, _ id: String) throws -> PortionUnit { try #require(FoodUnits.units(for: food).first { $0.id == id }) }

    @Test func weightsAndVolumesTakeThemUnlessTheyreMetric() throws {
        let drink = UnitsTests.with([("1 cup", 240)], basis: .ml)
        for id in ["oz", "lb"] { #expect(try !unit(UnitsTests.bread, id).isFine, "\(id) is measured in halves") }
        for id in ["floz", "cup", "tbsp", "tsp"] { #expect(try !unit(drink, id).isFine, "\(id) is measured in halves") }
        #expect(try unit(UnitsTests.bread, "g").isFine)
        #expect(try unit(drink, "ml").isFine)
    }

    @Test func portionsTakeThemAndCaloriesDont() throws {
        let slice = try #require(FoodUnits.units(for: UnitsTests.bread).first { $0.kind == .portion })
        #expect(!slice.isFine)
        #expect(try !unit(UnitsTests.with([], basis: .serving), "serving").isFine)
        #expect(try unit(UnitsTests.bread, "kcal").isFine)
    }

    /// A fraction typed on a weight reads back as the number it is, in the amount and on the entry.
    @Test func aFractionOfAPoundCountsAndReadsInDecimals() throws {
        let pound = try unit(UnitsTests.bread, "lb")
        var amount = AmountEntry(count: 1, unit: pound)
        amount.press(.digit(1))
        amount.press(.fraction("½"))
        #expect(amount.count == 1.5)
        #expect(FoodUnits.label(count: 1.5, unit: pound) == "1.5 lb")
    }

    @Test func tensAreForTheSameUnits() throws {
        #expect(try FoodUnits.step(for: unit(UnitsTests.bread, "g")) == 10)
        #expect(try FoodUnits.step(for: unit(UnitsTests.bread, "kcal")) == 10)
        #expect(try FoodUnits.step(for: unit(UnitsTests.bread, "lb")) == 0.5)
    }
}

@Suite("Portion micronutrients")
struct PortionMicroTests {
    @Test("vitamins and minerals scale with the portion, and unlisted ones stay unknown")
    func scaling() {
        let spinach = Food(
            id: "usda:1", name: "Spinach, raw", basis: .g, nutrients: Nutrients(kcal: 23, protein: 2.9, carbs: 3.6, fat: 0.4),
            extras: ["potassium": 558, "vitaminK": 483], source: .usda)
        let grams = PortionUnit(id: "g", label: "g", kind: .mass, amount: 1)
        let micros = FoodUnits.micros(spinach, count: 150, unit: grams)
        #expect(micros["potassium"] == 837 && micros["vitaminK"] == 724.5)
        #expect(micros["calcium"] == nil, "not listed is unknown, not zero")
        let bar = Food(
            id: "off:1", name: "Bar", basis: .serving, nutrients: Nutrients(kcal: 200, protein: 10, carbs: 20, fat: 8),
            extras: ["iron": 3], source: .off)
        #expect(FoodUnits.micros(bar, count: 2, unit: PortionUnit(id: "serving", label: "bar", kind: .serving, amount: 1))["iron"] == 6)
    }
}
