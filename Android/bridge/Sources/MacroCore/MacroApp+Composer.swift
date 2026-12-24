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
        let answers = search.answers(to: text, searching: request.search)
        let reading = ComposerReading(text, answers: answers, personal: search.personal, date: moment.now)

        var offered: ComposerTiles?
        if day == moment.today, text.allSatisfy(\.isWhitespace) {
            offered = ComposerTiles(
                today: records.entries(on: day), entries: records.foodLog.eaten, logAgain: ranking(records, moment).logAgain, now: moment.now,
                calendar: moment.calendar)
        }
        return BridgeJSON.string(
            MacroComposerScreen(
                text: text, searching: !reading.unanswered.isEmpty, matches: reading.matches.map(MacroMatch.init),
                earlier: reading.earlier.map { MacroComposerPart($0, text: reading.parts[$0.id].text) },
                tiles: offered?.foods.map { MacroTile(id: tileOffers.offer($0.template), $0.template) } ?? [], goesWith: offered?.goesWith,
                header: MacroTypingHeader(
                    targets: records.targets(on: day, analysed.analysis, moment), counted: records.intake(on: day, moment).counted,
                    adding: reading.adding),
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
                guard let food = tileOffers.food(tile) else { return MacroComposerLogged(receipt: tooLate(moment), keeping: request.text) }
                return MacroComposerLogged(receipt: try log([LogAgain.copy(food, to: start)]), keeping: request.text)
            }
            search.follow(records.foodLog.eaten, now: moment.now)
            let typed = try typed(request.text, pick: request.pick, moment)
            guard !typed.entries.isEmpty else { return typed.nothingLogged(from: request.text) }
            return typed.logged(try log(typed.entries), from: request.text)
        }
        return BridgeJSON.string(answer)
    }

    /// Lets go of what search holds only to be quick, as the app leaves the screen or the phone runs short: the next key has it found
    /// again.
    public func releaseMemory() { search.releaseMemory() }

    // MARK: - What a tap logs

    /// What Return logs of `text`, or a tap on the match `pick`.
    private func typed(_ text: String, pick: String?, _ moment: Moment) throws(MacroCoreError) -> TypedFoods {
        var answers = search.answers(to: text, searching: true)
        guard let pick else {
            return TypedFoods(ComposerSubmission(text, answers: answers, personal: search.personal, date: moment.now))
        }
        let reading = ComposerReading(text, answers: answers, personal: search.personal, date: moment.now)
        if let match = reading.matches.first(where: { $0.id == pick }) { return TypedFoods(reading, picked: match) }
        // One that was offered before the search was done, and isn't among the best now: it's what was tapped all the same.
        if let part = reading.parts.last, let food = search.food(pick) {
            answers[part.query] = [food]
            let offered = ComposerReading(text, answers: answers, personal: search.personal, date: moment.now).matches
            if let match = offered.first, match.id == pick { return TypedFoods(reading, picked: match) }
        }
        throw .invalidRequest("There's no match '\(pick)' for what's typed")
    }
}

/// What a tap takes of the words typed, and what it leaves.
struct TypedFoods {
    /// The foods and quick adds, in the order typed.
    var entries: [FoodEntry]
    /// The words nothing was found for, as typed.
    var unmatched: [String]
    /// All the words that don't get logged: those, and what's still being typed.
    var left: [String]

    /// What was logged, as `receipt` has it. What the store refused stays in the field with the rest: it was typed all the same.
    func logged(_ receipt: MacroReceipt, from text: String) -> MacroComposerLogged {
        guard receipt.wrote else { return MacroComposerLogged(receipt: receipt, keeping: text) }
        // The words nothing was found for are left where they were typed while there's no logger to open with them.
        return MacroComposerLogged(receipt: receipt, keeping: left.joined(separator: ", "), find: find)
    }

    /// Whether a match is something to log, and not words nothing was found for.
    static func logs(_ match: ComposerReading.Candidate) -> Bool { match.kind == .food || match.kind == .quickAdd }

    /// With nothing in it to log the field stays as it is.
    func nothingLogged(from text: String) -> MacroComposerLogged { MacroComposerLogged(keeping: text, find: find) }

    private var find: String? { unmatched.isEmpty ? nil : unmatched.joined(separator: ", ") }
}

extension TypedFoods {
    /// Return's.
    init(_ made: ComposerSubmission) {
        self.init(entries: made.entries, unmatched: made.unmatched, left: made.unmatched + (made.keeping.isEmpty ? [] : [made.keeping]))
    }

    /// A tap's on one of the matches: the foods before it as they'd be logged, and that one.
    init(_ reading: ComposerReading, picked: ComposerReading.Candidate) {
        var words: String?
        if case .unmatched(let picked) = picked.kind { words = picked }
        let earlier = reading.earlier.filter { $0.entry == nil && reading.parts[$0.id].kind != .typing }
        self.init(
            entries: reading.earlier.compactMap(\.entry) + (Self.logs(picked) ? [picked.entry] : []),
            unmatched: earlier.compactMap(\.unmatched) + (words.map { [$0] } ?? []),
            left: earlier.map { reading.parts[$0.id].text } + (words.map { [$0] } ?? []))
    }
}

/// The one-tap foods this app has offered, each as it was: a tap on one logs what it said, though the food it came from has been changed
/// or deleted since. On iOS the button holds the food itself.
struct TileOffers {
    /// How many are kept: those of many an open keyboard.
    static let kept = 64

    private var foods: [(id: String, food: FoodEntry)] = []

    /// Offers a food, and gives the id a tap on it sends back. An edit stamps the food anew, which makes it another.
    mutating func offer(_ food: FoodEntry) -> String {
        let id = "\(food.id.uuidString)-\(food.updatedAt.wholeMilliseconds)"
        foods.removeAll { $0.id == id }
        foods.append((id, food))
        if foods.count > Self.kept { foods.removeFirst() }
        return id
    }

    /// Nil for one that was never offered, or too long ago to know.
    func food(_ id: String) -> FoodEntry? { foods.first { $0.id == id }?.food }
}

// MARK: - As Kotlin receives them

extension MacroMatch {
    init(_ match: ComposerReading.Candidate) {
        let kcal = Int(whole: match.entry.nutrients.kcal)
        let protein = Int(whole: match.entry.nutrients.protein)
        switch match.kind {
        case .food:
            let name = FoodLabel.spoken(match.entry.name)
            self.init(
                id: match.id, kind: "food", name: name.short, rest: name.rest, amount: match.entry.amountLabel, kcal: kcal, protein: protein,
                marker: FoodMarker.of(match.entry.name))
        case .quickAdd: self.init(id: match.id, kind: "quickAdd", name: match.entry.name, kcal: kcal, protein: protein)
        case .unmatched(let words): self.init(id: match.id, kind: "unmatched", name: words, kcal: kcal, protein: protein)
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
    init(id: String, _ food: FoodEntry) {
        self.init(
            id: id, name: FoodLabel.title(food.name), spokenName: FoodLabel.short(food.name), amount: food.amountLabel,
            kcal: Int(whole: food.nutrients.kcal), marker: FoodMarker.of(food.name))
    }
}

extension MacroTypingHeader {
    /// `counted` is all the day's food, what's logged for later included, and `adding` what's typed.
    init(targets: DailyTargets?, counted: Nutrients, adding: Nutrients?) {
        let after = counted + (adding ?? .zero)
        func left(_ target: Double?, _ value: Double) -> Int? { target.map { Int(whole: max(0, $0 - value)) } }
        let target = targets?.kcal
        // What's left of a target, or with none what's logged.
        func reading(_ kcal: Double) -> Int { Int(whole: target.map { $0 - kcal } ?? kcal) }
        self.init(
            reading: (target == nil ? DaySummary.Reading.logged : .left).rawValue, now: reading(counted.kcal),
            after: adding == nil ? nil : reading(after.kcal), fraction: target.flatMap { $0 > 0 ? min(max(after.kcal / $0, 0), 1) : nil },
            protein: left(targets?.protein, after.protein), carbs: left(targets?.carbs, after.carbs), fat: left(targets?.fat, after.fat))
    }
}
