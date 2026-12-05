"""Drawing primitives for the local Pakerek exercise demonstrations."""

from dataclasses import dataclass
from math import cos, hypot, radians, sin, sqrt

from PIL import Image, ImageDraw


Point = tuple[float, float]
Limb = tuple[Point, Point, Point]

INK = "#14111c"
FRAME = "#655776"
STEEL = "#8a7aa0"
PAD = "#493957"
GRIP = "#e1cef5"
PLATE = "#9270c4"
TOP = "#b89be6"
SHORTS = "#7357a2"
SKIN = "#eadef6"
SHOE = "#ddd1ed"


def at(point: Point, x: float, y: float) -> Point:
    return point[0] + x, point[1] + y


def polar(point: Point, length: float, angle: float) -> Point:
    angle = radians(angle)
    return point[0] + length * cos(angle), point[1] + length * sin(angle)


def mix(a, b, fraction):
    return a + (b - a) * fraction


def between(a: Point, b: Point, fraction: float) -> Point:
    return mix(a[0], b[0], fraction), mix(a[1], b[1], fraction)


def joint(a: Point, b: Point, first: float, second: float, bend: int) -> Point:
    """Place a knee or elbow while the end of the limb stays planted."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    actual = hypot(dx, dy)
    if not actual:
        return at(a, first, 0)
    distance = min(first + second, max(abs(first - second) + 0.001, actual))
    along = (first * first - second * second + distance * distance) / (2 * distance)
    height = bend * sqrt(max(0, first * first - along * along))
    return at(a, (dx * along - dy * height) / actual, (dy * along + dx * height) / actual)


@dataclass(frozen=True)
class Figure:
    hips: Point
    chest: Point
    arms: tuple[Limb, Limb]
    legs: tuple[Limb, Limb]
    toes: tuple[Point, Point]
    frontal: bool = False
    head: Point | None = None


def side(hips, chest, elbow, hand, knee, ankle, *, toe=None, head=None, far_arm=None, far_leg=None):
    shoulder = chest
    far_elbow, far_hand = far_arm or (at(elbow, -7, 3), at(hand, -7, 3))
    far_knee, far_ankle = far_leg or (at(knee, -9, 2), at(ankle, -9, 2))
    toe = toe or at(ankle, 13, -2)
    far_toe = at(far_ankle, toe[0] - ankle[0], toe[1] - ankle[1])
    return Figure(
        hips, chest,
        ((at(shoulder, -5, 3), far_elbow, far_hand), (shoulder, elbow, hand)),
        ((at(hips, -6, 2), far_knee, far_ankle), (hips, knee, ankle)),
        (far_toe, toe),
        head=head,
    )


def front(hips, chest, elbows=None, hands=None, knees=None, ankles=None, *, head=None):
    elbows = elbows or (at(chest, -22, -29), at(chest, 22, -29))
    hands = hands or (at(chest, -21, -55), at(chest, 21, -55))
    knees = knees or (at(hips, -14, -43), at(hips, 14, -43))
    ankles = ankles or (at(hips, -17, -86), at(hips, 17, -86))
    shoulders = (at(chest, -17, 0), at(chest, 17, 0))
    hip_joints = (at(hips, -10, 0), at(hips, 10, 0))
    return Figure(
        hips, chest, tuple(zip(shoulders, elbows, hands)), tuple(zip(hip_joints, knees, ankles)),
        (at(ankles[0], -8, -3), at(ankles[1], 8, -3)), frontal=True, head=head,
    )


class Stage:
    """A 480 × 270 illustration with world units measured upwards from the floor."""

    width = 480
    height = 270
    scale = 2

    def __init__(self):
        self.image = Image.new("RGBA", (self.width * self.scale, self.height * self.scale))
        self.draw = ImageDraw.Draw(self.image)

    def pixel(self, point):
        return (self.width / 2 + point[0]) * self.scale, (238 - point[1]) * self.scale

    def ellipse(self, center, radii, color, *, outline=None):
        x, y = center
        a, b = radii
        self.draw.ellipse((*self.pixel((x - a, y + b)), *self.pixel((x + a, y - b))),
                          fill=color, outline=outline, width=self.scale)

    def circle(self, center, radius, color, *, outline=None):
        self.ellipse(center, (radius, radius), color, outline=outline)

    def polygon(self, points, color, *, outline=None):
        self.draw.polygon([self.pixel(point) for point in points], fill=color, outline=outline)

    def line(self, start, end, width, color):
        thickness = max(1, round(width * self.scale))
        self.draw.line([self.pixel(start), self.pixel(end)], fill=color, width=thickness)
        if width > 2:
            self.circle(start, width / 2, color)
            self.circle(end, width / 2, color)

    def pad(self, start, end, width=12):
        self.line(start, end, width + 3, INK)
        self.line(start, end, width, PAD)
        self.line(at(start, 0, width / 3), at(end, 0, width / 3), 1.5, STEEL)

    def upright(self, x, height):
        self.line((x, 3), (x, height), 7, FRAME)
        self.line((x - 12, 3), (x + 12, 3), 6, FRAME)

    def bench(self, left, right):
        for point in (left, right):
            x, y = point
            self.line((x, 3), (x, y), 6, FRAME)
            self.line((x - 9, 3), (x + 9, 3), 5, FRAME)
        self.pad(left, right)

    def mat(self, left=-119, right=119):
        self.line((left, 2), (right, 2), 4, "#695481")

    def ball(self, center, radius):
        self.circle(center, radius, "#5b4679", outline="#9c80c3")
        self.ellipse(at(center, -5, 7), (radius * .81, radius * .72), None, outline="#8870ad")
        self.ellipse(at(center, -10, 11), (radius * .56, radius * .49), None, outline="#8870ad")

    def stack(self, x, height):
        self.upright(x, height)
        for level in range(4):
            y = 13 + level * 5
            self.line((x - 9, y), (x + 9, y), 3, STEEL)

    def cable(self, anchor, grip):
        self.line(anchor, grip, 1.8, STEEL)
        self.circle(anchor, 5, FRAME, outline=STEEL)

    def dumbbell(self, grip, angle=0):
        left = polar(grip, -13, angle)
        right = polar(grip, 13, angle)
        self.line(left, right, 4, GRIP)
        for end in (left, right):
            self.line(polar(end, -5, angle + 90), polar(end, 5, angle + 90), 7, PLATE)
        self.circle(grip, 3, GRIP)

    def barbell(self, location, *, half_width=51, profile=False, slim=False):
        if profile:
            height = 7 if slim else 10
            self.line(at(location, -10, 6), at(location, 10, -5), 4, STEEL)
            self.ellipse(at(location, -7, 4), (6, height), FRAME, outline=STEEL)
            self.ellipse(at(location, 7, -4), (6, height), PLATE, outline=GRIP)
            self.circle(at(location, 7, -4), 2, GRIP)
            return
        self.line(at(location, -half_width - 4, 0), at(location, half_width + 4, 0), 4, GRIP)
        height = 6 if slim else 11
        for side in (-1, 1):
            end = at(location, side * half_width, 0)
            self.line(at(end, 0, -height), at(end, 0, height), 8, PLATE)
            self.line(at(end, 0, -height), at(end, 0, height), 1, GRIP)

    def plate(self, center):
        self.circle(center, 10, PLATE, outline=GRIP)
        self.circle(center, 3, PAD)

    def figure(self, pose):
        hips, chest = pose.hips, pose.chest
        torso_length = hypot(chest[0] - hips[0], chest[1] - hips[1])
        axis = ((chest[0] - hips[0]) / torso_length, (chest[1] - hips[1]) / torso_length)
        cross = (-axis[1], axis[0])

        def offset(origin, amount, along=0):
            return at(origin, cross[0] * amount + axis[0] * along, cross[1] * amount + axis[1] * along)

        def leg(index, shorts, skin):
            hip, knee, ankle = pose.legs[index]
            self.line(hip, knee, 14, shorts)
            self.line(knee, ankle, 10, skin)
            self.line(hip, between(hip, knee, .54), 17, shorts)
            self.line(ankle, pose.toes[index], 8, SHOE if index else "#a094bb")
            self.line(at(ankle, 0, -3), at(pose.toes[index], 0, -3), 2, FRAME)

        def arm(index, skin):
            shoulder, elbow, hand = pose.arms[index]
            self.line(shoulder, elbow, 11, skin)
            self.line(elbow, hand, 8, skin)
            self.line(shoulder, between(shoulder, elbow, .38), 13, TOP if index else "#8e72b6")
            self.circle(hand, 4.4, skin)

        leg(0, "#54416e", "#a89abb")
        arm(0, "#a89abb")
        leg(1, SHORTS, SKIN)
        shoulder_width = 19 if pose.frontal else 11
        hip_width = 14 if pose.frontal else 10
        self.polygon(
            [offset(chest, shoulder_width, -1), offset(chest, -shoulder_width, -1),
             offset(hips, -hip_width, -2), offset(hips, hip_width, -2)],
            TOP,
        )
        self.line(offset(hips, hip_width - 2), offset(hips, 2 - hip_width), 7, SHORTS)
        self.line(offset(chest, shoulder_width - 3, -8), offset(hips, hip_width - 3, 8), 2, "#d3b8f7")
        head = pose.head or offset(chest, 0, 23)
        self.line(chest, head, 9, SKIN)
        self.circle(head, 12, SKIN, outline="#9686ac")
        self.line(at(head, -7, 8), at(head, 5, 9), 4, "#4f3b65")
        if pose.frontal:
            self.circle(at(head, -4, 1), 1, INK)
            self.circle(at(head, 4, 1), 1, INK)
        else:
            self.circle(at(head, 5, 2), 1, INK)
        arm(1, SKIN)

    def frame(self, size, bounds):
        width, height = size
        subject = self.image.crop(bounds)
        scale = min(width * .80 / subject.width, height * .75 / subject.height)
        subject = subject.resize((round(subject.width * scale), round(subject.height * scale)),
                                 Image.Resampling.LANCZOS)
        left = (width - subject.width) // 2
        top = round(height * .47 - subject.height / 2)
        floor = round(top + (self.pixel((0, 0))[1] - bounds[1]) * scale)
        background = Image.new("RGB", size, "#171220")
        surface = ImageDraw.Draw(background)
        surface.ellipse((width * .23, height * .06, width * .77, height * .87), fill="#1e172b")
        surface.ellipse((width * .27, height * .13, width * .73, height * .80), fill="#251a32")
        surface.ellipse((width * .23, floor - height * .018, width * .77, floor + height * .026),
                        fill="#130f1b")
        surface.line((width * .13, floor, width * .87, floor), fill="#443551", width=2)
        background.paste(subject, (left, top), subject)
        return background
