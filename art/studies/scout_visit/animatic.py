"""Scout's visit, played through: a moving storyboard. A study.

    .venv/bin/python art/studies/scout_visit/animatic.py

The whole of her bringing an egg, about 24 seconds, over the top of the
jar's own art (unlit). She and her dragonfly are the puppet (`puppet.py`)
playing the flights from `flight.py`, with the hand-off between them
([HAND]); the bug, the egg and the letter are stand-ins moved about. It's
for judging which beats drag or rush before any of it is built in the
game. A strip under the picture names the beat and the second.

The beats ([BEATS]), and where the seconds went: her flight in starts as
the bug notices (she's far off then anyway), the sill and the flutter
down keep only what plays, and the flight out is quicker once she's
through the window.

Writes `animatic.gif` beside this file, and `animatic_sheet.png` (stills
through it).
"""

import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

import draw_poses as P
import flight as F

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FPS, ZOOM = F.FPS, F.ZOOM
VIEW = (352, 440)
STRIP = 44

ART = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA").crop(
    (0, 0, *VIEW)
)
BACK = ART.resize((VIEW[0] * ZOOM, VIEW[1] * ZOOM), Image.NEAREST)
import json

# Your bug: the grown ladybug's own poses from the game, the sheet that
# faces left (toward the window and her).
_GROWN = [
    st
    for st in json.loads((ROOT / "assets/content/critters/ladybug.json").read_text())["stages"]
    if st["name"] == "grown"
][0]
_SHEET = Image.open(ROOT / "assets/images/critters/ladybug_left.png").convert("RGBA")
BUG = {
    name: _SHEET.crop((n * 76, 0, n * 76 + 76, 68))
    for n, name in enumerate(_GROWN["poses"])
}
EGG = P.EGG_ART

# The hand-off, down on the moss, the egg in sight all the way. The
# dragonfly dips its tail and bumps the basket: the egg hops out, high and
# slow over her head. She looks up, reaches, and catches it; holds it out
# for the bug to see; then lowers it onto the dragonfly's bowed nose, and
# it slides off onto the moss.
POP, CATCH, LOWER, DOWN = 0.4, 1.3, 2.2, 3.4
HAND = F.Show(
    "The hand-off",
    [(0.0, *F.ON_MOSS, 1.0), (9.0, *F.ON_MOSS, 1.0)],
    dict(
        lean=[(0, 0), (POP, 0), (0.8, -3), (CATCH, -2), (CATCH + 0.25, 0), (LOWER, 0), (2.9, 3.5), (3.4, 3.5), (4.0, 0)],
        tip=[(0, 0), (POP, 0), (0.7, -8), (CATCH, -5), (CATCH + 0.25, 0), (LOWER, 0), (2.9, 7), (3.4, 6), (4.0, 0)],
        face=[(0, "soft"), (POP, "open"), (CATCH + 0.1, "happy"), (LOWER, "down"), (3.8, "soft")],
        nod=[(0, 0), (0.2, -3), (POP, 4), (0.8, 0), (LOWER, 0), (2.8, 6), (3.0, 6), (3.2, 10), (3.9, 0)],
        pitch=[(0, 0), (0.22, 3), (POP, -5), (0.8, 0), (LOWER, 0), (2.8, -2), (3.0, -2), (3.2, -4), (3.9, 0)],
        jolt=[(0, 0), (0.25, 2), (POP, -3), (0.7, 0)],
        eye=[(0, (0, 0)), (POP, (0, -1)), (CATCH, (0, 0)), (LOWER, (1, 1)), (3.6, (0, 0))],
        blinks=[(CATCH + 0.3, 0.16), (3.8, 0.18)],
        legs=[(0, 3)],
        wings=[(0, 0)],
        fold=[(0, 1)],
        egg=[(0, True), (POP, False)],
        hand=[
            (POP + 0.1, (104, 58)),
            (0.95, (110, 42)),  # Up for it.
            (CATCH, (110, 43)),
            (CATCH + 0.14, (111, 53)),  # It lands in her hand, which gives.
            (CATCH + 0.4, (111, 50)),
            (LOWER, (111, 50)),
            (2.6, (112, 57)),
            (3.05, (112, 57)),  # She steadies it on his nose, and lets go.
            (3.6, (104, 58)),
        ],
    ),
    length=4.6,
    ground=F.MOSS,
    egg=True,
    lands=-1.0,
)


def _quicker(t, after, by):
    return t if t <= after else after + (t - after) * by


# Her flight out, quicker once she's through the window.
OUT = F.Show(
    "Flying out",
    [(_quicker(k[0], F.LIFT + 4.3, 0.55), *k[1:]) for k in F.FLY_OUT.keys],
    F.FLY_OUT.acting,
    length=8.0,
    ground=F.MOSS,
    egg=False,
    lifts=F.LIFT,
)

# What plays, in order: (the show, from its second, to its second).
CUTS = [(F.FLY_IN, 1.2, 8.0), (F.HOP, 0.4, 3.8), (HAND, 0.0, 4.6), (OUT, 0.0, 8.0)]
STARTS = []
_at = 0.0
for _show, _a, _b in CUTS:
    STARTS.append(_at)
    _at += _b - _a
GONE = _at
LENGTH = GONE + 1.8
TOUCH = STARTS[0] + F.FLY_IN.lands - 1.2
MOSSED = STARTS[1] + F.HOP_LAND - 0.4
H0, O0 = STARTS[2], STARTS[3]

BEATS = [
    (0.0, "1 · Your bug notices"),
    (TOUCH - 1.0, "2 · She lands"),
    (TOUCH + 0.5, "3 · She sees your bug"),
    (STARTS[1] + 0.6, "4 · Down to the moss"),
    (H0, "5 · The hand-off"),
    (O0, "6 · A wave, and off again"),
]


def scout_frames():
    """Her (show, its second, pose, placing) for every frame of the visit;
    None once she's gone."""
    out = []
    for show, a, b in CUTS:
        frames = show.frames()
        out += [(show, t, pose, pl) for t, pose, pl in frames if a <= t < b - 1e-6]
    return out


SCOUT = scout_frames()

EGG_REST = (232, 265)

LETTER = [
    " oooooooo ",
    "occcctccco",
    "occcctccco",
    "otttrRttto",
    "occcRtccco",
    "oCCCCtCCCo",
    " oooooooo ",
]
LETTER_COLORS = {
    "o": (74, 44, 36, 255),
    "c": (250, 236, 200, 255),
    "C": (232, 208, 164, 255),
    "t": (150, 104, 64, 255),
    "r": (214, 60, 50, 255),
    "R": (160, 40, 40, 255),
}


def ease(k):
    k = min(1.0, max(0.0, k))
    return k * k * (3 - 2 * k)


def span(t, a, b):
    return min(1.0, max(0.0, (t - a) / (b - a)))


def mix(a, b, k):
    return (a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k)


def hop(t, start, height, time=0.45):
    k = (t - start) / time
    return height * math.sin(math.pi * k) if 0 <= k <= 1 else 0


BUG_HOME = (312, 242)
BUG_FRONT = (284, 258)
BUG_BY_EGG = (266, 268)
BREATH = ["rest", "breatheHalf", "breathe", "breatheHalf"]
WALK = [f"walk{n}" for n in range(8)]
FLUTTER = [f"flyHappy{n}" for n in range(6)]


class Jump:
    """A glad little flutter off the ground: it crouches, springs up with
    its wings out, comes down and squashes."""

    def __init__(self, at, height=11, air=0.55):
        self.at, self.height, self.air = at, height, air

    def pose(self, t):
        k = t - self.at
        if -0.14 <= k < 0:
            return "crouch", 0
        if 0 <= k < self.air:
            up = self.height * math.sin(math.pi * k / self.air)
            return FLUTTER[int(k * 16) % 6], up
        if self.air <= k < self.air + 0.1:
            return "squash", 0
        return None


# Its jumps: three for her as she lands, one as she catches the egg, one
# back at her wave, one by the egg when she's gone.
JUMPS = (
    [Jump(TOUCH + 0.55 + 0.75 * n, 12 - n) for n in range(3)]
    + [Jump(H0 + CATCH + 0.3, 9, 0.45)]
    + [Jump(O0 + F.LIFT + 1.5, 10)]
    + [Jump(GONE + 0.5, 8, 0.45)]
)
CHEERS = (TOUCH + 0.55, TOUCH + 1.3, TOUCH + 2.05)


def bug(t):
    """Your bug at [t]: its pose, and its feet. It notices her far off and
    starts, trots to the front, watches her in, flutters for joy as she
    lands, follows the egg up and down, goes to it, waves her off and
    settles by the egg."""

    def walking(a, b, start, end):
        k = ease(span(t, start, end))
        at = mix(a, b, k)
        # A bob in its step.
        return WALK[int((t - start) * 11) % 8], (at[0], at[1])

    def idle(looks=None):
        """Breathing, a blink now and then, or the look it holds."""
        if int(t * 10) % 34 in (0, 2):
            return "blinkHalf"
        if int(t * 10) % 34 == 1:
            return "blink"
        return looks or BREATH[int(t * 3.2) % 4]

    drop = H0 + DOWN
    off = O0 + F.LIFT
    if t < 0.7:
        pose, at = idle(), BUG_HOME
    elif t < 1.25:
        pose, at = "surprised", BUG_HOME
    elif t < 1.5:
        pose, at = "curious", BUG_HOME
    elif t < 2.9:
        pose, at = walking(BUG_HOME, BUG_FRONT, 1.5, 2.9)
    elif t < TOUCH - 1.1:
        pose, at = idle("curious"), BUG_FRONT
    elif t < TOUCH + 0.3:
        # She's through the window, big, right there.
        pose, at = "surprised", BUG_FRONT
    elif t < STARTS[1] + 0.9:
        pose, at = "happy", BUG_FRONT
    elif t < MOSSED:
        # She flutters down to it.
        pose, at = idle("curious"), BUG_FRONT
    elif t < MOSSED + 0.35:
        pose, at = "surprised", BUG_FRONT
    elif t < H0 + POP:
        pose, at = idle("happy"), BUG_FRONT
    elif t < H0 + CATCH:
        # The egg, up in the air!
        pose, at = "surprised", BUG_FRONT
    elif t < H0 + LOWER:
        pose, at = "giggle0" if int(t * 6) % 2 else "giggle1", BUG_FRONT
    elif t < drop:
        pose, at = idle("curious"), BUG_FRONT
    elif t < drop + 0.4:
        pose, at = "surprised", BUG_FRONT
    elif t < drop + 1.5:
        pose, at = walking(BUG_FRONT, BUG_BY_EGG, drop + 0.4, drop + 1.5)
    elif t < off - 0.6:
        pose, at = idle("curious"), BUG_BY_EGG
    elif t < off + 0.9:
        # Her wings start up; it looks up from the egg.
        pose, at = "surprised", BUG_BY_EGG
    elif t < off + 2.9:
        # It waves back: arms out, arms wide.
        pose, at = "stretch" if int(t * 5) % 2 else "happy", BUG_BY_EGG
    elif t < GONE:
        pose, at = idle(), BUG_BY_EGG
    elif t < GONE + 1.2:
        pose, at = idle("curious"), BUG_BY_EGG
    else:
        pose, at = "happy", BUG_BY_EGG
    up = hop(t, 0.72, 5, 0.3)
    for jump in JUMPS:
        now = jump.pose(t)
        if now:
            pose, up = now
    return pose, at[0], at[1], up


def egg(t, scout):
    """The egg's foot once it's out of the basket; None while it rides in
    the basket."""
    k = t - H0
    if k < POP:
        return None
    if k >= DOWN or scout is None:
        # A small bounce as it lands, then it rocks and settles.
        j = k - DOWN
        bounce = 3 * abs(math.sin(j * 9)) * (1 - span(j, 0, 0.35)) if j < 0.35 else 0
        rock = 2 * math.sin((j - 0.3) * 14) * (1 - span(j, 0.3, 1.1)) if j > 0.3 else 0
        return EGG_REST[0] + rock, EGG_REST[1] - bounce, False
    ax, ay = scout[3]["at"]

    def by_her(x, y):
        return ax + x - 75, ay + y - 61

    hand = scout[2].hand or (104, 58)
    # In her hand it sits on her palm, out past her fingers.
    held = by_her(hand[0] + 7, hand[1] + 9)
    if k < CATCH:
        # Its hop: straight across, high and slow at the top.
        j = span(k, POP, CATCH)
        start, end = by_her(*P.SEAT), by_her(117, 52)
        at = mix(start, end, j)
        return at[0], at[1] - 62 * 4 * j * (1 - j) * (1 - 0.25 * j), False
    if k < 2.6:
        return held[0], held[1], False
    # Set on the dragonfly's bowed nose and steadied there; he tips his
    # head, and it rolls off: slowly, then quicker, onto the moss.
    nose = by_her(130, 73)
    if k < 3.05:
        at = mix(held, nose, ease(span(k, 2.6, 2.85)))
        return at[0], at[1], False
    j = span(k, 3.05, DOWN)
    return (
        nose[0] + (EGG_REST[0] - nose[0]) * j**1.3,
        nose[1] + (EGG_REST[1] - nose[1]) * j**2.2,
        False,
    )


def paste(frame, img, middle_x, foot_y):
    big = img.resize((img.width * ZOOM, img.height * ZOOM), Image.NEAREST)
    frame.alpha_composite(
        big, (round(middle_x * ZOOM - big.width / 2), round(foot_y * ZOOM - big.height))
    )


def draw_scout(frame, s):
    show, t, pose, placing = s
    z = ZOOM
    img, anchor = F.picture(pose, placing)
    layer = Image.new("RGBA", frame.size)
    x, y = placing["at"]
    layer.alpha_composite(img, (round(x * z - anchor[0]), round(y * z - anchor[1])))
    size = placing["size"]
    if size < 0.9:
        box = tuple(v * z for v in F.WINDOW)
        clip = Image.new("RGBA", frame.size)
        clip.paste(layer.crop(box), box[:2])
        layer = clip
        haze = round(150 * (1 - F.smooth((size - 0.05) / 0.4)))
        if haze:
            tint = Image.new("RGBA", frame.size, (150, 200, 235, 0))
            tint.putalpha(layer.getchannel("A").point(lambda a: haze * a // 255))
            layer.alpha_composite(tint)
    frame.alpha_composite(layer)
    for at in (show.lands, show.lifts):
        if at is not None and 0 <= t - at < 0.5:
            k = (t - at) / 0.5
            d = ImageDraw.Draw(frame)
            floor = show.ground(at) if callable(show.ground) else show.ground
            for i in range(8):
                dx = (i - 3.5) * (5 + 15 * k) - 6
                dy = -9 * math.sin(math.pi * k) * (1 - abs(i - 3.5) / 5)
                px, py = (x + dx) * z, (floor + dy) * z
                d.rectangle([px, py, px + z * 2 - 1, py + z * 2 - 1], fill=(250, 240, 210, 255))


def draw_frame(i):
    t = i / FPS
    z = ZOOM
    frame = BACK.copy()
    d = ImageDraw.Draw(frame)
    s = SCOUT[i] if i < len(SCOUT) else None
    outside = s is not None and s[3]["size"] < 0.9
    if outside:
        draw_scout(frame, s)

    def rect(x, y, w, h, fill):
        d.rectangle([x * z, y * z, (x + w) * z - 1, (y + h) * z - 1], fill=fill)

    things = []
    e = egg(t, s)
    if s is not None and not outside:
        show, st, _, placing = s
        ground = show.ground(st) if callable(show.ground) else show.ground
        F.shadow(frame, placing, ground)
        feet = placing["at"][1] + F.FEET_UNDER
        things.append((feet, lambda: draw_scout(frame, s)))
    if e:
        # In front of her, in the air and in her hand.
        depth = (s[3]["at"][1] + F.FEET_UNDER if s else 0) + 1
        if t - H0 >= DOWN:
            depth = e[1]
        things.append((depth, lambda: paste(frame, EGG, e[0], e[1])))
        if t - H0 > DOWN + 0.5:
            lx, ly = EGG_REST[0] - 30, EGG_REST[1] - 14

            def letter():
                for r, row in enumerate(LETTER):
                    for c, ch in enumerate(row):
                        if ch != " ":
                            rect(lx + c * 2, ly + r * 2, 2, 2, LETTER_COLORS[ch])
                if t > GONE + 0.6 and int(t * 4) % 2 == 0:
                    d.rectangle(
                        [(lx - 2) * z, (ly - 2) * z, (lx + 22) * z, (ly + 16) * z],
                        outline=(255, 244, 200, 255),
                        width=z,
                    )

            things.append((e[1] + 1, letter))
    pose, bx, by, up = bug(t)
    b = (bx, by - up)

    def draw_bug():
        # Its shadow stays on the moss, smaller the higher it's jumped.
        half = 16 - min(6, up / 2)
        shade = Image.new("RGBA", frame.size)
        ImageDraw.Draw(shade).ellipse(
            [(bx + 2 - half) * z, (by - 5) * z, (bx + 2 + half) * z, (by + 3) * z],
            fill=(30, 40, 20, 90),
        )
        frame.alpha_composite(shade)
        paste(frame, BUG[pose], bx, by - up)

    things.append((by, draw_bug))
    for _, draw in sorted(things, key=lambda th: th[0]):
        draw()

    # Hearts over the bug as it hops for her.
    if CHEERS[0] < t < CHEERS[0] + 2.1:
        rise = (t - CHEERS[0]) * 9
        heart = [(0, 1), (1, 0), (2, 1), (3, 0), (4, 1), (1, 2), (2, 2), (3, 2), (2, 3), (1, 1), (3, 1)]
        for n, dx in enumerate((-10, 4, 14)):
            y = b[1] - 74 - rise - n * 5
            for hx, hy in heart:
                rect(b[0] + dx + hx * 2, y + hy * 2, 2, 2, (240, 96, 120, 255))

    # The tool bar, a stand-in: it slides away as the bug notices and back
    # once she's gone.
    away = span(t, 1.6, 2.6) if t < GONE else 1 - span(t, GONE + 0.3, GONE + 1.1)
    top = VIEW[1] - 44 + round(50 * ease(away))
    d.rounded_rectangle(
        [20 * z, top * z, (VIEW[0] - 20) * z, (top + 38) * z], 8 * z, fill=(96, 58, 40, 255)
    )
    for n in range(6):
        x = 34 + n * 50
        d.rounded_rectangle(
            [x * z, (top + 6) * z, (x + 26) * z, (top + 32) * z], 5 * z, fill=(246, 226, 186, 255)
        )

    out = Image.new("RGBA", (frame.width, frame.height + STRIP), (38, 26, 22, 255))
    out.paste(frame, (0, 0))
    label = [name for start, name in BEATS if t >= start][-1]
    o = ImageDraw.Draw(out)
    o.text((14, frame.height + 10), label, fill=(250, 236, 200, 255), font_size=22)
    o.text(
        (frame.width - 120, frame.height + 10),
        f"{t:4.1f}s / {LENGTH:.0f}",
        fill=(200, 180, 150, 255),
        font_size=20,
    )
    return out


def sheet():
    times = [0.9, 3.4, 4.6, TOUCH + 0.1, TOUCH + 1.2, STARTS[1] + 1.6, MOSSED + 0.1,
             H0 + 0.8, H0 + 1.7, H0 + 2.6, H0 + 3.6, O0 + 1.0, O0 + F.LIFT + 1.6,
             O0 + F.LIFT + 3.6, O0 + 6.0, LENGTH - 0.5]
    cell = (VIEW[0], VIEW[1] + STRIP // ZOOM)
    out = Image.new("RGB", (cell[0] * 8, cell[1] * 2))
    for n, t in enumerate(times):
        img = draw_frame(round(t * FPS)).convert("RGB").resize(cell, Image.LANCZOS)
        out.paste(img, ((n % 8) * cell[0], (n // 8) * cell[1]))
    out.save(HERE / "animatic_sheet.png")


def main():
    sheet()
    if "--sheet" in sys.argv:
        return
    raw = [draw_frame(i).convert("RGB") for i in range(round(LENGTH * FPS))]
    palette = raw[round((H0 + 1.7) * FPS)].quantize(colors=255, dither=Image.Dither.NONE)
    frames = [f.quantize(palette=palette, dither=Image.Dither.NONE) for f in raw]
    frames[0].save(
        HERE / "animatic.gif",
        save_all=True,
        append_images=frames[1:],
        duration=1000 // FPS,
        loop=0,
        optimize=True,
    )


if __name__ == "__main__":
    main()
