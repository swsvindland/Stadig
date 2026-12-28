import SystemCore
import Testing

@Suite struct HealthWorkoutTypeTests {
    /// Each name with the activity iOS gives the Apple Health type that means the same (HealthBridge's `HealthMapping`), written down by hand.
    static let pairs: [(ActivityType, [String])] = [
        (.running, ["running", "running_treadmill"]),
        (.cycling, ["biking", "biking_stationary"]),
        (.swimming, ["swimming_open_water", "swimming_pool"]),
        (.rowing, ["rowing", "rowing_machine", "paddling"]),
        (.walking, ["walking", "wheelchair"]),
        (.hiking, ["hiking"]),
        (.stairs, ["stair_climbing", "stair_climbing_machine"]),
        (.bjj, ["martial_arts"]),
        (.boxing, ["boxing"]),
        (.yoga, ["yoga"]),
        (.pilates, ["pilates"]),
        (.mobility, ["stretching", "guided_breathing"]),
        (.hiit, ["high_intensity_interval_training", "boot_camp"]),
        (.climbing, ["rock_climbing"]),
        (
            .teamSport,
            [
                "soccer", "basketball", "football_american", "football_australian", "baseball", "softball", "cricket", "handball",
                "ice_hockey", "roller_hockey", "rugby", "volleyball", "water_polo", "frisbee_disc",
            ]
        ),
        (.racquet, ["tennis", "badminton", "squash", "racquetball", "table_tennis"]),
        (.dance, ["dancing"]),
        (.strength, ["strength_training", "weightlifting", "calisthenics"]),
        (
            .other,
            [
                "other_workout", "elliptical", "exercise_class", "fencing", "golf", "gymnastics", "ice_skating", "paragliding", "sailing",
                "scuba_diving", "skating", "skiing", "snowboarding", "snowshoeing", "surfing",
            ]
        ),
    ]

    @Test func everyNameHasItsActivity() {
        for (activity, names) in Self.pairs {
            for name in names { #expect(HealthWorkoutType.activity(named: name) == activity, "\(name)") }
        }
        #expect(Self.pairs.flatMap(\.1).sorted() == HealthWorkoutType.allCases.map(\.rawValue).sorted(), "no name without a pair")
    }

    @Test func anUnknownNameIsOther() {
        for name in ["unknown", "", "Running", "underwater_chess"] { #expect(HealthWorkoutType.activity(named: name) == .other, "\(name)") }
    }
}
