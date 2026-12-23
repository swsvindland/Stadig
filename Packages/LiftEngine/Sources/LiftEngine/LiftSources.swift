import SystemCore

/// What Stadig Lift's numbers and advice rest on, by topic: each says what the app does, where
/// that's its own rule of thumb, and the studies or guidelines behind it. A rule that changes
/// changes its words here too.
public enum LiftSources {
    public static let effort = SourceTopic(
        id: "effort", title: "How hard each set should be",
        summary:
            "Easy, Just right and Missed stand for how many reps you had left. Sets get closer to failure through a block, because that seems to matter for size more than for strength. People guess about one rep too few on average, so the app checks your ratings now and then. The exact numbers are ours.",
        citations: [
            Citation(
                "Robinson et al.",
                "Exploring the dose-response relationship between estimated resistance training proximity to failure, strength gain, and muscle hypertrophy: a series of meta-regressions",
                in: "Sports Med", 2024, url: "https://doi.org/10.1007/s40279-024-02069-2"),
            Citation(
                "Halperin et al.",
                "Accuracy in predicting repetitions to task failure in resistance exercise: a scoping review and exploratory meta-analysis",
                in: "Sports Med", 2022, url: "https://doi.org/10.1007/s40279-021-01559-x"),
        ])

    public static let program = SourceTopic(
        id: "program", title: "Sets, reps and blocks",
        summary:
            "Strength blocks use heavier weights for fewer reps, and size blocks use more. More sets a week build more muscle, with less return from each one, and lighter weights moved fast train power. How blocks take turns, and how quickly sets are added, are our own rules.",
        citations: [
            Citation(
                "Currier et al.",
                "American College of Sports Medicine Position Stand. Resistance training prescription for muscle function, hypertrophy, and physical performance in healthy adults: an overview of reviews",
                in: "Med Sci Sports Exerc", 2026, url: "https://doi.org/10.1249/MSS.0000000000003897"),
            Citation(
                "Pelland et al.",
                "The resistance training dose response: meta-regressions exploring the effects of weekly volume and frequency on muscle hypertrophy and strength gains",
                in: "Sports Med", 2026, url: "https://doi.org/10.1007/s40279-025-02344-w"),
        ])

    public static let shortSessions = SourceTopic(
        id: "shortSessions", title: "Supersets, drop sets and short sessions",
        summary:
            "When time is short the app pairs exercises or runs sets together, which takes about half the time for similar muscle growth, and may suit size better than strength. How few sets a busy week keeps is our own choice.",
        citations: [
            Citation(
                "Iversen et al.", "No time to lift? Designing time-efficient training programs for strength and hypertrophy: a narrative review",
                in: "Sports Med", 2021, url: "https://doi.org/10.1007/s40279-021-01490-1")
        ])

    public static let rest = SourceTopic(
        id: "rest", title: "Rest between sets",
        summary:
            "Big lifts start at two to three minutes and smaller ones at about a minute, then move with how you do. Ending a rest early on a recovered heart rate is our own rule, and never applies to the heaviest lifts.",
        citations: [
            Citation(
                "Grgic et al.", "Effects of rest interval duration in resistance training on measures of muscular strength: a systematic review",
                in: "Sports Med", 2018, url: "https://doi.org/10.1007/s40279-017-0788-x")
        ])

    public static let recovery = SourceTopic(
        id: "recovery", title: "Recovery, sleep and deload weeks",
        summary:
            "How you say you feel counts most, then training load, sleep, heart-rate variability and resting heart rate. Adults are advised to sleep seven hours or more. The cut-offs are our own rules of thumb, not a diagnosis. Deload weeks are common coaching practice, agreed by experts rather than proven in trials.",
        citations: [
            Citation(
                "Saw et al.",
                "Monitoring the athlete training response: subjective self-reported measures trump commonly used objective measures: a systematic review",
                in: "Br J Sports Med", 2016, url: "https://doi.org/10.1136/bjsports-2015-094758"),
            Citation(
                "Watson et al.",
                "Recommended amount of sleep for a healthy adult: a joint consensus statement of the American Academy of Sleep Medicine and Sleep Research Society",
                in: "Sleep", 2015, url: "https://doi.org/10.5665/sleep.4716"),
            Citation(
                "Bell et al.",
                "Integrating deloading into strength and physique sports training programmes: an international Delphi consensus approach",
                in: "Sports Med Open", 2023, url: "https://doi.org/10.1186/s40798-023-00633-0"),
        ])

    public static let zones = SourceTopic(
        id: "zones", title: "Heart-rate zones",
        summary:
            "Your maximum is estimated as 208 minus 0.7 times your age, and each zone is a share of the range between your resting heart rate and that. Your true maximum can be quite different, so treat zones as a guide. Where each zone starts is our own choice.",
        citations: [
            Citation(
                "Tanaka et al.", "Age-predicted maximal heart rate revisited", in: "J Am Coll Cardiol", 2001,
                url: "https://doi.org/10.1016/S0735-1097(00)01054-8"),
            SystemSources.exerciseGuidance,
        ])

    public static let steps = SourceTopic(
        id: "steps", title: "Daily steps",
        summary:
            "The aim starts from your usual count and rises about 1,000 a week, towards 8,000 a day, or 7,000 from age 60. That's about where, across large groups of people, more steps start to make less difference. The extra steps in a cut are our own rule.",
        citations: [
            Citation(
                "Paluch et al.", "Daily steps and all-cause mortality: a meta-analysis of 15 international cohorts", in: "Lancet Public Health", 2022,
                url: "https://doi.org/10.1016/S2468-2667(21)00302-9")
        ])

    public static let cutting = SourceTopic(
        id: "cutting", title: "Training while you lose weight",
        summary:
            "Eating less makes it harder to add muscle, but strength can still go up. So a cut keeps the heavy lifts and asks for less elsewhere. How much less is our own rule.",
        citations: [
            Citation(
                "Murphy and Koehler",
                "Energy deficiency impairs resistance training gains in lean mass but not strength: a meta-analysis and meta-regression",
                in: "Scand J Med Sci Sports", 2022, url: "https://doi.org/10.1111/sms.14075")
        ])

    public static let heat = SourceTopic(
        id: "heat", title: "Sauna and steam",
        summary:
            "Optional. The times, limits and temperature adjustment are our own cautious rules. Men in Finland who used a sauna more often had fewer heart deaths, which doesn't prove the sauna was why. Skip it after alcohol, and ask a doctor first if you have a heart condition or are pregnant.",
        citations: [
            Citation(
                "Laukkanen et al.", "Association between sauna bathing and fatal cardiovascular and all-cause mortality events",
                in: "JAMA Intern Med", 2015, url: "https://doi.org/10.1001/jamainternmed.2014.8187"),
            Citation(
                "Hannuksela and Ellahham", "Benefits and risks of sauna bathing", in: "Am J Med", 2001,
                url: "https://doi.org/10.1016/S0002-9343(00)00671-9"),
        ])

    public static let comingBack = SourceTopic(
        id: "comingBack", title: "Illness, injury and coming back",
        summary:
            "With a mild head cold, light training is usually fine. With a fever, chest symptoms or body aches, rest. That check is experts' opinion more than proof. How fast loads come back after a break or an injury is our own rule, and doesn't replace a physio or a doctor.",
        citations: [
            Citation(
                "Schwellnus et al.",
                "International Olympic Committee (IOC) consensus statement on acute respiratory illness in athletes part 1: acute respiratory infections",
                in: "Br J Sports Med", 2022, url: "https://doi.org/10.1136/bjsports-2022-105759"),
            Citation(
                "Caterisano et al.", "CSCCa and NSCA joint consensus guidelines for transition periods: safe return to training following inactivity",
                in: "Strength Cond J", 2019, url: "https://doi.org/10.1519/SSC.0000000000000477"),
        ])

    /// Everything, in the order a person meets it.
    public static let all = [
        SystemSources.strength, effort, program, shortSessions, rest, recovery, SystemSources.endurance, zones, steps, SystemSources.mobility,
        SystemSources.body, cutting, heat, comingBack,
    ]

    /// What a block's shape and its reasons rest on.
    public static let block = [program, effort, rest, recovery, cutting]
}

extension LiftSources {
    /// The pages with a Sources link, by the name each has in the link's identifier ("progress.strength.sources"),
    /// and what the page's numbers rest on.
    public enum Page: String, CaseIterable, Sendable {
        case onboarding, heat, summary, library, program, body
        case todaySteps = "today.steps"
        case planWhy = "plan.why"
        case programBlock = "program.block"
        case progressStrength = "progress.strength"
        case progressShape = "progress.shape"
        case progressEndurance = "progress.endurance"
        case progressAgility = "progress.agility"
        case progressRatings = "progress.ratingsPage"
        case bodyProportions = "body.proportions"
        case injury = "lifeMode.injury"
        case illness = "lifeMode.illness"

        public var topics: [SourceTopic] {
            switch self {
            case .onboarding: [SystemSources.strength] + LiftSources.block
            case .heat: [LiftSources.heat]
            case .summary, .library, .progressStrength: [SystemSources.strength]
            case .program: [SystemSources.strength, LiftSources.program, LiftSources.effort, LiftSources.rest]
            case .body, .bodyProportions: [SystemSources.body]
            case .todaySteps: [LiftSources.steps]
            case .planWhy, .programBlock: LiftSources.block
            case .progressShape: SystemSources.shape
            case .progressEndurance: [SystemSources.endurance, LiftSources.zones]
            case .progressAgility: [SystemSources.mobility]
            case .progressRatings: [LiftSources.effort]
            case .injury, .illness: [LiftSources.comingBack]
            }
        }
    }
}
