// Makes the drawings on Stadig Lift's exercise pages, from the set's files in `source` and what's drawn
// here. Run Scripts/exercise-drawings.sh after a change and look at every drawing: the numbers are
// positions on the set's 512-point page, read off it by eye. ATTRIBUTION.md says whose art it is.
import CoreGraphics

// MARK: Wall Slides

// The set's overhead press without its dumbbells: open hands drawn in, and a wall behind.
let pressedUp = source("arnold-press-1")
let pressedLow = source("arnold-press-3", speck: 7)

func againstWall(_ figure: CGPath, _ hands: [(lines: CGPath, body: CGPath)]) -> CGPath {
    let figure = hands.reduce(figure) { $0.cut($1.body).plus($1.lines) }
    let wall = line([(128, 0), (128, 448), (388, 425), (388, -23), (128, 0)], 3.2, smooth: false)
    return figure.plus(wall.cut(figure.solid))
}

let armsUp = againstWall(
    pressedUp.cut(area([(140, -5), (246, -5), (246, 72), (212, 72), (211, 54), (206, 55), (187, 55), (186.5, 60), (180, 66), (140, 68)]))
        .cut(area([(250, -5), (350, -5), (350, 68), (325, 66), (317.5, 60), (317, 55), (298, 55), (293, 54), (291, 72), (250, 72)])),
    [hand((197, 55), tilt: -2, flip: false, size: 0.97), hand((307, 55), tilt: 2, flip: true, size: 0.97)])

// The face and neck keep their fine lines: shaving the tracing's spurs off would take them too.
let face = area([
    (236, 116), (262, 120), (300, 138), (294, 160), (284, 185), (284, 236), (229, 236), (224, 200), (214, 172), (206, 140), (222, 131),
])
let lowArms = pressedLow.shaved(0.95).plus(pressedLow.keep(face)).keep(area([(120, 40), (400, 40), (400, 232), (120, 232)]))
    .cut(area([(120, 90), (196, 90), (196, 124), (190, 134), (183, 142), (176, 141), (152, 139), (150, 152), (120, 152)]))
    .cut(area([(312, 90), (395, 90), (395, 152), (366, 152), (363, 136), (345, 136), (338, 142), (312, 142)]))
    .moved(1.5, 9.5)
    .cut(area([(176, 120), (206, 128), (207, 142), (200, 147), (195, 156), (193, 167), (186, 172), (179, 162)]))
    .cut(area([(298, 132), (314, 138), (330, 160), (328, 169), (322, 173), (311, 165), (305, 153), (298, 145)]))
    .plus(line([(207, 136.5), (198, 141), (190.5, 150), (185.5, 162), (181, 173)], 3))
    .plus(line([(297, 138.5), (305, 142.5), (312.5, 151), (318.5, 163), (326.5, 174)], 3))
let standing = pressedUp.cut(area([(120, -10), (400, -10), (400, 240), (120, 240)]))
let armsBent = againstWall(
    lowArms.plus(standing), [hand((164.5, 150), tilt: -5, flip: false, size: 0.9), hand((353, 148), tilt: 5, flip: true, size: 0.9)])

write("wall-slides", [armsBent, armsUp])

// MARK: 90/90 Hip Switches

// The set's seated twist from the waist up, without its plate. The legs, feet and shorts are drawn.
let seated = source("torso-twist-stretch-1")

let seatedTop = seated.keep(
    area([
        (225, 30), (465, 30), (465, 256), (404, 256), (398, 246), (376, 256), (370, 244), (377, 214), (388, 196), (398, 184), (388, 168),
        (360, 176), (330, 178), (330, 186), (320, 196), (318, 212), (325, 222), (320, 246), (300, 250), (286, 238), (252, 238), (240, 228),
        (225, 226),
    ])
).turn(0, at: (335, 130), move: (-79, 20), scale: (0.88, 0.88))
/// The waistband's line, and what's above it: shorts and thighs stop there.
let waistband = area([
    (196, 262), (205, 280), (230, 287), (256, 289.5), (284, 286), (309, 279), (314, 266), (330, 250), (190, 250),
])
// With the chest, the belly and the sides the plate covered.
let torso = [
    line([(247, 199), (262, 203), (284, 202), (300, 193), (308, 185)], 3.4), line([(212, 248), (211, 262), (207, 280)]),
    line([(301, 252), (302, 264), (307, 279)]), line([(207, 279), (230, 287), (256, 289), (284, 286), (307, 279)], 3.6),
    flick((254, 208), (253, 238), (255, 276), 3), flick((236, 250), (238, 262), (245, 276), 2.8), flick((276, 250), (274, 262), (268, 276), 2.8),
    flick((240, 226), (248, 231), (254, 228), 2.8), flick((258, 228), (266, 231), (276, 227), 2.8),
].reduce(seatedTop) { $0.plus($1) }

/// A bare leg in shorts, bent at the knee; its calf to the left of the shin as it runs to the ankle, or the right.
struct Leg {
    let hip: Point
    let knee: Point
    let ankle: Point
    let calfLeft: Bool

    var skin: CGPath { thigh.plus(shin) }

    private var thigh: CGPath {
        limb(hip, knee, [(0, 28, 28), (0.3, 28, 28), (0.65, 25, 24), (0.9, 20, 20), (1.06, 17, 17), (1.16, 8, 8)])
    }

    private var shin: CGPath {
        let widths: [(CGFloat, CGFloat, CGFloat)] = [
            (-0.12, 9, 9), (0, 17, 17), (0.2, 22, 16), (0.36, 22.5, 15.5), (0.62, 17, 13.5), (0.88, 11.5, 10.5), (1.04, 10.5, 10.5),
        ]
        return limb(knee, ankle, calfLeft ? widths : widths.map { ($0.0, $0.2, $0.1) })
    }

    func shorts(hem: CGFloat) -> CGPath {
        limb(hip, knee, [(-0.25, 20, 20), (0, 31, 31), (0.3, 31, 31), (hem - 0.06, 29, 29), (hem, 25, 25), (hem + 0.03, 10, 10)])
    }
}

func kneesDown() -> CGPath {
    let lead = Leg(hip: (279, 304), knee: (402, 331), ankle: (353, 392), calfLeft: true)
    let trail = Leg(hip: (228, 313), knee: (279, 376), ankle: (152, 392), calfLeft: false)
    let leadFoot = foot((352, 392), turn: -38, flip: true)
    let trailFoot = foot((154, 391), turn: 62, flip: false)
    let seat = area(
        [(206, 280), (230, 287), (256, 289), (284, 286), (308, 279), (318, 300), (300, 336), (270, 344), (226, 340), (204, 316), (201, 296)],
        smooth: true)
    let shorts = seat.plus(lead.shorts(hem: 0.56)).plus(trail.shorts(hem: 0.62)).cut(waistband)
    let figure = torso.front(lead.skin.plus(leadFoot.skin).cut(waistband)).plus(leadFoot.lines)
        .front(trail.skin.plus(trailFoot.skin)).plus(trailFoot.lines).front(shorts)
    return [
        // The shorts' folds, then the knees and shins.
        line([(263, 337), (268, 325), (266, 312)], 3.6), flick((266, 312), (262, 302), (252, 294), 3.4),
        flick((318, 292), (300, 298), (284, 312), 3.2),
        flick((338, 300), (322, 306), (308, 318), 3), flick((216, 296), (226, 306), (240, 312), 3), flick((212, 316), (222, 328), (236, 336), 3),
        flick((372, 318), (384, 321), (392, 328), 2.8), flick((376, 350), (370, 362), (362, 372), 2.8),
        flick((392, 344), (396, 338), (396, 330), 2.6),
        flick((262, 372), (270, 374), (276, 382), 2.8), flick((242, 388), (218, 392), (196, 394), 2.8),
        flick((250, 378), (238, 377), (228, 379), 2.4),
    ].reduce(figure) { $0.plus($1) }
}

func kneesUp() -> CGPath {
    let left = Leg(hip: (222, 322), knee: (140, 270), ankle: (130, 380), calfLeft: false)
    let right = Leg(hip: (278, 322), knee: (360, 270), ankle: (370, 380), calfLeft: true)
    let leftFoot = foot((130, 380), turn: 20, flip: false)
    let rightFoot = foot((370, 380), turn: -20, flip: true)
    // Sitting: the seat is on the floor, behind the feet.
    let seat = area(
        [
            (206, 280), (230, 287), (256, 289), (284, 286), (308, 279), (312, 310), (304, 342), (284, 353), (250, 350), (216, 353), (196, 342),
            (188, 310),
        ],
        smooth: true)
    let shorts = seat.plus(left.shorts(hem: 0.58)).plus(right.shorts(hem: 0.58)).cut(waistband)
    let figure = torso.front(left.skin.plus(leftFoot.skin).cut(waistband)).plus(leftFoot.lines)
        .front(right.skin.plus(rightFoot.skin).cut(waistband)).plus(rightFoot.lines).front(shorts)
    return [
        // The floor either side of the seat, the shorts' folds, then the knees and shins.
        line([(168, 357), (332, 357)], 4), line([(250, 348), (251, 332), (249, 316)], 3.6), flick((249, 316), (246, 305), (238, 297), 3.2),
        flick((268, 334), (282, 322), (300, 316), 3.2), flick((232, 334), (218, 322), (200, 316), 3.2),
        flick((290, 300), (302, 294), (312, 286), 2.8), flick((210, 300), (198, 294), (188, 286), 2.8),
        flick((346, 268), (356, 274), (368, 270), 2.8), flick((154, 268), (144, 274), (132, 270), 2.8),
        flick((366, 302), (370, 324), (370, 346), 2.8), flick((134, 302), (130, 324), (130, 346), 2.8),
    ].reduce(figure) { $0.plus($1) }
}

// The other side is the same drawing mirrored about the middle of the hips.
write("hip-90-90-switches", [kneesDown(), kneesUp(), kneesDown().turn(0, at: (250, 0), scale: (-1, 1))])

// MARK: Couch Stretch

// The set's kneeling hip flexor stretch, with the back shin cut off at the knee and turned up a wall.
let kneeling = source("kneeling-hip-flexor-stretch-1")
let kneelingTall = source("kneeling-hip-flexor-stretch-3")

/// The wall at `x` and the floor at `y`, behind everything in `body`.
func inCorner(_ figure: CGPath, body: CGPath, x: CGFloat, y: CGFloat) -> CGPath {
    figure.plus(line([(x, 40), (x, y), (486, y)], 3.4, smooth: false).cut(body))
}

func couchTall() -> CGPath {
    let shin = area([(20, 370), (207, 384), (201, 412), (192, 452), (20, 452)])
    let figure = kneelingTall.cut(shin).cut(area([(186, 398), (204, 404), (201, 418), (196, 452), (186, 452)]))
        .plus(kneelingTall.keep(shin).turn(87, at: (205, 424), move: (-20, -8), scale: (0.97, 0.97)))
        .cut(area([(172, 394), (182, 394), (182, 411), (172, 411)]))
        .cut(area([(192, 402), (200, 403), (201, 412), (196, 420), (190, 412)]))
        .plus(line([(167, 400), (168, 416), (174, 431), (187, 440), (204, 444.5)], 4.6))
    return inCorner(figure, body: figure.solid, x: 160, y: 452)
}

func couchLeaning() -> CGPath {
    let shin = area([(20, 360), (179, 360), (177, 400), (172, 440), (20, 440)])
    // The body above the hips, tipped forward over the front thigh.
    let body = area([
        (100, 0), (320, 0), (320, 240), (299, 240), (298, 255), (282, 265), (256, 270), (256, 276), (240, 284), (206, 271), (100, 271),
    ])
    let belly = area([(212, 180), (298, 180), (298, 254), (281, 264), (254, 269), (216, 249)])
    let tipped: (CGPath) -> CGPath = { $0.turn(24, at: (250, 268)) }
    let figure = kneeling.cut(shin).cut(body).cut(tipped(belly)).cut(area([(196, 262), (218, 262), (218, 279), (196, 279)]))
        .plus(tipped(kneeling.keep(body))).plus(line([(201, 283), (204.5, 270), (212, 259)], 4.4))
        .cut(area([(160, 392), (186, 392), (179, 410), (176, 425), (160, 425)]))
        .plus(
            kneeling.keep(shin).turn(87, at: (178, 412), move: (-17, -8), scale: (0.97, 0.97))
                .cut(area([(146, 391), (186, 391), (186, 412), (146, 412)]))
        )
        .plus(line([(183, 376), (179, 392)], 3.8))
        .plus(line([(141, 396), (143, 411), (151, 423), (165, 430), (180, 433.5)], 4.6))
    let gap = area([
        (141, 290), (182, 300), (200, 280), (260, 280), (240, 380), (200, 434), (160, 430), (143, 410),
    ])
    return inCorner(figure, body: figure.solid.plus(gap), x: 133.5, y: 441)
}

// Both corners in the same place, so the body moves and the room doesn't.
write("couch-stretch", [couchLeaning().moved(26.5, 11), couchTall()])

// MARK: Cat-Cow

// Hands and knees in the same place, so the back moves and the floor doesn't.
write("cat-cow", [source("cat-cow-stretch-1").moved(-14, 16), source("cat-cow-stretch-3")])

// MARK: World's Greatest Stretch

// The last move isn't in the set: the hips back and the front leg straight. It's the set's inchworm,
// with one leg swung forward under the body and the other back on its toes.
func hipsBack() -> CGPath {
    let figure = source("inchworm-2")
    let shinArea = area([
        (74, 182), (90, 184), (101, 192), (131, 200), (137, 206), (136, 216), (123, 232), (121, 252), (103, 278), (75, 334), (64, 368), (50, 376),
        (38, 376), (28, 366), (30, 340), (36, 280), (70, 235),
    ])
    let shoeArea = area([
        (20, 360), (33, 369), (44, 378), (59, 366), (66, 368), (74, 376), (90, 388), (107, 393), (112, 400), (106, 412), (90, 420), (10, 420),
        (10, 395),
    ])
    /// The near leg swung about a hip, its shoe turned on its own at the ankle.
    func leg(_ swing: CGFloat, about hip: Point, shoe turn: CGFloat) -> CGPath {
        let ankle = CGPoint(x: 48, y: 372)
        let swung = ankle.applying(
            CGAffineTransform(translationX: hip.0, y: hip.1).rotated(by: swing * .pi / 180).translatedBy(x: -hip.0, y: -hip.1))
        let shoe = figure.keep(shoeArea).turn(turn, at: (ankle.x, ankle.y), move: (swung.x - ankle.x, swung.y - ankle.y))
        return figure.keep(shinArea).turn(swing, at: hip).cut(shoe.solid).plus(shoe)
    }
    let front = leg(-41, about: (135, 118), shoe: -14)
    let belowHem = area([
        (0, 183), (88, 183.5), (100, 193), (131, 204), (131, 192), (150, 192), (170, 196), (175, 215), (140, 300), (140, 430), (0, 430),
    ])
    // The front leg of the shorts, over the hip.
    let shorts = area([(119, 166), (150, 140), (178, 152), (192, 183), (168, 198), (134, 207), (128, 196)])
    return figure.cut(belowHem).plus(leg(7, about: (112, 150), shoe: 42)).cut(front.solid).plus(front).cut(shorts)
        .plus(line([(119, 166), (126, 185), (133, 206), (162, 199), (190, 183), (184, 168), (179, 157)], 4.2, smooth: false))
        .plus(line([(130, 198), (159, 191), (185, 176)], 2.6))
        .plus(flick((172, 160), (160, 164), (150, 173), 2.8)).plus(flick((168, 152), (154, 151), (140, 157), 2.8))
        // Facing the way the other two do, and their size, on the same floor.
        .turn(0, at: (250, 0), scale: (-1, 1)).turn(0, at: (0, 0), move: (24, 74), scale: (0.96, 0.96))
}

write("worlds-greatest-stretch", [source("worlds-greatest-stretch-3").moved(8, 26), source("worlds-greatest-stretch-1"), hipsBack()])
