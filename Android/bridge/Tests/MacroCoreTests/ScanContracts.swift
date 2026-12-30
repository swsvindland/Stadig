import FoodDatabase
import Foundation

@testable import MacroCore

// The big catalogs, what a barcode is, a scan and a label, for `MacroContractTests`' golden files.

/// Where the catalogs are and what came of it: `macro-catalogs.json`, and Kotlin's fixture too.
struct MacroCatalogsContract: Codable, Equatable {
    var open: MacroCatalogsOpen
    var opened: MacroCatalogsOpened

    static let contractBoth = MacroCatalogsContract(
        open: MacroCatalogsOpen(foods: "/data/packs/foods/off.db", supplements: "/data/packs/labels/supplements.db", region: "us"),
        opened: MacroCatalogsOpened(foods: true, foodsNextTime: false, supplements: false, changed: true))
}

/// A barcode typed, and an answer of each meaning: `macro-barcode.json`, and Kotlin's fixture too.
struct MacroBarcodeContract: Codable, Equatable {
    var ask: MacroBarcodeAsk
    var food: MacroBarcodeAnswer
    /// One of the person's, and a label.
    var supplement: MacroBarcodeAnswer
    var label: MacroBarcodeAnswer
    var unknown: MacroBarcodeAnswer
    var notHereYet: MacroBarcodeAnswer
    var notABarcode: MacroBarcodeAnswer

    static let contractEach = MacroBarcodeContract(
        ask: MacroBarcodeAsk(typed: "2 000000 001111", kind: "food"),
        food: MacroBarcodeAnswer(
            .food, "2000000001111", food: MacroScannedFood(id: "off:02000000001111", brand: "Made Up Foods", loggedBefore: true)),
        supplement: MacroBarcodeAnswer(
            .supplement, "2000000004440",
            supplement: MacroScannedSupplement(
                stack: contractID(1).uuidString, name: "Fish oil", brand: "Made Up Labs", form: "softgel",
                schedule: [MacroSchedule(serving: MacroServing(count: 2, unit: "softgels"), times: ["morning", "evening"], days: "mon, thu")],
                paused: false, take: MacroServing(count: 2, unit: "softgels"))),
        label: MacroBarcodeAnswer(
            .supplement, "2000000007779",
            supplement: MacroScannedSupplement(label: "dsld:4", name: "Whey shake", form: "powder", schedule: [], paused: false)),
        unknown: MacroBarcodeAnswer(.unknown, "2000000008882"),
        notHereYet: MacroBarcodeAnswer(.notHereYet, "2000000008882", missing: MacroCatalogName.allCases),
        notABarcode: MacroBarcodeAnswer(.notABarcode, "2000000001112"))
}

/// A picture, and what a scan answers: of a food as it fills in, of a bottle, and with what it found. `macro-scan.json`, and Kotlin's fixture
/// too.
struct MacroScanContract: Codable, Equatable {
    var frame: MacroScanFrame
    var food: MacroScanScreen
    var bottle: MacroScanScreen
    var found: MacroScanScreen
    var end: MacroScanEnd

    static let contractEach = MacroScanContract(
        frame: MacroScanFrame(
            scan: contractID(60).uuidString, kind: "food", paused: false, width: 1080, height: 1920, lines: [contractLine],
            codes: [MacroReadCode(value: "2000000008882", symbology: "ean13")]),
        food: MacroScanScreen(
            scan: contractID(60).uuidString, hint: MacroScanHint(kind: "stillReading", values: ["carbs", "protein"]), name: "Oat Crunch",
            newBarcode: "2000000008882", missing: ["foods"], panelSeen: true, isReading: true, ready: false, canReview: true, sure: 2,
            serving: MacroReadServing(label: "2/3 cup", amount: MacroQuantity(value: 55, unit: "g")),
            core: [
                MacroReadValue(key: "kcal", amount: MacroQuantity(value: 230, unit: "kcal"), sure: true),
                MacroReadValue(key: "fat", amount: MacroQuantity(value: 0.25, unit: "g"), sure: true),
                MacroReadValue(key: "carbs", amount: MacroQuantity(value: 37, unit: "g"), sure: false),
                MacroReadValue(key: "protein", sure: false),
            ], others: [MacroReadValue(key: "sodium", amount: MacroQuantity(value: 160, unit: "mg"), sure: false)], more: 3, supplementLines: [],
            linesAbove: 0),
        bottle: MacroScanScreen(
            scan: contractID(61).uuidString, hint: MacroScanHint(kind: "readyForMoreLines", values: []), missing: [], panelSeen: true,
            isReading: true, ready: true, canReview: true, sure: 7, core: [], others: [], more: 0,
            supplementLines: [MacroReadSupplementLine(name: "Vitamin E", amount: MacroQuantity(value: 13.5, unit: "mg"), sure: true)],
            linesAbove: 6),
        found: MacroScanScreen(
            scan: contractID(62).uuidString, hint: MacroScanHint(kind: "point", values: []), missing: [], panelSeen: false, isReading: false,
            ready: false, canReview: false, sure: 0, core: [], others: [], more: 0, supplementLines: [], linesAbove: 0,
            found: MacroBarcodeContract.contractEach.food),
        end: MacroScanEnd(scan: contractID(60).uuidString, mark: ","))

    /// A line of two words, held a little off level.
    static let contractLine = MacroReadLine(words: [
        MacroReadWord(text: "Calories", corners: [40, 80, 208, 82, 207.5, 122, 39.5, 120]),
        MacroReadWord(text: "230", corners: [600, 90, 660, 91, 659.5, 131, 599.5, 130]),
    ])
}

/// A photo of a label, what's opened of it, and the food's save: `macro-label.json`, and Kotlin's fixture too.
struct MacroLabelContract: Codable, Equatable {
    var picture: MacroLabelPicture
    var turn: MacroLabelOpened
    var food: MacroLabelOpened
    var bottle: MacroLabelOpened
    var check: MacroLabelCheck
    var save: MacroLabelSave
    var saved: MacroLabelSaved
    var refused: MacroLabelSaved

    /// Read from a label, with something of every note: a serving by the cup, fat that wasn't read, and calories that don't come to it.
    static let contractDraft = MacroLabelDraft(
        id: contractID(63).uuidString,
        reading: MacroLabelReading(
            servingLabel: "2/3 cup", servingGrams: 55, servingMilliliters: 50,
            amounts: ["kcal": 230, "protein": 3, "carbs": 37, "fat": 0, "sodium": 160, "vitaminD": 2.5], estimatedCalories: true,
            warnings: ["caloriesMismatch", "partOverTotal"], missing: ["fat", "iron"]), barcode: "2000000008882",
        typed: MacroFoodTyped(name: "Oats", brand: "Made Up Foods", kcal: "230", protein: "3,5", carbs: "37", fat: "a bit", mark: ","))

    /// A bottle's label that has just been read, on a phone that writes a comma.
    static let contractBottle = MacroSupplementEditor(
        draft: MacroSupplementDraft(
            id: contractID(64).uuidString, isNew: true, name: "Fish Oil", brand: "", serving: "2", unit: "softgel",
            lines: [MacroLineDraft(id: 0, name: "Vitamin D3", amount: "0,0025", unit: "mg")], nextLine: 1,
            doses: [MacroDoseDraft(id: contractID(65).uuidString, time: "morning", count: 2, days: MacroDoseDays(kind: "everyDay", weekdays: []))],
            paused: false, showsAll: false, mark: ",",
            origin: MacroLabelOrigin(id: "custom:\(contractID(64).uuidString)", source: "label", barcode: "02000000008882")),
        source: "label", canSave: true, units: ["softgel"], lineUnits: ["mg"], times: [MacroChoice(id: "morning", label: "Morning")], shownLines: 1,
        lineNotes: [], servingReads: true,
        doses: [
            MacroDoseRow(
                id: contractID(65).uuidString, time: "Morning", serving: MacroServing(count: 2, unit: "softgels"), days: "Every day", canLess: true,
                canMore: true)
        ], usesTrainingDays: false, counted: [])

    static let contractEach = MacroLabelContract(
        picture: MacroLabelPicture(
            kind: "supplement", barcode: "2000000008882",
            turns: [
                MacroLabelTurn(turned: 0, width: 2000, height: 1500, lines: []),
                MacroLabelTurn(turned: 90, width: 1500, height: 2000, lines: [MacroScanContract.contractLine]),
            ], mark: ","), turn: MacroLabelOpened(turn: 90),
        food: MacroLabelOpened(
            review: MacroLabelReview(
                draft: contractDraft, per: MacroReadServing(label: "2/3 cup"),
                notes: [
                    MacroLabelNote(kind: "unread", values: ["fat"]), MacroLabelNote(kind: "estimated", values: []),
                    MacroLabelNote(kind: "dontAddUp", values: []), MacroLabelNote(kind: "partOverTotal", values: []),
                    MacroLabelNote(kind: "check", values: []),
                ], refused: ["fat"], canSave: false)), bottle: MacroLabelOpened(supplement: contractBottle),
        check: MacroLabelCheck(draft: contractDraft, mark: "."),
        save: MacroLabelSave(action: contractID(66).uuidString, draft: contractDraft),
        saved: MacroLabelSaved(
            receipt: MacroReceipt(kind: "saved", foods: 0, kcal: 0, toNow: false, repeated: false, status: .contractOnboarded),
            food: "custom:\(contractID(63).uuidString)", refused: []),
        refused: MacroLabelSaved(
            receipt: MacroReceipt(
                kind: "notSaved", name: "Oats", foods: 1, kcal: 0, toNow: false, canRetry: false, repeated: false, status: .contractOnboarded),
            refused: ["fat"]))
}
