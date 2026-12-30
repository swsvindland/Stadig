import BridgeSupport
import FoodDatabase
import Foundation
import SystemCore

// The two big catalogs, which come with the app on an iPhone and after it on Android: opened as Kotlin says where they are, at launch or
// while the app is in use.

/// A list of packaged foods: which it is, and where. Its file can be moved, or another list's be put in its place, so the path says neither.
struct FoodsList: Equatable {
    let path: String
    let version: String
    let count: Int

    /// The packaged foods that `catalog` has, which were opened at `path`. Nil when it has none.
    init?(_ catalog: FoodCatalog, at path: String) {
        // They come after USDA's.
        guard catalog.hasPackagedFoods, let source = catalog.sources.last else { return nil }
        (self.path, version, count) = (path, source.version, source.foods)
    }

    func isSame(as other: FoodsList) -> Bool { version == other.version && count == other.count }
}

/// The files that `MacroApp`'s catalogs are open on.
struct OpenCatalogs {
    /// USDA's, which the app came with. Empty when there's none.
    let usda: String
    private(set) var foods: String?
    /// The packaged foods that were opened first, the only ones this process opens (see `openFoods`), where they were last.
    private(set) var firstFoods: FoodsList?
    /// The other list that was last found in the first one's place, so that the log has it once.
    private var refused: FoodsList?
    var supplements: String?
    /// As `FoodCatalog` has it.
    var region: String

    /// Which file of packaged foods to open when one is said to be at `path`: the first list's, for as long as that's there.
    func foods(at path: String?) -> String? {
        path == nil ? nil : Self.there(firstFoods?.path) ?? Self.there(path)
    }

    /// `path` while there's a file at it. What's open on one that has left goes on reading, and can't open the further connections that a
    /// search takes: it would find nothing, and say so.
    static func there(_ path: String?) -> String? { path.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil } }

    /// Whether `list` can be opened: it's the first there is, or that one again. Another waits for the next process.
    mutating func takes(_ list: FoodsList) -> Bool {
        guard let first = firstFoods, !first.isSame(as: list) else { return true }
        if refused?.isSame(as: list) != true {
            MacroApp.catalogsLog.notice(
                "Packaged foods \(list.version, privacy: .public) open with the next start: \(first.version, privacy: .public) were open in this one")
        }
        refused = list
        return false
    }

    mutating func hasOpened(_ list: FoodsList?) {
        foods = list?.path
        firstFoods = list ?? firstFoods
    }

    /// The region to rank foods for: the phone's, or where it says none the one iOS takes then.
    static func region(_ phones: String) -> String { phones.isEmpty ? "us" : phones.lowercased() }
}

extension MacroApp {
    static let catalogsLog = StadigLogger(subsystem: "dev.svindland.stadig.macro", category: "catalogs")

    /// Opens the packaged foods and the supplements' labels where they are now (a `MacroCatalogsOpen`), and lets go of one that isn't given
    /// any more or whose file has left, as `BridgeJSON` of a `MacroCatalogsOpened`. One that can't be opened is left out, and the app works
    /// without it. What is open already, and for the same region, stays as it is; one that couldn't be opened before is tried again.
    ///
    /// What was offered on a page stays good: an offer holds the food itself. And a food keeps its numbers for as long as the process lasts:
    /// a second list of packaged foods isn't opened in it. An app update is what brings one, and it ends the process.
    public func openCatalogsJSON(requestJSON: String) throws(MacroCoreError) -> String {
        let request: MacroCatalogsOpen = try Self.decode(requestJSON)
        let foods = openFoods(request.foods, for: OpenCatalogs.region(request.region))
        let labels = openLabels(request.supplements)
        return BridgeJSON.string(
            MacroCatalogsOpened(
                foods: openCatalogs.foods != nil, foodsNextTime: foods.wait, supplements: openCatalogs.supplements != nil,
                changed: foods.changed || labels))
    }

    /// Whether the foods are others than before, or in another place, and whether those at `path` wait for the next process. A second list of
    /// them would have other numbers for a food than an amount sheet that's open has shown, and Save would log those: the first stays while
    /// its file is there, it's opened anew where that has moved to, and in place of another there are none. The labels have no such rule: a
    /// draft holds all of its own.
    private func openFoods(_ path: String?, for region: String) -> (changed: Bool, wait: Bool) {
        let path = openCatalogs.foods(at: path)
        guard path != openCatalogs.foods || region != openCatalogs.region else { return (false, false) }
        var opened = Self.foods(usda: openCatalogs.usda, packaged: path, region: region)
        var list = path.flatMap { FoodsList(opened, at: $0) }
        var waits = false
        if let other = list, !openCatalogs.takes(other) {
            opened = Self.foods(usda: openCatalogs.usda, packaged: nil, region: region)
            list = nil
            waits = true
        }
        // As before, there's none to open.
        guard list?.path != openCatalogs.foods || region != openCatalogs.region else { return (false, waits) }
        openCatalogs.hasOpened(list)
        openCatalogs.region = region
        catalog = opened
        search = search.over(opened)
        fixes.lookAgain()
        return (true, waits)
    }

    /// Whether the labels are others than before.
    private func openLabels(_ path: String?) -> Bool {
        let path = OpenCatalogs.there(path)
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
