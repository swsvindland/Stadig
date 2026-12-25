import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// The composer's calls: what the words typed come to, and logging them. How words are read is NutritionEngine's (`AddFoodText`), what
// they come to FoodLogging's (`ComposerReading`, `ComposerSubmission`, `ComposerTiles`) and finding them `FoodSearch`'s; here are the
// day they're for, and what's written.

extension MacroApp {
    // MARK: - Calls

    /// What's typed in a composer (a `MacroComposerRequest`), as `BridgeJSON` of a `MacroComposerScreen`. Kotlin asks twice for each key:
    /// at once without `search`, which touches no catalog, and a moment after the last with it.
    public func composerJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroComposerRequest = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        let (records, analysed) = try analysed(at: moment)

        let text = request.submitted.map { ComposerSubmission.left(in: request.text, submitted: $0, keeping: request.keeping ?? "") } ?? request.text
        search.follow(records.foodLog.eaten, now: moment.now)
        let reading = reading(TypedText(text), searching: request.search, moment)

        var offered: ComposerTiles?
        if day == moment.today, text.allSatisfy(\.isWhitespace) {
            offered = ComposerTiles(
                today: records.entries(on: day), entries: records.foodLog.eaten, logAgain: ranking(records, moment).logAgain, now: moment.now,
                calendar: moment.calendar)
        }
        return BridgeJSON.string(
            MacroComposerScreen(
                text: text, searching: !reading.unanswered.isEmpty, hasCatalog: search.hasCatalog,
                matches: reading.matches.map { match in
                    MacroMatch(id: matchOffers.offer(MatchOffer(text: text, reading: reading, match: match), as: UUID().uuidString), match)
                },
                earlier: reading.earlier.map { MacroComposerPart($0, text: reading.parts[$0.id].text) },
                tiles: offered?.foods.map { MacroTile(id: tileOffers.offer($0.template, as: MacroTile.id($0.template)), $0.template) } ?? [],
                goesWith: offered?.goesWith,
                header: MacroTypingHeader(
                    TypingSummary(
                        targets: records.targets(on: day, analysed.analysis, moment), counted: records.intake(on: day, moment).counted,
                        adding: reading.adding)),
                foods: reading.earlier.count { $0.entry != nil } + (reading.matches.first.map(TypedFoods.logs) == true ? 1 : 0)))
    }

    /// Logs from a composer (a `MacroComposerLog`), in one write with one Undo, and says what stays in the field, as `BridgeJSON` of a
    /// `MacroComposerLogged`. Words that haven't been searched for are first, or a food that's there would be taken for one that isn't.
    public func composerLogJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroComposerLog = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        // A meal's foods go in a second apart, so that they keep the order they were typed in.
        let start = LogTime.date(picked: nil, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
        func log(_ foods: [FoodEntry]) throws(MacroCoreError) -> MacroReceipt {
            try self.log(ComposerSubmission.timed(foods, from: start, calendar: moment.calendar), as: .foods, moment)
        }
        let answer = try once(request.action, moment) { records throws(MacroCoreError) in
            if let tile = request.tile {
                guard let food = tileOffers[tile] else { return MacroComposerLogged(receipt: tooLate(moment), keeping: request.text) }
                return MacroComposerLogged(receipt: try log([LogAgain.copy(food, to: start)]), keeping: request.text)
            }
            search.follow(records.foodLog.eaten, now: moment.now)
            let typed: TypedFoods
            if let pick = request.pick {
                guard let offer = matchOffers[pick] else { return MacroComposerLogged(receipt: tooLate(moment), keeping: request.text) }
                guard offer.text == request.text else { throw .invalidRequest("The match '\(pick)' was offered for other words") }
                typed = picked(offer, moment)
            } else {
                typed = submitted(TypedText(request.text), moment)
            }
            return typed.logged(typed.entries.isEmpty ? nothing(moment) : try log(typed.entries), from: request.text)
        }
        return BridgeJSON.string(answer)
    }

    /// Lets go of what search holds only to be quick, as the app leaves the screen or the phone runs short: the next key has it found
    /// again.
    public func releaseMemory() { search.releaseMemory() }

    // MARK: - What's read, and what a tap logs

    private func reading(_ typed: TypedText, searching: Bool, _ moment: Moment) -> ComposerReading {
        let answers = search.answers(to: typed.read, searching: searching)
        guard let rest = typed.rest else { return ComposerReading(typed.read, answers: answers, personal: search.personal, date: moment.now) }
        // With a comma after them the foods read are all before the one being typed, which is somewhere in the rest.
        var reading = ComposerReading(typed.read + ", ", answers: answers, personal: search.personal, date: moment.now)
        reading.matches = [.unmatched(rest, date: moment.now)]
        return reading
    }

    /// What Return logs.
    private func submitted(_ typed: TypedText, _ moment: Moment) -> TypedFoods {
        let answers = search.answers(to: typed.read, searching: true)
        let made = ComposerSubmission(typed.read, answers: answers, personal: search.personal, date: moment.now)
        return TypedFoods(entries: made.entries, unmatched: made.unmatched + (typed.rest.map { [$0] } ?? []), unfinished: made.keeping)
    }

    /// What a tap on a match logs: the foods before it as they were shown with it, and that one. Those that had no answer yet, which were
    /// shown as words being looked for, are searched for now.
    private func picked(_ offer: MatchOffer, _ moment: Moment) -> TypedFoods {
        var earlier = offer.reading.earlier
        let unknown = earlier.indices.filter { earlier[$0].entry == nil && earlier[$0].unmatched == nil }
        if !unknown.isEmpty {
            let words = unknown.map { offer.reading.parts[earlier[$0].id].text }.joined(separator: ", ")
            let found = reading(TypedText(read: words + ", "), searching: true, moment).earlier
            for (place, food) in zip(unknown, found) { earlier[place] = food }
        }
        var typed = TypedFoods(entries: earlier.compactMap(\.entry), unmatched: earlier.compactMap(\.unmatched), unfinished: "")
        switch offer.match.kind {
        case .food, .quickAdd: typed.entries.append(offer.match.entry)
        case .unmatched(let words): typed.unmatched.append(words)
        }
        return typed
    }
}

/// What's typed, as one call takes it. The foods in the first `most` letters of it are read and searched for, and what comes after them
/// is answered as words nothing was found for: it stays in the field, where the next Return takes the foods at its front. The store has
/// one thread, and a page of notes pasted into the field would hold everything else up while each food in it was looked for.
struct TypedText: Equatable {
    static let most = 500

    var read: String
    var rest: String?
}

extension TypedText {
    init(_ text: String) {
        self.init(read: text)
        guard text.count > Self.most else { return }
        var room = Self.most
        let parts = AddFoodText.parse(text).map(\.text)
        let fitting = parts.prefix {
            room -= $0.count + 2
            return room >= 0
        }
        let beyond = parts.dropFirst(fitting.count).joined(separator: ", ")
        guard !beyond.isEmpty else { return }
        read = fitting.joined(separator: ", ")
        rest = beyond
    }
}

/// What a tap takes of the words typed, and what it leaves.
struct TypedFoods {
    /// The foods and quick adds, in the order typed.
    var entries: [FoodEntry]
    /// The words nothing was found for, as typed.
    var unmatched: [String]
    /// What Return leaves as a food still being typed; a tap on a match leaves none.
    var unfinished: String

    /// What was logged, as `receipt` has it. With nothing logged the field stays as it is: what the store refused was typed all the same.
    func logged(_ receipt: MacroReceipt, from text: String) -> MacroComposerLogged {
        let find = unmatched.isEmpty ? nil : unmatched.joined(separator: ", ")
        guard receipt.wrote else { return MacroComposerLogged(receipt: receipt, keeping: text, find: entries.isEmpty ? find : nil) }
        // The words nothing was found for are left in it while there's no logger to open with them.
        return MacroComposerLogged(receipt: receipt, keeping: [find ?? "", unfinished].filter { !$0.isEmpty }.joined(separator: ", "), find: find)
    }

    /// Whether a match is something to log, and not words nothing was found for.
    static func logs(_ match: ComposerReading.Candidate) -> Bool { match.kind == .food || match.kind == .quickAdd }
}

/// A match as it was offered: for which words, and what its row and the ones before it said.
struct MatchOffer {
    var text: String
    var reading: ComposerReading
    var match: ComposerReading.Candidate
}

/// What this app has offered to log with one tap, each as it was: a tap logs what was said, though the log or the search has come to say
/// something else since. On iOS the button holds the food itself.
struct Offers<Offered> {
    /// How many are kept. An older one is gone, and a tap on it is told so.
    let kept: Int

    private var offered: [(id: String, what: Offered)] = []

    init(kept: Int) { self.kept = kept }

    /// Offers something, and gives the id a tap on it sends back. Offered again it's new again.
    mutating func offer(_ what: Offered, as id: String) -> String {
        offered.removeAll { $0.id == id }
        offered.append((id, what))
        if offered.count > kept { offered.removeFirst() }
        return id
    }

    /// Nil for one that was never offered, or too long ago to know.
    subscript(id: String) -> Offered? { offered.first { $0.id == id }?.what }
}

// MARK: - As Kotlin receives them

extension MacroMatch {
    init(id: String, _ match: ComposerReading.Candidate) {
        let kcal = Int(whole: match.entry.nutrients.kcal)
        let protein = Int(whole: match.entry.nutrients.protein)
        switch match.kind {
        case .food:
            let name = FoodLabel.spoken(match.entry.name)
            self.init(
                id: id, kind: "food", name: name.short, rest: name.rest, fullName: match.entry.name, amount: match.entry.amountLabel, kcal: kcal,
                protein: protein, marker: FoodMarker.of(match.entry.name))
        case .quickAdd:
            self.init(id: id, kind: "quickAdd", name: match.entry.name, fullName: match.entry.name, kcal: kcal, protein: protein)
        case .unmatched(let words): self.init(id: id, kind: "unmatched", name: words, fullName: words, kcal: kcal, protein: protein)
        }
    }
}

extension MacroComposerPart {
    init(_ part: ComposerReading.Resolved, text: String) {
        let food = part.entry.flatMap { $0.source == .quickAdd ? nil : $0 }
        self.init(
            text: text, name: food.map { FoodLabel.title($0.name) }, amount: food?.amountLabel, marker: food.map { FoodMarker.of($0.name) },
            kcal: part.entry.map { Int(whole: $0.nutrients.kcal) }, unmatched: part.unmatched != nil)
    }
}

extension MacroTile {
    /// The food's own id, and the time it was last changed: an edit makes it another.
    static func id(_ food: FoodEntry) -> String { "\(food.id.uuidString)-\(food.updatedAt.wholeMilliseconds)" }

    init(id: String, _ food: FoodEntry) {
        self.init(
            id: id, name: FoodLabel.title(food.name), spokenName: FoodLabel.short(food.name), fullName: food.name, amount: food.amountLabel,
            kcal: Int(whole: food.nutrients.kcal), marker: FoodMarker.of(food.name))
    }
}

extension MacroTypingHeader {
    init(_ line: TypingSummary) {
        self.init(
            reading: line.reading.rawValue, now: line.now, after: line.after, fraction: line.fraction, protein: line.protein, carbs: line.carbs,
            fat: line.fat)
    }
}
