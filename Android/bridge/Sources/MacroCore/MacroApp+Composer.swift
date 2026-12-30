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
        search.follow(records.foodLog.eaten, own: records.own, now: moment.now)
        let reading = reading(TypedText(text), searching: request.search, moment)

        var offered: ComposerTiles?
        if day == moment.today, text.allSatisfy(\.isWhitespace) {
            offered = ComposerTiles(
                today: records.entries(on: day), entries: suggested(records), logAgain: ranking(records, moment).logAgain, now: moment.now,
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
    /// Sent again after it failed, a tap logs what it worked out the first time, on the day and at the time it was made: neither what's
    /// been logged since, nor midnight, nor another time zone changes them.
    public func composerLogJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroComposerLog = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        let answer = try once(request.action, moment) { records throws(MacroCoreError) in
            let done = try log(request.action, asked: .composer(request), moment) { () throws(MacroCoreError) in
                try tap(request, on: day, records, moment)
            }
            guard let (tap, receipt) = done else { return MacroComposerLogged(receipt: tooLate(moment), keeping: request.text) }
            // A tile has nothing to do with the words.
            return tap.typed?.logged(receipt, from: request.text) ?? MacroComposerLogged(receipt: receipt, keeping: request.text)
        }
        return BridgeJSON.string(answer)
    }

    /// Logs what a tap is for, as `making` works it out, and keeps that while it can be tried again. Nil when `making` finds that what was
    /// tapped isn't known any more, and for one that failed before a food's numbers changed (`FoodTap.outdate`).
    func log(
        _ action: String, asked: FoodTap.Asked, _ moment: Moment, making: () throws(MacroCoreError) -> FoodTap?
    ) throws(MacroCoreError) -> (tap: FoodTap, receipt: MacroReceipt)? {
        var made = failedTaps[action]
        if let made, made.asked != asked { throw Self.anothers(action, sentTo: made.asked.call, now: asked.call) }
        if made?.isOutdated == true { return nil }
        if made == nil { made = try making() }
        guard let tap = made else { return nil }
        let receipt: MacroReceipt
        do throws(MacroCoreError) {
            receipt = try log(ready: tap.foods, as: tap.said, moment)
        } catch {
            // Only now: a tap that's answered takes no place, not for a moment, or it would push out one that can still be tried again.
            _ = failedTaps.offer(tap, as: action)
            throw error
        }
        failedTaps.remove(action)
        return (tap, receipt)
    }

    /// Lets go of what search holds only to be quick, as the app leaves the screen or the phone runs short: the next key has it found
    /// again.
    public func releaseMemory() {
        search.releaseMemory()
        supplementCatalog?.releaseMemory()
        suggestedLog = nil
    }

    // MARK: - What's read, and what a tap logs

    private func reading(_ typed: TypedText, searching: Bool, _ moment: Moment) -> ComposerReading {
        let answers = search.answers(to: typed.read, searching: searching)
        let last = typed.unreadLast
        // With a comma after them the foods read are all before the one being typed.
        let read = last == nil ? typed.read : typed.read + ", "
        var reading = ComposerReading(read, answers: answers, personal: search.personal, date: moment.now)
        if let last { reading.matches = [.unmatched(last, date: moment.now)] }
        for part in typed.tooLong where !part.isLast {
            reading.parts.insert(part.part, at: part.place)
            reading.earlier.insert(.init(id: part.place, unmatched: part.part.text), at: part.place)
        }
        for place in reading.earlier.indices { reading.earlier[place].id = place }
        return reading
    }

    /// What a tap logs: each food at its time, ready to be saved. Nil for a row or a tile that isn't known any more.
    private func tap(_ request: MacroComposerLog, on day: Day, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> FoodTap? {
        let start = LogTime.date(picked: nil, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
        if let tile = request.tile {
            guard let food = tileOffers[tile] else { return nil }
            return FoodTap(asked: .composer(request), foods: try newEntries([LogAgain.copy(food, to: start, calendar: moment.calendar)], moment))
        }
        search.follow(records.foodLog.eaten, own: records.own, now: moment.now)
        let typed: TypedFoods
        if let pick = request.pick {
            guard let offer = matchOffers[pick] else { return nil }
            guard offer.text == request.text else { throw .invalidRequest("The match '\(pick)' was offered for other words") }
            typed = picked(offer, moment)
        } else {
            typed = submitted(TypedText(request.text), moment)
        }
        // A meal's foods go in a second apart, so that they keep the order they were typed in.
        let foods = ComposerSubmission.timed(typed.entries, from: start, calendar: moment.calendar)
        return FoodTap(asked: .composer(request), foods: try newEntries(foods, moment), typed: typed)
    }

    /// What Return logs.
    private func submitted(_ typed: TypedText, _ moment: Moment) -> TypedFoods {
        let answers = search.answers(to: typed.read, searching: true)
        let made = ComposerSubmission(typed.read, answers: answers, personal: search.personal, date: moment.now)
        return TypedFoods(
            entries: made.entries, unmatched: made.unmatched + typed.tooLong.map(\.part.text), unfinished: made.keeping, unread: typed.rest,
            before: typed.before)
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
        case .unmatched(let words):
            let all = TypedText(offer.text)
            if words == all.rest {
                typed.unread = words
                typed.before = all.before
            } else {
                typed.unmatched.append(words)
            }
        }
        return typed
    }
}

/// What's typed, as one call takes it. The foods in the first `most` letters of it are read and searched for, and what comes after them
/// is answered as words nothing was found for: it goes to the front of the field, where the next Return reads it. A part too long for any
/// call is one of those words, and is read past, or no Return would get to what's after it. The store has one thread, and a page of notes
/// pasted into the field would hold everything else up while each food in it was looked for.
struct TypedText: Equatable {
    static let most = 500

    struct TooLong: Equatable {
        /// Which of the parts before `rest` it is, and whether it's the last there is.
        var place: Int
        var isLast: Bool
        var part: AddFoodPart
    }

    var read: String
    var tooLong: [TooLong] = []
    /// Everything before `rest`, as typed. Empty when there's none.
    var before = ""
    var rest: String?

    /// The words being typed, where they aren't read.
    var unreadLast: String? { rest ?? tooLong.last.flatMap { $0.isLast ? $0.part.text : nil } }
}

extension TypedText {
    init(_ text: String) {
        self.init(read: text)
        guard text.count > Self.most else { return }
        var room = Self.most
        var fitting: [String] = []
        let parts = AddFoodText.parse(text)
        // After a comma at the end there's an empty one, which is no food to read, nor to answer for.
        let foods = parts.last?.text.isEmpty == true ? parts.dropLast() : parts[...]
        for (place, part) in foods.enumerated() {
            // With the comma and the space after it.
            let length = part.text.count + 2
            guard length <= Self.most else {
                tooLong.append(TooLong(place: place, isLast: place == parts.count - 1, part: part))
                continue
            }
            room -= length
            guard room >= 0 else {
                before = foods[..<place].map(\.text).joined(separator: ", ")
                rest = foods[place...].map(\.text).joined(separator: ", ")
                break
            }
            fitting.append(part.text)
        }
        guard rest != nil || !tooLong.isEmpty else { return }
        read = fitting.joined(separator: ", ")
        // The comma at the end says that the last of them isn't being typed any more.
        if rest == nil, foods.count < parts.count { read += ", " }
    }
}

/// What a tap in a composer, the logger or a saved meal logs, as it was worked out when it was made.
struct FoodTap {
    enum Asked: Equatable {
        case composer(MacroComposerLog)
        case logger(MacroLoggerAdd)
        case meal(MacroMealChange)

        /// The call it's sent to.
        var call: String {
            switch self {
            case .composer: "composerLogJSON"
            case .logger: "loggerAddJSON"
            case .meal: "changeMealJSON"
            }
        }
    }

    var asked: Asked
    /// New entries as they're saved (`MacroApp.newEntries`), with their ids, days and times.
    var foods: [FoodEntry]
    /// What it says it logged.
    var said = MacroApp.Logged.foods
    /// What a composer's took of the words. Nil for a tile's, and the logger's.
    var typed: TypedFoods?
    /// Whether it's too late to try it again.
    private(set) var isOutdated = false

    /// It said numbers that may not be the ones there are now. The tap itself is still known, since one that wasn't would be worked out
    /// anew, at numbers that weren't on the screen.
    mutating func outdate() { (foods, typed, isOutdated) = ([], nil, true) }
}

/// What a tap takes of the words typed, and what it leaves.
struct TypedFoods {
    /// The foods and quick adds, in the order typed.
    var entries: [FoodEntry]
    /// The words nothing was found for, as typed.
    var unmatched: [String]
    /// What Return leaves as a food still being typed; a tap on a match leaves none.
    var unfinished: String
    /// What's typed past what one call reads, and everything before it, as typed.
    var unread: String?
    var before = ""

    /// What was logged, as `receipt` has it. What the store refused was typed all the same, so the field stays as it is. So it does with
    /// nothing in it to log or to find, but that what hasn't been read goes first, for the next Return to read, and all the rest after it.
    func logged(_ receipt: MacroReceipt, from text: String) -> MacroComposerLogged {
        guard receipt.wrote || entries.isEmpty else { return MacroComposerLogged(receipt: receipt, keeping: text) }
        let find = unmatched.isEmpty ? nil : unmatched.joined(separator: ", ")
        guard receipt.wrote || find != nil else {
            return MacroComposerLogged(receipt: receipt, keeping: unread.map { "\($0), \(before)" } ?? text)
        }
        let left = [unread, unfinished].compactMap { $0 }.filter { !$0.isEmpty }
        return MacroComposerLogged(receipt: receipt, keeping: left.joined(separator: ", "), find: find)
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

    /// How many times all of it has been let go of, which the ids then say.
    private var times = 0

    init(kept: Int) { self.kept = kept }

    /// Lets go of what has been offered. What's offered from then on goes by another id, or a tap on a screen from before would be one on
    /// what has its place now. With nothing offered since the last time there's no screen from before.
    mutating func forget() {
        guard !offered.isEmpty else { return }
        offered = []
        times += 1
    }

    /// Offers something, and gives the id a tap on it sends back. Offered again it's new again.
    mutating func offer(_ what: Offered, as name: String) -> String {
        let id = times == 0 ? name : "\(name)~\(times)"
        offered.removeAll { $0.id == id }
        offered.append((id, what))
        if offered.count > kept { offered.removeFirst() }
        return id
    }

    mutating func remove(_ id: String) { offered.removeAll { $0.id == id } }

    /// Lets go of all of it where the ids are looked up by name (`openedFoods`): what's kept from then on goes by the same names.
    mutating func empty() { offered = [] }

    /// Changes each one where it is.
    mutating func change(_ change: (inout Offered) -> Void) {
        for index in offered.indices { change(&offered[index].what) }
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
