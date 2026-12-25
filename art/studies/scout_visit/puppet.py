"""Scout and her dragonfly as a jointed puppet. A study.

Her painting (snapped to the palette, `draw_poses.py`) cut into parts that
each move by themselves, put back together fresh for every frame ([draw]):

- the dragonfly's **tail** bends along its length ([bent]), following a
  chain that trails its body ([Chain]);
- its **legs** are drawn anew each frame from hip to foot ([legs]): tucked
  up in flight, reaching for the ground, standing and giving under her;
- its four **wings** each beat about their own root ([wings]), the hind
  pair a little behind the fore, smeared when they're fast, and fold back
  at rest;
- its **head** nods and turns a little, its eye looks about and blinks;
- **Scout** leans from her seat (her rows shift, hips still), her **head**
  tips and bobs on her neck with a face for the moment ([FACES]), her
  **antennae** whip and her **scarf**'s tails stream behind her, both on
  chains of their own; her basket jolts a beat behind.

Everything is whole pixels of her own art: parts shift, shear and bend
by pixels, and only her head and the wings ever turn, by small angles
([turned]). A [Pose] says where every part is; `flight.py` plays poses.
"""

import math
from dataclasses import dataclass, field

import numpy as np
from PIL import Image, ImageDraw

import draw_poses as P

W, H = 150, 122
# Room round her art for parts that swing out of it.
PAD = (44, 40)
CANVAS = (W + 2 * PAD[0], H + 2 * PAD[1])
FEET = 110  # The row her dragonfly's feet stand on.

BODY = P.BODY
INK = P.OUTLINE


def _gold(c):
    return c[3] > 0 and c[0] > 170 and c[1] > 110 and c[2] < 150 and c[0] - c[2] > 70


def _part(x, y, c):
    """Which part of her the pixel at ([x], [y]) is."""
    if y < 45:
        if _gold(c) and x < 80 and y >= 28:
            return "scarf"
        return "antennae" if y <= 13 else "head"
    if y <= 63 and x >= 59:
        if _gold(c) and x < 64 and y <= 50:
            return "scarf"
        return "torso"
    if 42 <= x <= 68 and 60 <= y <= 85:
        return "basket"
    if x < 63 and y >= 79:
        return "tail"
    if y >= 95 and x < 103:
        return "legs"
    if x >= 104 and y >= 67:
        return "dhead"
    return "thorax"


def _cut(src):
    parts = {}
    px = src.load()
    for y in range(H):
        for x in range(W):
            c = px[x, y]
            if c[3] == 0:
                continue
            name = _part(x, y, c)
            if name not in parts:
                parts[name] = Image.new("RGBA", (W, H))
            parts[name].putpixel((x, y), c)
    return parts


PARTS = _cut(BODY)

# Her faces: her painted one, and it redrawn ([draw_poses]).


def _shut(img, eye, smiling=False):
    """[eye] closed: its lid's one curved line, lashes down (or arched up,
    [smiling])."""
    l, t, r, b = eye
    P.box(img, P.SKIN, l, t, r, b)
    ends, mid = (33, 32) if smiling else (32, 33)
    P.dots(img, P.INK, [(l, ends), (r, ends)])
    P.dots(img, P.INK, [(x, mid) for x in range(l + 1, r)])


def _mouth(img, shape):
    """Her mouth redrawn, as small as her painted one."""
    P.box(img, P.SKIN, 91, 38, 97, 41)
    if shape == "smile":
        P.dots(img, P.INK, [(92, 38), (93, 39), (94, 39), (95, 39), (96, 38)])
    elif shape == "set":
        P.dots(img, P.INK, [(93, 39), (94, 39), (95, 39)])
    elif shape == "glad":
        # Open in a smile: a flat top, round under, her tongue showing.
        P.dots(img, P.INK, [(x, 38) for x in range(91, 98)])
        P.dots(img, P.INK, [(91, 39), (97, 39), (92, 40), (96, 40)])
        P.dots(img, P.INK, [(93, 41), (94, 41), (95, 41)])
        P.box(img, P.INK, 92, 39, 96, 39)
        P.box(img, P.TONGUE, 93, 40, 95, 40)


# Her eyes as painted, lashes and all: (left, top, right, bottom).
NEAR_EYE, FAR_EYE = (83, 28, 90, 36), (98, 29, 103, 36)


def _face(name):
    """Her painted face, changed as little as says it: her big eyes stay
    hers (their shine where it was painted), and her mouth stays small."""
    img = BODY.copy()
    if name == "happy":
        _mouth(img, "glad")
        # A second glint low in each eye.
        P.dots(img, P.SHINE, [(85, 33), (101, 33)])
    elif name == "blink":
        _shut(img, NEAR_EYE)
        _shut(img, FAR_EYE)
        _mouth(img, "smile")
    elif name == "soft":
        _mouth(img, "smile")
    elif name == "ahead":
        _mouth(img, "set")
    elif name == "down":
        # Her lids half down over her eyes, looking at the garden.
        P.box(img, P.SKIN, 83, 28, 90, 29)
        P.dots(img, P.INK, [(x, 30) for x in range(83, 90)])
        P.box(img, P.SKIN, 98, 29, 102, 29)
        P.dots(img, P.INK, [(x, 30) for x in range(98, 104)])
        _mouth(img, "smile")
    elif name == "wink":
        _shut(img, FAR_EYE, smiling=True)
        _mouth(img, "smile")
    return _cut(img)["head"]


FACES = {n: _face(n) for n in ["open", "happy", "blink", "soft", "ahead", "down", "wink"]}

# The wings: the four of the spread frame, each with the root it beats
# about, whether it's on her far side (drawn behind her) and how it folds.


def _wings():
    spread = P.WINGS.crop((0, 0, W, H))
    boxes = {
        "far_hind": ((0, 36, 50, 86), (47, 83), True, -1),
        "far_fore": ((104, 34, 150, 78), (110, 74), True, -1),
        "near_hind": ((0, 86, 78, 122), (74, 91), False, 1),
        "near_fore": ((94, 90, 128, 116), (98, 93), False, 1),
    }
    out = {}
    for name, (box, root, far, side) in boxes.items():
        img = Image.new("RGBA", (W, H))
        img.paste(spread.crop(box), box[:2])
        out[name] = (img, root, far, side)
    return out


WINGS = _wings()



def _leg_colors():
    """Her dragonfly's legs' own teals, lightest first, off the painting."""
    seen = {}
    for c in PARTS["legs"].getdata():
        if c[3] and sum(c[:3]) > 170:
            seen[c] = seen.get(c, 0) + 1
    common = sorted(seen, key=seen.get, reverse=True)[:6]
    return sorted(common, key=lambda c: -sum(c[:3]))


_TEALS = _leg_colors()
LEG, LEG_DARK, LEG_FAR = _TEALS[1], _TEALS[3], _TEALS[-1]
LID = PARTS["dhead"].getpixel((109, 82))


@dataclass
class Pose:
    """Where every part of her is. Distances are her own pixels."""

    # The tail's rise at points along it from root to tip, and the scarf's.
    tail: list = field(default_factory=lambda: [0.0] * 7)
    scarf: list = field(default_factory=lambda: [0.0] * 5)
    # How far her antennae's tips trail behind (plus is back, left).
    antennae: float = 0.0
    # Legs: 0 tucked up, 1 hanging, 2 reaching forward and down, 3 standing;
    # between is between. [sink] is how far she's sunk on them, standing.
    legs: float = 1.0
    sink: float = 0.0
    # Wings: where in their beat (turns), how far folded back (0 to 1),
    # and whether they're fast enough to smear.
    beat: float = 0.0
    fold: float = 0.0
    smear: bool = False
    # The dragonfly's head: its nod, where its eye looks, how shut its lid.
    nod: float = 0.0
    eye: tuple = (0, 0)
    lid: float = 0.0
    # Scout: her lean at her shoulders (plus forward), her head's shift and
    # tip (degrees, plus is chin down and forward), her face, and how far
    # she's bounced down in her seat. Her basket's jolt.
    lean: float = 0.0
    head: tuple = (0, 0)
    tip: float = 0.0
    face: str = "open"
    seat: float = 0.0
    basket: float = 0.0
    egg: bool = True
    # How much of a wingbeat passes in one frame (0 holds them still).
    sweep: float = 0.0
    # Her near arm. [rein]: how far her hand on the reins has pulled them
    # (pixels, back and up). [hand]: where her hand is, in her art's
    # pixels, when it's let go (a wave); None is on the reins.
    rein: tuple = (0, 0)
    hand: object = None
    elbow: object = None


def turned(img, degrees, pivot):
    """[img] turned about [pivot], clean for pixel art: turned four times
    its size, then every fourth pixel kept."""
    if abs(degrees) < 0.5:
        return img
    k = 4
    big = img.resize((img.width * k, img.height * k), Image.NEAREST)
    big = big.rotate(
        degrees,
        resample=Image.NEAREST,
        center=(pivot[0] * k + k / 2, pivot[1] * k + k / 2),
    )
    return big.resize(img.size, Image.NEAREST)


def bent(img, rise, root_x, length, box):
    """[img] bent along its length: each column in [box] moved up by the
    chain's [rise] at its distance from [root_x] (toward the left)."""
    l, t, r, b = box
    out = Image.new("RGBA", img.size)
    src = np.asarray(img)
    dst = np.zeros_like(src)
    n = len(rise) - 1
    for x in range(l, r + 1):
        s = min(1.0, max(0.0, (root_x - x) / length)) * n
        i = min(n - 1, int(s))
        dy = round(rise[i] + (rise[i + 1] - rise[i]) * (s - i))
        rows = np.arange(t - 30, b + 31)
        from_rows = rows + dy
        ok = (rows >= 0) & (rows < H) & (from_rows >= t) & (from_rows <= b)
        dst[rows[ok], x] = src[from_rows[ok], x]
    out = Image.fromarray(dst)
    return out


def sheared(img, shift_at, pivot_row, top_row):
    """[img] leaning: each row from [pivot_row] up to [top_row] moved
    across, by [shift_at] at the top and nothing at the pivot."""
    src = np.asarray(img)
    dst = np.zeros_like(src)
    for y in range(H):
        k = (pivot_row - y) / (pivot_row - top_row)
        dx = round(shift_at * min(1.0, max(0.0, k)))
        row = np.roll(src[y], dx, axis=0)
        dst[y] = row
    return Image.fromarray(dst)


def _limb(d, a, b, color, width=2):
    """A leg's half from [a] to [b]: [width] pixels of [color], outlined."""
    a = (round(a[0]), round(a[1]))
    b = (round(b[0]), round(b[1]))
    d.line([a, b], fill=INK, width=width + 2)
    for p in (a, b):
        r = width / 2 + 1
        d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=INK)
    d.line([a, b], fill=color, width=width)


# Each leg's hip, and its foot from the hip tucked, hanging, reaching and
# standing. Its upper and lower halves are [LEG_LENGTH] long.
HIPS = [(72, 93), (84, 94), (95, 93)]
LEG_LENGTH = (9.0, 10.0)
FEET_AT = [
    [(-9, 4), (-9, 15), (2, 16), (-2, 17)],
    [(-8, 5), (-7, 17), (5, 16), (0, 16)],
    [(-7, 5), (-4, 15), (9, 14), (3, 17)],
]


def legs(img, pose, far):
    """Draws her dragonfly's legs for [pose] onto [img]: the far side's
    (darker, set back) or the near side's."""
    d = ImageDraw.Draw(img)
    k = min(3.0, max(0.0, pose.legs))
    i = min(2, int(k))
    for n, (hip, feet) in enumerate(zip(HIPS, FEET_AT)):
        if far and n == 1:
            continue
        fx = feet[i][0] + (feet[i + 1][0] - feet[i][0]) * (k - i)
        fy = feet[i][1] + (feet[i + 1][1] - feet[i][1]) * (k - i)
        hx, hy = hip
        if far:
            hx, hy, fx = hx + 4, hy - 1, fx + 3
        # Standing, her body sinks (whoever places her lowers her by
        # [Pose.sink]) and her feet stay put, so her legs fold.
        fy -= pose.sink * (k - 2 if k > 2 else 0)
        foot = (hx + fx, hy + fy)
        # The knee: where two legs of [LEG_LENGTH] meet, bent back.
        dist = min(sum(LEG_LENGTH) - 0.5, max(2.0, math.hypot(fx, fy)))
        a = (LEG_LENGTH[0] ** 2 - LEG_LENGTH[1] ** 2 + dist**2) / (2 * dist)
        h = math.sqrt(max(0.0, LEG_LENGTH[0] ** 2 - a * a))
        ux, uy = fx / dist, fy / dist
        knee = (hx + ux * a - uy * h * -1, hy + uy * a + ux * h * -1)
        knee = (hx + ux * a - h * uy, hy + uy * a + h * ux)
        if knee[0] > hx + ux * a:
            knee = (hx + ux * a + h * uy, hy + uy * a - h * ux)
        color = LEG_FAR if far else LEG
        hip_at = (hx + PAD[0], hy + PAD[1])
        knee_at = (knee[0] + PAD[0], knee[1] + PAD[1])
        foot_at = (foot[0] + PAD[0], foot[1] + PAD[1])
        _limb(d, knee_at, foot_at, LEG_DARK if not far else color, 1)
        _limb(d, hip_at, knee_at, color, 2)


def wings(canvas, pose, far):
    """Draws the wings of her far or near side for [pose]."""
    for name, (img, root, is_far, side) in WINGS.items():
        if is_far != far:
            continue
        lag = 0.18 if "hind" in name else 0.0

        def at(beat):
            # How open the wing is across its beat: wide, shut, wide.
            open_ = 0.5 + 0.5 * math.cos(2 * math.pi * (beat - lag))
            return 0.22 + 0.78 * open_

        def stamp(height, alpha):
            scale = height * (1 - 0.45 * pose.fold) + 0.02
            box = img.getbbox()
            wing = img.crop(box)
            new_h = max(2, round(wing.height * scale))
            wing = wing.resize((wing.width, new_h), Image.NEAREST)
            # Scaled about its root's row.
            top = root[1] - round((root[1] - box[1]) * scale)
            layer = Image.new("RGBA", (W, H))
            layer.paste(wing, (box[0], max(0, min(H - new_h, top))))
            if pose.fold > 0:
                # Folded, its tip swings back toward her tail.
                tipward = 1 if root[0] > 75 else -0.35
                layer = turned(layer, 26 * pose.fold * tipward * -side, root)
            return layer

        if pose.fold >= 1:
            canvas.alpha_composite(stamp(1.0, 255), PAD)
            continue
        # What the eye sees of a wing over the frame: every place it was
        # in, laid over each other. A slow beat covers little of its swing
        # in a frame and stays sharp. A fast one covers about half, which
        # frame by frame would flash open, shut, open; so once it's fast
        # it's shown over its whole swing, a steady fan of blur, as a real
        # dragonfly's wings look.
        fast = min(1.0, max(0.0, (pose.sweep - 0.12) / 0.08))
        window = pose.sweep + fast * fast * (3 - 2 * fast) * (1 - pose.sweep)
        samples = 1 if window < 0.04 else 4 if window < 0.3 else 10
        total = np.zeros((H, W, 4))
        for n in range(samples):
            phase = pose.beat - window * (n + 0.5) / samples + window / 2
            a = np.asarray(stamp(at(phase), 255), float)
            a[..., :3] *= a[..., 3:] / 255
            total += a
        total /= samples
        alpha = total[..., 3:]
        color = np.divide(total[..., :3] * 255, alpha, out=np.zeros((H, W, 3)), where=alpha > 0)
        # A blur still reads as a wing: nearer solid than a true average.
        alpha = 255 * (alpha / 255) ** 0.5
        layer = Image.fromarray(np.concatenate([color, alpha], -1).round().astype("uint8"), "RGBA")
        canvas.alpha_composite(layer, PAD)


def _dhead(pose):
    """The dragonfly's head: nodding, its eye looking and blinking."""
    img = PARTS["dhead"].copy()
    px = img.load()
    # The eye: its pupil is the dark of rows 76 to 87, columns 116 to 124;
    # its shine the two light spots on it.
    ex, ey = pose.eye
    if ex or ey:
        eye_box = (114, 75, 126, 88)
        eye = PARTS["dhead"].crop(eye_box)
        dark = Image.new("RGBA", eye.size)
        ep = eye.load()
        dp = dark.load()
        for y in range(eye.height):
            for x in range(eye.width):
                c = ep[x, y]
                if c[3] and (sum(c[:3]) < 150 or sum(c[:3]) > 600):
                    dp[x, y] = c
                    # Where it was, the eye's own teal shows.
                    px[eye_box[0] + x, eye_box[1] + y] = PARTS["dhead"].getpixel((112, 84))
        img.alpha_composite(dark, (eye_box[0] + ex, eye_box[1] + ey))
    if pose.lid > 0:
        # Its lid comes down over the eye from the top.
        rows = round(13 * pose.lid)
        for y in range(75, 75 + rows):
            for x in range(113, 127):
                # Only the eye itself: inside its dark rim.
                if (x - 119.5) ** 2 / 42 + (y - 81.5) ** 2 / 44 <= 1:
                    px[x, y] = LID
        if pose.lid >= 1:
            for x in range(115, 125):
                px[x, 86 - (1 if x in (115, 124) else 0)] = INK
    if abs(pose.nod) >= 0.5:
        img = turned(img, -pose.nod, (106, 84))
    return img


# Her near forearm and gloved hand on the reins, as painted, and her
# shoulder, where a redrawn arm starts.
FOREARM = (98, 54, 108, 63)
SHOULDER = (98.0, 51.0)
ARM = 7.0  # Each half of her arm, shoulder to elbow and elbow to hand.


def _torso(pose):
    """Her torso, its near hand moved along the reins or lifted off."""
    if pose.rein == (0, 0) and pose.hand is None:
        return PARTS["torso"]
    torso = PARTS["torso"].copy()
    if pose.hand is None:
        hand = torso.crop(FOREARM)
        # Under her hand, her lap.
        P.patch(torso, P.LAP, FOREARM[0], FOREARM[1], FOREARM[2] - 1, FOREARM[3] - 1)
        torso.alpha_composite(
            hand, (FOREARM[0] + pose.rein[0], FOREARM[1] + pose.rein[1])
        )
    else:
        # Lifted off: only her pale cuff goes from the reins; the grip
        # she held stays where it is.
        for y in range(53, 59):
            for x in range(97, 104):
                c = torso.getpixel((x, y))
                if c[3] and sum(c[:3]) > 430:
                    torso.putpixel((x, y), P.LAP)
    return torso


# Her sleeve's and hand's colors, off her painting.
_SLEEVE = [BODY.getpixel(p) for p in ((98, 52), (97, 50), (80, 52))]
_HAND = [BODY.getpixel((86, 57)), (212, 168, 126, 255)]
_ARM_INK = BODY.getpixel((97, 51))


def _arm(pose):
    """Her near arm lifted off the reins and redrawn to match her painted
    one: a sleeve that narrows from her shoulder to her wrist, lit from
    above, bent at the elbow ([Pose.elbow], or found from her reach), and
    her bare hand at [Pose.hand], a mitten with its thumb up."""
    img = Image.new("RGBA", (W, H))
    sx, sy = SHOULDER
    hx, hy = pose.hand
    if pose.elbow is not None:
        ex, ey = pose.elbow
    else:
        far = min(2 * ARM - 0.01, max(1.0, math.hypot(hx - sx, hy - sy)))
        ux, uy = (hx - sx) / far, (hy - sy) / far
        out = math.sqrt(ARM * ARM - (far / 2) ** 2)
        # Her elbow, out to the side that's forward and down.
        nx, ny = -uy, ux
        if nx + ny < 0:
            nx, ny = -nx, -ny
        ex, ey = sx + ux * far / 2 + nx * out, sy + uy * far / 2 + ny * out
    # Her forearm's way, and her wrist, where her sleeve ends.
    fore = math.hypot(hx - ex, hy - ey) or 1.0
    fx, fy = (hx - ex) / fore, (hy - ey) / fore
    wx, wy = hx - fx * 2.4, hy - fy * 2.4
    upper = math.hypot(ex - sx, ey - sy)
    whole = upper + math.hypot(wx - ex, wy - ey)

    def nearest(px, py):
        """How far ([px], [py]) is from her sleeve's middle, how far along
        it that is (0 to 1), and the way from the middle to the pixel."""
        best = None
        along = 0.0
        for (x0, y0), (x1, y1) in (((sx, sy), (ex, ey)), ((ex, ey), (wx, wy))):
            dx, dy = x1 - x0, y1 - y0
            length = math.hypot(dx, dy) or 1.0
            k = max(0.0, min(1.0, ((px - x0) * dx + (py - y0) * dy) / length**2))
            cx, cy = x0 + dx * k, y0 + dy * k
            d = math.hypot(px - cx, py - cy)
            if best is None or d < best[0]:
                best = (d, (along + k * length) / whole, px - cx, py - cy)
            along += length
        return best

    box = (
        int(min(sx, ex, hx) - 6), int(min(sy, ey, hy) - 6),
        int(max(sx, ex, hx) + 7), int(max(sy, ey, hy) + 7),
    )
    spots = [
        (x, y)
        for y in range(max(0, box[1]), min(H, box[3]))
        for x in range(max(0, box[0]), min(W, box[2]))
    ]
    sleeve = {}
    for x, y in spots:
        d, u, vx, vy = nearest(x + 0.5, y + 0.5)
        r = 2.3 - 0.7 * u
        if d <= r + 1.0:
            lit = (vx * -0.45 + vy * -0.9) / r
            sleeve[(x, y)] = (
                None if d > r else _SLEEVE[0 if lit > 0.3 else 2 if lit < -0.45 else 1]
            )

    # Her hand: longer along her forearm than across, and her thumb.
    def in_hand(px, py, grow):
        ax, ay = px - hx, py - hy
        a, c = ax * fx + ay * fy, -ax * fy + ay * fx
        if (a / (2.5 + grow)) ** 2 + (c / (2.0 + grow)) ** 2 <= 1:
            return True
        # The thumb, on the side that's up.
        side = 1 if -fx < 0 else -1
        tx, ty = hx - fx * 0.6 + -fy * 2.1 * side, hy - fy * 0.6 + fx * 2.1 * side
        return math.hypot(px - tx, py - ty) <= 0.9 + grow

    for (x, y), color in sleeve.items():
        img.putpixel((x, y), color or _ARM_INK)
    for x, y in spots:
        if in_hand(x + 0.5, y + 0.5, 1.0):
            img.putpixel((x, y), _ARM_INK)
    for x, y in spots:
        if in_hand(x + 0.5, y + 0.5, 0.0):
            under = (x + 0.5 - hx) * 0.45 + (y + 0.5 - hy) * 0.9 > 1.0
            img.putpixel((x, y), _HAND[1 if under else 0])
    return img


def draw(pose: Pose) -> Image.Image:
    """Her, put together for [pose], on a canvas [CANVAS] big with her
    art's corner at [PAD]."""
    out = Image.new("RGBA", CANVAS)

    def put(img, dx=0, dy=0):
        out.alpha_composite(img, (PAD[0] + round(dx), PAD[1] + round(dy)))

    wings(out, pose, far=True)
    legs(out, pose, far=True)
    put(bent(PARTS["tail"], pose.tail, 63, 62, (0, 76, 63, 98)))
    legs(out, pose, far=False)
    put(PARTS["thorax"])
    # Under the joins (her hips, the dragonfly's neck), her painting as it
    # was, so nothing shows through when a part moves a pixel off.
    for box in ((59, 57, 111, 67), (99, 69, 110, 97)):
        put(BODY.crop(box), box[0], box[1])
    # The basket jolts a beat behind, the egg riding in it.
    basket = Image.new("RGBA", (W, H))
    basket.alpha_composite(PARTS["basket"])
    if pose.egg:
        basket.alpha_composite(
            P.EGG_ART, (P.SEAT[0] - P.EGG[0] // 2, P.SEAT[1] - P.EGG[1])
        )
    basket.alpha_composite(P.BASKET)
    put(basket, 0, pose.basket)
    put(_dhead(pose))
    # Scout, from her seat up: she bounces in it, and leans from her hips.
    seat = pose.seat
    torso = sheared(_torso(pose), pose.lean, 63, 45)
    put(torso, 0, seat)
    neck = (pose.lean, seat)
    put(BODY.crop((82, 39, 101, 48)), 82 + neck[0], 39 + neck[1])
    scarf = bent(PARTS["scarf"], pose.scarf, 80, 30, (48, 26, 80, 54))
    put(scarf, neck[0], neck[1])
    # Her head keeps its painting whole (turning pixel art a few degrees
    # makes it shimmer and loll): it only reaches forward or draws back a
    # pixel or two on her neck, and dips a pixel when she looks down.
    head = FACES[pose.face]
    reach = max(-2, min(2, round(pose.tip / 4)))
    hx = neck[0] + pose.head[0] + reach
    hy = neck[1] + pose.head[1] + (1 if pose.tip > 5 else 0)
    # Her antennae: their rows trail, most at the tips.
    ant = np.asarray(PARTS["antennae"])
    trail = np.zeros_like(ant)
    for y in range(14):
        k = ((13 - y) / 13) ** 1.6
        trail[y] = np.roll(ant[y], -round(pose.antennae * k), axis=0)
    antennae = Image.fromarray(trail)
    put(antennae, hx, hy)
    put(head, hx, hy)
    if pose.hand is not None:
        put(_arm(pose), neck[0], neck[1])
    wings(out, pose, far=False)
    return out


class Chain:
    """A tail or a ribbon trailing behind its root: each point along it
    follows the one before a little late and swings past, so it whips and
    settles. Heights are in the world's pixels; [rise] is each point's
    over the root, for [bent]."""

    def __init__(self, points, stiff=0.32, damp=0.62, reach=4.0):
        self.y = [0.0] * points
        self.v = [0.0] * points
        self.stiff, self.damp, self.reach = stiff, damp, reach
        self.started = False

    def step(self, root_y, slope=0.0):
        """Moves it on a frame, its root now at [root_y]; [slope] is how
        much each point hangs below the one before (her pitch, a droop)."""
        if not self.started:
            self.y = [root_y + slope * i for i in range(len(self.y))]
            self.started = True
        self.y[0] = root_y
        for i in range(1, len(self.y)):
            want = self.y[i - 1] + slope
            self.v[i] = (self.v[i] + (want - self.y[i]) * self.stiff) * self.damp
            self.y[i] += self.v[i]
            # It can only bend so far at each joint.
            low, high = self.y[i - 1] - self.reach, self.y[i - 1] + self.reach
            self.y[i] = min(high, max(low, self.y[i]))

    @property
    def rise(self):
        return [self.y[0] - y for y in self.y]


class Spring:
    """One value following another a little late, and past it."""

    def __init__(self, stiff=0.3, damp=0.7):
        self.x, self.v, self.stiff, self.damp = None, 0.0, stiff, damp

    def step(self, want):
        if self.x is None:
            self.x = want
        self.v = (self.v + (want - self.x) * self.stiff) * self.damp
        self.x += self.v
        return self.x


if __name__ == "__main__":
    from pathlib import Path

    here = Path(__file__).resolve().parent
    poses = [
        Pose(),
        Pose(legs=0, lean=4, tip=8, face="ahead", tail=[0, 1, 2, 4, 6, 9, 12], scarf=[0, 1, 3, 4, 6], antennae=5, beat=0.5, smear=True, nod=6),
        Pose(legs=2, lean=-3, tip=-8, face="down", tail=[0, -1, -3, -5, -8, -10, -12], antennae=-3, beat=0.25, eye=(1, 2)),
        Pose(legs=3, sink=3, seat=2, fold=1, face="blink", lid=1, basket=2),
        Pose(legs=3, fold=1, face="happy", tip=-5, head=(0, -1)),
    ]
    z = 4
    sheet = Image.new("RGBA", (CANVAS[0] * 3 * z, CANVAS[1] * 2 * z), (112, 150, 62, 255))
    for i, p in enumerate(poses):
        img = draw(p)
        sheet.alpha_composite(img.resize((CANVAS[0] * z, CANVAS[1] * z), Image.NEAREST), ((i % 3) * CANVAS[0] * z, (i // 3) * CANVAS[1] * z))
    sheet.save(here / "puppet_test.png")
