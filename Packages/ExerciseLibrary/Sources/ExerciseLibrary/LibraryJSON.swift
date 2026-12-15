// Written by Scripts/build_library.py from its tables. Do not edit it: change the script and rerun it.
// swift-format-ignore-file

let libraryJSON = #"""
[
 {
  "id": "barbell-bench-press",
  "name": "Barbell Bench Press",
  "aliases": [
   "Bench Press",
   "Flat Bench Press",
   "BB Bench"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "barbell",
  "apparatus": [
   "bench",
   "rack"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.5,
   "stimulus": 0.85,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "horizontalPress",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pin shoulder blades back; touch low chest; drive feet into the floor.",
  "custom": false
 },
 {
  "id": "barbell-bench-press-paused",
  "name": "Paused Bench Press",
  "aliases": [
   "Pause Bench"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "barbell",
  "apparatus": [
   "bench",
   "rack"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "horizontalPress",
   "factor": 1.05
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 4,
    "upper": 8
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold a still one-count pause on the chest, then press without bouncing.",
  "custom": false
 },
 {
  "id": "barbell-decline-bench-press",
  "name": "Decline Barbell Bench Press",
  "aliases": [
   "Decline Bench Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "barbell",
  "apparatus": [
   "bench",
   "rack"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lock legs in; lower to the lower chest and press back over the shoulders.",
  "custom": false
 },
 {
  "id": "db-bench-press",
  "name": "Dumbbell Bench Press",
  "aliases": [
   "DB Bench Press",
   "Flat Dumbbell Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.45,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "horizontalPress",
   "factor": 2.4
  },
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lower to chest level for a deep stretch; press up and slightly in.",
  "custom": false
 },
 {
  "id": "db-decline-bench-press",
  "name": "Decline Dumbbell Press",
  "aliases": [
   "Decline DB Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.4,
   "stimulus": 0.8,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep shoulders pinned to the bench; lower wide and press to lockout.",
  "custom": false
 },
 {
  "id": "db-bench-press-single",
  "name": "Single-Arm Dumbbell Bench Press",
  "aliases": [
   "One-Arm Dumbbell Bench Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.4,
   "stimulus": 0.75,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Brace hard so hips stay level; lower to a full stretch and press.",
  "custom": false
 },
 {
  "id": "db-floor-press",
  "name": "Dumbbell Floor Press",
  "aliases": [],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.35,
   "stimulus": 0.7,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Let upper arms touch the floor softly, pause, then press.",
  "custom": false
 },
 {
  "id": "db-squeeze-press",
  "name": "Dumbbell Squeeze Press",
  "aliases": [
   "Crush Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.25,
   "local": 0.35,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Press the dumbbells together hard the whole rep as you lower and press.",
  "custom": false
 },
 {
  "id": "smith-bench-press",
  "name": "Smith Machine Bench Press",
  "aliases": [
   "Smith Bench Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "smith",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Set the bench so the bar lands on low chest; stack wrists over elbows.",
  "custom": false
 },
 {
  "id": "machine-chest-press",
  "name": "Machine Chest Press",
  "aliases": [
   "Chest Press Machine",
   "Seated Chest Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Set handles at mid-chest; keep shoulder blades back and press smoothly.",
  "custom": false
 },
 {
  "id": "plate-loaded-chest-press",
  "name": "Plate-Loaded Chest Press",
  "aliases": [
   "Hammer Strength Chest Press",
   "Iso-Lateral Chest Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Adjust the seat so handles line up with mid-chest; drive through the palms.",
  "custom": false
 },
 {
  "id": "plate-loaded-decline-press",
  "name": "Plate-Loaded Decline Press",
  "aliases": [
   "Hammer Strength Decline Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Drive the handles down and forward along the arc; keep shoulders pinned.",
  "custom": false
 },
 {
  "id": "cable-chest-press",
  "name": "Cable Chest Press",
  "aliases": [
   "Standing Cable Press"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.25,
   "local": 0.35,
   "stimulus": 0.7,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stagger your stance; press handles forward and together at chest height.",
  "custom": false
 },
 {
  "id": "push-up",
  "name": "Push-Up",
  "aliases": [
   "Press-Up",
   "Weighted Push-Up"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.35,
   "stimulus": 0.7,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 20
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold a straight line from head to heels; lower until the chest nearly touches.",
  "custom": false
 },
 {
  "id": "deficit-push-up",
  "name": "Deficit Push-Up",
  "aliases": [
   "Push-Up on Handles"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.22,
   "local": 0.4,
   "stimulus": 0.75,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hands on handles or plates so the chest sinks below hand level.",
  "custom": false
 },
 {
  "id": "barbell-incline-bench-press",
  "name": "Incline Barbell Bench Press",
  "aliases": [
   "Incline Bench Press",
   "Incline Bench"
  ],
  "kind": "strength",
  "pattern": "inclinePress",
  "equipment": "barbell",
  "apparatus": [
   "bench",
   "rack"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.5,
   "stimulus": 0.85,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "inclinePress",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Set the bench near 30°; lower to the upper chest with elbows slightly tucked.",
  "custom": false
 },
 {
  "id": "db-incline-bench-press",
  "name": "Incline Dumbbell Press",
  "aliases": [
   "Incline DB Press",
   "Incline Dumbbell Bench Press"
  ],
  "kind": "strength",
  "pattern": "inclinePress",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.42,
   "local": 0.45,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "inclinePress",
   "factor": 2.4
  },
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Bench at 30–45°; lower to a deep stretch beside the upper chest, then press.",
  "custom": false
 },
 {
  "id": "db-low-incline-press",
  "name": "Low-Incline Dumbbell Press",
  "aliases": [
   "15-Degree Dumbbell Press"
  ],
  "kind": "strength",
  "pattern": "inclinePress",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.42,
   "local": 0.45,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Bench at 15–20°; keep elbows about 45° from the torso; control the stretch.",
  "custom": false
 },
 {
  "id": "smith-incline-press",
  "name": "Smith Machine Incline Press",
  "aliases": [
   "Smith Incline Bench Press"
  ],
  "kind": "strength",
  "pattern": "inclinePress",
  "equipment": "smith",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Position the bench so the bar touches the upper chest; control each descent.",
  "custom": false
 },
 {
  "id": "machine-incline-chest-press",
  "name": "Incline Machine Chest Press",
  "aliases": [
   "Incline Chest Press Machine"
  ],
  "kind": "strength",
  "pattern": "inclinePress",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.33,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep the chest up and shoulders down; take a full stretch at the bottom.",
  "custom": false
 },
 {
  "id": "plate-loaded-incline-press",
  "name": "Plate-Loaded Incline Press",
  "aliases": [
   "Hammer Strength Incline Press",
   "Iso-Lateral Incline Press"
  ],
  "kind": "strength",
  "pattern": "inclinePress",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep the upper back tight on the pad; let hands travel back for a deep stretch.",
  "custom": false
 },
 {
  "id": "pec-deck",
  "name": "Pec Deck",
  "aliases": [
   "Machine Fly",
   "Pec Fly",
   "Butterfly Machine"
  ],
  "kind": "strength",
  "pattern": "chestFly",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep a slight elbow bend; squeeze the handles together and control the stretch.",
  "custom": false
 },
 {
  "id": "cable-crossover",
  "name": "Cable Crossover",
  "aliases": [
   "High-to-Low Cable Fly",
   "Cable Crossovers"
  ],
  "kind": "strength",
  "pattern": "chestFly",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pulleys high; sweep hands down and together in front of the hips.",
  "custom": false
 },
 {
  "id": "cable-fly",
  "name": "Cable Fly",
  "aliases": [
   "Standing Cable Fly",
   "Mid Cable Fly"
  ],
  "kind": "strength",
  "pattern": "chestFly",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pulleys at shoulder height; hug a wide arc and meet hands at mid-chest.",
  "custom": false
 },
 {
  "id": "cable-fly-low-to-high",
  "name": "Low-to-High Cable Fly",
  "aliases": [
   "Low Cable Fly",
   "Upper Chest Cable Fly"
  ],
  "kind": "strength",
  "pattern": "chestFly",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pulleys low; scoop hands up and in to upper-chest height, palms up.",
  "custom": false
 },
 {
  "id": "cable-fly-single",
  "name": "Single-Arm Cable Fly",
  "aliases": [
   "One-Arm Cable Fly"
  ],
  "kind": "strength",
  "pattern": "chestFly",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand side-on; sweep one arm across the body just past the midline.",
  "custom": false
 },
 {
  "id": "cable-fly-incline",
  "name": "Incline Cable Fly",
  "aliases": [
   "Incline Bench Cable Fly"
  ],
  "kind": "strength",
  "pattern": "chestFly",
  "equipment": "cable",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Bench at 30° between low pulleys; open wide, then bring hands over upper chest.",
  "custom": false
 },
 {
  "id": "db-fly",
  "name": "Dumbbell Fly",
  "aliases": [
   "Flat Dumbbell Fly",
   "DB Fly"
  ],
  "kind": "strength",
  "pattern": "chestFly",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.4,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Soft elbows; lower in a wide arc until the chest stretches, then hug up.",
  "custom": false
 },
 {
  "id": "db-incline-fly",
  "name": "Incline Dumbbell Fly",
  "aliases": [
   "Incline DB Fly"
  ],
  "kind": "strength",
  "pattern": "chestFly",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.4,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Bench at 30°; open wide with a fixed elbow bend; stop before dumbbells touch.",
  "custom": false
 },
 {
  "id": "chest-dip",
  "name": "Chest Dip",
  "aliases": [
   "Weighted Dip",
   "Forward-Lean Dip"
  ],
  "kind": "strength",
  "pattern": "dip",
  "equipment": "bodyweight",
  "apparatus": [
   "dipStation"
  ],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.5,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lean forward, let elbows flare slightly, and descend until the chest stretches.",
  "custom": false
 },
 {
  "id": "assisted-dip",
  "name": "Assisted Dip",
  "aliases": [
   "Assisted Dip Machine"
  ],
  "kind": "strength",
  "pattern": "dip",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.25,
   "local": 0.4,
   "stimulus": 0.75,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "assisted",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Kneel on the pad; lower until shoulders dip below elbows, then press up.",
  "custom": false
 },
 {
  "id": "barbell-row",
  "name": "Barbell Row",
  "aliases": [
   "Bent-Over Row",
   "Barbell Bent-Over Row",
   "BB Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.6,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "strength": {
   "category": "horizontalPull",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hinge to about 45°, brace, and row the bar to the lower ribs.",
  "custom": false
 },
 {
  "id": "pendlay-row",
  "name": "Pendlay Row",
  "aliases": [],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.6,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "strength": {
   "category": "horizontalPull",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Torso near parallel; pull each rep explosively from a dead stop on the floor.",
  "custom": false
 },
 {
  "id": "barbell-row-underhand",
  "name": "Underhand Barbell Row",
  "aliases": [
   "Yates Row",
   "Reverse-Grip Barbell Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.6,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Supinated grip, torso fairly upright; drive the elbows back toward the hips.",
  "custom": false
 },
 {
  "id": "t-bar-row",
  "name": "T-Bar Row",
  "aliases": [
   "Landmine Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "barbell",
  "apparatus": [
   "landmine"
  ],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Straddle the bar, hinge with a flat back, and pull the handle to the chest.",
  "custom": false
 },
 {
  "id": "t-bar-row-chest-supported",
  "name": "Chest-Supported T-Bar Row",
  "aliases": [
   "Machine T-Bar Row",
   "Lying T-Bar Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep the chest glued to the pad; drive elbows back and squeeze the shoulder blades.",
  "custom": false
 },
 {
  "id": "seal-row",
  "name": "Barbell Seal Row",
  "aliases": [
   "Seal Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "barbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.5
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lie prone on a high bench; row the bar to the bench without lifting the chest.",
  "custom": false
 },
 {
  "id": "db-seal-row",
  "name": "Dumbbell Seal Row",
  "aliases": [],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lie flat on a raised bench and row both dumbbells up, elbows at about 45°.",
  "custom": false
 },
 {
  "id": "chest-supported-db-row",
  "name": "Chest-Supported Dumbbell Row",
  "aliases": [
   "Incline Dumbbell Row",
   "Incline Bench Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Chest on an incline bench; let the shoulder blades reach, then row.",
  "custom": false
 },
 {
  "id": "db-row-single",
  "name": "Single-Arm Dumbbell Row",
  "aliases": [
   "One-Arm Dumbbell Row",
   "DB Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "safeToFail",
  "strength": {
   "category": "horizontalPull",
   "factor": 2.2
  },
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Brace on a bench; pull the dumbbell toward the hip, not straight up.",
  "custom": false
 },
 {
  "id": "db-row-bent-over",
  "name": "Bent-Over Dumbbell Row",
  "aliases": [
   "Two-Arm Dumbbell Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.35
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hinge with a neutral spine and row both dumbbells to the lower ribs.",
  "custom": false
 },
 {
  "id": "meadows-row",
  "name": "Meadows Row",
  "aliases": [],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "barbell",
  "apparatus": [
   "landmine"
  ],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand perpendicular to a landmine; row the sleeve high with the elbow flared.",
  "custom": false
 },
 {
  "id": "cable-row",
  "name": "Seated Cable Row",
  "aliases": [
   "Cable Row",
   "Seated Row",
   "V-Grip Cable Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Sit tall, let the shoulders reach forward, then pull the handle to the stomach.",
  "custom": false
 },
 {
  "id": "cable-row-wide",
  "name": "Wide-Grip Cable Row",
  "aliases": [
   "Wide-Grip Seated Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Use a wide bar, flare the elbows, and pull to the lower chest.",
  "custom": false
 },
 {
  "id": "cable-row-single",
  "name": "Single-Arm Cable Row",
  "aliases": [
   "One-Arm Cable Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.22,
   "local": 0.35,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Reach long at the front, then drive the elbow back past the torso.",
  "custom": false
 },
 {
  "id": "machine-row",
  "name": "Seated Row Machine",
  "aliases": [
   "Machine Row",
   "Chest-Supported Machine Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.28,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Chest on the pad; pull until elbows pass the torso, then reach forward.",
  "custom": false
 },
 {
  "id": "plate-loaded-row",
  "name": "Plate-Loaded Row",
  "aliases": [
   "Hammer Strength Row",
   "Iso-Lateral Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep the chest on the pad and row each handle to the side of the ribs.",
  "custom": false
 },
 {
  "id": "plate-loaded-low-row",
  "name": "Plate-Loaded Low Row",
  "aliases": [
   "Hammer Strength Low Row",
   "Iso-Lateral Low Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pull low and toward the hips, keeping the elbows close to the body.",
  "custom": false
 },
 {
  "id": "smith-row",
  "name": "Smith Machine Row",
  "aliases": [
   "Smith Bent-Over Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "smith",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.45,
   "stimulus": 0.75,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hinge with a flat back; pull the bar to the lower ribs along the track.",
  "custom": false
 },
 {
  "id": "inverted-row",
  "name": "Inverted Row",
  "aliases": [
   "Bodyweight Row",
   "Australian Pull-Up"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "bodyweight",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.35,
   "stimulus": 0.7,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Body rigid like a plank; pull the chest to the bar and lower under control.",
  "custom": false
 },
 {
  "id": "band-row",
  "name": "Band Row",
  "aliases": [
   "Banded Row"
  ],
  "kind": "strength",
  "pattern": "horizontalRow",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "upperBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Anchor the band at chest height; squeeze the shoulder blades as elbows go back.",
  "custom": false
 },
 {
  "id": "lat-pulldown",
  "name": "Lat Pulldown",
  "aliases": [
   "Pulldown",
   "Wide-Grip Pulldown",
   "Wide-Grip Lat Pulldown"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Thighs locked under the pad; pull the bar to the upper chest, elbows to your sides.",
  "custom": false
 },
 {
  "id": "lat-pulldown-close-grip",
  "name": "Close-Grip Pulldown",
  "aliases": [
   "V-Bar Pulldown",
   "Close-Grip Lat Pulldown",
   "V-Grip Pulldown"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lean back slightly and pull the handle to the chest with elbows tight.",
  "custom": false
 },
 {
  "id": "lat-pulldown-neutral",
  "name": "Neutral-Grip Pulldown",
  "aliases": [
   "Neutral-Grip Lat Pulldown",
   "Parallel-Grip Pulldown"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Use a wide parallel-grip bar; drive the elbows down toward the back pockets.",
  "custom": false
 },
 {
  "id": "lat-pulldown-underhand",
  "name": "Underhand Pulldown",
  "aliases": [
   "Reverse-Grip Pulldown",
   "Supinated Pulldown"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Shoulder-width underhand grip; pull to the upper chest, elbows in front.",
  "custom": false
 },
 {
  "id": "lat-pulldown-single",
  "name": "Single-Arm Cable Pulldown",
  "aliases": [
   "Single-Arm Lat Pulldown",
   "One-Arm Pulldown"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Reach high for a full stretch, then pull the elbow down to the hip.",
  "custom": false
 },
 {
  "id": "machine-pulldown",
  "name": "Machine Pulldown",
  "aliases": [
   "Pulldown Machine",
   "Selectorized Pulldown"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Set the pad snug on the thighs; pull handles to the shoulders and control the rise.",
  "custom": false
 },
 {
  "id": "plate-loaded-pulldown",
  "name": "Plate-Loaded Pulldown",
  "aliases": [
   "Hammer Strength Pulldown",
   "Iso-Lateral Pulldown"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lean slightly into the stretch, then pull the elbows down and back.",
  "custom": false
 },
 {
  "id": "plate-loaded-high-row",
  "name": "Plate-Loaded High Row",
  "aliases": [
   "Hammer Strength High Row",
   "Iso-Lateral High Row"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pull the handles down and back toward the hips; stretch fully at the top.",
  "custom": false
 },
 {
  "id": "pull-up",
  "name": "Pull-Up",
  "aliases": [
   "Wide-Grip Pull-Up",
   "Weighted Pull-Up"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "bodyweight",
  "apparatus": [
   "pullUpBar"
  ],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.5,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "safeToFail",
  "strength": {
   "category": "verticalPull",
   "factor": 1.0
  },
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Start from a dead hang; pull the chest toward the bar without kipping.",
  "custom": false
 },
 {
  "id": "chin-up",
  "name": "Chin-Up",
  "aliases": [
   "Weighted Chin-Up",
   "Underhand Pull-Up"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "bodyweight",
  "apparatus": [
   "pullUpBar"
  ],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.5,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "safeToFail",
  "strength": {
   "category": "verticalPull",
   "factor": 0.95
  },
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Palms facing you, shoulder-width; pull until the chin clears the bar.",
  "custom": false
 },
 {
  "id": "neutral-grip-pull-up",
  "name": "Neutral-Grip Pull-Up",
  "aliases": [
   "Hammer-Grip Pull-Up",
   "Parallel-Grip Pull-Up"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "bodyweight",
  "apparatus": [
   "pullUpBar"
  ],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.5,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "safeToFail",
  "strength": {
   "category": "verticalPull",
   "factor": 0.97
  },
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Palms facing each other; lead with the chest and control the descent.",
  "custom": false
 },
 {
  "id": "assisted-pull-up",
  "name": "Assisted Pull-Up",
  "aliases": [
   "Assisted Chin-Up",
   "Assisted Pull-Up Machine"
  ],
  "kind": "strength",
  "pattern": "verticalPull",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "assisted",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Use enough assistance to reach full range with a smooth tempo.",
  "custom": false
 },
 {
  "id": "straight-arm-pulldown",
  "name": "Straight-Arm Pulldown",
  "aliases": [
   "Cable Pullover",
   "Straight-Arm Cable Pulldown",
   "Rope Pullover"
  ],
  "kind": "strength",
  "pattern": "pullover",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hinge slightly with arms nearly straight; sweep the bar or rope to the thighs.",
  "custom": false
 },
 {
  "id": "db-pullover",
  "name": "Dumbbell Pullover",
  "aliases": [
   "DB Pullover"
  ],
  "kind": "strength",
  "pattern": "pullover",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   },
   {
    "muscle": "chest",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.35,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders",
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "Lower the dumbbell behind the head with soft elbows until the lats stretch.",
  "custom": false
 },
 {
  "id": "machine-pullover",
  "name": "Machine Pullover",
  "aliases": [
   "Pullover Machine",
   "Nautilus Pullover"
  ],
  "kind": "strength",
  "pattern": "pullover",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Drive through the elbow pads in an arc until the bar reaches the stomach.",
  "custom": false
 },
 {
  "id": "barbell-shrug",
  "name": "Barbell Shrug",
  "aliases": [],
  "kind": "strength",
  "pattern": "shrug",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "traps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand tall and lift the shoulders straight up toward the ears; pause briefly.",
  "custom": false
 },
 {
  "id": "db-shrug",
  "name": "Dumbbell Shrug",
  "aliases": [
   "DB Shrug"
  ],
  "kind": "strength",
  "pattern": "shrug",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "traps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Dumbbells at your sides; shrug straight up, hold a beat, lower slowly.",
  "custom": false
 },
 {
  "id": "db-shrug-incline",
  "name": "Incline Dumbbell Shrug",
  "aliases": [
   "Chest-Supported Shrug"
  ],
  "kind": "strength",
  "pattern": "shrug",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "traps",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Chest down on an incline bench; pull the shoulder blades up and together.",
  "custom": false
 },
 {
  "id": "smith-shrug",
  "name": "Smith Machine Shrug",
  "aliases": [
   "Smith Shrug"
  ],
  "kind": "strength",
  "pattern": "shrug",
  "equipment": "smith",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "traps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand close to the bar; lift the shoulders straight up without rolling them.",
  "custom": false
 },
 {
  "id": "trap-bar-shrug",
  "name": "Trap Bar Shrug",
  "aliases": [
   "Hex Bar Shrug"
  ],
  "kind": "strength",
  "pattern": "shrug",
  "equipment": "trapBar",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "traps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand in the center of the bar and shrug high with the arms long.",
  "custom": false
 },
 {
  "id": "machine-shrug",
  "name": "Machine Shrug",
  "aliases": [
   "Shrug Machine"
  ],
  "kind": "strength",
  "pattern": "shrug",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "traps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep the arms relaxed like hooks; lift from the traps, not the biceps.",
  "custom": false
 },
 {
  "id": "cable-shrug",
  "name": "Cable Shrug",
  "aliases": [],
  "kind": "strength",
  "pattern": "shrug",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "traps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand between low pulleys; shrug up and slightly back, pausing at the top.",
  "custom": false
 },
 {
  "id": "barbell-overhead-press",
  "name": "Overhead Press",
  "aliases": [
   "OHP",
   "Military Press",
   "Standing Barbell Press",
   "Strict Press"
  ],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "strength": {
   "category": "verticalPress",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Squeeze the glutes, press in a straight line, and push the head through at lockout.",
  "custom": false
 },
 {
  "id": "barbell-seated-overhead-press",
  "name": "Seated Barbell Overhead Press",
  "aliases": [
   "Seated Military Press"
  ],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "barbell",
  "apparatus": [
   "bench",
   "rack"
  ],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.42,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "verticalPress",
   "factor": 0.95
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Sit upright with the back supported; lower to the chin and press overhead.",
  "custom": false
 },
 {
  "id": "push-press",
  "name": "Push Press",
  "aliases": [],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.5,
   "stimulus": 0.7,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Dip a few inches at the knees, drive up, and finish the press with the arms.",
  "custom": false
 },
 {
  "id": "db-shoulder-press",
  "name": "Seated Dumbbell Shoulder Press",
  "aliases": [
   "Dumbbell Shoulder Press",
   "DB Shoulder Press",
   "Dumbbell Overhead Press"
  ],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.45,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "verticalPress",
   "factor": 2.5
  },
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lower until the dumbbells reach ear level; press up without clanking them.",
  "custom": false
 },
 {
  "id": "db-shoulder-press-standing",
  "name": "Standing Dumbbell Shoulder Press",
  "aliases": [
   "Standing DB Press"
  ],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.42,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "verticalPress",
   "factor": 2.5
  },
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Brace abs and glutes; press straight up without leaning back.",
  "custom": false
 },
 {
  "id": "db-shoulder-press-single",
  "name": "Single-Arm Dumbbell Shoulder Press",
  "aliases": [
   "One-Arm Dumbbell Press"
  ],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.8,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Resist leaning sideways; press one dumbbell straight overhead.",
  "custom": false
 },
 {
  "id": "arnold-press",
  "name": "Arnold Press",
  "aliases": [],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.38,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Start with palms facing you; rotate them outward as you press overhead.",
  "custom": false
 },
 {
  "id": "smith-overhead-press",
  "name": "Smith Machine Shoulder Press",
  "aliases": [
   "Smith Overhead Press",
   "Smith Military Press"
  ],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "smith",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Set the bench slightly behind the bar path; lower to chin level and press.",
  "custom": false
 },
 {
  "id": "machine-shoulder-press",
  "name": "Machine Shoulder Press",
  "aliases": [
   "Shoulder Press Machine"
  ],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Seat so the handles start at shoulder height; press up without shrugging.",
  "custom": false
 },
 {
  "id": "plate-loaded-shoulder-press",
  "name": "Plate-Loaded Shoulder Press",
  "aliases": [
   "Hammer Strength Shoulder Press",
   "Iso-Lateral Shoulder Press"
  ],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep the back on the pad and ribs down; press through the full range.",
  "custom": false
 },
 {
  "id": "landmine-press",
  "name": "Landmine Press",
  "aliases": [
   "Single-Arm Landmine Press"
  ],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "barbell",
  "apparatus": [
   "landmine"
  ],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "chest",
    "weight": 0.5
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.75,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold the sleeve at the shoulder and press up and forward along the arc.",
  "custom": false
 },
 {
  "id": "pike-push-up",
  "name": "Pike Push-Up",
  "aliases": [],
  "kind": "strength",
  "pattern": "verticalPress",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.35,
   "stimulus": 0.65,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hips high; lower the head just ahead of the hands, then press back up.",
  "custom": false
 },
 {
  "id": "db-front-raise",
  "name": "Dumbbell Front Raise",
  "aliases": [
   "Front Raise"
  ],
  "kind": "strength",
  "pattern": "frontRaise",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.25,
   "stimulus": 0.6,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Raise to shoulder height with a slight elbow bend; lower slowly.",
  "custom": false
 },
 {
  "id": "cable-front-raise",
  "name": "Cable Front Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "frontRaise",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.25,
   "stimulus": 0.6,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Face away from a low pulley; raise the handle to eye level with a long arm.",
  "custom": false
 },
 {
  "id": "db-lateral-raise",
  "name": "Dumbbell Lateral Raise",
  "aliases": [
   "Lateral Raise",
   "Side Raise",
   "DB Lateral Raise"
  ],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lead with the elbows and raise out to the sides to shoulder height, no swing.",
  "custom": false
 },
 {
  "id": "db-lateral-raise-seated",
  "name": "Seated Dumbbell Lateral Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Sit tall to remove momentum; raise out and slightly forward.",
  "custom": false
 },
 {
  "id": "db-lateral-raise-lean-away",
  "name": "Lean-Away Dumbbell Lateral Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold a post and lean away; raise the dumbbell out to the side.",
  "custom": false
 },
 {
  "id": "db-lateral-raise-lying",
  "name": "Lying Incline Lateral Raise",
  "aliases": [
   "Side-Lying Lateral Raise"
  ],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lie on your side on an incline bench; raise the arm up in a wide arc.",
  "custom": false
 },
 {
  "id": "db-y-raise",
  "name": "Dumbbell Y-Raise",
  "aliases": [
   "Incline Y-Raise",
   "Chest-Supported Y-Raise"
  ],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   },
   {
    "muscle": "traps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Chest on an incline bench; raise the dumbbells in a Y with thumbs up.",
  "custom": false
 },
 {
  "id": "cable-lateral-raise-single",
  "name": "Single-Arm Cable Lateral Raise",
  "aliases": [
   "Cable Lateral Raise",
   "One-Arm Cable Lateral Raise"
  ],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Set the pulley near hip height; sweep the handle out to shoulder level.",
  "custom": false
 },
 {
  "id": "cable-lateral-raise-lean-away",
  "name": "Lean-Away Cable Lateral Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold the frame and lean away; raise from the low pulley out to the side.",
  "custom": false
 },
 {
  "id": "cable-lateral-raise-behind-back",
  "name": "Behind-the-Back Cable Lateral Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Run the cable behind your back from the far side; raise the arm out wide.",
  "custom": false
 },
 {
  "id": "cable-y-raise",
  "name": "Cable Y-Raise",
  "aliases": [
   "Cross-Cable Y-Raise"
  ],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Cross the low cables and raise the hands up and out into a wide Y.",
  "custom": false
 },
 {
  "id": "machine-lateral-raise",
  "name": "Machine Lateral Raise",
  "aliases": [
   "Lateral Raise Machine"
  ],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Align shoulders with the pivot; drive the elbows out and up against the pads.",
  "custom": false
 },
 {
  "id": "band-lateral-raise",
  "name": "Band Lateral Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.2,
   "stimulus": 0.6,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 15,
    "upper": 25
   },
   "hypertrophy": {
    "lower": 15,
    "upper": 25
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand on the band; raise the arms out to the sides and control the return.",
  "custom": false
 },
 {
  "id": "barbell-upright-row",
  "name": "Barbell Upright Row",
  "aliases": [
   "Upright Row",
   "EZ-Bar Upright Row"
  ],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   },
   {
    "muscle": "traps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.35,
   "stimulus": 0.65,
   "failureMultiplier": 1.1
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Grip wider than the shoulders and lift the elbows to shoulder height.",
  "custom": false
 },
 {
  "id": "cable-upright-row",
  "name": "Cable Upright Row",
  "aliases": [],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   },
   {
    "muscle": "traps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Wide grip; pull the elbows up and out to shoulder height, bar close.",
  "custom": false
 },
 {
  "id": "db-upright-row",
  "name": "Dumbbell Upright Row",
  "aliases": [],
  "kind": "strength",
  "pattern": "lateralRaise",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "sideDelts",
    "weight": 1.0
   },
   {
    "muscle": "traps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lead with the elbows, pulling the dumbbells up the front of the body.",
  "custom": false
 },
 {
  "id": "reverse-pec-deck",
  "name": "Reverse Pec Deck",
  "aliases": [
   "Rear Delt Fly Machine",
   "Reverse Fly Machine",
   "Rear Delt Machine"
  ],
  "kind": "strength",
  "pattern": "rearDeltFly",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.2,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Arms slightly bent; sweep the handles back wide without pinching the blades.",
  "custom": false
 },
 {
  "id": "cable-rear-delt-fly",
  "name": "Cable Rear Delt Fly",
  "aliases": [
   "Cable Reverse Fly",
   "Reverse Cable Crossover"
  ],
  "kind": "strength",
  "pattern": "rearDeltFly",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.2,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Cross the cables at shoulder height and pull the hands apart in a wide arc.",
  "custom": false
 },
 {
  "id": "cable-rear-delt-fly-single",
  "name": "Single-Arm Cable Rear Delt Fly",
  "aliases": [],
  "kind": "strength",
  "pattern": "rearDeltFly",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.2,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pull across the body from the opposite pulley, moving the arm out and back.",
  "custom": false
 },
 {
  "id": "db-rear-delt-fly",
  "name": "Bent-Over Dumbbell Reverse Fly",
  "aliases": [
   "Rear Delt Fly",
   "Dumbbell Reverse Fly",
   "Rear Delt Raise"
  ],
  "kind": "strength",
  "pattern": "rearDeltFly",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.2,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hinge forward and raise the dumbbells out wide, pinkies leading.",
  "custom": false
 },
 {
  "id": "db-rear-delt-fly-chest-supported",
  "name": "Chest-Supported Reverse Fly",
  "aliases": [
   "Incline Rear Delt Fly"
  ],
  "kind": "strength",
  "pattern": "rearDeltFly",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.2,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Chest on an incline bench; raise the dumbbells out to the sides in a wide arc.",
  "custom": false
 },
 {
  "id": "db-rear-delt-row",
  "name": "Dumbbell Rear Delt Row",
  "aliases": [
   "Rear Delt Row"
  ],
  "kind": "strength",
  "pattern": "rearDeltFly",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Flare the elbow to 90° and row the dumbbell toward the upper chest.",
  "custom": false
 },
 {
  "id": "band-pull-apart",
  "name": "Band Pull-Apart",
  "aliases": [],
  "kind": "strength",
  "pattern": "rearDeltFly",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.2,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 15,
    "upper": 25
   },
   "hypertrophy": {
    "lower": 15,
    "upper": 25
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Arms straight at shoulder height; pull the band apart until it meets the chest.",
  "custom": false
 },
 {
  "id": "face-pull",
  "name": "Face Pull",
  "aliases": [
   "Cable Face Pull",
   "Rope Face Pull"
  ],
  "kind": "strength",
  "pattern": "facePull",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.2,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pull the rope toward the eyes, splitting the ends and rotating the hands back.",
  "custom": false
 },
 {
  "id": "band-face-pull",
  "name": "Band Face Pull",
  "aliases": [],
  "kind": "strength",
  "pattern": "facePull",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.2,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 15,
    "upper": 25
   },
   "hypertrophy": {
    "lower": 15,
    "upper": 25
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Anchor the band at face height; pull and spread the hands beside the ears.",
  "custom": false
 },
 {
  "id": "barbell-curl",
  "name": "Barbell Curl",
  "aliases": [
   "BB Curl",
   "Standing Barbell Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pin the elbows at your sides; curl without swinging the torso.",
  "custom": false
 },
 {
  "id": "ez-bar-curl",
  "name": "EZ-Bar Curl",
  "aliases": [
   "EZ Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "ezBar",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold the angled grips; curl up and lower all the way under control.",
  "custom": false
 },
 {
  "id": "ez-bar-preacher-curl",
  "name": "EZ-Bar Preacher Curl",
  "aliases": [
   "Preacher Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "ezBar",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.07,
   "local": 0.3,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Armpits snug on the pad; lower until the arms are nearly straight.",
  "custom": false
 },
 {
  "id": "db-preacher-curl-single",
  "name": "Single-Arm Dumbbell Preacher Curl",
  "aliases": [
   "Dumbbell Preacher Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.3,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Brace the upper arm on the pad and curl through a full stretch.",
  "custom": false
 },
 {
  "id": "machine-preacher-curl",
  "name": "Machine Preacher Curl",
  "aliases": [
   "Machine Curl",
   "Biceps Curl Machine"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.3,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Line the elbows up with the pivot; curl hard and resist on the way down.",
  "custom": false
 },
 {
  "id": "db-curl",
  "name": "Dumbbell Curl",
  "aliases": [
   "Alternating Dumbbell Curl",
   "DB Curl",
   "Dumbbell Biceps Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Turn the palms up as you curl; keep the elbows still near your sides.",
  "custom": false
 },
 {
  "id": "db-hammer-curl",
  "name": "Hammer Curl",
  "aliases": [
   "Dumbbell Hammer Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   },
   {
    "muscle": "forearms",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Palms face each other; curl without letting the elbows drift forward.",
  "custom": false
 },
 {
  "id": "cross-body-hammer-curl",
  "name": "Cross-Body Hammer Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   },
   {
    "muscle": "forearms",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Curl each dumbbell across the body toward the opposite shoulder.",
  "custom": false
 },
 {
  "id": "rope-hammer-curl",
  "name": "Cable Rope Hammer Curl",
  "aliases": [
   "Rope Hammer Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   },
   {
    "muscle": "forearms",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.07,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Neutral grip on the rope; curl up and pull the ends apart at the top.",
  "custom": false
 },
 {
  "id": "db-incline-curl",
  "name": "Incline Dumbbell Curl",
  "aliases": [
   "Incline Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.07,
   "local": 0.3,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Bench at 45–60°; let the arms hang behind the torso for a deep stretch.",
  "custom": false
 },
 {
  "id": "db-concentration-curl",
  "name": "Concentration Curl",
  "aliases": [
   "Dumbbell Concentration Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Brace the elbow on the inner thigh; curl and squeeze without moving the arm.",
  "custom": false
 },
 {
  "id": "db-spider-curl",
  "name": "Dumbbell Spider Curl",
  "aliases": [
   "Spider Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Chest on an incline bench, arms hanging straight down; curl with no swing.",
  "custom": false
 },
 {
  "id": "ez-bar-spider-curl",
  "name": "EZ-Bar Spider Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "ezBar",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lie chest-down on an incline bench and curl the bar with arms vertical.",
  "custom": false
 },
 {
  "id": "cable-curl",
  "name": "Cable Curl",
  "aliases": [
   "Cable Bar Curl",
   "Straight-Bar Cable Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.07,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand close to a low pulley; curl with the elbows fixed at your sides.",
  "custom": false
 },
 {
  "id": "cable-curl-single",
  "name": "Single-Arm Cable Curl",
  "aliases": [
   "One-Arm Cable Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Face the pulley and curl one handle while holding the elbow still.",
  "custom": false
 },
 {
  "id": "bayesian-curl",
  "name": "Bayesian Cable Curl",
  "aliases": [
   "Bayesian Curl",
   "Behind-the-Body Cable Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.25,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Face away from the pulley; let the arm trail behind you, then curl.",
  "custom": false
 },
 {
  "id": "cable-curl-high",
  "name": "Overhead Cable Curl",
  "aliases": [
   "High Cable Curl",
   "Double Biceps Cable Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Arms out at shoulder height between high pulleys; curl hands toward the head.",
  "custom": false
 },
 {
  "id": "zottman-curl",
  "name": "Zottman Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   },
   {
    "muscle": "forearms",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Curl palms up, rotate palms down at the top, then lower slowly.",
  "custom": false
 },
 {
  "id": "band-curl",
  "name": "Band Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.2,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand on the band and curl, squeezing hard where the tension peaks.",
  "custom": false
 },
 {
  "id": "cable-pushdown-rope",
  "name": "Rope Pushdown",
  "aliases": [
   "Triceps Rope Pushdown",
   "Rope Triceps Extension"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Elbows pinned to your sides; push down and spread the rope at the bottom.",
  "custom": false
 },
 {
  "id": "cable-pushdown-bar",
  "name": "Bar Pushdown",
  "aliases": [
   "Triceps Pushdown",
   "Straight-Bar Pushdown",
   "V-Bar Pushdown",
   "Cable Pushdown"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lean slightly forward, keep the elbows still, and press the bar to the thighs.",
  "custom": false
 },
 {
  "id": "cable-pushdown-single",
  "name": "Single-Arm Cable Pushdown",
  "aliases": [
   "One-Arm Pushdown"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Use a single handle; extend fully with the elbow tucked at your side.",
  "custom": false
 },
 {
  "id": "cable-overhead-extension",
  "name": "Overhead Cable Triceps Extension",
  "aliases": [
   "Overhead Rope Extension",
   "Cable Overhead Extension"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Face away from the pulley; let the rope reach behind the head, then extend.",
  "custom": false
 },
 {
  "id": "cable-overhead-extension-single",
  "name": "Single-Arm Overhead Cable Extension",
  "aliases": [],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Point the elbow up; lower the handle behind the head and extend fully.",
  "custom": false
 },
 {
  "id": "cable-cross-body-extension",
  "name": "Cross-Body Cable Extension",
  "aliases": [
   "Katana Extension"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pull from the opposite high pulley and extend the arm across the body.",
  "custom": false
 },
 {
  "id": "ez-bar-skull-crusher",
  "name": "EZ-Bar Skull Crusher",
  "aliases": [
   "Skull Crusher",
   "Skullcrusher",
   "Lying Triceps Extension"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "ezBar",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "wrist",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lower the bar just behind the head with the elbows angled slightly back.",
  "custom": false
 },
 {
  "id": "db-skull-crusher",
  "name": "Dumbbell Skull Crusher",
  "aliases": [
   "Dumbbell Lying Triceps Extension"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.09,
   "local": 0.35,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Palms facing in; lower the dumbbells beside the head, then extend.",
  "custom": false
 },
 {
  "id": "ez-bar-overhead-extension",
  "name": "EZ-Bar Overhead Triceps Extension",
  "aliases": [
   "French Press",
   "Overhead EZ-Bar Extension"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "ezBar",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep the elbows narrow; lower the bar behind the head for a deep stretch.",
  "custom": false
 },
 {
  "id": "db-overhead-extension",
  "name": "Dumbbell Overhead Triceps Extension",
  "aliases": [
   "Seated Dumbbell Triceps Extension",
   "Two-Hand Overhead Extension"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Cup one dumbbell with both hands; lower it deep behind the head, then extend.",
  "custom": false
 },
 {
  "id": "db-overhead-extension-single",
  "name": "Single-Arm Dumbbell Overhead Extension",
  "aliases": [],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep the elbow pointing up; lower behind the head and press to lockout.",
  "custom": false
 },
 {
  "id": "jm-press",
  "name": "JM Press",
  "aliases": [],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "barbell",
  "apparatus": [
   "bench",
   "rack"
  ],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.4,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 6,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lower the bar toward the chin by letting the elbows travel forward; press up.",
  "custom": false
 },
 {
  "id": "smith-jm-press",
  "name": "Smith Machine JM Press",
  "aliases": [
   "Smith JM Press"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "smith",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "wrist",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Let the elbows drift forward as the bar drops toward the upper chest.",
  "custom": false
 },
 {
  "id": "machine-triceps-extension",
  "name": "Machine Triceps Extension",
  "aliases": [
   "Triceps Extension Machine"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Align the elbows with the pivot; extend fully and resist on the way back.",
  "custom": false
 },
 {
  "id": "db-kickback",
  "name": "Dumbbell Kickback",
  "aliases": [
   "Triceps Kickback"
  ],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Upper arm parallel to the floor; straighten the elbow without swinging.",
  "custom": false
 },
 {
  "id": "cable-triceps-kickback",
  "name": "Cable Triceps Kickback",
  "aliases": [],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hinge forward with the upper arm by your side; extend the handle straight back.",
  "custom": false
 },
 {
  "id": "band-pushdown",
  "name": "Band Pushdown",
  "aliases": [],
  "kind": "strength",
  "pattern": "tricepsExtension",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.2,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 15,
    "upper": 25
   },
   "hypertrophy": {
    "lower": 15,
    "upper": 25
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Anchor the band high; extend down with the elbows fixed at your sides.",
  "custom": false
 },
 {
  "id": "close-grip-bench-press",
  "name": "Close-Grip Bench Press",
  "aliases": [
   "CGBP",
   "Close-Grip Bench"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "barbell",
  "apparatus": [
   "bench",
   "rack"
  ],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   },
   {
    "muscle": "chest",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "horizontalPress",
   "factor": 1.1
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hands about shoulder-width, elbows tucked; touch the lower chest and press.",
  "custom": false
 },
 {
  "id": "smith-close-grip-bench-press",
  "name": "Smith Machine Close-Grip Bench Press",
  "aliases": [],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "smith",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   },
   {
    "muscle": "chest",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.4,
   "stimulus": 0.75,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Narrow grip and tucked elbows; lower to the sternum along the track.",
  "custom": false
 },
 {
  "id": "diamond-push-up",
  "name": "Diamond Push-Up",
  "aliases": [
   "Close-Grip Push-Up"
  ],
  "kind": "strength",
  "pattern": "horizontalPress",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   },
   {
    "muscle": "chest",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.35,
   "stimulus": 0.65,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hands together under the chest; keep the elbows close as you lower.",
  "custom": false
 },
 {
  "id": "triceps-dip",
  "name": "Triceps Dip",
  "aliases": [
   "Dip",
   "Parallel Bar Dip"
  ],
  "kind": "strength",
  "pattern": "dip",
  "equipment": "bodyweight",
  "apparatus": [
   "dipStation"
  ],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   },
   {
    "muscle": "chest",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 3
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.5,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stay upright with elbows back; lower to about 90° and lock out fully.",
  "custom": false
 },
 {
  "id": "bench-dip",
  "name": "Bench Dip",
  "aliases": [],
  "kind": "strength",
  "pattern": "dip",
  "equipment": "bodyweight",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 3
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.35,
   "stimulus": 0.6,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hands on a bench behind you; lower until the elbows reach 90°, then press.",
  "custom": false
 },
 {
  "id": "machine-dip",
  "name": "Seated Dip Machine",
  "aliases": [
   "Dip Machine",
   "Machine Dip"
  ],
  "kind": "strength",
  "pattern": "dip",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   },
   {
    "muscle": "chest",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.25,
   "local": 0.35,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Sit tall, push the handles down to full lockout, and control the rise.",
  "custom": false
 },
 {
  "id": "ez-bar-reverse-curl",
  "name": "EZ-Bar Reverse Curl",
  "aliases": [
   "Reverse Curl",
   "Reverse-Grip Curl"
  ],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "ezBar",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Overhand grip; curl with the wrists straight and the elbows at your sides.",
  "custom": false
 },
 {
  "id": "db-reverse-curl",
  "name": "Dumbbell Reverse Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.3,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Palms down; curl both dumbbells up without letting the wrists drop.",
  "custom": false
 },
 {
  "id": "cable-reverse-curl",
  "name": "Cable Reverse Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "curl",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   },
   {
    "muscle": "biceps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "elbow",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.3,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Overhand grip on a straight bar; curl slowly and keep the knuckles up.",
  "custom": false
 },
 {
  "id": "barbell-wrist-curl",
  "name": "Barbell Wrist Curl",
  "aliases": [
   "Wrist Curl"
  ],
  "kind": "strength",
  "pattern": "wrist",
  "equipment": "barbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Forearms on the thighs, palms up; let the bar roll to the fingers, then curl.",
  "custom": false
 },
 {
  "id": "db-wrist-curl",
  "name": "Dumbbell Wrist Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "wrist",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Rest the forearm on a bench, palm up; curl the wrist through its full range.",
  "custom": false
 },
 {
  "id": "barbell-reverse-wrist-curl",
  "name": "Barbell Reverse Wrist Curl",
  "aliases": [
   "Reverse Wrist Curl",
   "Wrist Extension"
  ],
  "kind": "strength",
  "pattern": "wrist",
  "equipment": "barbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.25,
   "stimulus": 0.65,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Palms down over the knees; lift the knuckles and lower slowly.",
  "custom": false
 },
 {
  "id": "db-reverse-wrist-curl",
  "name": "Dumbbell Reverse Wrist Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "wrist",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.25,
   "stimulus": 0.65,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Palm down with the forearm supported; raise the back of the hand toward you.",
  "custom": false
 },
 {
  "id": "cable-wrist-curl",
  "name": "Cable Wrist Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "wrist",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Kneel at a low pulley with forearms on a bench; curl the handle up.",
  "custom": false
 },
 {
  "id": "behind-back-wrist-curl",
  "name": "Behind-the-Back Wrist Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "wrist",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold the bar behind your hips and curl it up using only the wrists.",
  "custom": false
 },
 {
  "id": "barbell-back-squat",
  "name": "Barbell Back Squat",
  "aliases": [
   "Back Squat",
   "Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.85,
   "local": 0.6,
   "stimulus": 0.9,
   "failureMultiplier": 1.6
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "squat",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Brace, sit down between the hips, and keep the knees tracking over the toes.",
  "custom": false
 },
 {
  "id": "high-bar-squat",
  "name": "High-Bar Back Squat",
  "aliases": [
   "High-Bar Squat",
   "Olympic Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.85,
   "local": 0.6,
   "stimulus": 0.9,
   "failureMultiplier": 1.6
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "squat",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Bar on the traps, torso upright; squat deep with the knees traveling forward.",
  "custom": false
 },
 {
  "id": "low-bar-squat",
  "name": "Low-Bar Back Squat",
  "aliases": [
   "Low-Bar Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 3
   },
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.9,
   "local": 0.6,
   "stimulus": 0.85,
   "failureMultiplier": 1.6
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "squat",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Bar below the traps; lean slightly more and push the floor away.",
  "custom": false
 },
 {
  "id": "pause-squat",
  "name": "Pause Squat",
  "aliases": [
   "Paused Back Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.8,
   "local": 0.6,
   "stimulus": 0.85,
   "failureMultiplier": 1.6
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "squat",
   "factor": 1.1
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 4,
    "upper": 8
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold two seconds in the hole while staying tight, then drive up.",
  "custom": false
 },
 {
  "id": "front-squat",
  "name": "Barbell Front Squat",
  "aliases": [
   "Front Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "upperBack",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.8,
   "local": 0.6,
   "stimulus": 0.9,
   "failureMultiplier": 1.6
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "squat",
   "factor": 1.2
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [
   "ankles",
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "Elbows high, torso upright; sit straight down between the heels.",
  "custom": false
 },
 {
  "id": "safety-bar-squat",
  "name": "Safety Bar Squat",
  "aliases": [
   "SSB Squat",
   "Safety Squat Bar Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "upperBack",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.85,
   "local": 0.6,
   "stimulus": 0.85,
   "failureMultiplier": 1.6
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "squat",
   "factor": 1.08
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold the handles and keep the chest up against the bar's forward pull.",
  "custom": false
 },
 {
  "id": "smith-squat",
  "name": "Smith Machine Squat",
  "aliases": [
   "Smith Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "smith",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Feet slightly ahead of the bar; descend deep with a vertical torso.",
  "custom": false
 },
 {
  "id": "hack-squat",
  "name": "Hack Squat",
  "aliases": [
   "Machine Hack Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.6,
   "local": 0.55,
   "stimulus": 0.9,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Back flat on the pad; lower until the thighs pass parallel, knees forward.",
  "custom": false
 },
 {
  "id": "reverse-hack-squat",
  "name": "Reverse Hack Squat",
  "aliases": [],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "quads",
    "weight": 0.5
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Face the pad, push the hips back, and drive up through the whole foot.",
  "custom": false
 },
 {
  "id": "pendulum-squat",
  "name": "Pendulum Squat",
  "aliases": [],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.55,
   "stimulus": 0.9,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Shoulders under the pads; sink as deep as possible and drive through midfoot.",
  "custom": false
 },
 {
  "id": "belt-squat",
  "name": "Belt Squat",
  "aliases": [],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.55,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Belt on the hips, torso upright; squat deep with no load on the spine.",
  "custom": false
 },
 {
  "id": "v-squat",
  "name": "V-Squat",
  "aliases": [
   "Power Squat Machine"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.55,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Shoulders under the pads; control the descent and push through the heels.",
  "custom": false
 },
 {
  "id": "goblet-squat",
  "name": "Goblet Squat",
  "aliases": [
   "Dumbbell Goblet Squat",
   "Kettlebell Goblet Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.45,
   "stimulus": 0.75,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [
   "hips",
   "ankles"
  ],
  "timed": false,
  "cue": "Hold the weight at the chest; sit between the knees with elbows inside them.",
  "custom": false
 },
 {
  "id": "bodyweight-squat",
  "name": "Bodyweight Squat",
  "aliases": [
   "Air Squat",
   "BW Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.25,
   "stimulus": 0.5,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 15,
    "upper": 30
   },
   "hypertrophy": {
    "lower": 15,
    "upper": 30
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Sit down between the heels at a steady tempo; pause briefly at the bottom.",
  "custom": false
 },
 {
  "id": "pistol-squat",
  "name": "Pistol Squat",
  "aliases": [
   "Single-Leg Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.25,
   "local": 0.45,
   "stimulus": 0.7,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [
   "ankles",
   "hips"
  ],
  "timed": false,
  "cue": "Hold the free leg out in front; sit to a box or door frame until you own the depth.",
  "custom": false
 },
 {
  "id": "leg-press",
  "name": "Leg Press",
  "aliases": [
   "45-Degree Leg Press",
   "Sled Leg Press"
  ],
  "kind": "strength",
  "pattern": "legPress",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.55,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lower until the knees are deep while the hips stay down on the seat.",
  "custom": false
 },
 {
  "id": "leg-press-seated",
  "name": "Seated Leg Press",
  "aliases": [
   "Horizontal Leg Press",
   "Leg Press Machine"
  ],
  "kind": "strength",
  "pattern": "legPress",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Back flat on the pad; bring the knees toward the chest and press out.",
  "custom": false
 },
 {
  "id": "leg-press-single",
  "name": "Single-Leg Leg Press",
  "aliases": [
   "Single-Leg Press"
  ],
  "kind": "strength",
  "pattern": "legPress",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "One foot centered on the platform; lower slowly with the hip staying down.",
  "custom": false
 },
 {
  "id": "leg-press-high-foot",
  "name": "High-Foot Leg Press",
  "aliases": [
   "Wide-Stance Leg Press"
  ],
  "kind": "strength",
  "pattern": "legPress",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "quads",
    "weight": 0.5
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.55,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Place the feet high and wide; drive through the heels without the hips lifting.",
  "custom": false
 },
 {
  "id": "db-bulgarian-split-squat",
  "name": "Dumbbell Bulgarian Split Squat",
  "aliases": [
   "Bulgarian Split Squat",
   "BSS",
   "Rear-Foot-Elevated Split Squat"
  ],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.6,
   "stimulus": 0.9,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Rear foot on a bench; drop the back knee straight down, front foot flat.",
  "custom": false
 },
 {
  "id": "smith-bulgarian-split-squat",
  "name": "Smith Machine Bulgarian Split Squat",
  "aliases": [
   "Smith Bulgarian Split Squat"
  ],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "smith",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.55,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Rear foot on a bench behind the bar; lower straight down along the track.",
  "custom": false
 },
 {
  "id": "db-split-squat",
  "name": "Dumbbell Split Squat",
  "aliases": [
   "Split Squat",
   "Static Lunge"
  ],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.55,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Staggered stance, feet hip-width; lower the back knee toward the floor.",
  "custom": false
 },
 {
  "id": "smith-split-squat",
  "name": "Smith Machine Split Squat",
  "aliases": [],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "smith",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Front foot ahead of the bar; sink the back knee down and drive up evenly.",
  "custom": false
 },
 {
  "id": "db-walking-lunge",
  "name": "Dumbbell Walking Lunge",
  "aliases": [
   "Walking Lunge"
  ],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.6,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Take long steps and lower the rear knee gently toward the floor.",
  "custom": false
 },
 {
  "id": "db-reverse-lunge",
  "name": "Dumbbell Reverse Lunge",
  "aliases": [
   "Reverse Lunge"
  ],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.55,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Step back and drop the rear knee; push through the front heel to return.",
  "custom": false
 },
 {
  "id": "db-deficit-reverse-lunge",
  "name": "Deficit Reverse Lunge",
  "aliases": [],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "dumbbell",
  "apparatus": [
   "box"
  ],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "quads",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.6,
   "stimulus": 0.85,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Stand on a low step and reach back deep so the front hip fully flexes.",
  "custom": false
 },
 {
  "id": "barbell-reverse-lunge",
  "name": "Barbell Reverse Lunge",
  "aliases": [],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.55,
   "local": 0.55,
   "stimulus": 0.85,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Brace with the bar on the traps and step back into each rep under control.",
  "custom": false
 },
 {
  "id": "smith-reverse-lunge",
  "name": "Smith Machine Reverse Lunge",
  "aliases": [],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "smith",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Step one foot back under the bar and lower straight down.",
  "custom": false
 },
 {
  "id": "db-lunge",
  "name": "Dumbbell Forward Lunge",
  "aliases": [
   "Forward Lunge",
   "Dumbbell Lunge"
  ],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.55,
   "stimulus": 0.8,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Step forward, lower to a controlled depth, and push back to standing.",
  "custom": false
 },
 {
  "id": "db-step-up",
  "name": "Dumbbell Step-Up",
  "aliases": [
   "Step-Up"
  ],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "dumbbell",
  "apparatus": [
   "box"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.35
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Plant the whole foot on the box and stand up without pushing off the back leg.",
  "custom": false
 },
 {
  "id": "bodyweight-bulgarian-split-squat",
  "name": "Bodyweight Bulgarian Split Squat",
  "aliases": [
   "BW Bulgarian Split Squat"
  ],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "bodyweight",
  "apparatus": [
   "box"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.45,
   "stimulus": 0.7,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 20
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Rear foot on a chair or bed; lower slowly and keep the front heel down.",
  "custom": false
 },
 {
  "id": "bodyweight-reverse-lunge",
  "name": "Bodyweight Reverse Lunge",
  "aliases": [
   "BW Lunge",
   "Air Lunge"
  ],
  "kind": "strength",
  "pattern": "lunge",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.35,
   "stimulus": 0.6,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Step back long enough that the front shin stays upright; drive through the front foot.",
  "custom": false
 },
 {
  "id": "leg-extension",
  "name": "Leg Extension",
  "aliases": [
   "Quad Extension",
   "Knee Extension"
  ],
  "kind": "strength",
  "pattern": "legExtension",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Align the knee with the pivot; kick up to lockout and lower slowly.",
  "custom": false
 },
 {
  "id": "leg-extension-single",
  "name": "Single-Leg Leg Extension",
  "aliases": [
   "Single-Leg Extension"
  ],
  "kind": "strength",
  "pattern": "legExtension",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Work one leg at a time; pause briefly with the knee fully straight.",
  "custom": false
 },
 {
  "id": "sissy-squat",
  "name": "Sissy Squat",
  "aliases": [],
  "kind": "strength",
  "pattern": "legExtension",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.4,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Rise onto the toes and lean back as the knees travel far forward; stand tall.",
  "custom": false
 },
 {
  "id": "reverse-nordic",
  "name": "Reverse Nordic",
  "aliases": [
   "Reverse Nordic Curl"
  ],
  "kind": "strength",
  "pattern": "legExtension",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.4,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Kneel upright with hips straight; lean back only as far as you can control.",
  "custom": false
 },
 {
  "id": "conventional-deadlift",
  "name": "Conventional Deadlift",
  "aliases": [
   "Deadlift",
   "Barbell Deadlift"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   },
   {
    "muscle": "quads",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 3
   },
   {
    "joint": "knee",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 1.0,
   "local": 0.6,
   "stimulus": 0.8,
   "failureMultiplier": 2.0
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "floorPull",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 180,
   "hypertrophy": 180
  },
  "restRole": "deadlift",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Bar over midfoot; pull the slack out, then push the floor away.",
  "custom": false
 },
 {
  "id": "sumo-deadlift",
  "name": "Sumo Deadlift",
  "aliases": [],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   },
   {
    "muscle": "quads",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 3
   },
   {
    "joint": "knee",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.95,
   "local": 0.6,
   "stimulus": 0.8,
   "failureMultiplier": 2.0
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "floorPull",
   "factor": 1.0
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 180,
   "hypertrophy": 180
  },
  "restRole": "deadlift",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Wide stance, hands inside the knees; spread the floor and keep the chest up.",
  "custom": false
 },
 {
  "id": "trap-bar-deadlift",
  "name": "Trap Bar Deadlift",
  "aliases": [
   "Hex Bar Deadlift"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "trapBar",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "quads",
    "weight": 0.5
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.85,
   "local": 0.55,
   "stimulus": 0.85,
   "failureMultiplier": 2.0
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "floorPull",
   "factor": 0.92
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 180,
   "hypertrophy": 180
  },
  "restRole": "deadlift",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand centered, grip the handles, and drive up with hips and knees together.",
  "custom": false
 },
 {
  "id": "rack-pull",
  "name": "Rack Pull",
  "aliases": [
   "Block Pull"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "lowerBack",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "traps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.75,
   "local": 0.55,
   "stimulus": 0.65,
   "failureMultiplier": 2.0
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 180,
   "hypertrophy": 180
  },
  "restRole": "deadlift",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Set the bar just below the knees; lock the hips through without leaning back.",
  "custom": false
 },
 {
  "id": "barbell-rdl",
  "name": "Barbell Romanian Deadlift",
  "aliases": [
   "RDL",
   "Romanian Deadlift",
   "Barbell RDL"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.65,
   "local": 0.55,
   "stimulus": 0.85,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": false,
  "cue": "Soft knees; push the hips back until the hamstrings stretch, bar on the thighs.",
  "custom": false
 },
 {
  "id": "db-rdl",
  "name": "Dumbbell Romanian Deadlift",
  "aliases": [
   "DB RDL",
   "Dumbbell RDL"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.35
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": false,
  "cue": "Slide the dumbbells down the thighs by hinging back; keep the spine neutral.",
  "custom": false
 },
 {
  "id": "db-rdl-single-leg",
  "name": "Single-Leg Dumbbell RDL",
  "aliases": [
   "Single-Leg RDL",
   "Single-Leg Romanian Deadlift"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.45,
   "stimulus": 0.8,
   "failureMultiplier": 1.35
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": false,
  "cue": "Hinge on one leg with the hips square; reach the dumbbell toward the floor.",
  "custom": false
 },
 {
  "id": "smith-rdl",
  "name": "Smith Machine RDL",
  "aliases": [
   "Smith Romanian Deadlift"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "smith",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.5,
   "local": 0.5,
   "stimulus": 0.8,
   "failureMultiplier": 1.2
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand close to the bar and push the hips back until the hamstrings stretch.",
  "custom": false
 },
 {
  "id": "stiff-leg-deadlift",
  "name": "Stiff-Leg Deadlift",
  "aliases": [
   "SLDL",
   "Stiff-Legged Deadlift"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.7,
   "local": 0.55,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": false,
  "cue": "Knees nearly locked; hinge and lower the bar to mid-shin or the floor.",
  "custom": false
 },
 {
  "id": "good-morning",
  "name": "Good Morning",
  "aliases": [
   "Barbell Good Morning"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "barbell",
  "apparatus": [
   "rack"
  ],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.7,
   "local": 0.55,
   "stimulus": 0.75,
   "failureMultiplier": 1.5
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": false,
  "cue": "Bar on the back, soft knees; bow forward from the hips with a flat back.",
  "custom": false
 },
 {
  "id": "cable-pull-through",
  "name": "Cable Pull-Through",
  "aliases": [
   "Pull-Through"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.35,
   "stimulus": 0.7,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Face away from a low pulley; hinge back, then snap the hips forward.",
  "custom": false
 },
 {
  "id": "kb-swing",
  "name": "Kettlebell Swing",
  "aliases": [
   "KB Swing",
   "Russian Swing"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "kettlebell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.4,
   "stimulus": 0.6,
   "failureMultiplier": 1.35
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hike the bell back, then drive the hips forward so it floats to chest height.",
  "custom": false
 },
 {
  "id": "back-extension-45",
  "name": "45° Back Extension",
  "aliases": [
   "Back Extension",
   "Hyperextension",
   "Roman Chair Back Extension"
  ],
  "kind": "strength",
  "pattern": "backExtension",
  "equipment": "bodyweight",
  "apparatus": [
   "backExtensionBench"
  ],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.35,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hips just above the pad; hinge down and squeeze the glutes to rise to neutral.",
  "custom": false
 },
 {
  "id": "back-extension-machine",
  "name": "Machine Back Extension",
  "aliases": [
   "Lower Back Machine"
  ],
  "kind": "strength",
  "pattern": "backExtension",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lowerBack",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.35,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Seat the hips firmly; extend against the pad smoothly without snapping back.",
  "custom": false
 },
 {
  "id": "reverse-hyper",
  "name": "Reverse Hyperextension",
  "aliases": [
   "Reverse Hyper"
  ],
  "kind": "strength",
  "pattern": "backExtension",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.35,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lie prone on the pad; swing the legs up to hip level using the glutes.",
  "custom": false
 },
 {
  "id": "barbell-hip-thrust",
  "name": "Barbell Hip Thrust",
  "aliases": [
   "Hip Thrust"
  ],
  "kind": "strength",
  "pattern": "hipThrust",
  "equipment": "barbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.45,
   "stimulus": 0.85,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Upper back on a bench, chin tucked; drive the hips up until thighs are level.",
  "custom": false
 },
 {
  "id": "machine-hip-thrust",
  "name": "Machine Hip Thrust",
  "aliases": [
   "Hip Thrust Machine",
   "Glute Drive"
  ],
  "kind": "strength",
  "pattern": "hipThrust",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Belt over the hips, feet flat; thrust up and pause at full lockout.",
  "custom": false
 },
 {
  "id": "smith-hip-thrust",
  "name": "Smith Machine Hip Thrust",
  "aliases": [
   "Smith Hip Thrust"
  ],
  "kind": "strength",
  "pattern": "hipThrust",
  "equipment": "smith",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.4,
   "stimulus": 0.85,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pad the bar, set up under it, and drive straight up the track.",
  "custom": false
 },
 {
  "id": "db-hip-thrust",
  "name": "Dumbbell Hip Thrust",
  "aliases": [],
  "kind": "strength",
  "pattern": "hipThrust",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.25,
   "local": 0.35,
   "stimulus": 0.75,
   "failureMultiplier": 1.35
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold the dumbbell on the hip crease; press through the heels to full extension.",
  "custom": false
 },
 {
  "id": "hip-thrust-single-leg",
  "name": "Single-Leg Hip Thrust",
  "aliases": [],
  "kind": "strength",
  "pattern": "hipThrust",
  "equipment": "bodyweight",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.35,
   "stimulus": 0.75,
   "failureMultiplier": 1.2
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "One foot planted, the other lifted; drive the hips up level with no twisting.",
  "custom": false
 },
 {
  "id": "barbell-glute-bridge",
  "name": "Barbell Glute Bridge",
  "aliases": [],
  "kind": "strength",
  "pattern": "hipThrust",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.4,
   "stimulus": 0.8,
   "failureMultiplier": 1.5
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lie on the floor with the bar on the hips; squeeze the glutes to lift, pause.",
  "custom": false
 },
 {
  "id": "glute-bridge",
  "name": "Glute Bridge",
  "aliases": [],
  "kind": "strength",
  "pattern": "hipThrust",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Feet close to the hips; push through the heels and squeeze at the top.",
  "custom": false
 },
 {
  "id": "cable-glute-kickback",
  "name": "Cable Glute Kickback",
  "aliases": [
   "Cable Kickback"
  ],
  "kind": "strength",
  "pattern": "hipThrust",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Ankle strap on; drive the leg back and up while the lower back stays still.",
  "custom": false
 },
 {
  "id": "machine-glute-kickback",
  "name": "Glute Kickback Machine",
  "aliases": [
   "Glute Machine",
   "Machine Glute Kickback"
  ],
  "kind": "strength",
  "pattern": "hipThrust",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Brace on the pads and push the platform back through the heel.",
  "custom": false
 },
 {
  "id": "seated-leg-curl",
  "name": "Seated Leg Curl",
  "aliases": [
   "Seated Hamstring Curl"
  ],
  "kind": "strength",
  "pattern": "legCurl",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.35,
   "stimulus": 0.9,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lock the thigh pad down, lean forward slightly, and curl the heels under.",
  "custom": false
 },
 {
  "id": "seated-leg-curl-single",
  "name": "Single-Leg Seated Leg Curl",
  "aliases": [],
  "kind": "strength",
  "pattern": "legCurl",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Curl one leg at a time with the thigh pad tight and the hips square.",
  "custom": false
 },
 {
  "id": "lying-leg-curl",
  "name": "Lying Leg Curl",
  "aliases": [
   "Prone Leg Curl",
   "Lying Hamstring Curl"
  ],
  "kind": "strength",
  "pattern": "legCurl",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hips pressed into the pad; curl the heels toward the glutes and lower slowly.",
  "custom": false
 },
 {
  "id": "standing-leg-curl-single",
  "name": "Standing Single-Leg Curl",
  "aliases": [
   "Standing Leg Curl"
  ],
  "kind": "strength",
  "pattern": "legCurl",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Brace on the frame and curl one heel up without hiking the hip.",
  "custom": false
 },
 {
  "id": "cable-leg-curl",
  "name": "Cable Leg Curl",
  "aliases": [
   "Standing Cable Leg Curl"
  ],
  "kind": "strength",
  "pattern": "legCurl",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Ankle strap on a low pulley; curl the heel toward the glute.",
  "custom": false
 },
 {
  "id": "db-leg-curl",
  "name": "Dumbbell Leg Curl",
  "aliases": [
   "Lying Dumbbell Leg Curl"
  ],
  "kind": "strength",
  "pattern": "legCurl",
  "equipment": "dumbbell",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "failWithSetup",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Lie face down with a dumbbell between the feet; curl up and lower slowly.",
  "custom": false
 },
 {
  "id": "nordic-curl",
  "name": "Nordic Hamstring Curl",
  "aliases": [
   "Nordic Curl",
   "Nordics"
  ],
  "kind": "strength",
  "pattern": "legCurl",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 3
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.6,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 4,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 4,
    "upper": 8
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Anchor the ankles, keep the hips straight, and lower as slowly as possible.",
  "custom": false
 },
 {
  "id": "glute-ham-raise",
  "name": "Glute-Ham Raise",
  "aliases": [
   "GHR",
   "Glute Ham Raise"
  ],
  "kind": "strength",
  "pattern": "legCurl",
  "equipment": "bodyweight",
  "apparatus": [
   "gluteHamBench"
  ],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.25,
   "local": 0.5,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 6,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Knees behind the pad; lower with the hips straight, then curl back up.",
  "custom": false
 },
 {
  "id": "sliding-leg-curl",
  "name": "Sliding Leg Curl",
  "aliases": [
   "Stability Ball Leg Curl",
   "Slider Leg Curl"
  ],
  "kind": "strength",
  "pattern": "legCurl",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold a bridge; slide the heels in and out without the hips dropping.",
  "custom": false
 },
 {
  "id": "hip-adduction-machine",
  "name": "Hip Adduction Machine",
  "aliases": [
   "Adductor Machine",
   "Inner Thigh Machine",
   "Seated Hip Adduction"
  ],
  "kind": "strength",
  "pattern": "hipAdduction",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "adductors",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Start wide in a stretch; squeeze the knees together and control the return.",
  "custom": false
 },
 {
  "id": "cable-hip-adduction",
  "name": "Cable Hip Adduction",
  "aliases": [],
  "kind": "strength",
  "pattern": "hipAdduction",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "adductors",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Strap the near ankle; sweep the leg across the body in front of you.",
  "custom": false
 },
 {
  "id": "hip-abduction-machine",
  "name": "Hip Abduction Machine",
  "aliases": [
   "Abductor Machine",
   "Outer Thigh Machine",
   "Seated Hip Abduction"
  ],
  "kind": "strength",
  "pattern": "hipAbduction",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Sit tall or lean forward; press the knees out and control the return.",
  "custom": false
 },
 {
  "id": "cable-hip-abduction",
  "name": "Cable Hip Abduction",
  "aliases": [],
  "kind": "strength",
  "pattern": "hipAbduction",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 15
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Strap the far ankle; lift the leg out to the side without leaning.",
  "custom": false
 },
 {
  "id": "band-hip-abduction",
  "name": "Banded Hip Abduction",
  "aliases": [
   "Band Hip Abduction",
   "Seated Band Abduction"
  ],
  "kind": "strength",
  "pattern": "hipAbduction",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.04,
   "local": 0.2,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 15,
    "upper": 25
   },
   "hypertrophy": {
    "lower": 15,
    "upper": 25
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Band above the knees; push the knees apart and hold briefly.",
  "custom": false
 },
 {
  "id": "standing-calf-raise",
  "name": "Standing Calf Raise",
  "aliases": [
   "Standing Calf Machine",
   "Machine Standing Calf Raise"
  ],
  "kind": "strength",
  "pattern": "calfRaise",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "calves",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pause in the bottom stretch, then rise as high as possible on the toes.",
  "custom": false
 },
 {
  "id": "seated-calf-raise",
  "name": "Seated Calf Raise",
  "aliases": [
   "Seated Calf Machine"
  ],
  "kind": "strength",
  "pattern": "calfRaise",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "calves",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pad over the knees; sink the heels deep, pause, and press up fully.",
  "custom": false
 },
 {
  "id": "leg-press-calf-raise",
  "name": "Leg Press Calf Raise",
  "aliases": [
   "Calf Press"
  ],
  "kind": "strength",
  "pattern": "calfRaise",
  "equipment": "plateLoaded",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "calves",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Balls of the feet on the platform edge; press through a full ankle range.",
  "custom": false
 },
 {
  "id": "smith-calf-raise",
  "name": "Smith Machine Calf Raise",
  "aliases": [
   "Smith Calf Raise"
  ],
  "kind": "strength",
  "pattern": "calfRaise",
  "equipment": "smith",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "calves",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand on a step under the bar; stretch deep at the bottom, then rise high.",
  "custom": false
 },
 {
  "id": "db-calf-raise-single",
  "name": "Single-Leg Dumbbell Calf Raise",
  "aliases": [
   "Single-Leg Calf Raise"
  ],
  "kind": "strength",
  "pattern": "calfRaise",
  "equipment": "dumbbell",
  "apparatus": [
   "box"
  ],
  "muscles": [
   {
    "muscle": "calves",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand on a step holding a dumbbell; lower slowly and pause at the bottom.",
  "custom": false
 },
 {
  "id": "bodyweight-calf-raise-single",
  "name": "Bodyweight Single-Leg Calf Raise",
  "aliases": [
   "BW Calf Raise"
  ],
  "kind": "strength",
  "pattern": "calfRaise",
  "equipment": "bodyweight",
  "apparatus": [
   "box"
  ],
  "muscles": [
   {
    "muscle": "calves",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "ankle",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 25
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 25
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand on a stair edge with a hand on the wall; full stretch, pause at the top.",
  "custom": false
 },
 {
  "id": "donkey-calf-raise",
  "name": "Donkey Calf Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "calfRaise",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "calves",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hinge forward under the pad; get a deep stretch and rise fully.",
  "custom": false
 },
 {
  "id": "cable-crunch",
  "name": "Cable Crunch",
  "aliases": [
   "Kneeling Cable Crunch",
   "Rope Crunch"
  ],
  "kind": "strength",
  "pattern": "crunch",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Kneel, hold the rope by your head, and curl the ribs toward the pelvis.",
  "custom": false
 },
 {
  "id": "machine-crunch",
  "name": "Machine Crunch",
  "aliases": [
   "Ab Crunch Machine",
   "Crunch Machine"
  ],
  "kind": "strength",
  "pattern": "crunch",
  "equipment": "machine",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Round the spine to crunch down; do not just pull with the arms.",
  "custom": false
 },
 {
  "id": "crunch",
  "name": "Crunch",
  "aliases": [
   "Floor Crunch"
  ],
  "kind": "strength",
  "pattern": "crunch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.2,
   "stimulus": 0.65,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Curl the shoulders off the floor by closing the gap between ribs and hips.",
  "custom": false
 },
 {
  "id": "decline-sit-up",
  "name": "Decline Sit-Up",
  "aliases": [
   "Weighted Decline Sit-Up"
  ],
  "kind": "strength",
  "pattern": "crunch",
  "equipment": "bodyweight",
  "apparatus": [
   "bench"
  ],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "neck",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hook the feet, curl up one vertebra at a time, and lower slowly.",
  "custom": false
 },
 {
  "id": "hanging-leg-raise",
  "name": "Hanging Leg Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "legRaise",
  "equipment": "bodyweight",
  "apparatus": [
   "pullUpBar"
  ],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hang still; raise the legs by curling the pelvis up, not just the thighs.",
  "custom": false
 },
 {
  "id": "hanging-knee-raise",
  "name": "Hanging Knee Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "legRaise",
  "equipment": "bodyweight",
  "apparatus": [
   "pullUpBar"
  ],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Pull the knees toward the chest and tilt the pelvis up; avoid swinging.",
  "custom": false
 },
 {
  "id": "captains-chair-knee-raise",
  "name": "Captain's Chair Knee Raise",
  "aliases": [
   "Roman Chair Knee Raise",
   "Vertical Knee Raise"
  ],
  "kind": "strength",
  "pattern": "legRaise",
  "equipment": "bodyweight",
  "apparatus": [
   "dipStation"
  ],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.25,
   "stimulus": 0.75,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Back against the pad; lift the knees and curl the hips off the pad.",
  "custom": false
 },
 {
  "id": "toes-to-bar",
  "name": "Toes-to-Bar",
  "aliases": [],
  "kind": "strength",
  "pattern": "legRaise",
  "equipment": "bodyweight",
  "apparatus": [
   "pullUpBar"
  ],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 6,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "From a hang, lift the feet to touch the bar using the abs with minimal swing.",
  "custom": false
 },
 {
  "id": "lying-leg-raise",
  "name": "Lying Leg Raise",
  "aliases": [],
  "kind": "strength",
  "pattern": "legRaise",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.65,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Press the low back into the floor and lower straight legs without arching.",
  "custom": false
 },
 {
  "id": "reverse-crunch",
  "name": "Reverse Crunch",
  "aliases": [],
  "kind": "strength",
  "pattern": "legRaise",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 20
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Curl the hips off the floor toward the ribs, then lower with control.",
  "custom": false
 },
 {
  "id": "ab-wheel-rollout",
  "name": "Ab Wheel Rollout",
  "aliases": [
   "Ab Roller",
   "Ab Wheel"
  ],
  "kind": "strength",
  "pattern": "core",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Keep the ribs tucked; roll out only as far as you can without the back sagging.",
  "custom": false
 },
 {
  "id": "barbell-rollout",
  "name": "Barbell Rollout",
  "aliases": [],
  "kind": "strength",
  "pattern": "core",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "shoulder",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Use round plates; roll out with a hollow body and pull back with the abs.",
  "custom": false
 },
 {
  "id": "pallof-press",
  "name": "Pallof Press",
  "aliases": [
   "Anti-Rotation Press"
  ],
  "kind": "strength",
  "pattern": "core",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.2,
   "stimulus": 0.6,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Side-on to the pulley; press the handle out and resist being rotated.",
  "custom": false
 },
 {
  "id": "cable-woodchop",
  "name": "Cable Woodchop",
  "aliases": [
   "Woodchopper"
  ],
  "kind": "strength",
  "pattern": "core",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.65,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "external",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Rotate through the torso, moving the handle diagonally across the body.",
  "custom": false
 },
 {
  "id": "db-side-bend",
  "name": "Dumbbell Side Bend",
  "aliases": [],
  "kind": "strength",
  "pattern": "core",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 0.06,
   "local": 0.25,
   "stimulus": 0.65,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 15
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Hold one dumbbell; bend sideways, then pull back up using the obliques.",
  "custom": false
 },
 {
  "id": "dead-bug",
  "name": "Dead Bug",
  "aliases": [],
  "kind": "strength",
  "pattern": "core",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.2,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "bodyweightPlus",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 12
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Low back flat; extend the opposite arm and leg slowly without arching.",
  "custom": false
 },
 {
  "id": "box-squat",
  "name": "Box Squat",
  "aliases": [
   "Barbell Box Squat"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "barbell",
  "apparatus": [
   "rack",
   "box"
  ],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 3
   },
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.8,
   "local": 0.55,
   "stimulus": 0.8,
   "failureMultiplier": 1.6
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "squat",
   "factor": 1.05
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "heavyCompound",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Sit back to the box under control, stay tight, drive up without rocking.",
  "custom": false
 },
 {
  "id": "deficit-deadlift",
  "name": "Deficit Deadlift",
  "aliases": [
   "Deficit Pull"
  ],
  "kind": "strength",
  "pattern": "hinge",
  "equipment": "barbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   },
   {
    "muscle": "lowerBack",
    "weight": 0.5
   },
   {
    "muscle": "quads",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 3
   },
   {
    "joint": "hip",
    "stress": 3
   },
   {
    "joint": "knee",
    "stress": 2
   }
  ],
  "fatigue": {
   "systemic": 1.0,
   "local": 0.6,
   "stimulus": 0.8,
   "failureMultiplier": 2.0
  },
  "safetyTier": "failWithSetup",
  "strength": {
   "category": "floorPull",
   "factor": 1.08
  },
  "loadBasis": "external",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 3,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 4,
    "upper": 8
   }
  },
  "rest": {
   "strength": 180,
   "hypertrophy": 180
  },
  "restRole": "deadlift",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Stand on a 3–5 cm plate; hips lower than usual, chest up, push the floor away.",
  "custom": false
 },
 {
  "id": "plank",
  "name": "Plank",
  "aliases": [
   "Front Plank",
   "Forearm Plank"
  ],
  "kind": "strength",
  "pattern": "core",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.2,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 45,
  "cue": "Elbows under shoulders, squeeze glutes, ribs down; a straight line head to heel.",
  "custom": false
 },
 {
  "id": "side-plank",
  "name": "Side Plank",
  "aliases": [
   "Side Bridge"
  ],
  "kind": "strength",
  "pattern": "core",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.2,
   "stimulus": 0.55,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 30,
  "cue": "Elbow under shoulder, hips high, body in one line.",
  "custom": false
 },
 {
  "id": "dead-hang",
  "name": "Dead Hang",
  "aliases": [
   "Bar Hang",
   "Passive Hang"
  ],
  "kind": "strength",
  "pattern": "wrist",
  "equipment": "bodyweight",
  "apparatus": [
   "pullUpBar"
  ],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "elbow",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.05,
   "local": 0.3,
   "stimulus": 0.6,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 75,
   "hypertrophy": 60
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Full grip, arms straight, let the shoulders open; breathe.",
  "custom": false
 },
 {
  "id": "wall-sit",
  "name": "Wall Sit",
  "aliases": [
   "Wall Squat Hold"
  ],
  "kind": "strength",
  "pattern": "squat",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.1,
   "local": 0.35,
   "stimulus": 0.5,
   "failureMultiplier": 1.1
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 90,
   "hypertrophy": 75
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 45,
  "cue": "Back flat on the wall, thighs parallel, knees over ankles.",
  "custom": false
 },
 {
  "id": "farmers-carry",
  "name": "Farmer's Carry",
  "aliases": [
   "Farmer's Walk",
   "Farmer Carry",
   "Loaded Carry"
  ],
  "kind": "strength",
  "pattern": "carry",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   },
   {
    "muscle": "traps",
    "weight": 1.0
   },
   {
    "muscle": "abs",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.45,
   "stimulus": 0.7,
   "failureMultiplier": 1.35
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "perHand",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 40,
  "cue": "Heavy bells, tall posture, short quick steps; set them down before the grip goes.",
  "custom": false
 },
 {
  "id": "suitcase-carry",
  "name": "Suitcase Carry",
  "aliases": [
   "Single-Arm Farmer's Carry",
   "One-Arm Carry"
  ],
  "kind": "strength",
  "pattern": "carry",
  "equipment": "dumbbell",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   },
   {
    "muscle": "forearms",
    "weight": 1.0
   },
   {
    "muscle": "traps",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.25,
   "local": 0.4,
   "stimulus": 0.7,
   "failureMultiplier": 1.35
  },
  "safetyTier": "neverToFailure",
  "loadBasis": "perHand",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 120,
   "hypertrophy": 120
  },
  "restRole": "compound",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 30,
  "cue": "One bell, stay level; don't lean toward or away from it.",
  "custom": false
 },
 {
  "id": "hip-90-90-switches",
  "name": "90/90 Hip Switches",
  "aliases": [
   "90/90 Switches",
   "Hip 90/90",
   "90-90 Hip Switch"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Sit tall in 90/90, rotate both knees to the other side without hands.",
  "custom": false
 },
 {
  "id": "pigeon-stretch",
  "name": "Pigeon Stretch",
  "aliases": [
   "Pigeon Pose"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": true,
  "seconds": 45,
  "cue": "Front shin across, back leg long, hips square; breathe into the front hip.",
  "custom": false
 },
 {
  "id": "couch-stretch",
  "name": "Couch Stretch",
  "aliases": [
   "Rear-Foot-Elevated Hip Flexor Stretch"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": true,
  "seconds": 45,
  "cue": "Back knee in the corner, shin up the wall; squeeze the glute, ribs down.",
  "custom": false
 },
 {
  "id": "frog-rocks",
  "name": "Frog Rocks",
  "aliases": [
   "Frog Stretch Rocks",
   "Adductor Rocks"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 12
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Knees wide on the floor, spine long; rock hips back toward the heels and forward.",
  "custom": false
 },
 {
  "id": "hip-airplanes",
  "name": "Hip Airplanes",
  "aliases": [
   "Hip Airplane"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Hinge on one leg, rotate the pelvis open and closed under control.",
  "custom": false
 },
 {
  "id": "cossack-squat",
  "name": "Cossack Squat",
  "aliases": [
   "Side Squat",
   "Cossack Squat to Stand"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 6,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 8
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips",
   "ankles"
  ],
  "timed": false,
  "cue": "Shift into one deep side squat, other leg straight, heel down; stand and switch.",
  "custom": false
 },
 {
  "id": "squat-to-stand",
  "name": "Squat to Stand",
  "aliases": [
   "Toe Touch to Squat"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 6,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 8
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hamstrings",
   "hips"
  ],
  "timed": false,
  "cue": "Hold the toes, sink into a deep squat, then straighten the legs keeping hold.",
  "custom": false
 },
 {
  "id": "deep-squat-pry",
  "name": "Deep Squat Pry",
  "aliases": [
   "Squat Pry",
   "Goblet Squat Hold"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips",
   "ankles"
  ],
  "timed": true,
  "seconds": 45,
  "cue": "Sit in the bottom of a squat, elbows inside the knees; pry the knees open.",
  "custom": false
 },
 {
  "id": "hip-cars",
  "name": "Hip Circles",
  "aliases": [
   "Hip CARs",
   "Hip Controlled Articular Rotations"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "On hands and knees, draw the biggest slow circle you can with one knee, the rest of you still.",
  "custom": false
 },
 {
  "id": "adductor-rock-backs",
  "name": "Adductor Rock-Backs",
  "aliases": [
   "Adductor Rock Backs",
   "Quadruped Adductor Rocks"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "On all fours, one leg straight out to the side; sit the hips back with a flat back until the inner thigh pulls.",
  "custom": false
 },
 {
  "id": "half-kneeling-adductor-stretch",
  "name": "Half-Kneeling Adductor Stretch",
  "aliases": [
   "Kneeling Adductor Stretch"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": true,
  "seconds": 45,
  "cue": "Kneel with the other foot out to the side, toes forward; shift the hips toward that foot, chest tall.",
  "custom": false
 },
 {
  "id": "knee-to-wall-rocks",
  "name": "Knee-to-Wall Ankle Rocks",
  "aliases": [
   "Knee to Wall",
   "Ankle Rocks",
   "Wall Ankle Mobilisation"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "ankle",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 12
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "ankles"
  ],
  "timed": false,
  "cue": "Heel down, drive the knee over the little toes to the wall.",
  "custom": false
 },
 {
  "id": "banded-ankle-mobilisation",
  "name": "Banded Ankle Mobilisation",
  "aliases": [
   "Banded Ankle Mobilization",
   "Banded Ankle Distraction"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "band",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "ankles"
  ],
  "timed": false,
  "cue": "Band low on the front of the ankle pulling back; rock the knee forward over the toes.",
  "custom": false
 },
 {
  "id": "elevated-calf-stretch",
  "name": "Elevated Calf Stretch",
  "aliases": [
   "Step Calf Stretch",
   "Calf Stretch on a Step"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [
   "box"
  ],
  "muscles": [],
  "joints": [
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "ankles"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Ball of the foot on a step, knee straight, let the heel sink.",
  "custom": false
 },
 {
  "id": "ankle-cars",
  "name": "Ankle CARs",
  "aliases": [
   "Ankle Controlled Articular Rotations",
   "Ankle Circles"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "ankles"
  ],
  "timed": false,
  "cue": "Hold the shin still; draw the biggest slow circle you can with the foot.",
  "custom": false
 },
 {
  "id": "bent-knee-calf-stretch",
  "name": "Bent-Knee Calf Stretch",
  "aliases": [
   "Soleus Stretch",
   "Soleus Wall Stretch"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "ankle",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "ankles"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Hands on a wall, one foot back; bend the back knee with the heel down until the low calf pulls.",
  "custom": false
 },
 {
  "id": "tibialis-raises",
  "name": "Tibialis Raises",
  "aliases": [
   "Tib Raises",
   "Wall Tibialis Raises",
   "Toe Raises"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 15
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "ankles"
  ],
  "timed": false,
  "cue": "Lean your back on a wall, feet a step out; lift the toes as high as they go, lower slowly.",
  "custom": false
 },
 {
  "id": "leg-swings",
  "name": "Front-to-Back Leg Swings",
  "aliases": [
   "Leg Swings",
   "Forward Leg Swings"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hamstrings",
   "hips"
  ],
  "timed": false,
  "cue": "Hold a wall, swing the leg forward and back, growing the range each rep.",
  "custom": false
 },
 {
  "id": "active-straight-leg-raise",
  "name": "Active Straight-Leg Raise",
  "aliases": [
   "ASLR",
   "Active SLR"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": false,
  "cue": "On your back, lift one straight leg as high as it goes; lower slowly.",
  "custom": false
 },
 {
  "id": "hamstring-floss",
  "name": "Hamstring Floss",
  "aliases": [
   "Hamstring Flossing",
   "Hamstring Nerve Floss"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 12
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": false,
  "cue": "Seated or lying, hold behind the thigh; straighten and bend the knee with the foot flexed.",
  "custom": false
 },
 {
  "id": "bodyweight-good-morning",
  "name": "Bodyweight Good Morning",
  "aliases": [
   "BW Good Morning"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": false,
  "cue": "Hands behind head, soft knees; push the hips back until the hamstrings pull.",
  "custom": false
 },
 {
  "id": "jefferson-curl",
  "name": "Jefferson Curl",
  "aliases": [
   "Jefferson Curls"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 5,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 5,
    "upper": 8
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": false,
  "cue": "Very light or no weight; roll down one vertebra at a time and roll back up.",
  "custom": false
 },
 {
  "id": "downward-dog-pedals",
  "name": "Downward Dog Pedals",
  "aliases": [
   "Pedalling Downward Dog",
   "Walk the Dog"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hamstrings",
   "ankles"
  ],
  "timed": false,
  "cue": "Hips high, hands and feet on the floor; bend one knee and press the other heel down, then switch.",
  "custom": false
 },
 {
  "id": "wall-slides",
  "name": "Wall Slides",
  "aliases": [
   "Wall Angels",
   "Forearm Wall Slides"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 12
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders",
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "Back and forearms on the wall, ribs down; slide up without losing contact.",
  "custom": false
 },
 {
  "id": "band-dislocates",
  "name": "Band Dislocates",
  "aliases": [
   "Band Pass-Throughs",
   "Shoulder Dislocates",
   "Shoulder Pass-Throughs"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "band",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": false,
  "cue": "Wide grip on a light band; arc it overhead and behind with straight arms.",
  "custom": false
 },
 {
  "id": "sleeper-stretch",
  "name": "Sleeper Stretch",
  "aliases": [
   "Sleeper Stretch for Shoulder"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Lie on the side, upper arm at 90°; ease the forearm down with the other hand.",
  "custom": false
 },
 {
  "id": "prone-y-t-w",
  "name": "Prone Y-T-W",
  "aliases": [
   "Prone YTW",
   "Y-T-W Raises",
   "YTWs"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 6,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 8
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders",
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "Face down, thumbs up; lift into a Y, then a T, then a W, squeezing the shoulder blades.",
  "custom": false
 },
 {
  "id": "shoulder-cars",
  "name": "Shoulder Circles",
  "aliases": [
   "Shoulder CARs",
   "Shoulder Controlled Articular Rotations"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 4,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 4,
    "upper": 6
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": false,
  "cue": "Arm straight, draw the biggest slow circle you can, up by the ear and round behind; ribs still.",
  "custom": false
 },
 {
  "id": "overhead-wall-lift-offs",
  "name": "Overhead Wall Lift-Offs",
  "aliases": [
   "Wall Lift-Offs",
   "Overhead Lift-Offs"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders",
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "Face a wall, arms up against it; lift both hands off without arching the back, pause, and put them back.",
  "custom": false
 },
 {
  "id": "open-books",
  "name": "Open Books",
  "aliases": [
   "Open Book Stretch",
   "Side-Lying Thoracic Rotation"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "upperBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "Side-lying, knees stacked; open the top arm across to the floor behind, eyes follow.",
  "custom": false
 },
 {
  "id": "cat-cow",
  "name": "Cat-Cow",
  "aliases": [
   "Cat Camel",
   "Cat-Camel"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "upperBack",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "On hands and knees, round the whole spine up, then arch it down, slowly.",
  "custom": false
 },
 {
  "id": "thread-the-needle",
  "name": "Thread the Needle",
  "aliases": [
   "Thread-the-Needle Rotation"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "upperBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine",
   "shoulders"
  ],
  "timed": false,
  "cue": "On all fours, reach one arm under the body, then open it to the ceiling.",
  "custom": false
 },
 {
  "id": "foam-roller-thoracic-extension",
  "name": "Foam Roller Thoracic Extensions",
  "aliases": [
   "T-Spine Extensions",
   "Thoracic Extensions",
   "Foam Roller Extensions"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "upperBack",
    "stress": 1
   },
   {
    "joint": "neck",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "Roller across the upper back, hands behind head; extend over it, move up a segment, repeat.",
  "custom": false
 },
 {
  "id": "quadruped-thoracic-rotation",
  "name": "Quadruped T-Spine Rotation",
  "aliases": [
   "Quadruped Thoracic Rotation",
   "Hand-Behind-Head Rotation",
   "T-Spine Rotation"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "upperBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "On all fours, hand behind head; rotate the elbow down then up to the ceiling.",
  "custom": false
 },
 {
  "id": "puppy-pose",
  "name": "Puppy Pose",
  "aliases": [
   "Extended Puppy Pose",
   "Melting Heart"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "upperBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine",
   "shoulders"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "On hands and knees, walk the hands forward and sink the chest to the floor, hips above the knees.",
  "custom": false
 },
 {
  "id": "side-lying-windmill",
  "name": "Side-Lying Windmill",
  "aliases": [
   "Side-Lying Arm Circles",
   "Side-Lying Windmills"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "upperBack",
    "stress": 1
   },
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 6,
    "upper": 8
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 8
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine",
   "shoulders"
  ],
  "timed": false,
  "cue": "On your side, knees stacked; sweep the top hand along the floor in a big circle over your head, eyes on it.",
  "custom": false
 },
 {
  "id": "thoracic-bridge",
  "name": "Thoracic Bridge",
  "aliases": [
   "T-Spine Bridge",
   "Thoracic Bridges"
  ],
  "kind": "mobility",
  "pattern": "mobility",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 2
   },
   {
    "joint": "wrist",
    "stress": 2
   },
   {
    "joint": "upperBack",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.02,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 4,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 4,
    "upper": 6
   }
  },
  "rest": {
   "strength": 30,
   "hypertrophy": 30
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine",
   "shoulders",
   "hips"
  ],
  "timed": false,
  "cue": "From hands and knees, turn one foot through and the chest up; push the hips high and reach the free arm over.",
  "custom": false
 },
 {
  "id": "easy-bike-warmup",
  "name": "Easy Bike",
  "aliases": [
   "Bike Warm-Up",
   "5-Minute Easy Bike"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bike",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 300,
  "cue": "Easy spin, conversational; just get warm.",
  "custom": false
 },
 {
  "id": "easy-row-warmup",
  "name": "Easy Row",
  "aliases": [
   "Row Warm-Up",
   "5-Minute Easy Row"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "rower",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   },
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.05,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 300,
  "cue": "Easy strokes, legs then back then arms; build gently.",
  "custom": false
 },
 {
  "id": "arm-circles",
  "name": "Arm Circles",
  "aliases": [
   "Arm Swings"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "frontDelts",
    "weight": 0.5
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   },
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": false,
  "cue": "Small to big circles, forwards then backwards.",
  "custom": false
 },
 {
  "id": "band-pull-apart-warmup",
  "name": "Light Band Pull-Aparts",
  "aliases": [
   "Warm-Up Band Pull-Aparts"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 15,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 15,
    "upper": 20
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": false,
  "cue": "Light band, straight arms; pull to the chest, squeeze, return slowly.",
  "custom": false
 },
 {
  "id": "face-pull-warmup",
  "name": "Light Face Pulls",
  "aliases": [
   "Warm-Up Face Pulls"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "cable",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 15,
    "upper": 20
   },
   "hypertrophy": {
    "lower": 15,
    "upper": 20
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": false,
  "cue": "Light stack, rope to the eyes, elbows high, pause at the back.",
  "custom": false
 },
 {
  "id": "band-external-rotation",
  "name": "Band External Rotations",
  "aliases": [
   "Banded External Rotation",
   "Rotator Cuff External Rotation"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 12,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 12,
    "upper": 15
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": false,
  "cue": "Elbow pinned at the side, rotate the forearm out against a light band.",
  "custom": false
 },
 {
  "id": "scap-push-up",
  "name": "Scap Push-Ups",
  "aliases": [
   "Scapular Push-Ups",
   "Push-Up Plus"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 12
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": false,
  "cue": "Arms straight in a plank; let the chest sink between the shoulder blades, then push away.",
  "custom": false
 },
 {
  "id": "push-up-to-downward-dog",
  "name": "Push-Up to Downward Dog",
  "aliases": [
   "Push-Up to Down Dog"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 0.5
   },
   {
    "muscle": "triceps",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 6,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 6,
    "upper": 10
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders",
   "hamstrings"
  ],
  "timed": false,
  "cue": "One easy push-up, then push the hips up and back into downward dog.",
  "custom": false
 },
 {
  "id": "wrist-circles",
  "name": "Wrist Circles",
  "aliases": [
   "Wrist CARs",
   "Wrist Rolls"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Fingers laced, draw slow circles with both wrists, one way and then the other.",
  "custom": false
 },
 {
  "id": "quadruped-wrist-rocks",
  "name": "Wrist Rocks on All Fours",
  "aliases": [
   "Quadruped Wrist Rocks",
   "Wrist Rocks"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 12
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 12
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": false,
  "cue": "Palms flat under the shoulders, fingers forward; rock the weight over the hands and back, then turn the fingers in and repeat.",
  "custom": false
 },
 {
  "id": "glute-bridge-warmup",
  "name": "Activation Glute Bridges",
  "aliases": [
   "Warm-Up Glute Bridges"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Feet flat, drive through the heels, squeeze the glutes at the top.",
  "custom": false
 },
 {
  "id": "lateral-band-walk",
  "name": "Lateral Band Walks",
  "aliases": [
   "Monster Walks",
   "Banded Side Steps",
   "Band Walks"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "band",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Band above the knees, half squat; step sideways keeping tension.",
  "custom": false
 },
 {
  "id": "lateral-leg-swings",
  "name": "Lateral Leg Swings",
  "aliases": [
   "Side-to-Side Leg Swings",
   "Leg Swings"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "adductors",
    "weight": 0.5
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Face a wall, swing one leg across the body and out to the side.",
  "custom": false
 },
 {
  "id": "bodyweight-squat-warmup",
  "name": "Slow Air Squats",
  "aliases": [
   "Warm-Up Squats",
   "Bodyweight Squats"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 0.5
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 10,
    "upper": 15
   },
   "hypertrophy": {
    "lower": 10,
    "upper": 15
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips",
   "ankles"
  ],
  "timed": false,
  "cue": "Slow bodyweight squats, sitting deeper each rep.",
  "custom": false
 },
 {
  "id": "walking-lunge-warmup",
  "name": "Bodyweight Walking Lunges",
  "aliases": [
   "Walking Lunges (Warm-Up)"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 0.5
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 8,
    "upper": 10
   },
   "hypertrophy": {
    "lower": 8,
    "upper": 10
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": false,
  "cue": "Long steps, back knee kisses the floor, torso tall.",
  "custom": false
 },
 {
  "id": "worlds-greatest-stretch",
  "name": "World's Greatest Stretch",
  "aliases": [
   "WGS",
   "Lunge with Rotation"
  ],
  "kind": "warmup",
  "pattern": "warmup",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 0.5
   },
   {
    "muscle": "hamstrings",
    "weight": 0.5
   },
   {
    "muscle": "adductors",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   },
   {
    "joint": "upperBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.03,
   "local": 0.08,
   "stimulus": 0.3,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 4,
    "upper": 6
   },
   "hypertrophy": {
    "lower": 4,
    "upper": 6
   }
  },
  "rest": {
   "strength": 15,
   "hypertrophy": 15
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips",
   "hamstrings",
   "thoracicSpine"
  ],
  "timed": false,
  "cue": "Lunge, elbow to the instep, rotate the arm to the ceiling, then straighten the front leg.",
  "custom": false
 },
 {
  "id": "doorway-chest-stretch",
  "name": "Doorway Chest Stretch",
  "aliases": [
   "Doorway Pec Stretch",
   "Chest Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "chest",
    "weight": 1.0
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Forearm on the frame at shoulder height; step through until the chest opens.",
  "custom": false
 },
 {
  "id": "lat-stretch",
  "name": "Lat Stretch",
  "aliases": [
   "Hanging Lat Stretch",
   "Rack Lat Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lats",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders",
   "thoracicSpine"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Hold a post or rack, sit the hips back and away; feel it along the side.",
  "custom": false
 },
 {
  "id": "childs-pose",
  "name": "Child's Pose",
  "aliases": [
   "Childs Pose",
   "Balasana"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lowerBack",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine",
   "hips"
  ],
  "timed": true,
  "seconds": 45,
  "cue": "Knees wide, sit back to the heels, arms long; breathe into the back.",
  "custom": false
 },
 {
  "id": "cross-body-shoulder-stretch",
  "name": "Cross-Body Shoulder Stretch",
  "aliases": [
   "Cross-Body Stretch",
   "Rear Delt Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "rearDelts",
    "weight": 1.0
   },
   {
    "muscle": "sideDelts",
    "weight": 0.5
   },
   {
    "muscle": "upperBack",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Pull the straight arm across the chest just below the shoulder.",
  "custom": false
 },
 {
  "id": "upper-trap-stretch",
  "name": "Upper Trap Stretch",
  "aliases": [
   "Neck Side Stretch",
   "Trap Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "traps",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "neck",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 30,
  "cue": "Ear toward shoulder, gentle hand assist, opposite shoulder down.",
  "custom": false
 },
 {
  "id": "overhead-triceps-stretch",
  "name": "Overhead Triceps Stretch",
  "aliases": [
   "Triceps Stretch",
   "Overhead Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "triceps",
    "weight": 1.0
   },
   {
    "muscle": "lats",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Hand down the upper back, other hand eases the elbow behind the head.",
  "custom": false
 },
 {
  "id": "biceps-wall-stretch",
  "name": "Biceps Wall Stretch",
  "aliases": [
   "Biceps Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "biceps",
    "weight": 1.0
   },
   {
    "muscle": "chest",
    "weight": 0.5
   },
   {
    "muscle": "frontDelts",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "shoulder",
    "stress": 1
   },
   {
    "joint": "elbow",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "shoulders"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Palm on the wall behind you at shoulder height, thumb up; turn the body away.",
  "custom": false
 },
 {
  "id": "wrist-flexor-stretch",
  "name": "Wrist Flexor Stretch",
  "aliases": [
   "Forearm Stretch",
   "Wrist Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 30,
  "cue": "Arm straight, palm up; ease the fingers back with the other hand.",
  "custom": false
 },
 {
  "id": "wrist-extensor-stretch",
  "name": "Wrist Extensor Stretch",
  "aliases": [
   "Reverse Wrist Stretch",
   "Forearm Extensor Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "forearms",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "wrist",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 30,
  "cue": "Arm straight, palm down; ease the back of the hand toward you with the other hand.",
  "custom": false
 },
 {
  "id": "cobra-stretch",
  "name": "Cobra Stretch",
  "aliases": [
   "Cobra",
   "Prone Press-Up",
   "Abs Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "abs",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 30,
  "cue": "Face down, hands under shoulders; press the chest up, hips stay down.",
  "custom": false
 },
 {
  "id": "standing-quad-stretch",
  "name": "Standing Quad Stretch",
  "aliases": [
   "Quad Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Hold the ankle behind you, knees together, tuck the pelvis.",
  "custom": false
 },
 {
  "id": "hamstring-stretch",
  "name": "Hamstring Stretch",
  "aliases": [
   "Standing Hamstring Stretch",
   "Seated Hamstring Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "hamstrings",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hamstrings"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Straight leg, hinge from the hips with a flat back until it pulls.",
  "custom": false
 },
 {
  "id": "kneeling-hip-flexor-stretch",
  "name": "Kneeling Hip Flexor Stretch",
  "aliases": [
   "Hip Flexor Stretch",
   "Half-Kneeling Hip Flexor Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "quads",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Half kneeling, squeeze the back glute and shift forward; ribs down.",
  "custom": false
 },
 {
  "id": "figure-four-stretch",
  "name": "Figure-4 Glute Stretch",
  "aliases": [
   "Figure Four Stretch",
   "Glute Stretch",
   "Supine Piriformis Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "glutes",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "On your back, ankle over the opposite knee; pull the thigh in.",
  "custom": false
 },
 {
  "id": "butterfly-stretch",
  "name": "Butterfly Stretch",
  "aliases": [
   "Adductor Stretch",
   "Groin Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "adductors",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "hips"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Soles together, sit tall, let the knees fall; hinge forward gently.",
  "custom": false
 },
 {
  "id": "wall-calf-stretch",
  "name": "Wall Calf Stretch",
  "aliases": [
   "Calf Stretch",
   "Standing Calf Stretch"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "calves",
    "weight": 1.0
   }
  ],
  "joints": [
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "ankles"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "Hands on the wall, back leg straight, heel down; lean in.",
  "custom": false
 },
 {
  "id": "supine-spinal-twist",
  "name": "Supine Spinal Twist",
  "aliases": [
   "Lying Spinal Twist",
   "Supine Twist"
  ],
  "kind": "stretch",
  "pattern": "stretch",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [
   {
    "muscle": "lowerBack",
    "weight": 1.0
   },
   {
    "muscle": "glutes",
    "weight": 0.5
   }
  ],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.02,
   "stimulus": 0.2,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": true,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 10,
   "hypertrophy": 10
  },
  "restRole": "accessory",
  "mobilityTargets": [
   "thoracicSpine",
   "hips"
  ],
  "timed": true,
  "seconds": 30,
  "cue": "On your back, arms wide; let both knees fall to one side and look the other way, shoulders down.",
  "custom": false
 },
 {
  "id": "stairmaster-zone-2",
  "name": "StairMaster",
  "aliases": [
   "StairMaster Zone 2",
   "Stair Climber Zone 2",
   "Stairs Steady"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "stairClimber",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   },
   {
    "joint": "ankle",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1800,
  "conditioning": {
   "style": "steady",
   "zones": [
    2,
    2
   ],
   "progression": {
    "intensity": {
     "unit": "level",
     "step": 1,
     "range": [
      1,
      20
     ],
     "start": 6,
     "label": "Level",
     "lowerIsHarder": false
    },
    "amount": {
     "unit": "floors",
     "step": 10,
     "range": [
      10,
      500
     ],
     "start": 50,
     "label": "Floors",
     "lowerIsHarder": false
    }
   }
  },
  "cue": "Steady pace you could talk through; stand tall, light hands on the rails.",
  "custom": false
 },
 {
  "id": "stairmaster-intervals",
  "name": "StairMaster Intervals",
  "aliases": [
   "Stair Climber Intervals",
   "Stair Intervals"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "stairClimber",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 1
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.35,
   "stimulus": 0.8,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1200,
  "conditioning": {
   "style": "intervals",
   "zones": [
    4,
    5
   ],
   "progression": {
    "intensity": {
     "unit": "level",
     "step": 1,
     "range": [
      1,
      20
     ],
     "start": 10,
     "label": "Level",
     "lowerIsHarder": false
    },
    "amount": {
     "unit": "rounds",
     "step": 1,
     "range": [
      1,
      30
     ],
     "start": 4,
     "label": "Rounds",
     "lowerIsHarder": false
    },
    "setting": "easyInterval"
   },
   "workSeconds": 60,
   "restSeconds": 60
  },
  "cue": "Hard minute, easy minute; let the heart rate fall before the next push.",
  "custom": false
 },
 {
  "id": "bike-zone-2",
  "name": "Bike",
  "aliases": [
   "Bike Zone 2",
   "Cycling Zone 2",
   "Easy Bike Ride"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "bike",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.15,
   "local": 0.2,
   "stimulus": 0.7,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1800,
  "conditioning": {
   "style": "steady",
   "zones": [
    2,
    2
   ],
   "progression": {
    "intensity": {
     "unit": "level",
     "step": 1,
     "range": [
      1,
      40
     ],
     "start": 8,
     "label": "Level",
     "lowerIsHarder": false
    },
    "amount": {
     "unit": "distance",
     "step": 0.5,
     "range": [
      500,
      100000
     ],
     "start": 5000,
     "label": "Distance",
     "lowerIsHarder": false,
     "mileStep": 0.25
    }
   }
  },
  "cue": "Steady spin at a pace you could hold a conversation at.",
  "custom": false
 },
 {
  "id": "bike-30-30-intervals",
  "name": "Bike 30/30 Intervals",
  "aliases": [
   "Bike Intervals",
   "Bike Sprints",
   "30-30 Bike"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "bike",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.35,
   "local": 0.3,
   "stimulus": 0.8,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1200,
  "conditioning": {
   "style": "intervals",
   "zones": [
    4,
    5
   ],
   "progression": {
    "intensity": {
     "unit": "level",
     "step": 1,
     "range": [
      1,
      40
     ],
     "start": 14,
     "label": "Level",
     "lowerIsHarder": false
    },
    "amount": {
     "unit": "rounds",
     "step": 1,
     "range": [
      1,
      60
     ],
     "start": 8,
     "label": "Rounds",
     "lowerIsHarder": false
    },
    "setting": "easyInterval"
   },
   "workSeconds": 30,
   "restSeconds": 30
  },
  "cue": "30 seconds hard, 30 easy; keep every hard rep the same power.",
  "custom": false
 },
 {
  "id": "rower-zone-2",
  "name": "Rower",
  "aliases": [
   "Rower Zone 2",
   "Rowing Zone 2",
   "Erg Steady"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "rower",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.2,
   "local": 0.25,
   "stimulus": 0.7,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1800,
  "conditioning": {
   "style": "steady",
   "zones": [
    2,
    2
   ],
   "progression": {
    "intensity": {
     "unit": "splitPace",
     "step": 5,
     "range": [
      80,
      240
     ],
     "start": 150,
     "label": "Pace",
     "lowerIsHarder": true
    },
    "amount": {
     "unit": "metres",
     "step": 250,
     "range": [
      250,
      30000
     ],
     "start": 2000,
     "label": "Distance",
     "lowerIsHarder": false
    }
   }
  },
  "cue": "Steady strokes, about 20 a minute; legs, back, arms.",
  "custom": false
 },
 {
  "id": "rower-500m-repeats",
  "name": "Rower 500 m Repeats",
  "aliases": [
   "500m Repeats",
   "Row Intervals",
   "Erg Intervals"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "rower",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "lowerBack",
    "stress": 2
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.45,
   "local": 0.35,
   "stimulus": 0.85,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1440,
  "conditioning": {
   "style": "intervals",
   "zones": [
    4,
    5
   ],
   "progression": {
    "intensity": {
     "unit": "splitPace",
     "step": 2,
     "range": [
      76,
      220
     ],
     "start": 126,
     "label": "Pace",
     "lowerIsHarder": true
    },
    "amount": {
     "unit": "rounds",
     "step": 1,
     "range": [
      1,
      20
     ],
     "start": 2,
     "label": "Rounds",
     "lowerIsHarder": false
    },
    "setting": "easyInterval"
   },
   "workSeconds": 120,
   "restSeconds": 120
  },
  "cue": "Hold one hard split for every 500; rest easy between.",
  "custom": false
 },
 {
  "id": "treadmill-incline-walk",
  "name": "Treadmill Incline Walk",
  "aliases": [
   "Incline Walk",
   "12-3-30"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "treadmill",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "ankle",
    "stress": 1
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.12,
   "local": 0.2,
   "stimulus": 0.65,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1800,
  "conditioning": {
   "style": "steady",
   "zones": [
    2,
    2
   ],
   "progression": {
    "intensity": {
     "unit": "speed",
     "step": 0.5,
     "range": [
      2,
      9
     ],
     "start": 5,
     "label": "Speed",
     "lowerIsHarder": false,
     "mileStep": 0.3
    },
    "amount": {
     "unit": "distance",
     "step": 0.1,
     "range": [
      100,
      20000
     ],
     "start": 1000,
     "label": "Distance",
     "lowerIsHarder": false,
     "mileStep": 0.05
    },
    "setting": "incline"
   }
  },
  "cue": "Brisk walk on a steep incline; don't hold the rails.",
  "custom": false
 },
 {
  "id": "treadmill-intervals",
  "name": "Treadmill Intervals",
  "aliases": [
   "Treadmill Sprints",
   "Run Intervals"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "treadmill",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.4,
   "local": 0.35,
   "stimulus": 0.8,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1200,
  "conditioning": {
   "style": "intervals",
   "zones": [
    4,
    5
   ],
   "progression": {
    "intensity": {
     "unit": "speed",
     "step": 0.5,
     "range": [
      4,
      25
     ],
     "start": 11,
     "label": "Speed",
     "lowerIsHarder": false,
     "mileStep": 0.3
    },
    "amount": {
     "unit": "rounds",
     "step": 1,
     "range": [
      1,
      30
     ],
     "start": 3,
     "label": "Rounds",
     "lowerIsHarder": false
    },
    "setting": "easyInterval"
   },
   "workSeconds": 60,
   "restSeconds": 90
  },
  "cue": "Fast minute, then walk or jog easy until breathing settles.",
  "custom": false
 },
 {
  "id": "outdoor-run",
  "name": "Outdoor Run",
  "aliases": [
   "Run",
   "Easy Run",
   "Jog"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "knee",
    "stress": 2
   },
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "hip",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.25,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1800,
  "conditioning": {
   "style": "steady",
   "zones": [
    2,
    3
   ],
   "progression": {
    "intensity": {
     "unit": "pace",
     "step": 10,
     "range": [
      150,
      720
     ],
     "start": 360,
     "label": "Pace",
     "lowerIsHarder": true,
     "mileStep": 15
    },
    "amount": {
     "unit": "distance",
     "step": 0.2,
     "range": [
      200,
      50000
     ],
     "start": 2000,
     "label": "Distance",
     "lowerIsHarder": false,
     "mileStep": 0.1
    }
   }
  },
  "cue": "Easy to moderate; you should be able to speak in sentences.",
  "custom": false
 },
 {
  "id": "brisk-walk",
  "name": "Brisk Walk",
  "aliases": [
   "Walk",
   "Power Walk"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "ankle",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.08,
   "local": 0.15,
   "stimulus": 0.55,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 1800,
  "conditioning": {
   "style": "steady",
   "zones": [
    2,
    2
   ],
   "progression": {
    "intensity": {
     "unit": "pace",
     "step": 15,
     "range": [
      420,
      1200
     ],
     "start": 660,
     "label": "Pace",
     "lowerIsHarder": true,
     "mileStep": 20
    },
    "amount": {
     "unit": "distance",
     "step": 0.1,
     "range": [
      100,
      30000
     ],
     "start": 1000,
     "label": "Distance",
     "lowerIsHarder": false,
     "mileStep": 0.05
    }
   }
  },
  "cue": "Purposeful pace, arms swinging; hills welcome.",
  "custom": false
 },
 {
  "id": "jump-rope-intervals",
  "name": "Jump Rope Intervals",
  "aliases": [
   "Skipping Intervals",
   "Jump Rope"
  ],
  "kind": "conditioning",
  "pattern": "conditioning",
  "equipment": "bodyweight",
  "apparatus": [],
  "muscles": [],
  "joints": [
   {
    "joint": "ankle",
    "stress": 2
   },
   {
    "joint": "knee",
    "stress": 1
   }
  ],
  "fatigue": {
   "systemic": 0.3,
   "local": 0.3,
   "stimulus": 0.75,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 600,
  "conditioning": {
   "style": "intervals",
   "zones": [
    4,
    5
   ],
   "progression": {
    "intensity": {
     "unit": "skips",
     "step": 10,
     "range": [
      60,
      220
     ],
     "start": 110,
     "label": "Skips a minute",
     "lowerIsHarder": false
    },
    "amount": {
     "unit": "rounds",
     "step": 1,
     "range": [
      1,
      60
     ],
     "start": 8,
     "label": "Rounds",
     "lowerIsHarder": false
    }
   },
   "workSeconds": 30,
   "restSeconds": 30
  },
  "cue": "Light bounces on the balls of the feet; 30 on, 30 off.",
  "custom": false
 },
 {
  "id": "sauna",
  "name": "Sauna",
  "aliases": [
   "Dry Sauna",
   "Finnish Sauna"
  ],
  "kind": "recovery",
  "pattern": "recovery",
  "equipment": "bodyweight",
  "apparatus": [
   "sauna"
  ],
  "muscles": [],
  "joints": [],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.0,
   "stimulus": 0.0,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 900,
  "cue": "Sit or lie on a lower bench to start; leave if you feel dizzy or unwell. A big glass of water afterwards.",
  "custom": false
 },
 {
  "id": "steam-room",
  "name": "Steam Room",
  "aliases": [
   "Steam Bath",
   "Hammam"
  ],
  "kind": "recovery",
  "pattern": "recovery",
  "equipment": "bodyweight",
  "apparatus": [
   "steamRoom"
  ],
  "muscles": [],
  "joints": [],
  "fatigue": {
   "systemic": 0.0,
   "local": 0.0,
   "stimulus": 0.0,
   "failureMultiplier": 1.0
  },
  "safetyTier": "safeToFail",
  "loadBasis": "none",
  "unilateral": false,
  "reps": {
   "strength": {
    "lower": 1,
    "upper": 1
   },
   "hypertrophy": {
    "lower": 1,
    "upper": 1
   }
  },
  "rest": {
   "strength": 0,
   "hypertrophy": 0
  },
  "restRole": "accessory",
  "mobilityTargets": [],
  "timed": true,
  "seconds": 600,
  "cue": "Shorter than a sauna: the wet heat feels hotter. Leave if you feel dizzy; drink water afterwards.",
  "custom": false
 }
]
"""#
