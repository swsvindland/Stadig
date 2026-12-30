import BridgeSupport
import FoodDatabase
import Foundation

// The two big catalogs, which come with the app on an iPhone and after it on Android: opened as Kotlin says where they are, at launch or
// while the app is in use.

/// The files that `MacroApp`'s catalogs are open on.
struct OpenCatalogs {
    /// USDA's, which the app came with. Empty when there's none.
    let usda: String
    var foods: String?
    var supplements: String?
    /// As `FoodCatalog` has it.
    var region: String

    /// The region to rank foods for: the phone's, or where it says none the one iOS takes then.
    static func region(_ phones: String) -> String { phones.isEmpty ? "us" : phones.lowercased() }
}

extension MacroApp {
    /// Opens the packaged foods and the supplements' labels where they are now (a `MacroCatalogsOpen`), and lets go of one that isn't given
    /// any more, as `BridgeJSON` of a `MacroCatalogsOpened`. One that can't be opened is left out, and the app works without it. What is
    /// open already, and for the same region, stays as it is; one that couldn't be opened before is tried again.
    ///
    /// What was offered on a page stays good: an offer holds the food itself.
    public func openCatalogsJSON(requestJSON: String) throws(MacroCoreError) -> String {
        let request: MacroCatalogsOpen = try Self.decode(requestJSON)
        let foods = openFoods(request.foods, for: OpenCatalogs.region(request.region))
        let labels = openLabels(request.supplements)
        return BridgeJSON.string(
            MacroCatalogsOpened(foods: openCatalogs.foods != nil, supplements: openCatalogs.supplements != nil, changed: foods || labels))
    }

    /// Whether the foods are others than before.
    private func openFoods(_ path: String?, for region: String) -> Bool {
        guard path != openCatalogs.foods || region != openCatalogs.region else { return false }
        let opened = Self.foods(usda: openCatalogs.usda, packaged: path, region: region)
        let here = opened.hasPackagedFoods ? path : nil
        // As before, there's no such file.
        guard here != openCatalogs.foods || region != openCatalogs.region else { return false }
        openCatalogs.foods = here
        openCatalogs.region = region
        catalog = opened
        search = search.over(opened)
        fixes.lookAgain()
        return true
    }

    /// Whether the labels are others than before.
    private func openLabels(_ path: String?) -> Bool {
        guard path != openCatalogs.supplements else { return false }
        let opened = path.flatMap { SupplementCatalog.open(URL(fileURLWithPath: $0)) }
        let here = opened == nil ? nil : path
        guard here != openCatalogs.supplements else { return false }
        openCatalogs.supplements = here
        supplementCatalog = opened
        return true
    }

    /// USDA's foods and, when their file is given and can be opened, the packaged ones.
    static func foods(usda: String, packaged: String?, region: String) -> FoodCatalog {
        FoodCatalog(
            usda: usda.isEmpty ? nil : URL(fileURLWithPath: usda), off: packaged.map { URL(fileURLWithPath: $0) }, region: region)
    }
}
