import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// What the running session's notification says, through the bridge. What's up is LiftEngine's (`SessionGlanceTests`); these are what
    /// crosses, and that it's the session's and not the page's.
    @Suite("The live session's glance")
    struct LiveSessionGlanceTests {
        typealias Session = LiveSessionTests
        typealias Tools = LiveSessionToolsTests

        private func inASession(_ body: (LiftApp, LiveView) throws -> Void) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            try body(app, try #require(start.live))
        }

        private func show(_ app: LiftApp, look: String? = nil, at seconds: Int = 0) throws -> LiveView {
            try #require(try Session.send(app, Session.request("show", look: look), at: Session.at(seconds)).live)
        }

        @Test func glanceIsTheSetInFrontWhateverThePageLooksAt() throws {
            try inASession { app, start in
                let glance = start.glance
                let sets = try #require(start.focus?.sets)
                let row = try #require(sets.first { $0.state == "now" })
                #expect(glance.exercise == start.others[0].name && glance.target == row.line && glance.style == nil)
                // Counted among its own kind, so the first warm-up is one of the warm-ups.
                let alike = sets.filter { $0.warmup == row.warmup && $0.fast == row.fast }.count
                #expect(glance.position == PositionView(warmup: row.warmup, fast: row.fast, number: 1, count: alike))
                #expect(alike > 1 && alike < sets.count)
                #expect(glance.words == nil && glance.short == nil && !glance.mobilityTest)
                #expect(glance.openUntilMillis == Session.at(6 * 3600))

                let looked = try show(app, look: start.others[2].itemID, at: 5)
                #expect(looked.focus?.name == start.others[2].name && looked.focus?.name != glance.exercise)
                #expect(looked.glance == glance)

                // The next set is another one, and what was done moves the time it's left.
                let resting = try Session.send(app, Session.request("log", set: row.setID, rating: "orange"), at: Session.at(90))
                let after = try #require(resting.live)
                #expect(after.dock.kind == "rest" && after.glance.exercise == glance.exercise && after.glance.position?.number == 2)
                #expect(after.glance.openUntilMillis == Session.at(90 + 6 * 3600))
            }
        }

        /// In the gym's own unit, as the page's row has it.
        @Test func glanceInPounds() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            var answers = TodayScreenTests.answers
            answers.weightUnit = "lb"
            let app = try TodayScreenTests.seeded(in: folder, answers: answers)
            _ = try Session.send(app, Session.request("start"), at: Session.at(0))
            let first = try #require(app.live?.items[0].sets.firstIndex { $0.prescription.kind.countsAsWork })
            for index in 0..<first { app.live?.items[0].sets[index].skipped = true }
            app.live?.items[0].sets[first].prescription.loadKg = 100
            let page = try show(app)
            let load = try #require(page.glance.target?.load)
            let amount = try #require(load.amount)
            #expect(load.kind == .external && load.unit == "lb" && abs(amount - 220.46) < 0.01)
            #expect(page.glance.target == page.focus?.sets.first { $0.state == "now" }?.line)
        }

        /// A pair takes turns once it's warmed up, so with one set of the first lift done it's the second's turn, and the first isn't finished.
        @Test func glanceDuringASupersetIsThePartner() throws {
            try inASession { app, start in
                app.live?.items[0].plan.supersetGroup = 7
                app.live?.items[1].plan.supersetGroup = 7
                for item in 0..<2 {
                    for index in app.live?.items[item].sets.indices ?? 0..<0
                    where app.live?.items[item].sets[index].prescription.kind.countsAsWork == false {
                        app.live?.items[item].sets[index].skipped = true
                    }
                }
                #expect(try show(app).glance.exercise == start.others[0].name)
                let first = try #require(app.live?.items[0].sets.firstIndex { !$0.skipped })
                app.live?.items[0].sets[first].skipped = true
                let live = try show(app)
                #expect(live.others[0].done == false && live.others[0].name != live.others[1].name)
                #expect(live.glance.exercise == live.others[1].name && live.glance.position?.number == 1)
                let partner = try #require(app.live?.items[1].sets.first { !$0.skipped }).prescription
                #expect(live.glance.target?.reps == partner.targetReps && live.glance.target?.load?.kind == .pick && partner.loadKg == nil)
                #expect(live.focus?.name == live.glance.exercise)
            }
        }

        @Test func glanceWithEverySetDone() throws {
            try inASession { app, start in
                var clock = 0
                let last = Session.at(6 * 3600)
                let done = try #require(
                    try Session.logEverything(app, from: Session.send(app, Session.request("show"), at: Session.at(0)), clock: &clock).live)
                #expect(done.dock.kind == "done" && done.focus != nil)
                let until = done.glance.openUntilMillis
                #expect(
                    done.glance
                        == SessionGlanceView(
                            exercise: nil, position: nil, style: nil, target: nil, words: nil, short: nil, mobilityTest: false,
                            openUntilMillis: until))
                #expect(until > last && start.glance.openUntilMillis == last)
            }
        }

        /// The stairs, asked for by last time's numbers: the engine's sentence, and in a word or two.
        @Test func glanceOfACardioPieceIsItsWords() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Tools.atCardio(in: folder, last: CardioNumbers(intensity: 8, amount: 90))
            let plan = try #require(try Tools.cardioItem(app).plan.conditioning)
            let glance = try #require(start.live?.glance)
            #expect(glance.words == plan.shortSummary && glance.short == plan.shortest && glance.words != glance.short)
            #expect(glance.exercise == start.live?.focus?.name && glance.exercise != nil)
            #expect(glance.target == nil && glance.position == nil && glance.style == nil && !glance.mobilityTest)
        }

        /// A set's style is said beside its first set, a rep-out is its reps alone, and a mobility test has neither set nor words.
        @Test func eachKindOfWhatIsUp() throws {
            try inASession { app, start in
                let set = try #require(app.live?.items[0].sets.firstIndex { $0.prescription.kind.countsAsWork })
                for index in 0..<set { app.live?.items[0].sets[index].skipped = true }
                app.live?.items[0].sets[set].prescription.style = .restPause
                app.live?.items[0].sets[set].prescription.parts = [SetPart(loadKg: 0, reps: 4), SetPart(loadKg: 0, reps: 3)]
                let page = try show(app)
                let styled = page.glance
                #expect(page.focus?.sets.first { $0.state == "now" }?.line.parts.isEmpty == false)
                #expect(styled.style == "restPause" && styled.target?.parts.isEmpty == true && styled.target?.plus == false)
                #expect(styled.target?.reps == app.live?.items[0].sets[set].prescription.targetReps)

                app.live?.items[0].sets[set].prescription.style = nil
                app.live?.items[0].sets[set].prescription.kind = .repOut
                let live = try show(app)
                #expect(live.focus?.sets.first { $0.state == "now" }?.line.plus == true && live.glance.target?.plus == false)

                app.live?.items[0].exerciseID = MobilityTest.toeTouch.exerciseID
                app.live?.items[0].plan.role = .mobility
                let test = try show(app).glance
                #expect(test.mobilityTest && test.exercise == MobilityTest.toeTouch.label)
                #expect(test.target == nil && test.position == nil && test.style == nil && test.words == nil)
                #expect(start.glance.mobilityTest == false)
            }
        }
    }
}
