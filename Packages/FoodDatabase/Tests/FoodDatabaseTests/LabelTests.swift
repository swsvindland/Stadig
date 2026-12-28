import Foundation
import SystemCore
import Testing

@testable import FoodDatabase

/// Text boxes laid out like OCR output: text, x, y and a common line height.
private func boxes(_ rows: [(String, Double, Double, Double?)], height: Double = 0.03) -> [LabelTextBox] {
    rows.map { LabelTextBox(text: $0.0, x: $0.1, y: $0.2, width: 0.3, height: $0.3 ?? height) }
}

private func boxes(_ rows: [(String, Double, Double)], height: Double = 0.03) -> [LabelTextBox] {
    boxes(rows.map { ($0.0, $0.1, $0.2, nil) }, height: height)
}

@Suite("Nutrition labels")
struct LabelTests {
    @Test("the 2016 label layout, with calories and serving size split from their values")
    func layout2016() throws {
        let read = NutritionLabel.read(
            boxes([
                ("Nutrition Facts", 0.03, 0.01, 0.06),
                ("8 servings per container", 0.03, 0.08, nil),
                ("Serving size", 0.02, 0.115, nil),
                ("2/3 cup (55g)", 0.55, 0.118, nil),
                ("Amount per serving", 0.03, 0.19, nil),
                ("Calories", 0.03, 0.219, 0.042),
                ("230", 0.71, 0.206, 0.057),
                ("% Daily Value*", 0.62, 0.289, nil),
                ("Total Fat 8g", 0.03, 0.327, nil),
                ("10%", 0.85, 0.327, nil),
                ("Saturated Fat 1g", 0.09, 0.366, nil),
                ("Trans Fat 0g", 0.09, 0.407, nil),
                ("Cholesterol 0mg", 0.03, 0.447, nil),
                ("Sodium 160mg", 0.03, 0.485, nil),
                ("Total Carbohydrate 37g", 0.03, 0.524, nil),
                ("Dietary Fiber 4g", 0.09, 0.568, nil),
                ("Total Sugars 12g", 0.09, 0.607, nil),
                ("Includes 10g Added Sugars", 0.15, 0.646, nil),
                ("Protein 3g", 0.03, 0.68, nil),
                ("a serving of food contributes to a daily diet. 2,000 calories", 0.05, 0.937, nil),
            ]))
        #expect(
            read.amounts == [
                "kcal": 230, "fat": 8, "carbs": 37, "protein": 3, "fiber": 4, "sodium": 160, "saturatedFat": 1,
                "transFat": 0, "cholesterol": 0, "sugar": 12, "addedSugar": 10,
            ])
        #expect(read.servingLabel == "2/3 cup")
        #expect(read.servingAmount == 55 && read.servingUnit == "g")
        #expect(!read.estimatedCalories && read.warnings.isEmpty)
        #expect(read.found)
        let reading = read.reading
        #expect(reading.nutrients == Nutrients(kcal: 230, protein: 3, carbs: 37, fat: 8, fiber: 4, sugar: 12, saturatedFat: 1, sodium: 160))
        // Read for the checks, but not kept: Stadig Macro doesn't track them.
        #expect(reading.extras.isEmpty)
        #expect(reading.servingLabel == "2/3 cup" && reading.servingGrams == 55 && reading.servingMilliliters == nil)
        #expect(reading.fieldsRead == 11)
        #expect(reading.missing == ["vitaminD", "calcium", "iron", "potassium"])
    }

    @Test("the same label from plain lines, a value on the line after its name")
    func lines() throws {
        let reading = try #require(
            NutritionLabel.parse(lines: [
                "Nutrition Facts", "8 servings per container", "Serving size", "2/3 cup (55g)", "Amount per serving", "Calories", "230",
                "% Daily Value*", "Total Fat 8g", "10%", "Saturated Fat 1g", "Trans Fat 0g", "Cholesterol 0mg", "Sodium 160mg",
                "Total Carbohydrate 37g", "Dietary Fiber 4g", "Total Sugars 12g", "Includes 10g Added Sugars", "Protein 3g",
            ]))
        #expect(reading.nutrients == Nutrients(kcal: 230, protein: 3, carbs: 37, fat: 8, fiber: 4, sugar: 12, saturatedFat: 1, sodium: 160))
        #expect(reading.servingLabel == "2/3 cup" && reading.servingGrams == 55)
        #expect(reading.extras["addedSugar"] == nil)
        // A footer limit on the next line is not this food's sodium.
        let footer = try #require(NutritionLabel.parse(lines: ["Calories 250", "Total Fat 12g", "Protein 5g", "Sodium", "Less than 2,400mg"]))
        #expect(footer.missing.contains("sodium"))
        let own = try #require(NutritionLabel.parse(lines: ["Calories 250", "Total Fat 12g", "Protein 5g", "Sodium", "Menos de 5mg"]))
        #expect(own.nutrients.sodium == 2.5)
        #expect(NutritionLabel.parse(lines: ["SANDWICH BREAD", "Ingredients: Wheat Flour, Water, Sugar"]) == nil)
    }

    @Test("the vitamins and minerals a US label lists, but not % Daily Value alone")
    func micronutrients() {
        let reading = NutritionLabel.read(
            boxes([
                ("Calories 230", 0.03, 0.2), ("Total Fat 8g", 0.03, 0.3), ("Total Carbohydrate 37g", 0.03, 0.4),
                ("Total Sugars 1g", 0.09, 0.45), ("Sugar Alcohol 9g", 0.09, 0.47), ("Protein 3g", 0.03, 0.5),
                ("Vitamin D 2mcg 10%", 0.03, 0.6), ("Calcium 260mg 20%", 0.03, 0.64), ("Iron 8mg 45%", 0.03, 0.68),
                ("Potassium 235mg 6%", 0.03, 0.72),
            ])
        ).amounts
        #expect([reading["sugar"], reading["vitaminD"], reading["calcium"], reading["iron"], reading["potassium"]] == [1, 2, 260, 8, 235])
        // Older labels give only a share of the Daily Value, which isn't an amount.
        let old = NutritionLabel.read(
            boxes([
                ("Calories 110", 0.03, 0.2), ("Total Fat 1g", 0.03, 0.3), ("Protein 2g", 0.03, 0.5), ("Vitamin D 19%", 0.03, 0.6),
                ("Iron 10%", 0.03, 0.64), ("Sat. Fat 3g", 0.03, 0.7),
            ]))
        #expect(old.amounts["vitaminD"] == nil)
        #expect(old.amounts["iron"] == nil)
        #expect(old.amounts["saturatedFat"] == 3)
        #expect(old.warnings == [.partOverTotal])
    }

    @Test("a two-column can label merges neighbors and skips traps that are not amounts")
    func twoColumns() {
        let reading = NutritionLabel.read(
            boxes([
                ("Nutrition", 0.21, 0.417), ("Amount/serving", 0.4, 0.411), ("Total Fat 16g", 0.4, 0.459), ("25% Total Carb. 1g", 0.54, 0.451),
                ("Serv. Size 2 oz. (56g)", 0.21, 0.508), ("Sat. Fat 6g", 0.42, 0.502), ("Fiber Og", 0.6, 0.5), ("Servings: 6", 0.21, 0.551),
                ("Calories 180", 0.21, 0.593), ("Cholest. 40mg 13% Protein 7g", 0.4, 0.586), ("Fat Cal. 140", 0.22, 0.629),
                ("Sodium 580mg 24%", 0.4, 0.633), ("based on a 2,000 calorie diet.", 0.22, 0.697),
                ("SODIUM CONTENT HAS BEEN LOWERED FROM 790mg TO 580mg", 0.21, 0.731),
                ("Calories per gram: Fat 9 • Carbohydrate 4 • Protein 4", 0.21, 0.8),
            ]))
        let amounts = reading.amounts
        #expect(amounts["kcal"] == 180)
        #expect(amounts["fat"] == 16)
        #expect(amounts["carbs"] == 1)
        #expect(amounts["protein"] == 7)
        #expect(amounts["fiber"] == 0, "OCR's O is a zero")
        #expect(amounts["sodium"] == 580)
        #expect(reading.servingLabel == "2 oz.")
        #expect(reading.servingAmount == 56)
    }

    @Test("a skewed bag without calories estimates them and repairs the serving weight")
    func skewed() {
        let reading = NutritionLabel.read(
            boxes([
                ("Amount/Serving", 0.36, 0.33, 0.11), ("Total Fat 28g", 0.37, 0.42, 0.11), ("Sodium 400mg", 0.74, 0.3, 0.09),
                ("Total Carbohydrate 47g", 0.76, 0.32, 0.13), ("Dietary Fiber 4g", 0.78, 0.39, 0.1), ("Protein 5g", 0.74, 0.51, 0.07),
                // "(94g/3.3 oz)" read as "g4g/3.3 oz)": a 4 g serving can't hold 80 g of macros.
                ("erving Size 1 Package", -0.015, 0.628, 0.223), ("g4g/3.3 oz)", -0.017, 0.738, 0.167),
                ("carvings Per Contain-", -0.003, 0.755, 0.218),
            ]))
        #expect(reading.amounts["kcal"] == Double(9 * 28 + 4 * 47 + 4 * 5))
        #expect(reading.estimatedCalories)
        #expect(reading.servingLabel == "1 Package")
        #expect(reading.servingAmount == 93.6, "3.3 oz")
        #expect(reading.servingUnit == "g")
        #expect(reading.found)
        var missing = reading
        missing.amounts["fat"] = nil
        missing.amounts["carbs"] = nil
        #expect(!missing.found, "estimated calories alone aren't a label")
        #expect(reading.reading.fieldsRead == 5)
    }

    @Test("column layouts, implied units, bilingual labels and small amounts")
    func columns() {
        let drink = NutritionLabel.read(
            boxes([
                ("Supplement Facts", 0.03, 0.01), ("Serving Size 8.0 fl.oz. (240 mL)", 0.03, 0.089), ("Calories", 0.03, 0.248),
                ("100", 0.57, 0.252), ("Total Carb", 0.03, 0.301), ("27g", 0.57, 0.302), ("9%*", 0.84, 0.298), ("Sodium", 0.03, 0.609),
                ("180mg", 0.5, 0.606), ("Taurine", 0.03, 0.662), ("1000mg", 0.47, 0.654),
            ]))
        #expect(
            [drink.amounts["kcal"], drink.amounts["carbs"], drink.amounts["sodium"], drink.amounts["fat"], drink.amounts["protein"]]
                == [100, 27, 180, nil, nil])
        #expect(drink.servingAmount == 240 && drink.servingUnit == "ml")
        // Unknown values stay unknown instead of becoming zero.
        #expect(!drink.estimatedCalories)

        let cereal = NutritionLabel.read(
            boxes([
                ("SERVING SIZE: 1 OZ.", 0.07, 0.06), ("(28.4 g, ABOUT 1 CUP)", 0.43, 0.085), ("CALORIES.", 0.07, 0.236), ("100", 0.56, 0.234),
                ("140*", 0.77, 0.232), ("PROTEIN, g", 0.07, 0.261), ("2", 0.6, 0.262), ("6", 0.82, 0.262), ("CARBOHYDRATE, g.", 0.07, 0.289),
                ("24", 0.58, 0.289), ("SODIUM, mg.", 0.07, 0.424), ("290", 0.56, 0.424),
            ]))
        #expect([cereal.amounts["kcal"], cereal.amounts["protein"], cereal.amounts["carbs"], cereal.amounts["sodium"]] == [100, 2, 24, 290])
        #expect(cereal.servingAmount == 28.4)

        let agave = NutritionLabel.read(
            boxes(
                [
                    ("Serving Size/Tamaño de Porción (1.06 oz)/30 g", 0.53, 0.444), ("Calories 90", 0.53, 0.47),
                    ("Total Fat / Grasa Total 09", 0.53, 0.507), ("Sodium / Sodio 0.1g", 0.53, 0.52),
                    ("Total Carb. / Carb. Totales 23g", 0.53, 0.546),
                    ("Dietary Fiber <1g", 0.59, 0.555), ("Protein / Proteína 0g", 0.53, 0.57),
                ], height: 0.01))
        #expect(
            [
                agave.amounts["kcal"], agave.amounts["fat"], agave.amounts["sodium"], agave.amounts["carbs"], agave.amounts["fiber"],
                agave.amounts["protein"],
            ] == [90, 0, 100, 23, 0.5, 0])
        #expect(agave.servingAmount == 30)
        #expect(agave.servingLabel == "", "a measure without a number is not shown")
    }

    @Test("thousands commas next to a unit, and footer limits that are not amounts")
    func commas() {
        let soup = NutritionLabel.read(
            boxes([
                ("Serving size 1 cup (245g)", 0.03, 0.1), ("Calories 90", 0.03, 0.2), ("Total Fat 2g 3%", 0.03, 0.3),
                ("Sodium 1,160mg 50%", 0.03, 0.4), ("Total Carbohydrate 14g 5%", 0.03, 0.5), ("Protein 3g", 0.03, 0.6),
            ]))
        #expect(soup.amounts["sodium"] == 1160)
        #expect(soup.amounts["kcal"] == 90)

        let split = NutritionLabel.read(boxes([("Sodium", 0.03, 0.4), ("1,160mg", 0.6, 0.401), ("50%", 0.85, 0.4)]))
        #expect(split.amounts["sodium"] == 1160)

        // A 1990s label whose sodium row was cut off still prints the daily limits underneath.
        let footer = NutritionLabel.read(
            boxes([
                ("Calories 250", 0.03, 0.1), ("Total Fat 12g", 0.03, 0.2), ("Protein 5g", 0.03, 0.3), ("Calories: 2,000 2,500", 0.03, 0.7),
                ("Total Fat Less than 65g 80g", 0.03, 0.75), ("Sodium Less than 2,400mg 2,400mg", 0.03, 0.8), ("Sodium", 0.03, 0.85),
                ("Less than 2,400mg", 0.4, 0.85),
            ]))
        #expect([footer.amounts["kcal"], footer.amounts["fat"], footer.amounts["sodium"]] == [250, 12, nil])

        let small = NutritionLabel.read(boxes([("Sodium less than 5mg", 0.03, 0.1), ("Protein 0,125g", 0.03, 0.2)]))
        #expect(small.amounts["sodium"] == 2.5, "a real small amount is still read")
        #expect(small.amounts["protein"] == 0.125, "a leading zero means a decimal comma")
    }

    /// "37,5 g" was a serving of 5 g, which made 150 kcal a bar into 3,000 for 100 g.
    @Test("a label with decimal commas reads as the one with points does")
    func decimalCommas() throws {
        let label = { (mark: String) in
            [
                "Nutrition Facts", "Serving Size 1 bar (37\(mark)5 g)", "Calories 150", "Total Fat 5\(mark)5 g",
                "Saturated Fat less than 0\(mark)5 g",
                "Sodium 0\(mark)125 g", "Total Carbohydrate 19\(mark)25 g", "Includes 2\(mark)5 g Added Sugars", "Protein", "6\(mark)75g",
            ]
        }
        let reading = try #require(NutritionLabel.parse(lines: label(",")))
        #expect(reading == NutritionLabel.parse(lines: label(".")))
        #expect(reading.servingLabel == "1 bar" && reading.servingGrams == 37.5 && reading.warnings.isEmpty)
        #expect(reading.nutrients == Nutrients(kcal: 150, protein: 6.75, carbs: 19.25, fat: 5.5, saturatedFat: 0.25, sodium: 125))
        #expect(reading.food(name: "Bar", brand: nil, barcode: nil).nutrients.kcal == 400)
    }

    struct Serving: Sendable, CustomTestStringConvertible {
        var printed: String
        var amount: Double
        var unit: String
        var label: String
        var testDescription: String { printed }
    }

    static let servings = [
        Serving(printed: "1 bar 37,5 g", amount: 37.5, unit: "g", label: "1 bar"),
        Serving(printed: "2,5g", amount: 2.5, unit: "g", label: ""),
        Serving(printed: "0,125 g", amount: 0.125, unit: "g", label: ""),
        Serving(printed: "1,5 cups (37,5 g)", amount: 37.5, unit: "g", label: "1,5 cups"),
        Serving(printed: "0,5 oz", amount: 14.2, unit: "g", label: "0,5 oz"),
        Serving(printed: "2,5 fl oz", amount: 73.9, unit: "ml", label: "2,5 fl oz"),
        // Three digits after the comma are thousands. The last of these could be a gram and a quarter, which nothing on it says.
        Serving(printed: "1 bottle 1,000 ml", amount: 1000, unit: "ml", label: "1 bottle"),
        Serving(printed: "1,000 crackers (30 g)", amount: 30, unit: "g", label: "1,000 crackers"),
        Serving(printed: "1 tub 1,250 g", amount: 1250, unit: "g", label: "1 tub"),
        // A comma between two numbers, its space lost.
        Serving(printed: "2/3 cup,55g", amount: 55, unit: "g", label: "2/3 cup"),
        Serving(printed: "Pack of 3,1000 ml", amount: 1000, unit: "ml", label: "Pack of 3"),
        Serving(printed: "Pack of 10,1000 ml", amount: 1000, unit: "ml", label: "Pack of 10"),
        // Nothing before the mark is a zero.
        Serving(printed: ".5 oz", amount: 14.2, unit: "g", label: ".5 oz"),
        Serving(printed: ",5 cup (55 g)", amount: 55, unit: "g", label: ",5 cup"),
        Serving(printed: "1 packet .5 g", amount: 0.5, unit: "g", label: "1 packet"),
        // Most small servings are printed after a bracket, and the camera can take the zero there for an O.
        Serving(printed: "1 packet (O.5g)", amount: 0.5, unit: "g", label: "1 packet"),
        Serving(printed: "1/4 second spray (O,25 g)", amount: 0.25, unit: "g", label: "1/4 second spray"),
        Serving(printed: "1 stick (O.5 oz)", amount: 14.2, unit: "g", label: "1 stick"),
        // A space between thousands, where the three digits after it begin with a zero. Any others are two numbers.
        Serving(printed: "1 bottle 1 000 ml", amount: 1000, unit: "ml", label: "1 bottle"),
        Serving(printed: "1 tub 1 050 g", amount: 1050, unit: "g", label: "1 tub"),
        Serving(printed: "5 10 or 20 g", amount: 20, unit: "g", label: "5 10 or"),
        Serving(printed: "2 500 ml", amount: 500, unit: "ml", label: "2"),
        Serving(printed: "2.5 050 ml", amount: 50, unit: "ml", label: "2.5"),
    ]

    @Test("what the commas, points and spaces of a serving mean", arguments: servings)
    func servingCommas(_ serving: Serving) {
        let read = NutritionLabel.read(boxes([("Serving Size \(serving.printed)", 0.03, 0.1)]))
        #expect(read.servingAmount == serving.amount && read.servingUnit == serving.unit && read.servingLabel == serving.label)
    }

    /// A day's limit has two digits or a thousand after "less than"; an amount can have a comma there.
    @Test func lessThanAnAmountWithAComma() {
        let fat = { (text: String) in NutritionLabel.read(boxes([("Total Fat less than \(text)", 0.03, 0.1)])).amounts["fat"] }
        #expect([fat("0,5 g"), fat("0.5 g"), fat("0,125 g"), fat("65g"), fat("65,5 g"), fat("1,000 g")] == [0.25, 0.25, 0.0625, nil, nil, nil])
        // Only the words that end a box go with the next one's number.
        for (fiber, grams) in [("1g", 0.5), ("0,5 g", 0.25)] {
            let row = boxes([("Dietary Fiber less than \(fiber) Sodium", 0.03, 0.1), ("160mg", 0.6, 0.1)])
            #expect(NutritionLabel.read(row).amounts == ["fiber": grams, "sodium": 160], "\(fiber)")
        }
    }

    /// ".5 g" was 5 g. The dots up to an amount aren't its point, nor is the one that ends the name.
    @Test(
        arguments: [
            (["Total Fat .5 g"], 0.5), (["Total Fat ,5 g"], 0.5), (["Total Fat <.5g"], 0.25), (["Total Fat less than .5 g"], 0.25),
            (["Total Fat (.5 g)"], 0.5), (["Total Fat ,25 g"], 0.25), (["Total Fat .125 g"], 0.125), (["Total Fat", ".5 g"], 0.5),
            (["Total Fat", ",5 g"], 0.5), (["Total Fat", "<.5g"], 0.25),
            (["Total Fat ....5 g"], 5), (["Total Fat . . .5 g"], 5), (["Total Fat. 5 g"], 5),
        ] as [([String], Double)])
    func nothingBeforeThePointIsAZero(row: [String], fat: Double) {
        let read = NutritionLabel.read(boxes(row.enumerated().map { ($1, 0.03 + 0.5 * Double($0), 0.1) }))
        #expect(read.amounts["fat"] == fat)
    }

    /// Three digits after a bare comma are a thousand's whose number was lost: "1,160mg", not 0.16 mg.
    @Test func threeDigitsAfterABareCommaAreAThousands() {
        #expect(NutritionLabel.read(boxes([("Sodium ,160mg", 0.03, 0.1)])).amounts["sodium"] == 160)
        #expect(NutritionLabel.read(boxes([("Sodium", 0.03, 0.1), (",160mg", 0.6, 0.1)])).amounts["sodium"] == nil)
        #expect(NutritionLabel.read(boxes([("Protein ,1255 g", 0.03, 0.1)])).amounts["protein"] == 0.1255, "only a decimal has four")
    }

    @Test func theHeadingsPointIsntTheMeasures() {
        for row in ["Serving Size: .5 oz", "Serving Size .5 oz", "Serving Size. .5 oz", "Serving Size . .5 oz"] {
            let read = NutritionLabel.read(boxes([(row, 0.03, 0.1)]))
            #expect(read.servingAmount == 14.2 && read.servingLabel == ".5 oz", "\(row)")
        }
        for row in ["Serving Size.2/3 cup (55g)", "Serving Size . 2/3 cup (55g)"] {
            #expect(NutritionLabel.read(boxes([(row, 0.03, 0.1)])).servingLabel == "2/3 cup", "\(row)")
        }
    }

    @Test func aServingOfNothingIsNone() {
        for nothing in ["1 spray 0 ml", "1 spray 0 g", "0 fl oz", "1 spray 0.0 ml"] {
            let read = NutritionLabel.read(boxes([("Serving Size \(nothing)", 0.03, 0.1)]))
            #expect(read.servingAmount == nil && read.servingUnit == nil, "\(nothing)")
        }
    }

    /// A zero taken for an O, a space after the comma or a number cut short: it's still a day's limit, and not the food's own sodium.
    @Test(arguments: [
        ["Sodium Less than 2,40Omg"], ["Sodium Less than 2,4O0mg"], ["Sodium Less than 2, 400mg", "2,400mg"],
        ["Sodium Less than 2,4OOmg", "2,400mg"], ["Sodium Less than 2,4", "2,400mg"], ["Sodium Less than 2,", "400mg"],
        ["Sodium Less than 2", ",400mg"],
        ["Saturated Fat Less than 2Og", "25g"],
    ])
    func aDaysLimitThatWasMisread(row: [String]) {
        let read = NutritionLabel.read(boxes(row.enumerated().map { ($1, 0.03 + 0.5 * Double($0), 0.1) }))
        #expect(read.amounts.isEmpty)
    }

    /// The footer's row for sodium, cut or worded in every way it's been seen, on a label whose own sodium wasn't read.
    @Test(arguments: [
        ["Sodium Less than", "2,400mg"], ["Sodium Less than", "2,400mg 2,400mg"], ["Sodium Less than 2", "400mg"], ["Total Fat Less than", "65g"],
        ["Sodium Less than/Menos de", "2,400mg"], ["Sodium Max.", "2,400mg"], ["Sodium Less than/Menos de 2,400mg"],
        ["Sodium / Sodio", "Less than / Menos de 2,400mg"], ["Sodium Menos de 2,400mg 2,400mg"], ["Sodium Moins de 2 400 mg"],
        ["Sodium Moins de", "2 400 mg"], ["Sodium Not more than 2,400mg"], ["Sodium", "Max. 2,400mg"], ["Sodium Max: 2,400mg"],
        ["Sodium Maximum 2,400mg"], ["Sodium Iess than 2,400mg"], ["Sodium Les than 2,400mg"], ["Sodium", "ess than 2,400mg"],
        ["Sodium ess than", "2,400mg"], ["SodiumLess than", "2,400mg"], ["Total Fat Max", "12g"], ["Sodium Less than 2", ",400mg 2,400mg"],
        // "Than" misread.
        ["Sodium Less then 2,400mg"], ["Sodium Less thar 2,400mg"], ["Sodium Less tha 2,400mg"], ["Sodium Less tban 2,400mg"],
        ["Total Fat Less han 65g"],
        // A whole footer in one piece, whose other rows have no such words.
        ["Calories: 2,000 2,500 Total Fat Less than 65g 80g"], ["Total Fat Less than 65g 80g Total Carbohydrate 300g 375g"],
        ["Dietary Fiber 25g 30g Sodium Less than 2,400mg 2,400mg"], ["Dietary Fiber 25g Sodium Less than 2,400mg"],
        ["Calories: 2,000 2,500 Less than 65g 80g"], ["Total Fat Less than 65g, Total Carbohydrate 300g (Sodium Less than 2,400mg)"],
        // The limit's second column to the right, after a number or a % that gives no amount.
        ["Sodium 160 Less than 2,400mg", "2,400mg"], ["Total Fat 12% Less than 65g", "80g"], ["Calories 1.5% max 2,000"],
        ["Cholesterol 160 17% Max. 300mg", "300mg"], ["Sodium Less then 2,400mg", "2,400mg"], ["Sodium 17% Less han 2,400mg", "2,400mg"],
        // A % is no amount, also where its 9 could be a "g".
        ["Total Fat 19% Less than 65g"], ["Sodium", "19 % Less than 2,400mg"], ["Calories 17% Less than 2,000", "2,500"],
    ])
    func aDaysLimitHoweverItsCutOrWorded(row: [String]) {
        #expect(NutritionLabel.read(boxes(row.enumerated().map { ($1, 0.03 + 0.5 * Double($0), 0.1) })).amounts.isEmpty)
    }

    /// Those words before an amount of the food's own: half of it after "less than", all of it after "max.", and an amount before the limit.
    @Test(
        arguments: [
            (["Dietary Fiber Less than", "1g"], "fiber", 0.5), (["Dietary Fiber Less than 1", "g"], "fiber", 0.5),
            (["Dietary Fiber Less than 1g"], "fiber", 0.5), (["Dietary Fiber", "Les than 1 g"], "fiber", 0.5),
            (["Dietary Fiber Menos de 1 g"], "fiber", 0.5), (["Dietary Fiber Moins de", "1 g"], "fiber", 0.5),
            (["Dietary Fiber Less than/Menos de 1 g"], "fiber", 0.5), (["Sodium", "Not more than 5mg"], "sodium", 5),
            (["Sodium Max: 5mg"], "sodium", 5), (["Total Fat max 9g"], "fat", 9), (["Total Fat Max", ".5g"], "fat", 0.5),
            (["Sodium <5mg"], "sodium", 2.5), (["Sodium 160mg"], "sodium", 160), (["Sodium", "160mg", "Less than 2,400mg"], "sodium", 160),
            (["Includes less than/menos de 1g Added Sugars"], "addedSugar", 0.5), (["Includes max. 1g Added Sugars"], "addedSugar", 1),
            (["Dietary Fiber Less than", "lg"], "fiber", 0.5), (["Dietary Fiber Less than", "O.5g"], "fiber", 0.25),
            (["Dietary Fiber Less than", ".5g"], "fiber", 0.25), (["Dietary Fiber Less than", ",5 g"], "fiber", 0.25),
            (["Dietary Fiber Less than 0", ".5g"], "fiber", 0.25),
            (["Dietary Fiber 3g Less than 25g"], "fiber", 3), (["Dietary Fiber 3g 11% Menos de 25g 30g"], "fiber", 3),
            (["Calories 140 max 12 fl oz"], "kcal", 140), (["Sodium", "160mg Less than 2,400mg"], "sodium", 160),
            (["Total Fat 8g (10%) Menos de 65g"], "fat", 8), (["Total Fat 8g 10%* Menos de 65g", "80g"], "fat", 8),
            (["Total Fat 8g <1% Menos de 65g"], "fat", 8), (["Sodium 160mg, max 2,400mg"], "sodium", 160),
            (["Sodium 160mg (max 2,400mg)"], "sodium", 160), (["Calories 140 (max 12 fl oz)"], "kcal", 140),
            (["Sodium", "160mg* (7%) – Max. 2,400mg", "2,400mg"], "sodium", 160),
            // A "less" that is no limit.
            (["Protein, boneless 4 oz", "20g"], "protein", 20), (["Flavorless 30g Protein", "24g"], "protein", 24),
            (["Sodium (less 25%)", "140mg"], "sodium", 140), (["Reduced sodium, less salt 5", "140mg"], "sodium", 140),
            (["Reduced sodium, less sugar 10", "140mg"], "sodium", 140),
        ] as [([String], String, Double)])
    func anAmountBesideThoseWords(row: [String], key: String, amount: Double) {
        #expect(NutritionLabel.read(boxes(row.enumerated().map { ($1, 0.03 + 0.3 * Double($0), 0.1) })).amounts == [key: amount])
    }

    /// "Iron 29%" was 2 mg, its 9 taken for a "g", and "Calories 17%" 17. Older labels print vitamins and minerals that way.
    @Test(arguments: [
        ["Iron 29%"], ["Calcium 19%"], ["Total Fat 19%"], ["Calories 17%"], ["Calories 9%"], ["Calcium 109%"], ["Iron 29 %"], ["Iron 29%*"],
        ["Calories 1.5%"], ["Calories 1,9 %"], ["Calcium 19% • Iron 29%"], ["Iron", "29%"], ["Calories", "17 %"], ["PROTEIN, g", "20%"],
    ])
    func aPercentageIsNoAmount(row: [String]) {
        #expect(NutritionLabel.read(boxes(row.enumerated().map { ($1, 0.03 + 0.5 * Double($0), 0.1) })).amounts.isEmpty)
    }

    /// The amount beside one is read, and a 9 without one is still a "g".
    @Test(
        arguments: [
            (["Total Fat 09"], "fat", 0), (["Total Fat 09 10%"], "fat", 0), (["Total Fat 89 19%"], "fat", 8), (["Total Fat 8g 10%"], "fat", 8),
            (["Iron 8mg 45%"], "iron", 8), (["Iron 8mg", "29%"], "iron", 8), (["Iron", "8mg 29 %"], "iron", 8),
            (["Calories 230 12%"], "kcal", 230), (["Calories 33% less", "90"], "kcal", 90), (["PROTEIN, g", "20"], "protein", 20),
            // A % that was misread isn't known for one.
            (["Iron 8mg 29 °/o"], "iron", 8), (["Iron 29 °/o"], "iron", 2),
        ] as [([String], String, Double)])
    func anAmountBesideAPercentage(row: [String], key: String, amount: Double) {
        #expect(NutritionLabel.read(boxes(row.enumerated().map { ($1, 0.03 + 0.5 * Double($0), 0.1) })).amounts == [key: amount])
    }

    @Test func whatARowSaysBeforeALimit() {
        #expect(NutritionLabel.beforeLimit("Dietary Fiber 3g Less than 25g") == "Dietary Fiber 3g ", "nothing of the limit")
        #expect(NutritionLabel.beforeLimit("Sodium 160mg") == "Sodium 160mg" && NutritionLabel.beforeLimit("Sodium Less than 2,400mg") == nil)
    }

    @Test(arguments: [
        "Calories from Fat 70", "Calories (Fat Cal 70)", "Calories per gram: Fat 9", "Total Fat lowered from 12g", "Protein % DV 10g",
        "Protein Daily Value 50g", "Total Fat 65g on a 2,000 calorie diet", "Total Fat 65g for 2,000 calories a day",
    ])
    func aFootnoteIsNoAmount(row: String) {
        #expect(NutritionLabel.read(boxes([(row, 0.03, 0.1)])).amounts.isEmpty)
    }

    /// Only a zero can have more than three digits after its comma, and the camera may have read that zero as an O.
    @Test func aCommaAfterAZeroIsADecimalOne() {
        func fat(_ text: String...) -> Double? {
            NutritionLabel.read(boxes(text.enumerated().map { ($1, 0.03 + 0.5 * Double($0), 0.1) })).amounts["fat"]
        }
        #expect([fat("Total Fat 0,1255 g"), fat("Total Fat 0,0250 g"), fat("Total Fat 10,0250 g")] == [0.1255, 0.025, nil])
        #expect([fat("Total Fat O,5 g"), fat("Total Fat O.5 g"), fat("Total Fat", "O,5 g"), fat("Total Fat 1O.5 g")] == [0.5, 0.5, 0.5, 10.5])
    }

    @Test("inconsistent values are flagged and a photo without a label is rejected")
    func rejected() {
        let reading = NutritionLabel.read(
            boxes([
                ("Calories 900", 0.03, 0.1), ("Total Fat 8g", 0.03, 0.2), ("Total Carbohydrate 37g", 0.03, 0.3), ("Protein 3g", 0.03, 0.4),
            ]))
        #expect(reading.warnings == [.caloriesMismatch])
        #expect(
            NutritionLabel.parse(
                boxes: boxes([
                    ("SANDWICH BREAD", 0.1, 0.2), ("Ingredients: Wheat Flour, Water, Sugar", 0.1, 0.5),
                ])) == nil)
        #expect(NutritionLabel.parse(boxes: []) == nil)
        #expect(NutritionLabel.parse(lines: []) == nil)
    }

    @Test("per-serving label values become a per-100 g food with the serving as a portion")
    func customFood() {
        let nutrients = Nutrients(kcal: 230, protein: 3, carbs: 37, fat: 8, fiber: 4)
        let reading = LabelReading(
            servingLabel: "2/3 cup", servingGrams: 55, servingMilliliters: nil, nutrients: nutrients,
            extras: ["calcium": 260], fieldsRead: 6)
        let food = reading.food(name: " Granola ", brand: "Store", barcode: "036000291452")
        #expect(food.name == "Granola")
        #expect(food.brand == "Store")
        #expect(food.barcode == "00036000291452")
        #expect(food.basis == .g)
        #expect(food.source == .label)
        #expect(food.id.hasPrefix("custom:"))
        #expect(food.portions == [Portion(label: "1 serving (2/3 cup)", amount: 55)])
        #expect(abs(food.nutrients.kcal - 230 * 100 / 55) < 1e-9)
        #expect(food.nutrients.sodium == nil)
        #expect(abs(food.extras["calcium"]! - 260 * 100 / 55) < 1e-9)
        // Logging one serving gives back the label's own numbers.
        let one = food.nutrients(for: 55)
        #expect(abs(one.kcal - 230) < 1e-9 && abs(one.protein - 3) < 1e-9)
        // A serving by volume is a food per 100 ml; one without a weight stays per serving.
        var can = reading
        can.servingGrams = nil
        can.servingMilliliters = 355
        #expect(can.food(name: "Soda", brand: nil, barcode: nil).basis == .ml)
        var bar = reading
        bar.servingGrams = nil
        bar.servingLabel = "1 bar"
        let noWeight = bar.food(name: "Bar", brand: nil, barcode: nil)
        #expect(noWeight.basis == .serving && noWeight.nutrients.kcal == 230)
        #expect(noWeight.portions == [Portion(label: "1 serving (1 bar)", amount: 1)])
        #expect(FoodUnits.units(for: noWeight).map(\.label) == ["serving", "kcal"])
    }
}
