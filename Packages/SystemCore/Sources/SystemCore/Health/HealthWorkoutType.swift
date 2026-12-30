/// Health Connect's kinds of workout, by the names of its library's constants, and the activity each counts as: the one its nearest kin in
/// Apple Health counts as (HealthBridge's `HealthMapping`), so a run or a match is the same on both phones.
public enum HealthWorkoutType: String, CaseIterable, Sendable {
    case running, biking, rowing, paddling, walking, wheelchair, hiking, boxing, yoga, pilates, stretching, dancing
    case runningTreadmill = "running_treadmill"
    case bikingStationary = "biking_stationary"
    case swimmingOpenWater = "swimming_open_water"
    case swimmingPool = "swimming_pool"
    case rowingMachine = "rowing_machine"
    case stairClimbing = "stair_climbing"
    case stairClimbingMachine = "stair_climbing_machine"
    case martialArts = "martial_arts"
    case guidedBreathing = "guided_breathing"
    case highIntensityIntervalTraining = "high_intensity_interval_training"
    case bootCamp = "boot_camp"
    case rockClimbing = "rock_climbing"
    case soccer, basketball, baseball, softball, cricket, handball, rugby, volleyball
    case footballAmerican = "football_american"
    case footballAustralian = "football_australian"
    case iceHockey = "ice_hockey"
    case rollerHockey = "roller_hockey"
    case waterPolo = "water_polo"
    case frisbeeDisc = "frisbee_disc"
    case tennis, badminton, squash, racquetball
    case tableTennis = "table_tennis"
    case strengthTraining = "strength_training"
    case weightlifting, calisthenics
    case elliptical, fencing, golf, gymnastics, paragliding, sailing, skating, skiing, snowboarding, snowshoeing, surfing
    case exerciseClass = "exercise_class"
    case iceSkating = "ice_skating"
    case scubaDiving = "scuba_diving"
    case otherWorkout = "other_workout"

    public var activity: ActivityType {
        switch self {
        case .running, .runningTreadmill: .running
        case .biking, .bikingStationary: .cycling
        case .swimmingOpenWater, .swimmingPool: .swimming
        case .rowing, .rowingMachine, .paddling: .rowing
        case .walking, .wheelchair: .walking
        case .hiking: .hiking
        case .stairClimbing, .stairClimbingMachine: .stairs
        case .martialArts: .bjj
        case .boxing: .boxing
        case .yoga: .yoga
        case .pilates: .pilates
        case .stretching, .guidedBreathing: .mobility
        case .highIntensityIntervalTraining, .bootCamp: .hiit
        case .rockClimbing: .climbing
        case .soccer, .basketball, .footballAmerican, .footballAustralian, .baseball, .softball, .cricket, .handball, .iceHockey,
            .rollerHockey, .rugby, .volleyball, .waterPolo, .frisbeeDisc:
            .teamSport
        case .tennis, .badminton, .squash, .racquetball, .tableTennis: .racquet
        case .dancing: .dance
        case .strengthTraining, .weightlifting, .calisthenics: .strength
        case .elliptical, .fencing, .golf, .gymnastics, .paragliding, .sailing, .skating, .skiing, .snowboarding, .snowshoeing, .surfing,
            .exerciseClass, .iceSkating, .scubaDiving, .otherWorkout:
            .other
        }
    }

    /// The activity a workout by this name counts as; other for a name that isn't here, as when the library gets a new one.
    public static func activity(named name: String) -> ActivityType { HealthWorkoutType(rawValue: name)?.activity ?? .other }
}
