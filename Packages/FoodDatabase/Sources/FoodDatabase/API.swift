import Foundation
import Synchronization
import SystemCore

/// The offline catalogs, read-only: USDA's generic foods and, when the app ships it, Open Food
/// Facts' packaged foods. Each file is opened in place (no copy) and one that fails to open leaves
/// the other working. Thread-safe; search is synchronous and fast, so call it off the main actor.
public final class FoodCatalog: Sendable {
    /// The open catalogs, generic foods first.
    let catalogs: [Catalog]
    /// The phone's region as a catalog names a market ("us"), if it has one.
    let region: String?
    /// A word in fewer foods than `rare` is also searched as a word a typo away in ten times as
    /// many; a longer one in fewer than `uncommon` too, when that word is in 75 times as many.
    /// Labels misspell in proportion, so both grow with the catalogs: one food in 4,800 and one in 480.
    let rare: Double
    let uncommon: Double
    /// What a typed word probably meant, remembered for the launch since each keystroke asks again.
    let spellings = Mutex<[String: Spelling]>([:])
    /// Whether words name a brand, by their full-text expression, remembered for the launch.
    let brandish = Mutex<[String: Bool]>([:])
    /// How labels write two words they also write as one, by the two words; nil where few labels
    /// have the one word. Remembered for the launch.
    let compounds = Mutex<[String: Compound?]>([:])
    /// The chains and brands the generic catalog names, read on the first search that may name one.
    let chainNames = Mutex<[[String]]?>(nil)
    /// The last few searches of the catalogs and what they found, the newest first. Each
    /// keystroke of "grilled chicken and brown ri" searches "grilled chicken" again, and going
    /// back a letter searches what was just searched.
    let recent = Mutex<[RecentSearch]>([])
    /// The plain food each everyday kind of a food names, nil where none does: what follows
    /// the first result of a one-word search (see `Variety`). Remembered for the launch, so a
    /// kind's own search runs once however often "milk" is typed.
    let kindFoods = Mutex<[String: Ranked?]>([:])
    /// The kinds being looked up ahead of their word, by the first of them (see `warmKinds`).
    let warming = Mutex<Set<String>>([])

    /// Opens the catalogs at these URLs. `region` is the phone's ISO region ("us"), which ranks
    /// packaged foods sold here above those sold only elsewhere.
    public init(usda: URL?, off: URL?, region: String = Locale.current.region?.identifier.lowercased() ?? "us") {
        let here = region.lowercased()
        self.region = here.count == 2 && here.unicodeScalars.allSatisfy({ $0.value >= 0x61 && $0.value <= 0x7A }) ? here : nil
        var catalogs: [Catalog] = []
        if let usda, let catalog = Self.open(usda, kind: .generic, region: self.region) { catalogs.append(catalog) }
        if let off, let catalog = Self.open(off, kind: .branded, region: self.region) { catalogs.append(catalog) }
        self.catalogs = catalogs
        let foods = Double(catalogs.reduce(0) { $0 + $1.foods })
        rare = foods / 4800
        uncommon = foods / 480
    }

    /// A catalog file, or nil (logged) when it isn't one: the other catalog still works without it.
    private static func open(_ url: URL, kind: Catalog.Kind, region: String?) -> Catalog? {
        do {
            return try Catalog(url: url, kind: kind, region: region)
        } catch {
            catalogLog.error("\(url.lastPathComponent, privacy: .public) didn't open: \(SQLiteError.logged(error), privacy: .public)")
            return nil
        }
    }

    /// The USDA catalog bundled with this package.
    static var bundledUSDA: URL? { Bundle.module.url(forResource: "usda", withExtension: "db") }

    /// USDA from this package, plus `off.db` from the app bundle when it ships one.
    ///
    /// Never call this from an Android app: `Bundle.module` stops the process there, since its accessor
    /// wants a `<Package>_<Target>.bundle` beside the app and an APK has none. Android opens
    /// `FoodCatalog(usda:off:region:)` on files it ships as assets (M5); the package tests on the emulator
    /// are fine, because the runner stages the bundles.
    public static func standard(region: String = Locale.current.region?.identifier.lowercased() ?? "us") -> FoodCatalog {
        FoodCatalog(
            usda: bundledUSDA,
            off: Bundle.main.url(forResource: "off", withExtension: "db"), region: region)
    }

    /// Each open catalog's provenance and licence, for the attribution screen.
    public var sources: [CatalogInfo] {
        catalogs.map { catalog in
            CatalogInfo(
                name: catalog.kind == .generic ? "USDA FoodData Central" : "Open Food Facts",
                version: catalog.version, license: catalog.license, attribution: catalog.attribution, links: catalog.links,
                source: catalog.source, foods: catalog.foods)
        }
    }

    /// Whether packaged foods (Open Food Facts) are available.
    public var hasPackagedFoods: Bool { catalogs.contains { $0.kind == .branded } }

    /// Ranked results for what the person typed, with their own foods first where they match. Waits
    /// for a last word's second letter, and a number alone isn't a search.
    public func search(_ query: String, personal: [PersonalFood] = [], limit: Int = 50) -> [FoodMatch] {
        guard limit > 0 else { return [] }
        let known = Self.known(personal)
        // What's typed in place of words is read as the words first (see `Shorthand`).
        let asked = Shorthand.spelledOut(Self.bounded(query))
        let found = searchCatalog(asked, known: known)
        // The foods the word being typed will go on to are looked up ahead of it, so "milk"
        // has its kinds when its last letter is typed.
        if found.brand.isEmpty { warmKinds(kindsAhead(of: asked)) }
        // The person's own foods come first, ranked like the catalog below them, so rows already on
        // screen don't move when the catalog answers. A typo the catalog corrected finds them too.
        let typed = found.typed ?? found.text
        let matcher = QueryMatcher(typed, fixes: found.readings, doubted: found.doubted, respelt: found.respelt)
        let own = rankSearch(
            typed, personal.map(\.food).filter(matcher.matches), known: known,
            hints: RankHints(
                fixes: found.readings, brand: found.brand, doubted: found.doubted, respelt: found.respelt))
        var results = own.prefix(limit).map { FoodMatch(food: $0.food, score: $0.score, personal: true) }
        var listed = Set(results.map(\.food.id))
        // After the first result, the kinds of the food people log and the foods that differ
        // from it, before the ones that only differ in a note (see `Variety`). A brand's
        // search is in the order its products were found.
        let ranked = found.brand.isEmpty ? Variety.varied(found.ranked, typed: asked) { plainFoods(named: $0) } : found.ranked
        for row in ranked where results.count < limit && listed.insert(row.food.id).inserted {
            results.append(
                FoodMatch(
                    food: row.food, score: row.score, personal: known[row.food.id] != nil, away: found.elsewhere.contains(row.food.id),
                    named: row.name >= 1))
        }
        return results
    }

    /// The longest word a food may have, in letters. The longest in any catalog is a label's whole name
    /// in Japanese, 67 without a space, and a search forgives two more.
    static let longestWord = 80

    /// Whether some word of a search, as `search` reads it, is short enough to be a food's: "🍌" is "banana". A search with no word
    /// in it finds nothing.
    public static func couldFind(_ query: String) -> Bool { couldFind(query, spelledOut: Shorthand.spelledOut) }

    /// It's asked of everything typed, at every key. Spelling it out takes over ten times as long as reading the words, and makes a
    /// food's name of a word only where there was none short enough, as in an emoji.
    static func couldFind(_ query: String, spelledOut: (String) -> String) -> Bool {
        let short = { (words: String) in tokens(words).contains { length($0) <= longestWord } }
        return short(query) || short(spelledOut(query))
    }

    /// A search with each longer word cut to a letter more than a food's may have, which finds what it
    /// does whole. The time to look for one grows with the cube of its length: a line of 3,200 letters
    /// pasted without its spaces took 40 seconds.
    static func bounded(_ query: String) -> String {
        guard query.utf8.count > longestWord else { return query }
        var letters = 0
        var bounded = String.UnicodeScalarView()
        for scalar in query.unicodeScalars {
            // An accent written apart from its letter ends no word: it's taken off before the words are read.
            if !(0x300...0x36F).contains(scalar.value) { letters = isWordScalar(scalar) ? letters + 1 : 0 }
            if letters <= longestWord + 1 { bounded.append(scalar) }
        }
        return String(bounded)
    }

    /// Candidates for a food a model saw or a person described: specific to broad, ranked. The
    /// first is the best match; `score` lets a caller tell a clear winner (≥ 1.5, more than 1 ahead)
    /// from near-ties worth a second opinion. With a brand, two plain foods follow the brand's six
    /// best, so a misread brand is one tap from the plain food.
    public func candidates(name: String, brand: String?, personal: [PersonalFood] = [], limit: Int = 40) -> [FoodMatch] {
        matchCandidates(name: brand?.isEmpty == false ? name : Shorthand.spelledOut(name), brand: brand ?? "", personal: personal, limit: limit)
    }

    /// The food a name with no brand is for, as `candidates` reads it: apart from what it says
    /// comes with the food ("Whole wheat toast" for "Whole wheat toast with butter", "Cereal" for
    /// "Cereal with milk") and from what it puts in brackets, with a word for the food's form
    /// kept ("fresh Orange juice" for "Orange juice (fresh squeezed)"). Its last word names the
    /// food, which the last word of the whole name needn't.
    /// What people say for a food instead of its name is that name: "oj" is orange juice, and
    /// "roasties" are roast potatoes, not something roasted.
    public static func food(in name: String) -> String {
        // Nor from what it's said to be without: "Salad" for "Salad without dressing".
        let name = Shorthand.spelledOut(name)
        let main = seenName(named(withoutSaid(name)?.main ?? name, in: nil)).main
        let said = tokens(main)
        let whole = said.joined(separator: " ")
        return seenNames[whole] ?? shortNames[whole] ?? (said.count == 1 ? describingName(said[0]) : nil) ?? main
    }

    /// A name as it's read where the whole of it is what people say for a food instead of its
    /// name, there or anywhere: "beans on toast" are baked beans on toast.
    static func named(_ name: String, in region: String?) -> String {
        let said = tokens(name)
        return regionalName(said, in: region) ?? shortNames[said.joined(separator: " ")] ?? name
    }

    /// A food by id: "usda:171287", "off:00016000275287", and the earlier "off:" forms that leave out
    /// leading zeros ("off:0016000275287", "off:06175634").
    public func food(id: String) -> Food? {
        if id.hasPrefix("usda:") {
            return catalogs.lazy.filter { $0.kind == .generic }.compactMap { $0.food(id: id) }.first
        }
        if id.hasPrefix("off:") {
            let code = id.dropFirst(4)
            guard (1...14).contains(code.count), code.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else { return nil }
            let key = String(repeating: "0", count: 14 - code.count) + code
            return catalogs.lazy.filter { $0.kind == .branded }.compactMap { $0.food(barcode: key) }.first
        }
        return nil
    }

    /// A packaged food by any barcode form (EAN-13, EAN-8, UPC-A, UPC-E, ITF-14).
    public func food(barcode: String) -> Food? {
        food(barcode: barcode, symbology: nil)
    }

    /// A packaged food by barcode, trying first the reading the scanner's symbology makes likely.
    public func food(barcode: String, symbology: Barcode.Symbology?) -> Food? {
        for key in Barcode.keys(for: barcode, symbology: symbology) {
            for catalog in catalogs.reversed() {
                if let food = catalog.food(barcode: key) { return food }
            }
        }
        return nil
    }

    /// Frees what searches keep for the launch (rows already read, spelling guesses, spare
    /// connections and their page caches), for a memory warning or the move to the background.
    /// Searches after it are as quick as the first ones after launch.
    public func releaseMemory() {
        for catalog in catalogs { catalog.releaseMemory() }
        spellings.withLock { $0.removeAll() }
        brandish.withLock { $0.removeAll() }
        compounds.withLock { $0.removeAll() }
    }

    /// Reads that failed since the catalogs opened, each of which found nothing: more of them after a lookup than before it, and what it
    /// didn't find may be there all the same.
    public var failures: Int { catalogs.reduce(0) { $0 + $1.failures } }

    /// Warm caches and pages in the background after launch.
    public func prewarm() {
        DispatchQueue.global(qos: .utility).async { [self] in
            for query in ["ch", "chicken breast", "milk", "co"] { _ = searchCatalog(query, known: [:]) }
        }
    }

    /// The person's foods by id with how strongly each ranks; the strongest when one is listed twice.
    static func known(_ personal: [PersonalFood]) -> [String: Double] {
        var known: [String: Double] = [:]
        for item in personal { known[item.food.id] = max(known[item.food.id] ?? -.infinity, item.score) }
        return known
    }
}
