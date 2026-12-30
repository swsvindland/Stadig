import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A day of the block fitted to other minutes, for a look before it comes.
@Suite("A day at other lengths")
struct RefitTests {
    let states = LiftSnapshotTests()

    @Test func takesTheMinutesAskedAndTheSameWayEveryTime() throws {
        let snapshot = states.snapshot(analysed: true)
        let block = try #require(snapshot.mesocycles.first)
        let day = try #require(block.days.first)
        let short = try #require(snapshot.refitted(day, of: block, minutes: 30))
        let long = try #require(snapshot.refitted(day, of: block, minutes: 90))
        #expect(short.minutes < long.minutes)
        #expect(short.minutes <= 35)
        #expect(snapshot.refitted(day, of: block, minutes: 30) == short)
        #expect(short.id == day.id && short.name == day.name)
    }

    /// A trip's gym is today's: the day looked at is another.
    @Test func isForTheUsualGym() throws {
        let away = states.snapshot(analysed: true, lifeModes: [states.crunch])
        var home = away
        home.analysis = states.snapshot(analysed: true).analysis
        let block = try #require(away.mesocycles.first)
        let day = try #require(block.days.first)
        #expect(away.gymForToday.access != away.gym.access)
        #expect(away.refitted(day, of: block, minutes: 90) == home.refitted(day, of: block, minutes: 90))
    }

    @Test func nothingBeforeAnAnalysis() throws {
        let block = states.snapshot(analysed: false).generate(kind: .standard, start: states.today)
        #expect(states.snapshot(analysed: false).refitted(try #require(block.days.first), of: block, minutes: 45) == nil)
    }
}
