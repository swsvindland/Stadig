import FoodDatabase
import FoodLogging
import NutritionEngine
import Observation
import SwiftUI
import SystemCore

/// The composer: what's typed, read into foods (`ComposerReading`), the best match for each, and
/// Return logging all of them at once. The person's own foods answer at once; the catalogs answer a
/// beat later, off the main actor, and each query's answer is kept while it's typed. Every tab has
/// one at its foot (`TabComposer`), and the Mac's menu bar has one.
@MainActor @Observable
final class TodayComposer {
    var text = "" {
        didSet { if text != oldValue { reread() } }
    }
    /// Logs to the Log tab's day, at this time of day, rather than today at now: the Log tab's own
    /// composer, so a food typed while Tuesday is open lands on Tuesday, as the bar's logger did.
    var logsToSelectedDay = false
    /// When Return asked for the estimates this composer started, which a row split off one shares:
    /// the tab shows them over its field while they're rows.
    private(set) var asked: Set<Date> = []
    /// The parts of what's typed, in order.
    private(set) var parts: [AddFoodPart] = []
    /// What the part being typed could be, best first, at the amount typed.
    private(set) var matches: [Candidate] = []
    /// The parts before it, as they'd be logged.
    private(set) var earlier: [Resolved] = []
    /// What everything typed would add, for the header's "→".
    private(set) var adding: Nutrients?
    /// One-tap foods above the field, and what they're for.
    private(set) var tiles: [LogAgainItem] = []
    private(set) var tilesTitle = "Usually around now"
    /// Return pressed, the foods it logs being found.
    private(set) var submitting = false

    /// Search answers by query, kept while the composer is up: earlier parts don't search again.
    @ObservationIgnored private var answers: [String: [FoodMatch]] = [:]
    @ObservationIgnored private var personal: [PersonalFood] = []
    @ObservationIgnored private weak var model: AppModel?

    /// A food the composer could log, and a part as it would be logged.
    typealias Candidate = ComposerReading.Candidate
    typealias Resolved = ComposerReading.Resolved

    /// What a search waits on: the words, and the person's own foods, whose change drops the answers
    /// kept so far (what's typed would show only their own foods until the next key).
    struct SearchKey: Equatable {
        var text: String
        var foods: Int
    }

    /// Takes the person's own foods as they are now: on appearing, and whenever they change.
    func attach(_ model: AppModel) {
        self.model = model
        personal = model.personal
        answers = [:]
        reread()
    }

    /// Reads what's typed again, from what's known now: own foods at once, catalog answers kept.
    private func reread() {
        guard let model else { return }
        let reading = ComposerReading(text, answers: answers, personal: personal, date: model.logDate())
        parts = reading.parts
        earlier = reading.earlier
        matches = reading.matches
        adding = reading.adding
    }

    /// Searches for the parts typed that haven't an answer yet, a beat after the last key.
    func search() async {
        // What's missing is read after the beat: the person's own foods changing (`attach`) drops
        // the answers in the same update that starts this.
        try? await Task.sleep(for: .milliseconds(90))
        guard !Task.isCancelled, let model else { return }
        let queries = ComposerSubmission.unanswered(text, answers: answers)
        guard !queries.isEmpty else { return }
        for query in queries {
            let found = await Self.find(query, catalog: model.catalog, personal: personal)
            // Kept even when the next key cancelled this: the next search for it is free.
            answers[query] = model.corrected(found)
            guard !Task.isCancelled else { return }
        }
        reread()
    }

    /// The catalogs' answer for a query (`ComposerReading.search`), off the main actor.
    nonisolated static func find(_ query: String, catalog: FoodCatalog, personal: [PersonalFood]) async -> [FoodMatch] {
        await Task.detached(priority: .userInitiated) { ComposerReading.search(query, in: catalog, personal: personal) }.value
    }

    // MARK: Logging

    /// Return: every part typed, each as its best food at the amount typed, logged together. The
    /// field clears for the next food, and keeps the keyboard. Words nothing matched are worked out
    /// in place by Apple's model (`AppModel.estimate`), or without it go on to the logger.
    func submit() async {
        guard let model, !submitting else { return }
        let submitted = text
        guard !AddFoodText.loggable(AddFoodText.parse(submitted)).isEmpty else { return }
        submitting = true
        defer { submitting = false }
        // Return's own copy: the person's foods changing meanwhile (`attach`) drops the ones kept, and
        // a query with no answer would be a food that isn't there.
        var found = answers
        for query in ComposerSubmission.unanswered(submitted, answers: found) {
            // The search while typing may have answered it since.
            if answers[query] == nil {
                answers[query] = model.corrected(await Self.find(query, catalog: model.catalog, personal: personal))
            }
            found[query] = answers[query]
        }
        let made = ComposerSubmission(submitted, answers: found, personal: personal, date: model.logDate())
        log(made.entries, unmatched: made.unmatched, model: model, from: submitted, keeping: made.keeping)
    }

    /// A match tapped: the parts before it as they'd be logged, and this one. Not while Return is
    /// finding foods: it's logging these already.
    func log(_ candidate: Candidate) {
        guard let model, !submitting else { return }
        let before = earlier.compactMap(\.entry)
        switch candidate.kind {
        case .food, .quickAdd: log(before + [candidate.entry], unmatched: earlier.compactMap(\.unmatched), model: model)
        case .unmatched(let words): log(before, unmatched: earlier.compactMap(\.unmatched) + [words], model: model)
        }
    }

    /// A tile: the parts typed before it, and its food at its usual amount, now.
    func log(_ tile: LogAgainItem) {
        guard let model, !submitting else { return }
        log(earlier.compactMap(\.entry) + [LogAgain.copy(tile.template, to: Date())], unmatched: earlier.compactMap(\.unmatched), model: model)
    }

    /// A tile on its own, leaving what's typed as it is: on the Mac its key logs it mid-word, when
    /// the tiles are in sight while a food is typed.
    func logAlone(_ tile: LogAgainItem) {
        guard let model, !submitting else { return }
        model.log([LogAgain.copy(tile.template, to: Date())])
    }

    /// Logs `entries` now, and `unmatched` words as estimates after them (or in the logger). The
    /// field clears for the next food (keeping what wasn't logged). Typed on while Return's foods
    /// were found, it keeps what came after: left whole, a second Return would log them again.
    private func log(_ entries: [FoodEntry], unmatched: [String], model: AppModel, from submitted: String? = nil, keeping: String = "") {
        // Today's is always today, whichever day the Log tab was left on; the Log tab's is the day
        // it shows. A meal's foods go in a second apart, so they keep the order they were typed in.
        let now = Date()
        let day = logsToSelectedDay ? model.selectedDay : model.today
        let start = day == model.today ? now : day.at(sameTimeAs: now)
        let timed = ComposerSubmission.timed(entries, from: start, calendar: .current)
        text = submitted.map { ComposerSubmission.left(in: text, submitted: $0, keeping: keeping) } ?? keeping
        if !timed.isEmpty { model.log(timed) }
        guard !unmatched.isEmpty else { return }
        if day == model.today {
            // Rows of words still being worked out, or asked about, are the only ones worth keeping.
            let rows = Set(model.estimates.filter(\.isRow).map(\.asked))
            asked = asked.intersection(rows).union(model.estimate(unmatched, at: start.addingTimeInterval(Double(timed.count))))
        } else {
            // Estimates in place log to today at now: words for another day are found in the
            // logger, which logs to that day.
            model.openLogger(with: unmatched.joined(separator: ", "))
        }
    }

    /// What the field says with nothing typed.
    static let placeholder = "Add food, or say what you ate"

    /// The field's words on the Log tab: where Return logs, when that isn't today. "Add food to
    /// Tuesday" within a week either side, and the date further off, where a weekday is ambiguous.
    static func placeholder(for day: Day, today: Day) -> String {
        guard day != today else { return placeholder }
        let near = abs(day.days(until: today)) < 7
        return "Add food to \(Format.day(day, style: near ? .dateTime.weekday(.wide) : .dateTime.month(.abbreviated).day()))"
    }

    /// An amount as typed in one of a food's units (`ComposerReading.portion`).
    static func portion(_ amount: AddFoodAmount, food: Food, usual: (unit: PortionUnit, count: Double)) -> (unit: PortionUnit, count: Double) {
        ComposerReading.portion(amount, food: food, usual: usual)
    }

    // MARK: Tiles

    /// The one-tap foods as they are now (`ComposerTiles`), and what they're for.
    func refreshTiles(now: Date = Date()) {
        guard let model else { return }
        let offered = ComposerTiles(
            today: model.allEntries(on: model.today), entries: model.entries, logAgain: model.logAgain, now: now, calendar: .current)
        tilesTitle = offered.goesWith.map { "Goes with \($0)" } ?? "Usually around now"
        tiles = offered.foods
    }
}

extension TodayComposer.Candidate {
    /// What a match is called: the name it's said by and the rest of the catalog's, which tells it
    /// from the next one ("…, meat only" from "…, meat and skin"), or what Return does with it.
    func title(canDescribe: Bool) -> (short: String, rest: String?) {
        switch kind {
        case .food: FoodLabel.spoken(entry.name)
        case .quickAdd: ("Quick add \(Format.kcal(entry.nutrients.kcal))", nil)
        // Worked out in place where Apple's model can read it; found in the logger where not.
        case .unmatched(let words): (canDescribe ? "Estimate “\(words)”" : "Find “\(words)”", nil)
        }
    }

    /// The line under it: the amount and its numbers, or what happens to words nothing matched.
    func detail(_ ai: MealAIService) -> String {
        switch kind {
        case .food: "\(entry.amountLabel) · \(Format.kcal(entry.nutrients.kcal)) · \(Format.whole(entry.nutrients.protein)) P"
        case .quickAdd: "Just the number, no food"
        case .unmatched:
            if !ai.canDescribe {
                "Not in your foods or the catalog. Find it in the logger."
            } else if ai.describesOnDevice {
                "Not in your foods. Worked out on device."
            } else {
                "Not in your foods. Worked out by Private Cloud Compute."
            }
        }
    }
}
