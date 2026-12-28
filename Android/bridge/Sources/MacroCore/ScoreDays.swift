import Foundation
import NutritionEngine
import SQLiteStore
import SystemCore
import SystemRecords

/// The person's scores day by day, kept while their screens are read, as iOS's `AppModel.publish` keeps them. It's no write that a screen
/// hears of (`MacroApp.save`): a page that was asked for again because it had been asked for would never stop. And a store that can't read
/// the days or take one leaves the screen as it is, without the changes that are measured from them.
struct ScoreDays {
    /// As the store had them, with what this handle has kept since. Nil until they've been read, and when they couldn't be.
    var days: [ScoreDayRecord]?

    /// Whether the store has a day this handle hasn't read, so that they're read again with the next analysis. Not with every one: there's a
    /// record for each day the app was opened, and five years of them took 22 ms to read on an emulator, optimized.
    var areStale = false

    /// What the days make, today's scores among them: what a change is measured from. Empty while the days can't be read.
    var history = ScoreHistory(app: .macroTrack)

    /// The days' scores that couldn't be saved, tried again by each call until they are, or until the day has a newer copy. In memory: one
    /// that never gets there is a day the changes aren't measured from, and nothing a person is told of.
    var unsaved: [Day: ScoreDayRecord] = [:]

    /// The time of the scores kept of today where they stand for now, by a clock that is wrong or was when they were kept
    /// (`ScoreDayRecord.saved(over:)`): from then on today's own are the later ones. Nothing else would have them kept that day.
    var standUntil: Date?

    /// Whether the log has it that they couldn't be read or saved: once, not at every screen until they are.
    var saidSo = false
}

extension MacroApp {
    private static let scoresLog = StadigLogger(subsystem: "dev.svindland.stadig.macro", category: "scores")

    /// What Stadig Macro says of the person now, as iOS publishes it for the other app. It's made at the moment and stamped with it: the
    /// board leaves out one a month old by its own stamp, which would be the machine's clock.
    func summary(_ state: MacroRecords, _ analysis: MacroAnalysis, _ moment: Moment) -> AppSummary? {
        guard let state = state.macroState(moment) else { return nil }
        var summary = MacroAnalyst.appSummary(state, analysis)
        summary.updated = moment.now
        return summary
    }

    /// Lets go of what this handle has read, for an erase or a restore, which puts other records in its place. The days' scores are read apart
    /// from the rest and have to go with it: after a restore the next reading finds somebody, and after an erase it can be the next person.
    /// Left here, theirs would be measured from the days there were before, and those a backup brought wouldn't be. What was found with the
    /// person's own foods, and the log at their corrections, go too, or somebody else's search would list them. So does all that's on offer:
    /// a restore can bring other numbers for a food, and after an erase it isn't theirs. What's offered next has other ids.
    ///
    /// The logged foods whose sheets were opened, and what those sheets saved, are looked up by the names they were kept under. They're
    /// emptied and the names stay, or no sheet opened from then on would find its own again, and every save would be too late.
    func forgetRecords() {
        records = nil
        scores = ScoreDays()
        search.forget()
        suggestedLog = nil
        loggerSuggestions = nil
        forgetOffers()
        openedFoods.empty()
        sheetSaves.empty()
    }

    /// Every score, each with how far it has moved this month. Without a person nothing is measured. Stadig Lift's aren't read until the
    /// Android apps share what they publish.
    func board(_ state: MacroRecords, _ analysis: MacroAnalysis?, _ moment: Moment) -> [StatLine] {
        StatsBoard.lines(
            lift: nil, macro: analysis.flatMap { summary(state, $0, moment) }, histories: [scores.history], today: moment.today, timeZone: moment.zone
        )
    }

    /// Keeps the day's scores from the `analysis` just made of `state`, into the store and the history all the days make: saved only when
    /// they change the day's record. With no person there are none, and nothing of an earlier one's is held.
    func recordScores(_ state: MacroRecords, _ analysis: MacroAnalysis?, _ moment: Moment) {
        guard let analysis, let summary = summary(state, analysis, moment) else {
            scores = ScoreDays()
            return
        }
        guard let days = scoreDays() else { return }
        // What waits to be saved is a day's last reading all the same: measured from, and not made anew while it still holds.
        let known = days.filter { scores.unsaved[$0.day] == nil } + scores.unsaved.values
        let (history, record) = ScoreHistory.recorded(summary.stats, days: known, app: .macroTrack, on: moment.today, now: moment.now)
        scores.history = history
        scores.standUntil = nil
        if let record {
            if let later = record.saved(over: known) {
                scores.unsaved[later.day] = later
            } else {
                scores.standUntil = known.first { $0.day == record.day }?.updatedAt
            }
        }
        saveScores()
    }

    /// Tries again what an earlier call couldn't do of the day's scores, with the analysis that's held: nothing is analysed for it.
    func catchUpOnScores(_ state: MacroRecords, _ analysed: Analysed, _ moment: Moment) {
        let areDue = scores.standUntil.map { moment.now >= $0 } ?? false
        if analysed.analysis != nil, scores.days == nil || areDue {
            recordScores(state, analysed.analysis, moment)
        } else {
            saveScores()
        }
    }

    /// The days as the store has them: read once, and again when it has one this handle hasn't. Nil when they can't be read.
    private func scoreDays() -> [ScoreDayRecord]? {
        if let days = scores.days, !scores.areStale { return days }
        do {
            let days = try all(ScoreDayRecord.self)
            // What waits was made past the copy there was then, so one it isn't past is another device's, and later.
            for copy in days where scores.unsaved[copy.day].map({ copy.updatedAt.wholeMilliseconds >= $0.updatedAt.wholeMilliseconds }) ?? false {
                scores.unsaved[copy.day] = nil
            }
            scores.days = days
            scores.areStale = false
            scores.saidSo = false
            return days
        } catch {
            scores.days = nil
            scores.history = ScoreHistory(app: .macroTrack)
            say("Couldn't read the days' scores, and will try again", LogWords.of(error))
            return nil
        }
    }

    /// Saves the scores that wait for it. It goes to the database itself, since `save` counts a write and has the records follow it.
    private func saveScores() {
        guard !scores.unsaved.isEmpty else { return }
        let records = Array(scores.unsaved.values)
        beforeSave?(ScoreDayRecord.self)
        let outcomes: [UUID: RecordOutcome]
        do {
            outcomes = try database.save(records)
        } catch {
            return say("Couldn't save the day's scores, and will try again", LogWords.of(error))
        }
        var refusal: String?
        for record in records {
            switch outcomes[record.id] {
            // A newer version of the app has kept this day, and its copy stands.
            case .written, .newerSchemaStored: break
            // The store's copy is newer, and not one this handle has read: it's read with the next analysis.
            case let outcome:
                refusal = String(describing: outcome)
                scores.areStale = true
                continue
            }
            scores.unsaved[record.day] = nil
            scores.days?.removeAll { $0.day == record.day }
            scores.days?.append(record)
        }
        if let refusal { say("Couldn't save the day's scores, and will try again", refusal) } else { scores.saidSo = false }
    }

    /// No score and no day is in what's said: those are the person's.
    private func say(_ what: String, _ why: String) {
        if !scores.saidSo { Self.scoresLog.error("\(what, privacy: .public): \(why, privacy: .public)") }
        scores.saidSo = true
    }
}
