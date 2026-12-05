"""Key poses and equipment for each exercise in the Pakerek atlas."""

from functools import partial

from exercise_art import FRAME, GRIP, PAD, STEEL, at, between, front, joint, mix, polar, side


def press(stage, t, *, kind):
    hips, chest = (14, 64), (-36, 65)
    knee, ankle = (52, 61), (61, 7)
    if kind == "incline":
        hips, chest = (15, 55), (-25, 86)
        knee, ankle = (49, 58), (57, 7)
        stage.bench((5, 44), (34, 44))
        stage.bench((-58, 96), (12, 43))
    elif kind == "ball":
        stage.ball((-20, 28), 31)
    else:
        stage.bench((-68, 54), (30, 54))

    if kind == "french":
        elbow = at(chest, -1, 30)
        hand = polar(elbow, 27, mix(182, 91, t))
    else:
        low_x = 6 if kind in ("dumbbells", "ball") else 13
        hand = at(chest, mix(low_x, 1, t), mix(20, 57, t))
        elbow = joint(chest, hand, 31, 27, -1)
    pose = side(hips, chest, elbow, hand, knee, ankle)
    stage.figure(pose)
    if kind in ("dumbbells", "ball"):
        stage.dumbbell(pose.arms[0][2], -10)
        stage.dumbbell(hand, 9)
    else:
        stage.barbell(hand, profile=True, slim=kind == "french")


def dip(stage, t):
    hips = (mix(-12, -9, t), mix(88, 62, t))
    chest = (mix(-3, 17, t), mix(137, 104, t))
    hand = (0, 85)
    for x, y in ((-5, 91), (5, 85)):
        stage.upright(x - 43, y)
        stage.line((x - 43, y), (x + 33, y), 6, STEEL)
    stage.figure(side(hips, chest, joint(chest, hand, 30, 27, -1), hand,
                      at(hips, 9, -36), at(hips, -24, -54), toe=at(hips, -37, -56)))


def overhead(stage, t):
    chest = (0, 144)
    height = mix(145, 199, t)
    hands = ((-24, height), (24, height))
    elbows = tuple(joint(at(chest, sign * 17, 0), hand, 30, 28, -sign)
                   for sign, hand in zip((-1, 1), hands))
    stage.figure(front((0, 94), chest, elbows, hands))
    stage.barbell((0, height))


def lateral_raise(stage, t):
    chest = (0, 146)
    angle = mix(-84, 3, t)
    elbow = polar(at(chest, 17, 0), 30, angle)
    hand = polar(elbow, 27, angle - 7)
    hands = ((-hand[0], hand[1]), hand)
    stage.figure(front((0, 95), chest, ((-elbow[0], elbow[1]), elbow), hands))
    stage.dumbbell(hands[0], 8)
    stage.dumbbell(hands[1], -8)


def rear_fly(stage, t):
    hips, chest = (-13, 89), (5, 128)
    hands = ((mix(9, -68, t), mix(74, 121, t)), (mix(-9, 78, t), mix(74, 121, t)))
    shoulders = (at(chest, -17, 0), at(chest, 17, 0))
    elbows = tuple(joint(shoulder, hand, 30, 27, sign)
                   for sign, shoulder, hand in zip((-1, 1), shoulders, hands))
    for anchor, hand in zip(((105, 14), (-105, 14)), hands):
        stage.stack(anchor[0], 112)
        stage.cable(anchor, hand)
    stage.figure(front(hips, chest, elbows, hands, ((-26, 45), (13, 45)),
                       ((-30, 7), (15, 7))))


def upright_row(stage, t):
    chest = (0, 145)
    y = mix(88, 138, t)
    hands = ((-18, y), (18, y))
    elbows = tuple(joint(at(chest, sign * 17, 0), hand, 30, 27, sign)
                   for sign, hand in zip((-1, 1), hands))
    stage.figure(front((0, 94), chest, elbows, hands))
    stage.barbell((0, y), half_width=43)


def curls(stage, t, *, kind):
    if kind in ("incline", "preacher", "wrist"):
        hips, chest = (0, 54), (-5, 104)
        knee, foot = (43, 54), (47, 8)
        stage.bench((-22, 44), (22, 44))
        if kind == "incline":
            chest = (-25, 99)
            stage.bench((-48, 112), (-1, 44))
            elbow = at(chest, -3, -31)
            hand = polar(elbow, 28, mix(-81, 71, t))
        elif kind == "preacher":
            chest = (4, 103)
            elbow = (33, 78)
            stage.bench((13, 93), (40, 73))
            hand = polar(elbow, 27, mix(-28, 84, t))
        else:
            chest = (16, 98)
            elbow = (24, 57)
            wrist = (51, 58)
            hand = wrist
        pose = side(hips, chest, elbow, hand, knee, foot)
        stage.figure(pose)
        if kind == "wrist":
            grip = polar(wrist, 9, mix(-43, 55, t))
            stage.line(wrist, grip, 7, GRIP)
            stage.barbell(grip, profile=True, slim=True)
        else:
            stage.dumbbell(hand, 90 if kind == "preacher" else -8)
        return

    elbow = (7, 116)
    hand = polar(elbow, 28, mix(-90, 76 if kind == "standard" else 58, t))
    stage.figure(side((0, 96), (5, 146), elbow, hand, (3, 53), (4, 7)))
    stage.barbell(hand, profile=True, slim=kind == "reverse")


def shrug(stage, t, *, equipment):
    elevation = 9 * t
    chest = (0, 143 + elevation)
    y = 86 + elevation
    hands = ((-28, y), (28, y))
    elbows = ((-24, y + 27), (24, y + 27))
    stage.figure(front((0, 93), chest, elbows, hands, head=(0, 167)))
    if equipment == "bar":
        stage.barbell((0, y), half_width=51)
    else:
        for hand in hands:
            stage.dumbbell(hand, 16)


def vertical_pull(stage, t, *, hanging):
    if hanging:
        height = 208
        torso_y = mix(151, 196, t)
        hips = (0, torso_y - 49)
        knees = ((-16, hips[1] - 39), (16, hips[1] - 39))
        ankles = ((-10, hips[1] - 74), (9, hips[1] - 74))
        for x in (-101, 101):
            stage.upright(x, height)
        stage.line((-101, height), (101, height), 6, STEEL)
        stage.line((-53, height), (53, height), 5, GRIP)
    else:
        height = mix(187, 135, t)
        torso_y = 127
        hips = (0, 77)
        knees, ankles = ((-26, 53), (26, 53)), ((-25, 8), (25, 8))
        stage.stack(0, 213)
        stage.bench((-22, 66), (22, 66))
        stage.pad((-29, 57), (29, 57), 9)
        stage.cable((0, 210), (0, height))
    chest = (0, torso_y)
    hands = ((-41, height), (41, height))
    elbows = tuple(joint(at(chest, sign * 17, 0), hand, 31, 29, -sign)
                   for sign, hand in zip((-1, 1), hands))
    stage.figure(front(hips, chest, elbows, hands, knees, ankles))
    if not hanging:
        stage.line((-50, height), (50, height), 4, GRIP)


def row(stage, t, *, kind):
    if kind == "seated":
        hips, chest = (-47, 51), (-43, 101)
        knees, ankle = (-6, 52), (38, 23)
        hand = (mix(14, -24, t), mix(81, 83, t))
        elbow = joint(chest, hand, 32, 28, -1)
        stage.bench((-70, 40), (-24, 40))
        stage.pad((38, 10), (52, 38), 7)
        stage.stack(89, 85)
        stage.cable((89, 48), hand)
    else:
        hips, chest = (-34, 93), (10, 118)
        knees, ankle = (-10, 51), (-22, 7)
        if kind == "machine":
            hips, chest = (-40, 90), (6, 105)
            knees, ankle = (-34, 52), (-51, 7)
            stage.bench((-17, 89), (36, 108))
        hand = at(chest, mix(3, -15, t), mix(-59, -14, t))
        elbow = joint(chest, hand, 32, 28, -1)
        if kind == "machine":
            stage.line((73, 12), hand, 5, STEEL)
            stage.pad((61, 4), (86, 4), 8)
            stage.plate(between(hand, (73, 12), 0.26))
    stage.figure(side(hips, chest, elbow, hand, knees, ankle))
    if kind == "barbell":
        stage.barbell(hand, profile=True)
    else:
        stage.circle(hand, 5, GRIP)


def straight_arm_pull(stage, t):
    hips, chest = (-18, 94), (0, 140)
    elbow = polar(chest, 30, mix(30, -67, t))
    hand = polar(elbow, 27, mix(21, -74, t))
    stage.stack(107, 202)
    stage.cable((107, 197), hand)
    stage.figure(side(hips, chest, elbow, hand, (-13, 53), (-21, 7)))
    stage.line(at(hand, -9, 3), at(hand, 9, -3), 4, GRIP)


def squat(stage, t, *, kind):
    if kind == "hack":
        hips = (mix(-8, 17, t), mix(95, 52, t))
        chest = at(hips, -26, 45)
        ankle = (45, 7)
        for offset in (-12, 3):
            stage.line((44 + offset, 13), (-53 + offset, 176), 5, FRAME)
        stage.pad((13, 3), (66, 3), 9)
        stage.pad(at(hips, -11, -9), at(chest, -11, 7), 13)
        stage.pad(at(chest, -20, 10), at(chest, 3, 10), 9)
        hand = at(chest, 10, 7)
        elbow = at(chest, 15, -22)
    elif kind == "ball":
        hips = (mix(-3, -16, t), mix(93, 48, t))
        chest = at(hips, mix(-5, 8, t), 48)
        ankle = (26, 7)
        stage.line((-59, 2), (-59, 185), 6, FRAME)
        stage.ball((-35, chest[1] - 14), 22)
        hand = at(chest, 54, -13)
        elbow = joint(chest, hand, 29, 27, -1)
    else:
        hips = (mix(0, -28, t), mix(94, 50, t))
        chest = polar(hips, 50, mix(85, 68, t))
        ankle = (12, 7)
        hand = at(chest, -8, 5)
        elbow = at(chest, -25, -20)
    knee = joint(hips, ankle, 44, 44, 1)
    stage.figure(side(hips, chest, elbow, hand, knee, ankle))
    if kind == "bar":
        stage.barbell(hand, profile=True)
    elif kind == "hack":
        stage.plate(at(hips, -27, -5))


def leg_press(stage, t, *, calf):
    hips, chest = (-55, 46), (-84, 86)
    hand, elbow = (-46, 49), (-66, 60)
    stage.bench((-103, 95), (-44, 33))
    for delta in (0, 11):
        stage.line((-15, 24 + delta), (84, 123 + delta), 5, FRAME)
    contact = (29, 99) if calf else (mix(2, 28, t), mix(73, 96, t))
    stage.pad(at(contact, 10, -15), at(contact, -13, 17), 11)
    stage.plate(at(contact, 15, 1))
    toe = at(contact, -9, 6)
    ankle = polar(toe, 13, mix(240, 198, t) if calf else 235)
    knee = joint(hips, ankle, 44, 44, 1)
    stage.figure(side(hips, chest, elbow, hand, knee, ankle, toe=toe))


def hip_thrust(stage, t):
    hips, chest = (mix(5, 13, t), mix(32, 65, t)), (-37, 64)
    ankle = (50, 7)
    knee = joint(hips, ankle, 43, 43, 1)
    hand = at(hips, 0, 10)
    elbow = joint(chest, hand, 29, 27, -1)
    stage.bench((-66, 51), (-29, 51))
    stage.figure(side(hips, chest, elbow, hand, knee, ankle, head=(-58, 74)))
    stage.barbell(hand, profile=True)


def hinge(stage, t, *, exercise):
    hips = (mix(-2, -24, t), mix(93, 89, t))
    chest = polar(hips, 51, mix(87, 23 if exercise == "good-morning" else 17, t))
    ankle = (6, 7)
    knee = joint(hips, ankle, 44, 44, 1)
    if exercise == "good-morning":
        hand, elbow = at(chest, -10, 6), at(chest, -25, -18)
    else:
        elbow, hand = at(chest, 1, -30), at(chest, 3, -57)
    stage.figure(side(hips, chest, elbow, hand, knee, ankle))
    stage.barbell(hand, profile=True)


def back_extension(stage, t):
    hips = (0, 69)
    chest = polar(hips, 50, mix(-48, 37, t))
    elbow, hand = at(chest, -3, -15), at(chest, 6, -3)
    stage.line((-85, 3), (20, 3), 7, FRAME)
    stage.line((12, 5), (12, 55), 8, FRAME)
    stage.line((-67, 13), (10, 60), 6, FRAME)
    stage.pad((-14, 53), (11, 64), 13)
    stage.pad((-72, 23), (-55, 23), 9)
    stage.figure(side(hips, chest, elbow, hand, (-35, 43), (-68, 17),
                      toe=(-57, 6), head=polar(chest, 22, mix(-41, 39, t))))


def leg_curl(stage, t, *, kind):
    if kind == "seated":
        hips, chest = (-37, 60), (-45, 110)
        knee = (5, 57)
        ankle = polar(knee, 43, mix(-8, -114, t))
        toe = at(ankle, 11, 4)
        stage.bench((-53, 49), (4, 49))
        stage.pad((-49, 49), (-61, 112))
        stage.pad((-10, 68), (10, 68), 10)
        stage.line((5, 54), ankle, 5, STEEL)
        stage.figure(side(hips, chest, (-29, 81), (-4, 68), knee, ankle, toe=toe))
        stage.pad(at(ankle, -6, -4), at(ankle, 0, -4), 8)
    elif kind == "ball":
        hips, chest = (-12, 40 + 4 * t), (-63, 19)
        center = (mix(75, 50, t), 24)
        ankle = at(center, mix(-2, 7, t), 28)
        knee = joint(hips, ankle, 43, 43, 1)
        if knee[1] < hips[1]:
            knee = joint(hips, ankle, 43, 43, -1)
        stage.mat()
        stage.ball(center, 24)
        stage.figure(side(hips, chest, (-37, 8), (-12, 8), knee, ankle,
                          toe=at(ankle, 7, 8), head=(-85, 14)))
    else:
        knee, ankle = (-35, 12), (-75, 9)
        angle = mix(89, 10, t)
        hips = polar(knee, 43, angle)
        chest = polar(hips, 50, angle)
        elbow = at(chest, 14, -13)
        hand = at(elbow, mix(1, 21, t), mix(19, -17, t))
        hand = (hand[0], max(8, hand[1]))
        stage.mat(-91, 109)
        stage.pad((-87, 3), (-65, 3), 8)
        stage.pad((-85, 17), (-68, 17), 8)
        stage.figure(side(hips, chest, elbow, hand, knee, ankle, toe=(-86, 6)))


def calf_raise(stage, t, *, seated):
    rise = 12 * t
    if seated:
        hips, chest = (-29, 65), (-29, 115)
        knee = (16, 61 + rise)
        ankle, toe = (25, 24 + rise), (42, 22)
        stage.bench((-48, 54), (-15, 54))
        stage.line((-56, 6), (33, 6), 7, FRAME)
        stage.pad((30, 15), (57, 15), 9)
        stage.line((-53, 34), (13, 66 + rise), 6, FRAME)
        stage.pad((2, 69 + rise), (23, 69 + rise), 9)
        stage.plate((-2, 57 + rise))
        elbow, hand = (-13, 90), (7, 75 + rise)
    else:
        hips, chest = (0, 101 + rise), (1, 151 + rise)
        knee = (8, 57 + rise)
        ankle, toe = (4, 16 + rise), (23, 14)
        stage.upright(-54, 183)
        stage.pad((9, 7), (47, 7), 10)
        stage.line((-54, 156 + rise), (14, 156 + rise), 6, STEEL)
        stage.pad((-12, 160 + rise), (18, 160 + rise), 10)
        stage.plate((-38, 147 + rise))
        elbow, hand = (19, 123 + rise), (21, 151 + rise)
    stage.figure(side(hips, chest, elbow, hand, knee, ankle, toe=toe))


def adduction(stage, t):
    span = mix(49, 15, t)
    hips, chest = (0, 65), (0, 114)
    knees, ankles = ((-span, 57), (span, 57)), ((-span, 20), (span, 20))
    stage.bench((-24, 53), (24, 53))
    stage.pad((0, 57), (0, 128), 30)
    for sign in (-1, 1):
        stage.line((sign * 13, 45), (sign * span, 42), 5, FRAME)
        stage.pad((sign * (span - 8), 48), (sign * (span - 8), 67), 8)
    stage.figure(front(hips, chest, ((-30, 86), (30, 86)), ((-27, 66), (27, 66)),
                       knees, ankles))


def abduction(stage, t):
    hips, chest = (-4, 94), (-6, 145)
    ankle = polar(at(hips, 10, 0), 83, mix(-87, -61, t))
    knee = between(at(hips, 10, 0), ankle, .52)
    stage.stack(-81, 153)
    cuff = at(ankle, -2, 6)
    stage.cable((-81, 11), cuff)
    stage.line((-80, 126), (-47, 126), 6, STEEL)
    stage.figure(front(hips, chest, ((-43, 115), (20, 117)), ((-48, 126), (19, 90)),
                       ((-16, 50), knee), ((-17, 7), ankle)))
    stage.line(at(cuff, -4, 0), at(cuff, 6, 0), 4, PAD)


def lateral_lunge(stage, signed):
    t = abs(signed)
    direction = -1 if signed < 0 else 1

    def mirror(x, y):
        return direction * x, y

    hips = mirror(34 * t, 94 - 27 * t)
    chest = at(hips, -8 * direction * t, 48)
    knee_move = mirror(mix(16, 55, t), mix(52, 51, t))
    ankle_move = mirror(mix(18, 58, t), 7)
    knee_fixed = mirror(mix(-16, -1, t), mix(52, 37, t))
    ankle_fixed = mirror(-18, 7)
    elbow_reach = at(chest, -direction * mix(22, 32, t), mix(-29, 19, t))
    hand_reach = at(chest, -direction * mix(21, 46, t), mix(-55, 40, t))
    elbow_down, hand_down = at(chest, direction * 22, -29), at(chest, direction * 21, -55)
    limbs = [(elbow_reach, hand_reach, knee_fixed, ankle_fixed),
             (elbow_down, hand_down, knee_move, ankle_move)]
    if direction < 0:
        limbs.reverse()
    elbows, hands, knees, ankles = zip(*limbs)
    stage.figure(front(hips, chest, elbows, hands, knees, ankles))


def leg_raise(stage, t):
    hips, chest = (1, 13), (-50, 17)
    angle = mix(-3, 81, t)
    knee = polar(hips, 42, angle)
    ankle = polar(knee, 42, angle + 3)
    stage.mat()
    stage.figure(side(hips, chest, (-22, 8), (5, 7), knee, ankle,
                      toe=polar(ankle, 12, angle - 22), head=(-73, 15)))


def trunk_curl(stage, t, *, weighted):
    hips = (4, 13)
    angle = mix(177, 147 if weighted else 79, t)
    chest = polar(hips, 47, angle)
    knee, ankle = (39, 43), (59, 7)
    elbow = at(chest, 13, 17)
    hand = at(chest, 2, 8)
    stage.mat()
    stage.figure(side(hips, chest, elbow, hand, knee, ankle,
                      head=polar(chest, 22, mix(170, 142 if weighted else 78, t))))
    if weighted:
        stage.plate(at(hand, 2, 3))


def superman(stage, t):
    hips, chest = (-12, 13), (37, mix(14, 29, t))
    knee = polar(hips, 42, mix(181, 169, t))
    ankle = polar(knee, 40, mix(183, 162, t))
    elbow = polar(chest, 30, mix(-8, 17, t))
    hand = polar(elbow, 27, mix(-5, 15, t))
    stage.mat(-130, 114)
    stage.figure(side(hips, chest, elbow, hand, knee, ankle,
                      toe=polar(ankle, 11, mix(213, 185, t)), head=at(chest, 21, mix(-1, 8, t))))


def cable_diagonal(stage, t, *, kind):
    chop = kind == "chop"
    start = (-53, 162) if chop else (-53, 53 if kind != "split" else 84)
    end = (54, 53) if chop else (53, 160 if kind != "split" else 186)
    middle = (mix(start[0], end[0], t), mix(start[1], end[1], t) + 12 * (4 * t * (1 - t)))
    hands = (at(middle, -5, 1), at(middle, 5, -1))
    if kind == "split":
        hips, chest = (0, 87), (mix(-7, 9, t), 137)
        knees = ((-22, 43), (21, 48))
        ankles = ((-24, 10), (46, 7))
    else:
        hips, chest = (0, 56), (mix(-6, 8, t), 107)
        knees, ankles = ((-16, 12), (16, 12)), ((-29, 7), (27, 7))
        stage.mat(-52, 63)
    shoulders = (at(chest, -17, 0), at(chest, 17, 0))
    elbows = tuple(joint(shoulder, hand, 30, 27, -1) for shoulder, hand in zip(shoulders, hands))
    anchor = (-103, 194 if chop else 16)
    stage.stack(anchor[0], 197 if chop else 151)
    stage.cable(anchor, middle)
    stage.figure(front(hips, chest, elbows, hands, knees, ankles))
    stage.line(hands[0], hands[1], 4, GRIP)


MOTIONS = {
    "dumbbell-bench-press": partial(press, kind="dumbbells"),
    "incline-bench-press": partial(press, kind="incline"),
    "exercise-ball-dumbbell-bench-press": partial(press, kind="ball"),
    "chest-dip": dip,
    "military-press": overhead,
    "dumbbell-lateral-raise": lateral_raise,
    "bent-over-low-pulley-rear-delt-fly": rear_fly,
    "close-grip-bench-press": partial(press, kind="close"),
    "ez-bar-skullcrusher": partial(press, kind="french"),
    "standing-barbell-curl": partial(curls, kind="standard"),
    "incline-dumbbell-curl": partial(curls, kind="incline"),
    "dumbbell-hammer-preacher-curl": partial(curls, kind="preacher"),
    "seated-barbell-wrist-curl": partial(curls, kind="wrist"),
    "reverse-grip-barbell-curl": partial(curls, kind="reverse"),
    "barbell-shrug": partial(shrug, equipment="bar"),
    "dumbbell-shrug": partial(shrug, equipment="dumbbells"),
    "barbell-upright-row": upright_row,
    "seated-cable-row": partial(row, kind="seated"),
    "machine-t-bar-row": partial(row, kind="machine"),
    "bent-over-row": partial(row, kind="barbell"),
    "lat-pull-down": partial(vertical_pull, hanging=False),
    "wide-grip-pull-up": partial(vertical_pull, hanging=True),
    "straight-arm-lat-pull-down": straight_arm_pull,
    "superman": superman,
    "sit-up": partial(trunk_curl, weighted=False),
    "lying-floor-leg-raise": leg_raise,
    "weighted-crunch": partial(trunk_curl, weighted=True),
    "tall-kneeling-cable-lift": partial(cable_diagonal, kind="lift"),
    "tall-kneeling-cable-chop": partial(cable_diagonal, kind="chop"),
    "split-stance-cable-lift": partial(cable_diagonal, kind="split"),
    "barbell-hip-thrust": hip_thrust,
    "hyperextension": back_extension,
    "good-mornings": partial(hinge, exercise="good-morning"),
    "barbell-back-squat": partial(squat, kind="bar"),
    "leg-press": partial(leg_press, calf=False),
    "machine-hack-squat": partial(squat, kind="hack"),
    "exercise-ball-wall-squat": partial(squat, kind="ball"),
    "stiff-leg-deadlift": partial(hinge, exercise="stiff-deadlift"),
    "seated-leg-curl": partial(leg_curl, kind="seated"),
    "exercise-ball-leg-curl": partial(leg_curl, kind="ball"),
    "nordic-hamstring-curl": partial(leg_curl, kind="nordic"),
    "standing-machine-calf-raise": partial(calf_raise, seated=False),
    "seated-calf-raise": partial(calf_raise, seated=True),
    "45-degree-leg-press-calf-raise": partial(leg_press, calf=True),
    "hip-adduction-machine": adduction,
    "alternating-lateral-lunge-with-overhead-reach": lateral_lunge,
    "cable-hip-abduction": abduction,
}
