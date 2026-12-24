import Foundation
import SystemCore
import Testing

/// Numbers no control sets, which a damaged or hand-edited backup can hold, are held to what there can be where they're read,
/// so nothing that multiplies or adds them has to look. What there really is comes back as it was written.
@Suite("Values held where they're read")
struct HeldValuesTests {
    // MARK: What there is

    /// Every adult there has been measured is inside these.
    @Test(arguments: [50, 54.6, 142, 171.5, 180, 251, 272, 300]) func aHeightIsKept(cm: Double) throws {
        #expect(try read(profile, "heightCm", cm).heightCm == cm)
    }

    /// Stadig Macro's stepper goes from no days to seven, and Stadig Lift's choices of minutes from 20 to 150.
    @Test func aScheduleIsKept() throws {
        for days in 0...7 { #expect(try read(profile.schedule, "daysPerWeek", days).daysPerWeek == days) }
        for minutes in 0...1_440 { #expect(try read(profile.schedule, "minutesPerSession", minutes).minutesPerSession == minutes) }
    }

    @Test func aClassIsKept() throws {
        for minutes in 0...1_440 { #expect(try read(bjj, "minutes", minutes).minutes == minutes) }
        for effort in 1...10 { #expect(try read(bjj, "intensity", effort).intensity == effort) }
    }

    /// A walk of days is one workout in Health.
    @Test(arguments: [0, 1, 5, 47, 60, 300, 1_440, 20_160, 1_000_000]) func anActivityIsKept(minutes: Int) throws {
        #expect(try read(log, "minutes", minutes).minutes == minutes)
    }

    @Test(arguments: [0, 38.5, 139.9, 220, 1_000]) func aHeartRateIsKept(beats: Double) throws {
        #expect(try read(log, "averageHeartRate", beats).averageHeartRate == beats)
    }

    @Test func repsAreKept() throws {
        for reps in 0...1_000 {
            #expect(try read(RepRange(0, 1_000), "lower", reps).lower == reps && read(RepRange(0, 1_000), "upper", reps).upper == reps)
        }
    }

    // MARK: What there isn't

    /// As though none was given. A height in metres, or none at all as 0, gave an 82 kg man 950 kcal a day; 1e300 cm made an energy
    /// need that no whole number holds, and next to nothing a muscle mass for the height that no file does.
    @Test(arguments: [0, 1.8, 18, 49.9, 300.1, 1e300, -1e300, -180, 1e-300]) func aHeightNobodyHasIsNone(cm: Double) throws {
        #expect(try read(profile, "heightCm", cm).heightCm == nil)
    }

    /// Stadig Lift says it as a whole number, which 1e300 isn't one of.
    @Test(arguments: [1e300, -1e300, -1, 1_001]) func aHeartRateNobodyHasIsNone(beats: Double) throws {
        var unread = log
        unread.averageHeartRate = nil
        #expect(try read(log, "averageHeartRate", beats) == unread)
    }

    @Test(arguments: [(-1, 0), (-2_000_000_000, 0), (2_000_000_000, 1)]) func aNumberPastItsRangeIsTheNearest(damaged: Int, end: Int) throws {
        #expect(try read(profile.schedule, "daysPerWeek", damaged).daysPerWeek == [0, 7][end])
        #expect(try read(profile.schedule, "minutesPerSession", damaged).minutesPerSession == [0, 1_440][end])
        #expect(try read(bjj, "minutes", damaged).minutes == [0, 1_440][end])
        #expect(try read(bjj, "intensity", damaged).intensity == [1, 10][end])
        #expect(try read(log, "minutes", damaged).minutes == [0, 1_000_000][end])
        #expect(try read(RepRange(8, 12), "lower", damaged).lower == [0, 1_000][end])
        #expect(try read(RepRange(8, 12), "upper", damaged).upper == [0, 1_000][end])
    }

    // MARK: The rest of each

    /// They're read by hand for this: every field comes back, only those that can be missing may be, and what a later version
    /// adds is passed over. A field added here and left out of that would only be seen with a value: give it one.
    @Test func everyOtherFieldIsReadAsItWasWritten() throws {
        try readsBack(profile.schedule)
        try readsBack(RepRange(8, 12))
        try readsBack(bjj)
        try readsBack(
            log,
            optionals: [
                "averageHeartRate": { $0.averageHeartRate = nil }, "distanceMeters": { $0.distanceMeters = nil },
                "martialArts": { $0.martialArts = nil },
            ])
    }

    private func readsBack<T: Codable & Equatable>(_ value: T, optionals: [String: (inout T) -> Void] = [:]) throws {
        let written = try json(value)
        #expect(Mirror(reflecting: value).children.count == written.count, "A field has no value here")
        #expect(try read(T.self, written) == value)
        #expect(try read(value, "addedLater", 1) == value)
        for key in written.keys {
            var gone = written
            gone[key] = nil
            if let clear = optionals[key] {
                var without = value
                clear(&without)
                #expect(try read(T.self, gone) == without && read(value, key, NSNull()) == without, "\(key)")
            } else {
                #expect(throws: DecodingError.self, "\(key)") { try read(T.self, gone) }
                #expect(throws: DecodingError.self, "\(key)") { try read(value, key, NSNull()) }
            }
        }
    }

    // MARK: Reading

    private let bjj = RecurringActivity(activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 75, intensity: 7, timeOfDay: .morning)
    private let log = ActivityLog(
        type: .bjj, start: Date(timeIntervalSince1970: 1_780_000_000.25), minutes: 75, intensity: 8, source: .declared(UUID()),
        averageHeartRate: 139, distanceMeters: 1_200.5, martialArts: MartialArtsDetails(classType: .sparring, sparringRounds: 5), note: "Hard")
    private var profile: SharedProfile {
        SharedProfile(
            goals: [.leaner], schedule: TrainingSchedule(daysPerWeek: 2, minutesPerSession: 75, preferredDays: [.monday, .friday]),
            recurring: [bjj], sex: .female, birthYear: 1988, heightCm: 171.5, createdBy: .macroTrack)
    }

    /// `value` as it's written, with `damaged` at `key`, and read again.
    private func read<T: Codable>(_ value: T, _ key: String, _ damaged: Any) throws -> T {
        var written = try json(value)
        written[key] = damaged
        return try read(T.self, written)
    }

    private func json(_ value: some Encodable) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
    }

    private func read<T: Decodable>(_ type: T.Type, _ object: [String: Any]) throws -> T {
        try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: object))
    }
}
