import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Looking at another exercise mid-session: which one the page shows, when it goes back to the one in
/// front of you, and whether the one looked at can be done now.
@Suite("Looking at another exercise")
struct SessionLookTests {
    /// Bench, leg curl, cable row and plank, three sets of each, none paired.
    func session(groups: [Int?] = [nil, nil, nil, nil]) -> LiveSession {
        let ids = ["barbell-bench-press", "seated-leg-curl", "cable-row", "lat-pulldown"]
        return DockSupport.session(
            zip(ids, groups).map { id, group in
                DockSupport.item(id, Array(repeating: DockSupport.set(.working, 60, 12), count: 3), group: group)
            })
    }

    /// Logs the set in front of you.
    func log(_ live: inout LiveSession, at seconds: Double = 60) {
        guard let current = live.current else { return }
        live.log(
            item: current.item, set: current.set, reps: 12, loadKg: 60, rating: .orange, environment: DockSupport.environment,
            now: DockSupport.at(seconds))
    }

    func finish(_ live: inout LiveSession, item: Int) {
        for set in live.items[item].sets.indices {
            live.log(
                item: item, set: set, reps: 12, loadKg: 60, rating: .orange, environment: DockSupport.environment,
                now: DockSupport.at(Double(60 + set * 120)))
        }
    }

    // MARK: Which exercise shows

    @Test func followsTheSessionUntilAnExerciseIsOpened() {
        var live = session()
        let look = SessionLook()
        #expect(look.away(in: live) == nil && look.shown(in: live) == 0)
        finish(&live, item: 0)
        #expect(look.away(in: live) == nil && look.shown(in: live) == 1)
    }

    @Test func showsTheOneOpenedAndGoesBack() {
        let live = session()
        var look = SessionLook()
        look.open(2, in: live)
        #expect(look.away(in: live) == 2 && look.shown(in: live) == 2)
        // On to another from there.
        look.open(3, in: live)
        #expect(look.shown(in: live) == 3)
        look.close()
        #expect(look.away(in: live) == nil && look.shown(in: live) == 0)
    }

    @Test func openingTheCurrentOneGoesBackToIt() {
        let live = session()
        var look = SessionLook()
        look.open(2, in: live)
        look.open(0, in: live)
        #expect(look == SessionLook())
    }

    @Test func anExerciseThatIsntThereOpensNothing() {
        let live = session()
        var look = SessionLook()
        look.open(9, in: live)
        #expect(look == SessionLook() && look.shown(in: live) == 0)
    }

    /// A rest running, changed or skipped, heart rate arriving: none of it moves the page.
    @Test func restsGoOnWhileLooking() {
        var live = session()
        log(&live)
        var look = SessionLook()
        look.open(2, in: live)
        live.extendRest(by: 15, now: DockSupport.at(70))
        live.record(heartRate: 120, zones: HeartRateZones.estimated(age: 40, resting: 60), now: DockSupport.at(75))
        #expect(look.away(in: live) == 2)
        live.endRest(now: DockSupport.at(80))
        #expect(look.away(in: live) == 2)
    }

    // MARK: Going back by itself

    @Test func loggingASetFollowsTheSessionAgain() {
        var live = session()
        var look = SessionLook()
        look.open(2, in: live)
        log(&live)
        // The same exercise is in front of you, its next set: the page is back on it.
        #expect(live.current?.item == 0 && look.away(in: live) == nil && look.shown(in: live) == 0)
    }

    @Test func undoingASetAndSkippingOneFollowToo() {
        var live = session()
        log(&live)
        var look = SessionLook()
        look.open(2, in: live)
        live.undoLastSet(now: DockSupport.at(70))
        #expect(look.away(in: live) == nil)
        look.open(2, in: live)
        // Logged again: the same set, but logged since the exercise was opened.
        log(&live, at: 80)
        #expect(look.away(in: live) == nil)
        look.open(2, in: live)
        live.skipSet(item: 0, set: 1, now: DockSupport.at(90))
        #expect(look.away(in: live) == nil)
    }

    @Test func correctingASetStaysOnTheExercise() {
        var live = session()
        finish(&live, item: 0)
        var look = SessionLook()
        look.open(0, in: live)
        live.edit(item: 0, set: 1, reps: 10, loadKg: 62.5, rating: .red, environment: DockSupport.environment, now: DockSupport.at(500))
        #expect(live.current?.item == 1 && look.away(in: live) == 0)
    }

    @Test func changingTheExerciseLookedAtStaysOnIt() {
        var live = session()
        var look = SessionLook()
        look.open(2, in: live)
        live.addSet(item: 2)
        #expect(look.away(in: live) == 2)
        live.swap(item: 2, to: Fixture.catalog.resolve("lat-pulldown"), environment: DockSupport.environment)
        #expect(look.away(in: live) == 2)
        // Skipping another that isn't in front of you changes neither.
        live.skip(item: 3)
        #expect(look.away(in: live) == 2)
    }

    @Test func movingTheSessionOnFollowsIt() {
        var live = session()
        var look = SessionLook()
        look.open(2, in: live)
        live.doNext(item: 3)
        // The pulldown came to the front.
        #expect(look.away(in: live) == nil && look.shown(in: live) == 0)
        #expect(live.items[0].exerciseID == "lat-pulldown")

        look.open(2, in: live)
        live.skip(item: 0)
        #expect(look.away(in: live) == nil && look.shown(in: live) == 1)
    }

    @Test func reorderingWhatsLeftKeepsTheExerciseByItsID() {
        var live = session()
        var look = SessionLook()
        look.open(2, in: live)
        live.move(items: IndexSet(integer: 2), to: 4)
        #expect(look.away(in: live) == 3 && live.items[3].exerciseID == "cable-row")
    }

    @Test func doingItNowShowsItAsTheCurrentOne() {
        var live = session()
        var look = SessionLook()
        look.open(2, in: live)
        live.doNext(item: 2)
        #expect(look.away(in: live) == nil && look.shown(in: live) == 0 && live.items[0].exerciseID == "cable-row")
    }

    /// Finished or skipped while it's looked at: back to the session, not left on it.
    @Test func finishingTheExerciseLookedAtGoesBack() {
        var live = session()
        var look = SessionLook()
        look.open(2, in: live)
        live.skip(item: 2)
        #expect(look.away(in: live) == nil && look.shown(in: live) == 0)
        // Opened again once it's skipped, it shows: it was done with before it was opened.
        look.open(2, in: live)
        #expect(look.away(in: live) == 2)
    }

    @Test func anExerciseGoneFromTheSessionGoesBack() {
        var live = session()
        var look = SessionLook()
        look.open(2, in: live)
        live.items.remove(at: 2)
        #expect(look.away(in: live) == nil && look.shown(in: live) == 0)
        live.items.removeAll()
        #expect(look.shown(in: live) == nil)
    }

    @Test func anotherSessionStartsFollowing() {
        let live = session()
        var look = SessionLook()
        look.open(2, in: live)
        var other = live
        other.id = UUID()
        #expect(look.away(in: other) == nil && look.shown(in: other) == 0)
    }

    /// Every set done: the page rests on the last exercise, and any of them can still be opened to
    /// correct a set.
    @Test func aFinishedSessionCanStillBeLookedThrough() {
        var live = session()
        for item in live.items.indices { finish(&live, item: item) }
        var look = SessionLook()
        #expect(live.current == nil && look.shown(in: live) == 3)
        look.open(1, in: live)
        #expect(look.away(in: live) == 1)
        live.edit(item: 1, set: 0, reps: 9, loadKg: 60, rating: .red, environment: DockSupport.environment)
        #expect(look.away(in: live) == 1)
        look.open(3, in: live)
        #expect(look == SessionLook())
    }

    // MARK: Doing it now

    func offer(_ index: Int, in live: LiveSession) -> DoNowOffer? { DoNowOffer.of(index, in: live, catalog: Fixture.catalog) }

    @Test func anOpenExerciseCanBeDoneNow() {
        var live = session()
        log(&live)
        #expect(offer(2, in: live) == .ready(with: [], first: nil))
        // The one in front of you has nothing to offer, nor does one that isn't there.
        #expect(offer(0, in: live) == nil && offer(9, in: live) == nil)
    }

    @Test func oneDoneOrSkippedSaysSo() {
        var live = session()
        finish(&live, item: 0)
        live.skip(item: 2)
        #expect(offer(0, in: live) == .done && offer(2, in: live) == .skipped)
        // A set added to it opens it again.
        live.addSet(item: 2)
        #expect(offer(2, in: live) == .ready(with: [], first: nil))
    }

    @Test func aPairComesForwardTogether() {
        var live = session(groups: [nil, nil, 1, 1])
        #expect(offer(2, in: live) == .ready(with: [3], first: nil))
        // The other half brings the pair too, and the first half's set is still the first.
        #expect(offer(3, in: live) == .ready(with: [2], first: 2))
        live.doNext(item: 3)
        #expect(live.current?.item == 0 && live.items[0].exerciseID == "cable-row")
    }

    @Test func aPartnerAlreadyDoneIsntWaitedFor() {
        var live = session(groups: [nil, nil, 1, 1])
        live.skip(item: 2)
        #expect(offer(3, in: live) == .ready(with: [], first: nil))
    }

    /// The other half of the pair being done comes up by itself: doing it now would change nothing.
    @Test func thePartnerOfTheCurrentOneComesUpByItself() {
        var live = session(groups: [1, 1, nil, nil])
        #expect(offer(1, in: live) == .alternates(with: [0]))
        log(&live)
        // Its turn now, and the first half waits for its own.
        #expect(live.current?.item == 1 && offer(0, in: live) == .alternates(with: [1]))
    }

    /// The button and the row's menu go by one rule.
    @Test func offersWhatTheMenuOffers() {
        var live = session(groups: [nil, 1, 1, nil])
        finish(&live, item: 0)
        live.skip(item: 3)
        for index in live.items.indices {
            let current = live.current?.item == index
            let menu = ItemOptions.of(index, in: live, current: current, catalog: Fixture.catalog).doNow
            let takes =
                switch offer(index, in: live) {
                case .ready, .alternates: true
                case .done, .skipped, nil: false
                }
            #expect(menu == takes)
        }
    }

    // MARK: What's said about it

    func words(_ index: Int, in live: LiveSession) -> String? {
        offer(index, in: live)?.words(for: index, in: live, catalog: Fixture.catalog)
    }

    /// The button's note names the exercise that waits, and the partners that come forward with it.
    @Test func saysWhatWaitsForIt() {
        let live = session(groups: [nil, nil, 1, 1])
        func name(_ index: Int) -> String { Fixture.catalog.resolve(live.items[index].exerciseID).name }
        #expect(words(0, in: live) == nil)
        #expect(words(1, in: live) == "\(name(0)) waits until it's done.")
        #expect(words(2, in: live) == "A superset with \(name(3)). \(name(0)) waits until they're done.")
        #expect(words(3, in: live) == "A superset with \(name(2)), which goes first. \(name(0)) waits until they're done.")
        // Three in a group: the ones that come with it are listed, and the first of them is named.
        let three = session(groups: [nil, 1, 1, 1])
        #expect(
            words(3, in: three) == "A superset with \(name(1)) and \(name(2)). \(name(1)) goes first. \(name(0)) waits until they're done.")
        let pair = session(groups: [1, 1, nil, nil])
        #expect(words(1, in: pair) == "A superset with \(name(0)). You alternate, so it comes up by itself.")
    }

    @Test func saysWhyItIsntOffered() {
        var live = session()
        finish(&live, item: 0)
        live.skip(item: 2)
        #expect(words(0, in: live) == "Done. Tap a set to correct it.")
        #expect(words(2, in: live) == "Skipped. To do it after all, add a set from its menu.")
    }

    /// A mobility test has no set to correct: its result is said, in the test's own words.
    @Test func saysAMobilityTestsResult() throws {
        let test = MobilityTest.hip9090
        var live = DockSupport.session([
            DockSupport.item(test.exerciseID, [DockSupport.set(.working, nil, 1)], block: .cooldown),
            DockSupport.item("cable-row", [DockSupport.set(.working, 60, 12)]),
        ])
        live.logMobility(item: 0, value: 2, painful: true, now: DockSupport.at(60))
        #expect(words(0, in: live) == "Done: Mostly clean · it hurt.")
    }

    @Test func aMobilityResultReadsInItsOwnTestsWords() {
        #expect(MobilityTest.hip9090.words(2) == "Mostly clean" && MobilityTest.toeTouch.words(9) == "Palms flat")
        #expect(MobilityTest.deepSquatHold.words(42) == "42 s" && MobilityTest.kneeToWall.words(9.5) == "9.5 cm")
        #expect(MobilityResult(test: .hip9090, day: Fixture.start, value: 3).words == "Clean")
        #expect(MobilityResult(test: .deepSquatHold, day: Fixture.start, value: 35, painful: true).words == "35 s · it hurt")
    }

    // MARK: What the last rating changed

    /// Doing another exercise during a rest: the last rating's sentence is about the exercise rested from.
    @Test func theRatingsSentenceStaysWithItsExercise() {
        var live = session()
        log(&live)
        #expect(live.message != nil && live.nextSetMessage == live.message)
        live.doNext(item: 2)
        #expect(live.rest != nil && live.message != nil && live.nextSetMessage != live.message)
        // Back to the first one before its rest is over, and it's about the next set again.
        live.doNext(item: 1)
        #expect(live.nextSetMessage == live.message)

        // A superset's partner is next: the sentence was about the first half's own next set.
        var pair = session(groups: [1, 1, nil, nil])
        log(&pair)
        #expect(pair.rest != nil && pair.message != nil && pair.nextSetMessage != pair.message)
    }
}
