/// How to do an exercise: its positions in order, each a drawing and the sentence that goes with it.
public struct ExerciseGuide: Hashable, Sendable {
    public struct Step: Hashable, Sendable {
        /// The drawing's name, "wall-slides-1": the exercise's id and the step's number.
        public let drawing: String
        public let text: String
    }

    public let exerciseID: String
    public let steps: [Step]

    private init(_ exerciseID: String, _ sentences: [String]) {
        self.exerciseID = exerciseID
        steps = sentences.enumerated().map { Step(drawing: "\(exerciseID)-\($0.offset + 1)", text: $0.element) }
    }

    /// Every guide, in library order.
    public static let all: [ExerciseGuide] = [
        ExerciseGuide(
            "hip-90-90-switches",
            [
                "Sit tall with your feet wide and both knees down to one side.",
                "Lift both knees over the top. Keep your hands off the floor.",
                "Lower them to the other side, then go back.",
            ]),
        ExerciseGuide(
            "couch-stretch",
            [
                "Back knee in the corner, shin up the wall, front foot flat. Lean forward to start.",
                "Squeeze your back glute and come up tall, ribs down. Feel it down the front of your back thigh.",
            ]),
        ExerciseGuide(
            "wall-slides",
            [
                "Stand with your back flat on the wall, elbows bent, backs of your hands touching it.",
                "Slide your arms up until they're nearly straight. Keep your ribs down and your hands on the wall.",
            ]),
        ExerciseGuide(
            "cat-cow",
            [
                "Hands under your shoulders, knees under your hips. Push the floor away and round your whole back.",
                "Let your belly sink, lift your chest and look up.",
            ]),
        ExerciseGuide(
            "worlds-greatest-stretch",
            [
                "Step into a long lunge and lower your elbow towards the inside of your front foot.",
                "Turn your chest open and reach that arm to the ceiling.",
                "Put both hands down, then push your hips back until your front leg is straight.",
            ]),
    ]

    /// Looked up from view bodies, so it's a dictionary, not a scan.
    private static let byID: [String: ExerciseGuide] = Dictionary(uniqueKeysWithValues: all.map { ($0.exerciseID, $0) })

    /// Nil for an exercise with no drawings yet.
    public static func of(_ exerciseID: String) -> ExerciseGuide? { byID[exerciseID] }

    /// The drawing that stands for the whole drill: its last step's, the drill finished. Nil without a guide.
    public static func still(of exerciseID: String) -> String? { of(exerciseID)?.steps.last?.drawing }
}
