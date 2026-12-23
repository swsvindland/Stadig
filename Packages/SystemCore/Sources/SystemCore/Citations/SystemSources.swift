/// The sources for what both apps show: the six scores, and the body's numbers behind them.
public enum SystemSources {
    public static let strength = SourceTopic(
        id: "strength", title: "Estimated max and Strength",
        summary:
            "Your estimated one-rep max comes from the weight, the reps and how many you had left, with a common formula (Epley's: the weight times one plus a thirtieth for each rep). It's an estimate, and can read a few percent high, more on leg machines. Your score sets it against your bodyweight, scaled as this review recommends. The levels from Beginner to Elite are our own.",
        citations: [
            Citation(
                "Nuzzo et al.",
                "Maximal number of repetitions at percentages of the one repetition maximum: a meta-regression and moderator analysis of sex, age, training status, and exercise",
                in: "Sports Med", 2024, url: "https://doi.org/10.1007/s40279-023-01937-7"),
            Citation(
                "Jaric", "Muscle strength testing: use of normalisation for body size", in: "Sports Med", 2002,
                url: "https://doi.org/10.2165/00007256-200232100-00002"),
        ])

    public static let endurance = SourceTopic(
        id: "endurance", title: "Endurance and weekly cardio",
        summary:
            "The score averages your VO₂ max against ranges for your age and sex, your resting heart rate, and your weekly cardio against the 150 minutes health guidance starts at. VO₂ max counts from about the lowest quarter of people your age to the top fifth, in the study linked here. How the three are combined, and the heart-rate scale, are our own.",
        citations: [
            Citation(
                "Bull et al.", "World Health Organization 2020 guidelines on physical activity and sedentary behaviour", in: "Br J Sports Med", 2020,
                url: "https://doi.org/10.1136/bjsports-2020-102955"),
            Citation(
                "Kaminsky et al.",
                "Reference standards for cardiorespiratory fitness measured with cardiopulmonary exercise testing: data from the Fitness Registry and the Importance of Exercise National Database",
                in: "Mayo Clin Proc", 2015, url: "https://doi.org/10.1016/j.mayocp.2015.07.026"),
            Citation(
                "Aune et al.",
                "Resting heart rate and the risk of cardiovascular disease, total cancer, and all-cause mortality: a systematic review and dose-response meta-analysis of prospective studies",
                in: "Nutr Metab Cardiovasc Dis", 2017, url: "https://doi.org/10.1016/j.numecd.2017.04.004"),
        ])

    public static let mobility = SourceTopic(
        id: "mobility", title: "Mobility and Agility",
        summary:
            "The six tests and their targets are our own, for following yourself over time. They don't diagnose anything. Guidance for healthy adults is to work on flexibility two or more days a week.",
        citations: [exerciseGuidance])

    public static let body = SourceTopic(
        id: "body", title: "Waist, body fat and muscle",
        summary:
            "Waist to height uses a health guideline's line at half your height. Body fat from a tape uses the US Navy's equations, and can be several points out. Muscle for your height is lean mass over height squared, adjusted to 1.8 m, set against what studies of athletes found. Near the top of the usual range starts a point under the most they found. The other bands, and the proportion targets, which are about looks rather than health, are ours.",
        citations: [
            Citation(
                "NICE", "Overweight and obesity management: identifying and assessing overweight, obesity and central adiposity",
                in: "Guideline NG246",
                url:
                    "https://www.nice.org.uk/guidance/ng246/chapter/Identifying-and-assessing-overweight-obesity-and-central-adiposity"),
            Citation(
                "Foulis et al.",
                "Body composition changes during 8 weeks of military training are not accurately captured by circumference-based assessments",
                in: "Front Physiol", 2023, url: "https://doi.org/10.3389/fphys.2023.1183836"),
            Citation(
                "Kouri et al.", "Fat-free mass index in users and nonusers of anabolic-androgenic steroids", in: "Clin J Sport Med", 1995,
                url: "https://doi.org/10.1097/00042752-199510000-00003"),
            Citation(
                "Harty et al.", "Upper and lower thresholds of fat-free mass index in a large cohort of female collegiate athletes",
                in: "J Sports Sci", 2019, url: "https://doi.org/10.1080/02640414.2019.1634964"),
        ])

    /// What Your shape's measured scores rest on. Discipline and Vitality count what you planned and logged.
    public static let shape = [strength, endurance, mobility, body]

    /// Read for heart-rate intensity and for flexibility work.
    public static let exerciseGuidance = Citation(
        "Garber et al.",
        "Quantity and quality of exercise for developing and maintaining cardiorespiratory, musculoskeletal, and neuromotor fitness in apparently healthy adults: guidance for prescribing exercise",
        in: "Med Sci Sports Exerc", 2011, url: "https://doi.org/10.1249/MSS.0b013e318213fefb")
}
