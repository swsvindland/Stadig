import Foundation
import SystemCore

/// A mobility hold's clock, the same in a session, at the check-in and on the Watch: it counts up
/// from its start, and stops on a tap or at the longest hold that counts (`MobilityTest.longestHold`).
public struct HoldClock: Hashable, Sendable {
    public private(set) var started: Date?
    /// The whole seconds held, once stopped.
    public private(set) var held: Int?

    public init() {}

    /// A clock as it was, from its start and the seconds held once it stopped: Android's screens keep those two
    /// between calls. `held` is kept to a hold there can be.
    public init(started: Date?, held: Int?) {
        self.started = started
        self.held = held.map { clamp($0, 0, MobilityTest.longestHold) }
    }

    public var isRunning: Bool { started != nil && held == nil }

    /// When a running hold stops by itself.
    public var endsAt: Date? { isRunning ? started?.addingTimeInterval(TimeInterval(MobilityTest.longestHold)) : nil }

    /// Starts the hold, or takes it again.
    public mutating func start(now: Date) {
        started = now
        held = nil
    }

    public mutating func stop(now: Date) {
        guard isRunning else { return }
        held = seconds(now: now)
    }

    /// The seconds on the clock: never past the longest hold, so one stopped late (the phone was
    /// locked) is the hold it would have been.
    public func seconds(now: Date) -> Int {
        if let held { return held }
        guard let started else { return 0 }
        return clamp(Int(now.timeIntervalSince(started)), 0, MobilityTest.longestHold)
    }
}

/// One test while it's being taken: the clock or the rating, and whether it hurt.
public struct MobilityTestDraft: Hashable, Sendable {
    public let test: MobilityTest
    public var clock = HoldClock()
    /// The place in the test's `ratings`.
    public var rating: Int?
    public var painful = false

    public init(_ test: MobilityTest) { self.test = test }

    /// What was managed, nil until there's something: a hold that's stopped, or a rating picked.
    public var value: Double? { (test.measure == .seconds ? clock.held : rating).map(Double.init) }

    /// Marked as hurting with no result yet. Pain is kept with a result, so it needs one: what was managed, even none.
    public var needsResult: Bool { painful && value == nil }

    /// Whether it can be left as it is: no clock running, and no pain that would be lost for want of a
    /// result to keep it with.
    public var isSettled: Bool { !clock.isRunning && !needsResult }

    public func result(on day: Day) -> MobilityResult? {
        value.map { MobilityResult(test: test, day: day, value: $0, painful: painful) }
    }
}
