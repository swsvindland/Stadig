import Foundation
import SystemCore

/// The NIH Dietary Supplement Label Database, offline: US supplement labels by barcode and by name,
/// with their Supplement Facts. Built by `Scripts/build-catalogs.py` into `supplements.db`,
/// which the app bundles when it's there. Read-only and thread-safe.
public final class SupplementCatalog: Sendable {
    public let version: String
    public let attribution: String
    /// The addresses in the attribution, to open.
    public let links: [CatalogLink]
    /// Labels in the file.
    public let count: Int
    let pool: ConnectionPool

    /// Reads that failed since the catalog opened, as `FoodCatalog.failures`.
    public var failures: Int { pool.failures.load(ordering: .relaxed) }

    private static let columns = "id, name, brand, barcode, serving, data"

    public init(url: URL) throws {
        pool = try ConnectionPool(url: url)
        var meta: [String: String] = [:]
        var count = 0
        try pool.with { connection in
            try connection.query("SELECT key, value FROM catalog_meta") { row in
                if let key = row.string(0), let value = row.string(1) { meta[key] = value }
            }
            try connection.query("SELECT count(*) FROM supplements") { row in count = Int(row.int(0)) }
        }
        guard let version = meta["version"] else { throw SQLiteError(code: 0, message: "\(url.lastPathComponent) has no catalog version") }
        self.version = version
        attribution = meta["attribution"] ?? ""
        links = CatalogNotice.links(in: attribution)
        self.count = count
    }

    /// `supplements.db` from the app bundle, when it ships one.
    public static func standard() -> SupplementCatalog? {
        Bundle.main.url(forResource: "supplements", withExtension: "db").flatMap(open)
    }

    /// The labels in a file, or nil (logged) when it isn't a catalog of them.
    public static func open(_ url: URL) -> SupplementCatalog? {
        do {
            return try SupplementCatalog(url: url)
        } catch {
            catalogLog.error("\(url.lastPathComponent, privacy: .public) didn't open: \(SQLiteError.logged(error), privacy: .public)")
            return nil
        }
    }

    /// Closes the spare connections and frees the page cache of the one that's kept, as `FoodCatalog.releaseMemory` does.
    public func releaseMemory() { pool.trim() }

    /// A label by any barcode form (UPC-A, EAN-13, UPC-E…).
    public func supplement(barcode: String, symbology: Barcode.Symbology? = nil) -> SupplementFacts? {
        for key in Barcode.keys(for: barcode, symbology: symbology) {
            if let found = first("SELECT \(Self.columns) FROM supplements WHERE barcode = ? LIMIT 1", [.integer(Int64(key) ?? -1)]) {
                return found
            }
        }
        return nil
    }

    /// A label by id: "dsld:12345".
    public func supplement(id: String) -> SupplementFacts? {
        guard id.hasPrefix("dsld:"), let number = Int64(id.dropFirst(5)) else { return nil }
        return first("SELECT \(Self.columns) FROM supplements WHERE id = ? LIMIT 1", [.integer(number)])
    }

    /// Whether there's enough in `query` to look for: two letters or digits. Of less, that nothing was found says nothing.
    public static func canSearch(_ query: String) -> Bool { words(query).joined().count >= 2 }

    private static func words(_ query: String) -> [String] {
        query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Labels whose name and brand hold every word typed (the last as a prefix), the ones on the
    /// market first, then the best full-text matches. Every match is ranked: rows are in DSLD id
    /// order, so a cap on matches would keep the oldest labels, and the most a two-letter prefix
    /// matches ("mg", about 24,000) ranks in tens of milliseconds.
    public func search(_ query: String, limit: Int = 30) -> [SupplementFacts] {
        guard Self.canSearch(query) else { return [] }
        let words = Self.words(query)
        let expression = words.enumerated().map { i, word in i == words.count - 1 ? "\"\(word)\"*" : "\"\(word)\"" }.joined(separator: " ")
        var found: [SupplementFacts] = []
        pool.read { connection in
            try connection.query(
                """
                SELECT \(Self.columns) FROM (
                  SELECT rowid, bm25(supplement_search, 3.0, 1.0) AS score FROM supplement_search WHERE supplement_search MATCH ?
                ) AS hit JOIN supplements ON supplements.id = hit.rowid
                ORDER BY supplements.market DESC, hit.score LIMIT ?
                """, [.text(expression), .integer(Int64(limit))]
            ) { row in
                if let facts = Self.facts(row) { found.append(facts) }
            }
        }
        return found
    }

    private func first(_ sql: String, _ parameters: [SQLValue]) -> SupplementFacts? {
        var found: SupplementFacts?
        pool.read { connection in
            try connection.query(sql, parameters) { row in found = found ?? Self.facts(row) }
        }
        return found
    }

    private static func facts(_ row: SQLRow) -> SupplementFacts? {
        guard let name = row.string(1) else { return nil }
        let serving = SupplementServing.parse(row.string(4) ?? "") ?? (1, "serving")
        let lines = row.string(5).flatMap { JSONValue.parse($0)?.array } ?? []
        let ingredients = lines.compactMap { line -> SupplementIngredient? in
            guard let parts = line.array, parts.count >= 3, let name = parts[0].string else { return nil }
            return SupplementIngredient(name: name, amount: parts[1].number, unit: parts[2].string ?? "")
        }
        let brand = row.string(2)
        // Only the lines Stadig Macro tracks: a label's herbs and blends add nothing it counts.
        return SupplementFacts(
            id: "dsld:\(row.int(0))", name: name, brand: brand?.isEmpty == false ? brand : nil,
            barcode: row.isNull(3) ? nil : barcodeKey(String(row.int(3))), servingCount: serving.count,
            unit: serving.unit, ingredients: ingredients.filter(\.isTracked), source: .dsld)
    }
}
