import Foundation
import SystemCore
import Testing

/// The words of SystemCore's types, in records and in the files both apps share, as the apps have stored them so far. A record with a word an app
/// doesn't know isn't read at all, so a case renamed while tidying up would take away everything stored with it. A renamed case keeps its old word:
/// `case new = "old"`.
@Suite("Stored words")
struct StoredWordsTests {
    @Test func everyWordStoredIsStillRead() {
        let changes: [[String]] = [
            changed(AdjustmentKind.self, "bump verify hold drop found"),
            changed(AppID.self, "liftTrack macroTrack knowledge hub"),
            changed(
                ActivityType.self,
                "running cycling spin swimming rowing walking hiking stairs bjj muayThai boxing wrestling judo mma yoga "
                    + "hotYoga pilates mobility hiit climbing teamSport racquet dance strength other"
            ),
            changed(BiologicalSex.self, "male female unspecified"),
            changed(BlockKind.self, "assessment neutral standard minimumEffective"),
            changed(BodySide.self, "left right both"),
            changed(CalibrationObservation.Source.self, "repOut laterSet verification"),
            changed(DistanceUnit.self, "km mile"),
            changed(EnduranceBenchmark.self, "row2k bike12min stairs10min run2_4k"),
            changed(
                Equipment.self,
                "barbell ezBar trapBar smith dumbbell kettlebell cable machine plateLoaded bodyweight band rower bike "
                    + "stairClimber treadmill"
            ),
            changed(EquipmentAccess.self, "fullGym homeGym hotelGym bodyweightOnly"),
            changed(FatigueStatus.self, "fresh productive strained overreached"),
            changed(FFMIBand.self, "lotsOfRoom someRoom nearCeiling"),
            changed(FoodControl.self, "cooking mixed eatingOut"),
            changed(IllnessKind.self, "aboveNeck systemic"),
            changed(InjurySeverity.self, "mild moderate severe"),
            changed(Joint.self, "neck shoulder elbow wrist upperBack lowerBack hip knee ankle"),
            changed(LengthUnit.self, "cm inch"),
            changed(MartialArtsClass.self, "technique drilling sparring openMat conditioning"),
            changed(MobilityTarget.self, "hips ankles hamstrings shoulders thoracicSpine"),
            changed(MobilityTest.self, "hip9090 deepSquatHold kneeToWall sitAndReach overheadReach kneeToWallFist toeTouch openBook"),
            changed(Muscle.Region.self, "push pull legs core"),
            changed(OutcomeGoal.self, "leaner biggerAndStronger stronger fitter moreMobile healthier"),
            changed(PhaseKind.self, "cut miniCut maintenance dietBreak reverseDiet recomp leanBulk"),
            changed(PhaseSource.self, "macroTrack selfReported assumed"),
            changed(PhysiqueRegion.self, "shoulders chest back arms core glutes thighs calves"),
            changed(Processing.self, "1 2 3 4"),
            changed(ProgressionMode.self, "findingWeight load reps deload"),
            changed(ProportionTargets.self, "vTaper hourglass leannessOnly off"),
            changed(QuestStatus.self, "open done skipped"),
            changed(SelfReportedPhase.self, "cutting maintaining bulking notSure"),
            changed(SessionKind.self, "strength conditioning mobility benchmark activity nutrition"),
            changed(SetKind.self, "warmup working findingWeight repOut deload fast"),
            changed(SetRating.self, "green orange red"),
            changed(SetStyle.self, "restPause dropSet"),
            changed(StallReport.Reading.self, "expectedInDeficit recovery programming"),
            changed(StatKind.self, "strength physique endurance vitality agility discipline"),
            changed(StrengthCategory.self, "squat floorPull horizontalPress inclinePress verticalPress verticalPull horizontalPull"),
            changed(StrengthCategory.Region.self, "lower upperPush upperPull"),
            changed(SupplementFacts.Source.self, "dsld label custom"),
            changed(TimeOfDay.self, "morning midday evening"),
            changed(TrainingExperience.self, "novice intermediate experienced"),
            changed(TrainingPriority.Source.self, "strength physique agility endurance hub person"),
            changed(Trajectory.self, "ahead onPace stalled regressing notEnoughData"),
            changed(Weekday.self, "1 2 3 4 5 6 7"),
            changed(WeightUnit.self, "kg lb"),
        ]
        #expect(changes.flatMap(\.self) == [])
    }

    @Test(arguments: [
        #"{"vacation":{}}"#,
        #"{"crunch":{"_0":{"equipment":"hotelGym","exemptFromDiscipline":true,"food":"eatingOut","minutesAvailable":20}}}"#,
        #"{"illness":{"_0":"systemic"}}"#,
        #"{"injury":{"_0":{"allowed":["leg-press"],"note":"","parts":[{"joint":"knee","side":"left"}],"removed":["db-lunge"],"severity":"mild"}}}"#,
    ])
    func aLifeModeIsStoredAsItWas(json: String) {
        #expect(same(LifeModeKind.self, json))
    }

    @Test(arguments: [
        #"{"category":{"_0":"squat"}}"#, #"{"region":{"_0":"upperPull"}}"#, #"{"physique":{"_0":"glutes"}}"#, #"{"mobility":{"_0":"hips"}}"#,
        #"{"conditioning":{}}"#,
    ])
    func aPriorityIsStoredAsItWas(json: String) {
        #expect(same(TrainingPriority.Target.self, json))
    }

    @Test(arguments: [
        #"{"health":{"_0":"00000000-0000-0000-0000-000000000001","sourceName":"Watch"}}"#, #"{"manual":{}}"#,
        #"{"declared":{"_0":"00000000-0000-0000-0000-000000000002"}}"#,
    ])
    func whereAnActivityCameFromIsStoredAsItWas(json: String) {
        #expect(same(ActivitySource.self, json))
    }

    /// What a score's change is over goes to the Watch with the scores and is kept there with the session.
    @Test(arguments: [
        #"{"thisMonth":{}}"#, #"{"thisYear":{}}"#, #"{"sinceCheckIn":{}}"#, #"{"since":{"month":"2026-08-01","withYear":true}}"#,
    ])
    func whatAChangeIsOverIsStoredAsItWas(json: String) {
        #expect(same(ScoreChange.Period.self, json))
    }

    /// What's wrong with `words`, each as an app has stored it: one that isn't read any more, or is written differently, and a case that isn't
    /// among them, so that it's listed here before anything is stored with it.
    private func changed<T: Codable & CaseIterable & RawRepresentable>(_ type: T.Type, _ words: String) -> [String] {
        let listed = words.split(separator: " ").map(String.init)
        let name = String(reflecting: type)
        let lost = listed.map { Int($0) == nil ? "\"\($0)\"" : $0 }.filter { word in
            let read = try? JSONDecoder().decode([T].self, from: Data("[\(word)]".utf8))
            return read.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) } != "[\(word)]"
        }
        let new = T.allCases.map { "\($0.rawValue)" }.filter { !listed.contains($0) }
        return lost.map { "\(name) \($0) isn't read any more: keep the old word, `case new = \($0)`" }
            + new.map { "\(name) \($0) is new: list it here" }
    }

    /// Whether JSON with something inside its word is still read and written as it is. Such a type can't list its cases: a new one is added to its
    /// test by hand. A renamed one keeps its old word in `CodingKeys`.
    private func same<T: Codable>(_ type: T.Type, _ json: String) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let read = try? JSONDecoder().decode([T].self, from: Data("[\(json)]".utf8))
        return read.flatMap { try? encoder.encode($0) }.map { String(decoding: $0, as: UTF8.self) } == "[\(json)]"
    }
}
