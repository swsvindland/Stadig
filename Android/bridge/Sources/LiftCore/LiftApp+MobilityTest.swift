import BridgeSupport
import Foundation
import LiftEngine

// The session's mobility test on Android. The rules are LiftEngine's (`MobilityTestDraft`, `HoldClock`, `LiveSession.logMobility`);
// what's here is which of them a request asks for. The draft is this handle's, as the sauna's reading is: a screen made again, or the
// app back from the background, finds a hold where it was, and a process that ended starts the test again, as iOS does.

extension LiftApp {
    /// The test in front: what it's rated or how long it's held, whether it hurt, and saving it. Only Save is the session's, so only that
    /// is written.
    func testChange(_ action: SessionAction, _ request: SessionRequest, _ work: inout Working, _ moment: Moment) throws(LiftCoreError) {
        guard let position = setInFront(request, work, moment), var live = work.live, var test = work.test,
            live.items[position.item].mobilityTest == test.test
        else { return }
        let timed = test.test.measure == .seconds
        switch action {
        case .testRate:
            guard !timed else { return }
            if let place = request.place, !test.test.ratings.indices.contains(place) {
                throw .invalidRequest("No such place in the test's ratings")
            }
            test.rating = request.place
        case .testHurt:
            guard let painful = request.painful else { throw .invalidRequest("Whether it hurt is yes or no") }
            test.painful = painful
        case .testStart:
            // Started once: the second tap of a double one doesn't set it back. Stopped, it's taken again.
            guard timed, !test.clock.isRunning else { return }
            test.clock.start(now: moment.now)
        case .testStop:
            guard timed else { return }
            test.clock.stop(now: moment.now)
        case .testSave:
            // Saved, the test is no longer in front, so a second tap is about nothing. The draft stays, for Undo to find.
            guard let value = test.value else { return }
            live.logMobility(item: position.item, value: value, painful: test.painful, now: moment.done(request, in: live))
            work.live = live
            work.changed = true
        default:
            return
        }
        work.test = test
    }
}
