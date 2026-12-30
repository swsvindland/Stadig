import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// What a barcode is. Who it's asked of and in what order is FoodLogging's (`BarcodeLookup`); here is what's said when nobody knows it, which on
// an iPhone, where the catalogs come with the app, is always that it's new.

extension MacroApp {
    /// What a typed barcode is (a `MacroBarcodeAsk`), as `BridgeJSON` of a `MacroBarcodeAnswer`. Nothing is saved or kept.
    public func barcodeJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroBarcodeAsk = try Self.decode(requestJSON)
        guard let kind = PackageScan.Kind(rawValue: request.kind) else { throw .invalidRequest("A package is a food's or a supplement's") }
        let records = try records(at: moment)
        return BridgeJSON.string(barcode(Barcode.digits(in: request.typed), symbology: nil, for: kind, records, moment))
    }

    /// What `digits` are the barcode of. Only a number that a product can have is looked for, and "unknown" only when all that could know it
    /// were asked: the person is about to photograph its label, or to look for what they mistyped.
    func barcode(
        _ digits: String, symbology: Barcode.Symbology?, for kind: PackageScan.Kind, _ records: MacroRecords, _ moment: Moment
    ) -> MacroBarcodeAnswer {
        guard !Barcode.keys(for: digits, symbology: symbology).isEmpty else { return MacroBarcodeAnswer(.notABarcode, digits) }
        let failed = (foods: catalog.failures, labels: supplementCatalog?.failures)
        let lookup = BarcodeLookup(own: records.own, stack: records.supplements, foods: catalog, labels: supplementCatalog)
        switch lookup.meaning(digits, symbology: symbology, for: kind) {
        case .food(let food):
            search.follow(records.foodLog.eaten, own: records.own, now: moment.now)
            return MacroBarcodeAnswer(
                .food, digits,
                food: MacroScannedFood(
                    id: food.id, brand: food.brandToShow, loggedBefore: search.personal.contains { $0.food.id == food.id }))
        case .supplement(let supplement): return MacroBarcodeAnswer(.supplement, digits, supplement: MacroScannedSupplement(supplement))
        case .label(let facts): return MacroBarcodeAnswer(.supplement, digits, supplement: MacroScannedSupplement(facts))
        case .unknown:
            var missing: [MacroCatalogName] = []
            if kind == .food, !catalog.hasPackagedFoods || catalog.failures != failed.foods { missing.append(.foods) }
            if supplementCatalog == nil || supplementCatalog?.failures != failed.labels { missing.append(.supplements) }
            return MacroBarcodeAnswer(missing.isEmpty ? .unknown : .notHereYet, digits, missing: missing)
        }
    }
}

extension MacroBarcodeAnswer {
    init(
        _ meaning: MacroBarcodeMeaning, _ digits: String, food: MacroScannedFood? = nil, supplement: MacroScannedSupplement? = nil,
        missing: [MacroCatalogName] = []
    ) {
        self.init(meaning: meaning.rawValue, digits: digits, food: food, supplement: supplement, missing: missing.map(\.rawValue))
    }
}

extension MacroScannedSupplement {
    /// One of the person's. What's taken of it is what `DoseMarks.extra` logs, which of a paused one is nothing (`takeExtraJSON`).
    init(_ supplement: Supplement) {
        let item = MacroStackItem(supplement)
        self.init(
            stack: item.id, name: item.name, brand: item.brand, form: item.form, schedule: item.schedule, paused: item.paused,
            take: supplement.paused
                ? nil : MacroServing(supplement.doses.first?.count ?? supplement.facts.servingCount, of: supplement.facts.unit))
    }

    init(_ label: SupplementFacts) {
        self.init(label: label.id, name: label.name, brand: label.brand, form: label.form.rawValue, schedule: [], paused: false)
    }
}
