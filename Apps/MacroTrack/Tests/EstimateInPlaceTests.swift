import FoodDatabase
import FoodIntelligence
import FoodLogging
import Foundation
import NutritionEngine
import OSLog
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// Words a composer matched to no food, worked out in place by the model (a stand-in here, held
/// until the test lets it answer): the row at once, the foods logged as estimates with Undo,
/// confirming them (Looks right, or their amount saved), and what's said when there's nothing.
@MainActor
struct EstimateInPlaceTests {
    /// Holds the stand-in model's answer until the test opens it.
    final class Gate {
        private var waiting: [CheckedContinuation<Void, Never>] = []
        private var isOpen = false

        func wait() async {
            guard !isOpen else { return }
            await withCheckedContinuation { waiting.append($0) }
        }

        func open() {
            isOpen = true
            for continuation in waiting { continuation.resume() }
            waiting = []
        }
    }

    struct Setup {
        let model: AppModel
        let composer: TodayComposer
        let gate: Gate
    }

    /// A model whose stand-in reads any words as a banana and something the catalog hasn't got.
    func setup(throwing error: MealAIError? = nil) throws -> Setup {
        let model = TestEnvironment().model()
        model.onboard()
        let banana = try model.requireFood(Foods.bananaID)
        let usual = FoodUnits.suggested(for: banana)
        let gate = Gate()
        model.ai.describeStub = { _ in
            await gate.wait()
            if let error { throw error }
            return MealGuess(
                scene: nil, isFood: true,
                items: [
                    GuessedItem(
                        seenName: "Banana", seenBrand: nil, match: FoodMatch(food: banana, score: 3, personal: false), alternatives: [],
                        unit: usual.unit, count: usual.count, nutrients: banana.nutrients, sure: true, approximate: true),
                    GuessedItem(
                        seenName: "Mystery sauce", seenBrand: nil, match: nil, alternatives: [], unit: nil, count: 1, nutrients: .zero, sure: false,
                        approximate: true),
                ], engine: .onDevice, seconds: 1)
        }
        let composer = TodayComposer()
        composer.attach(model)
        return Setup(model: model, composer: composer, gate: gate)
    }

    /// Until no estimate is working: the read answers on the main actor, a few hops after the gate.
    func settle(_ model: AppModel) async {
        for _ in 0..<1000 where model.estimates.contains(where: { $0.state == .working }) { await Task.yield() }
    }

    @Test func wordsNothingMatchesLandAsEstimates() async throws {
        let setup = try setup()
        let model = setup.model
        setup.composer.text = "banana 100, qqxzv"

        await setup.composer.submit()

        // The banana typed is logged at once; the words are a row over the composer, not the logger.
        #expect(model.entries(on: model.today).count == 1)
        #expect(model.logger == nil)
        let row = try #require(model.estimates.first)
        #expect(row.words == "qqxzv")
        #expect(row.state == .working)
        #expect(setup.composer.text.isEmpty)

        setup.gate.open()
        await settle(model)

        let estimate = try #require(model.estimates.first { $0.id == row.id })
        guard case .logged(let ids) = estimate.state else {
            Issue.record("expected its foods logged, not \(estimate.state)")
            return
        }
        let landed = model.entries(on: model.today).filter { ids.contains($0.id) }
        #expect(landed.count == 1)
        #expect(landed.allSatisfy { $0.isEstimate && $0.source == .description })
        // Logged when Return was pressed, after the banana typed with them, not when the model answered.
        let typed = try #require(model.entries(on: model.today).first { !ids.contains($0.id) })
        #expect(landed.allSatisfy { $0.date > typed.date && $0.date.timeIntervalSince(typed.date) < 5 })
        #expect(Set(model.toast?.undo ?? []) == Set(ids), "the fresh meal's Undo")
        // What the catalog hasn't got stays a row, a tap from the logger.
        let missed = try #require(model.estimates.first { $0.words == "Mystery sauce" })
        #expect(missed.state == .failed("Not in the catalog. Part of “qqxzv”."))
    }

    @Test func looksRightKeepsTheFoodsAsTheyAre() async throws {
        let setup = try setup()
        let model = setup.model
        setup.composer.text = "qqxzv"
        await setup.composer.submit()
        setup.gate.open()
        await settle(model)
        let ids = ThreadEstimates.unconfirmed(model.estimates)
        let before = model.entries(on: model.today).filter { ids.contains($0.id) }
        #expect(!ids.isEmpty)

        model.confirmEstimates(ids)

        let after = model.entries(on: model.today).filter { ids.contains($0.id) }
        #expect(after.count == before.count)
        #expect(after.allSatisfy { !$0.isEstimate && !$0.amountLabel.hasPrefix("≈") })
        #expect(after.map(\.nutrients) == before.map(\.nutrients))
        #expect(ThreadEstimates.unconfirmed(model.estimates).isEmpty)
    }

    /// A phone has no Looks right: saving an estimate's amount in the amount sheet is saying what it
    /// was, so it confirms it as Looks right does, at the amount saved.
    @Test func savingAnEstimatesAmountConfirmsIt() async throws {
        let setup = try setup()
        let model = setup.model
        setup.composer.text = "qqxzv"
        await setup.composer.submit()
        setup.gate.open()
        await settle(model)
        let id = try #require(ThreadEstimates.unconfirmed(model.estimates).first)
        let estimate = try #require(model.entries(on: model.today).first { $0.id == id })
        #expect(estimate.isEstimate && estimate.amountLabel.hasPrefix("≈"))

        // As the amount panel saves: its draft, a new amount, Save.
        var draft = model.draft(for: .edit(estimate))
        let count = try #require(draft.amount.count)
        draft.amount.choose(count * 2)
        let saved = try #require(model.edited(draft, at: estimate.date))
        model.update(saved)

        let after = try #require(model.entries(on: model.today).first { $0.id == id })
        #expect(!after.isEstimate)
        #expect(!after.amountLabel.hasPrefix("≈"))
        #expect(abs(after.nutrients.kcal - estimate.nutrients.kcal * 2) < 1)
        #expect(ThreadEstimates.unconfirmed(model.estimates).isEmpty, "no Looks right left waiting on the menu bar")
    }

    @Test func undoTakesTheEstimateWithItsFoods() async throws {
        let setup = try setup()
        let model = setup.model
        setup.composer.text = "qqxzv"
        await setup.composer.submit()
        setup.gate.open()
        await settle(model)
        #expect(!ThreadEstimates.unconfirmed(model.estimates).isEmpty)

        model.undo(try #require(model.toast))

        #expect(model.entries(on: model.today).isEmpty)
        #expect(ThreadEstimates.unconfirmed(model.estimates).isEmpty, "nothing left to say Looks right about")
    }

    /// A composer shows the rows it asked for over its field, the one split off for what the
    /// catalog hasn't got included, and not another's.
    @Test func aComposerKnowsTheRowsItAskedFor() async throws {
        let setup = try setup()
        let model = setup.model
        model.estimate(["somebody else's"], at: Date().addingTimeInterval(-60))
        setup.composer.text = "qqxzv"
        await setup.composer.submit()
        let row = try #require(model.estimates.first { $0.words == "qqxzv" })
        #expect(setup.composer.asked == [row.asked])

        setup.gate.open()
        await settle(model)

        let rows = model.estimates.filter { $0.isRow && setup.composer.asked.contains($0.asked) }
        #expect(rows.map(\.words) == ["Mystery sauce"], "its own split-off row, not the one asked from elsewhere")
    }

    /// The Log tab's composer on another day: estimates in place log to today, so the words go to
    /// the logger, which logs to that day.
    @Test func wordsForAnotherDayGoToTheLogger() async throws {
        let setup = try setup()
        let model = setup.model
        model.show(day: model.today.adding(days: -1))
        setup.composer.logsToSelectedDay = true
        setup.composer.text = "qqxzv"

        await setup.composer.submit()

        #expect(model.estimates.isEmpty)
        #expect(model.logger != nil)
        #expect(model.takeLoggerText() == "qqxzv")
    }

    @Test func vagueWordsAreAskedAboutBeforeAnythingIsLogged() async throws {
        let setup = try setup()
        let model = setup.model
        model.estimate(["whatever was in the fridge"], at: Date())
        setup.gate.open()
        await settle(model)

        // What the model made of it is shown, not logged.
        let row = try #require(model.estimates.first { $0.words == "whatever was in the fridge" })
        let proposal = try #require(row.proposal)
        #expect(proposal.count == 1)
        #expect(model.entries(on: model.today).isEmpty)
        #expect(row.isRow)

        model.acceptEstimate(row.id)

        // "Log" logs it as shown, asked and answered: not an estimate any more, with the usual Undo.
        let logged = model.entries(on: model.today)
        #expect(logged.count == 1)
        #expect(logged.allSatisfy { !$0.isEstimate && !$0.amountLabel.hasPrefix("≈") })
        #expect(logged.map(\.nutrients) == proposal.map(\.nutrients))
        #expect(Set(model.toast?.undo ?? []) == Set(logged.map(\.id)))
        #expect(!model.estimates.contains { $0.id == row.id })
    }

    @Test func aVagueGuessPutAwayLogsNothing() async throws {
        let setup = try setup()
        let model = setup.model
        model.estimate(["a big dinner"], at: Date())
        setup.gate.open()
        await settle(model)
        let row = try #require(model.estimates.first { $0.proposal != nil })

        model.dismissEstimate(row.id)

        #expect(model.entries(on: model.today).isEmpty)
        #expect(!model.estimates.contains { $0.id == row.id })
    }

    @Test func aFailedReadSaysSoAndOpensTheLogger() async throws {
        let setup = try setup(throwing: .busy)
        let model = setup.model
        setup.composer.text = "qqxzv"
        await setup.composer.submit()
        setup.gate.open()
        await settle(model)

        let row = try #require(model.estimates.first)
        #expect(row.state == .failed("The model is busy. Try again in a moment."))
        #expect(model.entries(on: model.today).isEmpty)

        model.openEstimateInLogger(row.id)
        #expect(model.estimates.isEmpty)
        #expect(model.logger != nil)
        #expect(model.takeLoggerText() == "qqxzv")
    }

    /// Apple's model says what it found no food in, which the row shows. The log, which outlives the row and can be sent to somebody, says
    /// only what kind of error it was.
    @Test func whatWasTypedStaysOutOfTheLog() async throws {
        let typed = "qqxlogz"
        let error = MealAIError.notFood("No food or drink found in “\(typed)”. Try naming what you ate.")
        let start = Date()
        let setup = try setup(throwing: error)
        setup.composer.text = typed
        await setup.composer.submit()
        setup.gate.open()
        await settle(setup.model)
        guard case .failed(let why) = try #require(setup.model.estimates.first).state else {
            Issue.record("expected the row to say why")
            return
        }
        #expect(why.contains(typed))

        let logged = try await Self.logged(since: start)
        #expect(logged.contains("An estimate in place failed: \(LogWords.of(error))"))
        #expect(!logged.contains { $0.contains(typed) })
    }

    /// The app's own lines since a moment, the private parts of them too. A line can take a moment to get there.
    @concurrent private static func logged(since start: Date) async throws -> [String] {
        for _ in 0..<20 {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let lines = try store.getEntries(
                at: store.position(date: start), matching: NSPredicate(format: "subsystem == %@", "dev.svindland.stadig.macro")
            ).map(\.composedMessage)
            if lines.contains(where: { $0.hasPrefix("An estimate in place failed") }) { return lines }
            try await Task.sleep(for: .milliseconds(100))
        }
        return []
    }

    @Test func dismissingAWorkingRowStopsIt() async throws {
        let setup = try setup()
        let model = setup.model
        setup.composer.text = "qqxzv"
        await setup.composer.submit()
        let row = try #require(model.estimates.first)

        model.dismissEstimate(row.id)
        setup.gate.open()
        for _ in 0..<100 { await Task.yield() }

        #expect(model.estimates.isEmpty)
        #expect(model.entries(on: model.today).isEmpty, "a read dismissed logs nothing")
    }
}
