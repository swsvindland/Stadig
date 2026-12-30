import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// Finding a bottle in the label database, and a new supplement as it opens with what's known of it. What a search lists is FoodLogging's
// (`SupplementMatches`). No words that were typed and no name are logged.

extension MacroApp {
    /// The person's bottles and the database's labels that have what's typed (a `MacroSupplementSearch`), as `BridgeJSON` of a
    /// `MacroSupplementMatches`.
    public func supplementMatchesJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroSupplementSearch = try Self.decode(requestJSON)
        // A keyboard that finishes words puts a space after them, which is in nobody's bottle's name.
        let text = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        // A page of it pasted in is no bottle's name, as in the logger, and the store has one thread to look for it on.
        guard text.count <= TypedText.most else {
            let isHere = supplementCatalog != nil
            return BridgeJSON.string(MacroSupplementMatches(isHere: isHere, noMatches: isHere, matches: []))
        }
        var stack = try records(at: moment).supplements
        let failures = supplementCatalog?.failures
        let found = SupplementMatches.list(text, stack: stack.map(\.facts), labels: supplementCatalog, locale: Self.plain)
        var (theirs, labels): ([MacroSupplementMatch], [MacroSupplementMatch]) = ([], [])
        for facts in found {
            if let place = stack.firstIndex(where: { $0.facts == facts }) {
                theirs.append(MacroSupplementMatch(facts, stack: stack.remove(at: place).id))
                continue
            }
            // One that's in the stack opens itself, by whatever name it was found, so its row has the name and the amounts it has there. Two
            // can be of one label, added on two phones, and each is a row of its own.
            let own = stack.filter { $0.facts.id == facts.id }
            stack.removeAll { $0.facts.id == facts.id }
            theirs += own.map { MacroSupplementMatch($0.facts, stack: $0.id) }
            if own.isEmpty { labels.append(MacroSupplementMatch(facts, stack: nil)) }
        }
        let isHere = supplementCatalog != nil && supplementCatalog?.failures == failures
        let matches = theirs + labels
        let noMatches = isHere && matches.isEmpty && SupplementCatalog.canSearch(text)
        return BridgeJSON.string(MacroSupplementMatches(isHere: isHere, noMatches: noMatches, matches: matches))
    }

    /// The editor on one that isn't in the stack yet: a label of the database's, one that's typed in with what's known of it, or a blank one.
    /// Nil for a label that isn't there any more.
    func newSupplement(_ start: MacroSupplementStart?, mark: Character, _ moment: Moment) throws(MacroCoreError) -> MacroSupplementEditor? {
        let id = UUID()
        guard let label = start?.label else {
            var facts = SupplementDraft.new(id: id, now: moment.now).supplement.facts
            facts.name = start?.name ?? ""
            facts.barcode = start?.barcode.flatMap { Barcode.keys(for: $0).first }
            return try editor(on: facts, id: id, mark: mark, moment)
        }
        guard start?.barcode == nil, start?.name == nil else { throw .invalidRequest("A label has its own name and barcode") }
        if let own = try records(at: moment).supplements.first(where: { $0.facts.id == label }) {
            return try editor(on: own, mark: mark, moment)
        }
        let failures = supplementCatalog?.failures
        guard let facts = supplementCatalog?.supplement(id: label) else {
            // That it isn't there is for nobody to say who couldn't look, as when the list went between the row and the tap on it.
            guard let failures, supplementCatalog?.failures == failures else { throw .storage("A supplement's label couldn't be read") }
            return nil
        }
        return try editor(on: facts, id: id, mark: mark, moment)
    }
}

extension MacroSupplementMatch {
    init(_ facts: SupplementFacts, stack: UUID?) {
        self.init(
            stack: stack?.uuidString, label: stack == nil ? facts.id : nil, name: facts.name, brand: facts.brand,
            serving: MacroServing(facts.servingCount, of: facts.unit),
            highlights: SupplementMatches.highlights(facts).map { MacroNutrientAmount($0.value, of: $0.info) })
    }
}
