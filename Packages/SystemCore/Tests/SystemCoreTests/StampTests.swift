import Foundation
import SystemCore
import Testing

/// Which of two copies is the newer goes by a date each carries. A damaged backup or file can hold one that no app wrote and
/// that whole milliseconds have no room for.
@Suite("Stamps")
struct StampTests {
    /// The first date past what whole milliseconds hold: 2^63 of them. The dates out here are two seconds apart.
    static let past = Date(timeIntervalSince1970: 9_223_372_036_854_775_808 / 1000)
    /// The last one they hold on the other side, 2^63 of them before 1970.
    static let first = Date(timeIntervalSince1970: -9_223_372_036_854_775_808 / 1000)
    /// The last one they hold.
    static let last = Date(timeIntervalSinceReferenceDate: past.timeIntervalSinceReferenceDate.nextDown)

    /// Dates that can be written, in order: the first and the last but one, years either side of now, and parts of one millisecond.
    static let real =
        [Date(timeIntervalSinceReferenceDate: first.timeIntervalSinceReferenceDate.nextUp), .distantPast]
        + [-5, 0, 1_780_000_000, 1_780_000_000.000_25, 1_780_000_000.000_5, 1_780_000_000.001].map(Date.init(timeIntervalSince1970:))
        + [.distantFuture, Date(timeIntervalSinceReferenceDate: last.timeIntervalSinceReferenceDate.nextDown)]
    static let damaged =
        [
            past, Date(timeIntervalSinceReferenceDate: past.timeIntervalSinceReferenceDate.nextUp),
            Date(timeIntervalSinceReferenceDate: first.timeIntervalSinceReferenceDate.nextDown),
        ] + [1e297, -1e297, .infinity, -.infinity, .nan].map(Date.init(timeIntervalSince1970:))

    @Test(arguments: real) func oneThatCanBeWrittenStaysAsItIs(date: Date) {
        #expect(date.asStamp == date)
        #expect(date.storedMilliseconds == Int64((date.timeIntervalSince1970 * 1000).rounded()))
    }

    @Test func theEdgesAreTheLastThereAre() {
        #expect(Self.first.storedMilliseconds == .min)
        #expect(Self.last.storedMilliseconds == 9_223_372_036_854_773_760)
    }

    @Test(arguments: damaged) func oneThatCannotIsTheOldest(date: Date) {
        #expect(date.storedMilliseconds == nil)
        #expect(date.asStamp == Date(timeIntervalSince1970: 0))
    }

    /// There's room for these two, but it's what a stamp that can't be written was written as by an app that didn't look first.
    @Test(arguments: [first, last]) func oneAtEitherEndIsOneOfThose(date: Date) {
        #expect(date.storedMilliseconds != nil)
        #expect(date.asStamp == Date(timeIntervalSince1970: 0))
    }

    // MARK: Inside a profile and a period

    /// Every field with a value of its own, so one read as another, or not at all, shows.
    private let profile = SharedProfile(
        goals: [.leaner, .stronger], schedule: TrainingSchedule(daysPerWeek: 2, minutesPerSession: 75, preferredDays: [.monday, .friday]),
        equipment: .homeGym, experience: .experienced, recurring: [RecurringActivity(activity: .bjj, weekdays: [.tuesday])], sex: .female,
        birthYear: 1988, heightCm: 171.5, units: UnitPreference(weight: .lb, length: .inch), createdBy: .macroTrack,
        createdAt: Date(timeIntervalSince1970: 1_780_000_000.25), updatedAt: Date(timeIntervalSince1970: 1_790_000_000.125))
    private let period = LifeModePeriod(
        kind: .injury(Injury(parts: [InjuredPart(.knee)], severity: .moderate)), start: Day(year: 2026, month: 12, day: 1),
        end: Day(year: 2026, month: 12, day: 20), createdBy: .liftTrack, updatedAt: Date(timeIntervalSince1970: 1_790_000_000.125),
        deletedAt: Date(timeIntervalSince1970: 1_790_000_000.5))

    private func json(_ value: some Encodable) throws -> [String: Any] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return try #require(JSONSerialization.jsonObject(with: encoder.encode(value)) as? [String: Any])
    }

    private func read<T: Decodable>(_ type: T.Type, _ json: [String: Any]) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(type, from: JSONSerialization.data(withJSONObject: json))
    }

    /// Both are read by hand for their stamps' sake: every field comes back, only those that can be missing may be, and what a
    /// later version adds is passed over. A field added here and left out of that would only be seen with a value: give it one.
    private func readsBack<T: Codable & Equatable>(_ value: T, optionals: [String: (T) -> T]) throws {
        var written = try json(value)
        #expect(Mirror(reflecting: value).children.count == written.count, "A field has no value here")
        #expect(try read(T.self, written) == value)
        written["addedLater"] = 1
        #expect(try read(T.self, written) == value)
        written["addedLater"] = nil
        for key in written.keys {
            var gone = written
            gone[key] = nil
            var null = written
            null[key] = NSNull()
            if let without = optionals[key] {
                #expect(try read(T.self, gone) == without(value) && read(T.self, null) == without(value), "\(key)")
            } else {
                #expect(throws: DecodingError.self, "\(key)") { try read(T.self, gone) }
                #expect(throws: DecodingError.self, "\(key)") { try read(T.self, null) }
            }
        }
    }

    @Test func aProfileAndAPeriodAreReadAsTheyWereWritten() throws {
        try readsBack(
            profile,
            optionals: [
                "birthYear": { value in
                    var value = value
                    value.birthYear = nil
                    return value
                },
                "heightCm": { value in
                    var value = value
                    value.heightCm = nil
                    return value
                },
            ])
        try readsBack(
            period,
            optionals: [
                "end": { value in
                    var value = value
                    value.end = nil
                    return value
                },
                "deletedAt": { value in
                    var value = value
                    value.deletedAt = nil
                    return value
                },
            ])
    }

    /// As a damaged file has it, and as an app that didn't look at it wrote it down.
    @Test(arguments: [1e300, -1e300, 9_223_372_036_854_775_808, 9_223_372_036_854_773_760, -9_223_372_036_854_775_808])
    func aDamagedStampInsideOneIsTheOldest(milliseconds: Double) throws {
        var damaged = (profile: try json(profile), period: try json(period))
        damaged.profile["updatedAt"] = milliseconds
        damaged.period["updatedAt"] = milliseconds
        var oldest = (profile: profile, period: period)
        oldest.profile.updatedAt = Date(timeIntervalSince1970: 0)
        oldest.period.updatedAt = Date(timeIntervalSince1970: 0)
        #expect(try read(SharedProfile.self, damaged.profile) == oldest.profile)
        #expect(try read(LifeModePeriod.self, damaged.period) == oldest.period)
    }
}
