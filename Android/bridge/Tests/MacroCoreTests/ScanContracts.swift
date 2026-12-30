import Foundation

@testable import MacroCore

// The big catalogs and what a barcode is, for `MacroContractTests`' golden files.

/// Where the catalogs are and what came of it: `macro-catalogs.json`, and Kotlin's fixture too.
struct MacroCatalogsContract: Codable, Equatable {
    var open: MacroCatalogsOpen
    var opened: MacroCatalogsOpened

    static let contractBoth = MacroCatalogsContract(
        open: MacroCatalogsOpen(foods: "/data/packs/foods/off.db", supplements: "/data/packs/labels/supplements.db", region: "us"),
        opened: MacroCatalogsOpened(foods: true, supplements: false, changed: true))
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
