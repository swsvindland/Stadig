import Foundation
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    @Suite("Sample session")
    struct SampleSessionTests {
        /// 10 December 2025, 21:53 in Oslo: the instant both these tests and the Android ones start from.
        static let start: Int64 = 1_765_400_000_000
        static let zone = "Europe/Oslo"

        /// The JSON the bridge hands Kotlin, read back as Kotlin reads it: every field there, none extra.
        static func decode(_ json: String) throws -> SessionScreen {
            try JSONDecoder().decode(SessionScreen.self, from: Data(json.utf8))
        }

        /// Every screen, from the first to the last, logging each set with one rating a minute and a half after the
        /// one before, from `start`, the instant the session started. BridgeContractDeviceTest and
        /// SampleSessionBridgeTest run the same loop on Android.
        static func run(_ session: SampleSession, rating: String, start: Int64 = SampleSessionTests.start) throws -> [SessionScreen] {
            var screens = [try decode(session.screen())]
            var calls: Int64 = 0
            while screens.last?.prompt != nil, calls < 200 {
                calls += 1
                screens.append(try decode(session.log(rating: rating, nowMillis: start + calls * 90_000)))
            }
            return screens
        }

        @Test func runsToCompletion() throws {
            let session = try SampleSession(startMillis: Self.start, timeZoneID: Self.zone)
            let screens = try Self.run(session, rating: "green")
            let first = try #require(screens.first)
            let last = try #require(screens.last)
            #expect(!first.title.isEmpty)
            #expect(!first.isComplete)
            #expect(last.isComplete)
            #expect(last.prompt == nil)
            #expect(last.done == last.total)
            #expect(screens.count < 200)
            // One log per set, warm-ups included, each counted once.
            #expect(screens.enumerated().allSatisfy { $0.element.done == $0.offset })
            #expect(screens.allSatisfy { $0.title == first.title && $0.total == first.total })
            let prompts = screens.compactMap(\.prompt)
            #expect(prompts.count == last.total)
            #expect(prompts.allSatisfy { !$0.exerciseName.isEmpty && $0.targetReps > 0 })
            #expect(prompts.allSatisfy { $0.position.number >= 1 && $0.position.number <= $0.position.count })
        }

        @Test func aLogReturnsTheNextScreen() throws {
            let session = try SampleSession(startMillis: Self.start, timeZoneID: Self.zone)
            let before = try Self.decode(session.screen())
            let returned = try session.log(rating: "orange", nowMillis: Self.start + 90_000)
            // The screen after the call, byte for byte, one set further on.
            #expect(returned == session.screen())
            let after = try Self.decode(returned)
            #expect(after.done == before.done + 1)
            #expect(after.prompt != nil && after.prompt != before.prompt)
            // The keys are sorted, so the same inputs give the same bytes.
            let twin = try SampleSession(startMillis: Self.start, timeZoneID: Self.zone)
            #expect(try twin.log(rating: "orange", nowMillis: Self.start + 90_000) == returned)
        }

        @Test func unknownRatingThrowsAndLogsNothing() throws {
            let session = try SampleSession(startMillis: Self.start, timeZoneID: Self.zone)
            let before = session.screen()
            #expect(throws: LiftCoreError.unknownRating("purple")) {
                try session.log(rating: "purple", nowMillis: Self.start + 90_000)
            }
            #expect(session.screen() == before)
            #expect(try Self.decode(session.screen()).done == 0)
        }

        @Test func loadsCrossAsKinds() throws {
            let session = try SampleSession(startMillis: Self.start, timeZoneID: Self.zone)
            let prompts = try Self.run(session, rating: "green").compactMap(\.prompt)
            // A novice's first day finds its weights. Each of the three lifts has two warm-ups with a load, a first
            // work set with a weight to pick, and two work sets after it with the weight that set found: 12 with a
            // number, 3 to pick. The twelve cardio, mobility and band sets after the lifts are exercises that take no
            // load, so they cross as none whatever weight they carry. Nothing here is loaded by the body, per hand or
            // assisted (ContractTests covers those kinds). Phase 0's 15 without a number and 12 with one still hold.
            // BridgeContractDeviceTest expects the same counts on Android.
            let kinds = Dictionary(grouping: prompts, by: \.load.kind).mapValues(\.count)
            #expect(kinds == [.external: 12, .pick: 3, .none: 12])
            #expect(prompts.filter { $0.load.amount == nil }.count == 15)
            #expect(prompts.filter { $0.load.amount != nil }.count == 12)
            #expect(prompts.allSatisfy { $0.load.unit == "kg" })
            #expect(prompts.first?.position.warmup == true)
            #expect(prompts.first?.load == LoadView(kind: .external, amount: 20, unit: "kg"))
        }

        @Test func anUnknownZoneThrows() {
            #expect(throws: LiftCoreError.unknownTimeZone("Mars/Base")) {
                try SampleSession(startMillis: Self.start, timeZoneID: "Mars/Base")
            }
        }
    }
}
