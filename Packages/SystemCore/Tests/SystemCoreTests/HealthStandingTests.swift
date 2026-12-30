import SystemCore
import Testing

@Suite struct HealthStandingTests {
    typealias Kind = HealthStanding.Kind
    static let all = Set(Kind.allCases)

    func standing(
        _ availability: HealthStanding.Availability? = .available, _ granted: Set<Kind>? = [], asked: Bool = false, disconnected: Bool = false
    ) -> HealthStanding? {
        HealthStanding(availability: availability, granted: granted, asked: asked, choice: HealthChoice(isDisconnected: disconnected))
    }

    @Test func everyStateFromWhatIsAllowed() {
        #expect(standing(.unavailable)?.state == .unavailable)
        #expect(standing(.missing)?.state == .missing)
        #expect(standing(.missing, nil, asked: true)?.state == .missing, "nothing is allowed by what isn't there")
        #expect(standing(disconnected: true)?.state == .disconnected)
        #expect(standing()?.state == .notAsked)
        #expect(standing(asked: true)?.state == .refused)
        #expect(standing(.available, Self.all, asked: true)?.state == .connected)
        #expect(standing(.available, [.saveWorkouts])?.state == .connected, "allowed in Health Connect itself, without being asked here")
        #expect(standing(.available, Self.all.subtracting([.saveWorkouts]), asked: true)?.state == .savingOff)
        #expect(standing(.available, [.saveBodyFat], asked: true)?.state == .savingOff)
        #expect(standing(.available, [.steps])?.state == .savingOff)
    }

    @Test func disconnectedWinsOverEverythingButUnavailable() {
        let answers: [HealthStanding.Availability?] = [.available, .missing, nil]
        for availability in answers {
            for granted in [Self.all, [], nil] {
                for asked in [true, false] {
                    #expect(standing(availability, granted, asked: asked, disconnected: true)?.state == .disconnected)
                    #expect(standing(.unavailable, granted, asked: asked, disconnected: true)?.state == .unavailable)
                }
            }
        }
    }

    /// The phone that doesn't answer beside the one that answers "it isn't there" and "nothing is allowed": the first changes nothing, so what
    /// was known stands, and the others are news.
    @Test func noAnswerIsNoNews() {
        #expect(standing(nil, Self.all, asked: true) == nil)
        #expect(standing(.missing, Self.all, asked: true)?.state == .missing)
        #expect(standing(nil, nil) == nil)
        #expect(standing(.available, nil, asked: true) == nil)
        #expect(standing(.available, [], asked: true)?.state == .refused)
        #expect(standing(.available, nil) == nil)
        #expect(standing(.available, [])?.state == .notAsked)
    }

    @Test func whatIsNotAllowedIsInOrder() {
        #expect(
            standing(.available, [.saveWorkouts, .distance, .weight])?.notAllowed.map(\.rawValue) == [
                "bodyFat", "sleep", "hrv", "restingHeartRate", "vo2Max", "steps", "workouts", "heartRate", "saveBodyFat",
            ])
        #expect(
            standing(.available, Self.all.subtracting([.steps, .sleep, .saveBodyFat]))?.notAllowed == [.sleep, .steps, .saveBodyFat])
        // "Connected" beside the name wouldn't say it. Of sessions it does: that's "Saving not allowed".
        #expect(standing(.available, Self.all.subtracting([.saveBodyFat]))?.notAllowed == [.saveBodyFat])
        #expect(standing(.available, Self.all.subtracting([.saveWorkouts]))?.notAllowed == [])
        #expect(standing(.available, Self.all)?.notAllowed == [])
        // Where nothing is allowed the state says it.
        for nothing in [
            standing(), standing(asked: true), standing(.missing), standing(.unavailable), standing(.available, [.steps], disconnected: true),
        ] {
            #expect(nothing?.notAllowed == [])
        }
    }
}
