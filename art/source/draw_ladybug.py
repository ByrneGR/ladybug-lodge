"""Draws the upright ladybug's sheet from data, on the palette.

    .venv/bin/python art/source/draw_ladybug.py [out.png] [--big preview.png]

From `art/source/ladybug_upright_reference.webp`: a chibi ladybug standing
upright, facing the viewer and turned a little to the right. The bug is
24 x 32 on a 38 x 32 canvas (its wings unfold to the sides), feet at
(19, 32). Frames in `CritterPose` order ([frames]): rest, breatheHalf,
breathe, blinkHalf, blink, twitchHalf, twitch, front, walk0-7, liftoff0-3,
fly0-5, flyKick0-5, flyReach0-5, flutterLand, happy, crouch, curious,
sleepy, then eating: gulp, munch, munchDown, yum. Writes each of its
forms ([FORMS]) into `art/source/`: the grown ladybug as `ladybug.png`, the
adolescent as `ladybug_adolescent.png` (no spots yet, a shell a column in
at each side and a row shorter under its head, so it's a pixel shorter, and
small, pale wings still too soft to fly on: it only hop-flutters), each with
its parts sheet beside it (`<name>_parts.png`), which the pipeline shapes
the light from (`art/pipeline/parts.py`), since every pixel here knows its
part. Rerun it, then `art/pipeline/build_critters.py`, after changing the
bug. With an output path, it writes just the grown one there.
"""

import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
KEY = {
    "K": "chitin0", "k": "chitin1", "h": "chitin2", "H": "chitin3",
    "r": "shell0", "s": "shell1", "S": "shell2", "R": "shell3", "L": "shell4",
    "c": "cream0", "C": "cream1", "f": "cream2", "F": "cream3",
    "w": "wood2", "W": "wood4",
    "b": "blush0", "B": "blush1", "m": "coral0", "M": "coral1",
}
W, H = 38, 32
OX = 9  # the bug's left column on the canvas (it's 20 wide)
LIGHT = (-0.55, -0.65, 0.52)


def rgba(ch):
    h = PAL[KEY[ch]].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def shade(nx, ny, ramp):
    nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
    d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
    i = int(round((d + 0.15) / 1.15 * (len(ramp) - 1)))
    return ramp[max(0, min(len(ramp) - 1, i))]


# The head, in the bug's columns: per row, runs of (first, last, color).
HEAD = {
    5: [(6, 13, "K")],
    6: [(4, 5, "K"), (6, 9, "H"), (10, 13, "h"), (14, 15, "K")],
    7: [(3, 3, "K"), (4, 4, "h"), (5, 8, "H"), (9, 15, "h"), (16, 16, "K")],
    8: [(2, 2, "K"), (3, 3, "h"), (4, 6, "H"), (7, 16, "h"), (17, 17, "K")],
    9: [(1, 1, "K"), (2, 3, "h"), (4, 4, "H"), (5, 7, "h"), (8, 12, "C"), (13, 16, "h"), (17, 17, "k"), (18, 18, "K")],
    10: [(1, 1, "K"), (2, 5, "h"), (6, 14, "C"), (15, 16, "h"), (17, 17, "k"), (18, 18, "K")],
    11: [(1, 1, "K"), (2, 3, "h"), (4, 16, "C"), (17, 17, "k"), (18, 18, "K")],
    12: [(1, 1, "K"), (2, 3, "h"), (4, 16, "C"), (17, 17, "k"), (18, 18, "K")],
    13: [(1, 1, "K"), (2, 3, "h"), (4, 16, "C"), (17, 17, "k"), (18, 18, "K")],
    14: [(1, 1, "K"), (2, 3, "h"), (4, 16, "C"), (17, 17, "k"), (18, 18, "K")],
    15: [(1, 1, "K"), (2, 3, "h"), (4, 15, "C"), (16, 16, "c"), (17, 17, "k"), (18, 18, "K")],
    16: [(1, 1, "K"), (2, 3, "h"), (4, 15, "C"), (16, 16, "c"), (17, 17, "k"), (18, 18, "K")],
    17: [(2, 2, "K"), (3, 3, "h"), (4, 15, "C"), (16, 16, "c"), (17, 17, "K")],
    18: [(3, 4, "K"), (5, 14, "c"), (15, 16, "K")],
    19: [(5, 14, "K")],
}
# The face is an arched window in the hood (like v1's roly-poly's), tall
# enough that the eyes have room under it, lit at the forehead's upper left.
FACE_LIGHT = [(8, 9, "f"), (9, 9, "f"), (6, 10, "f"), (7, 10, "f"), (5, 11, "f")]
# Big dark eyes with a tall catchlight and a red glint low on the other
# side (v1's roly-poly's sparkly eyes, at this size).
EYE = [".KK.", "KFKK", "KFKK", "KKSK", ".KK."]
EYE_SHUT = ["....", "....", "KKKK", "....", "...."]
# Half shut, on the way down to a blink and back up: narrowed to its
# middle rows, no shine (a lid over a glint reads as a scowl).
EYE_HALF = ["....", "....", "KKKK", ".KK.", "...."]
# The expressions' eyes: happy shut in upturned curves, sleepy half-lidded
# (the lid's edge across the middle, the eye's lower half under it).
EYE_HAPPY = ["....", ".KK.", "K..K", "....", "...."]
EYE_SLEEPY = ["....", "....", "cccc", "KKKK", ".KK."]
EYES = [(5, 12), (12, 12)]  # top-left corners, bug columns
# Facing straight out, halfway through turning round: the face centered on
# the head (its middle is between columns 9 and 10), so it's the same
# mirrored and the turn doesn't snap.
EYES_FRONT = [(5, 12), (11, 12)]
# A little open smile, a row clear of the eyes, and soft cheeks fading toward the middle.
MOUTH = (["KmK", ".K."], (9, 17))
BLUSH = [(["bbB"], (4, 17)), (["Bbb"], (14, 17))]
# The expressions' own mouths and blush: a wide grin with bigger cheeks
# (happy), a little "o" (curious).
MOUTH_HAPPY = (["K...K", ".KmK."], (8, 17))
MOUTH_CURIOUS = ([".K.", "KmK", ".K."], (9, 16))
BLUSH_HAPPY = [(["bbb", "bbb"], (4, 16)), (["bbb", "bbb"], (14, 16))]
MOUTH_FRONT = (["KmmK", ".KK."], (8, 17))
# Eating nectar: its mouth wide open for the drop, a little tongue inside
# (gulp); chewing with its mouth shut in a little "w" (munch); and a happy
# lick, its tongue poking out past its chin (yum).
MOUTH_GULP = ([".KKK.", "KmmmK", "KmMmK", ".KKK."], (8, 15))
MOUTH_MUNCH = (["K.K.K", ".K.K."], (8, 17))
MOUTH_YUM = (["K...K", ".KmK.", "..MM."], (8, 17))
BLUSH_FRONT = [(["bbB"], (3, 17)), (["Bbb"], (14, 17))]
FACES = {
    "rest": dict(eyes=EYE, mouth=MOUTH, blush=BLUSH, look=0),
    "half": dict(eyes=EYE_HALF, mouth=MOUTH, blush=BLUSH, look=0),
    "shut": dict(eyes=EYE_SHUT, mouth=MOUTH, blush=BLUSH, look=0),
    "front": dict(eyes=EYE, mouth=MOUTH_FRONT, blush=BLUSH_FRONT, look=0, at=EYES_FRONT),
    "happy": dict(eyes=EYE_HAPPY, mouth=MOUTH_HAPPY, blush=BLUSH_HAPPY, look=0),
    # looking up: its eyes a pixel higher
    "curious": dict(eyes=EYE, mouth=MOUTH_CURIOUS, blush=BLUSH, look=-1),
    "sleepy": dict(eyes=EYE_SLEEPY, mouth=MOUTH, blush=BLUSH, look=0),
    # eating: eyes wide and looking up at the drop as it opens wide; then
    # chewing, eyes shut happy and cheeks full; then licking its lips
    "gulp": dict(eyes=EYE, mouth=MOUTH_GULP, blush=BLUSH, look=-1),
    "munch": dict(eyes=EYE_HAPPY, mouth=MOUTH_MUNCH, blush=BLUSH_HAPPY, look=0),
    "yum": dict(eyes=EYE_HAPPY, mouth=MOUTH_YUM, blush=BLUSH_HAPPY, look=0),
}
# Antennae: a bead (".KK.", "KLRK", ".KK.") and a stalk down to where it
# meets the hood.
BEADS = [(1, 0), (15, 0)]  # bead top-left corners
ROOTS = [(5, 4), (14, 4)]  # where each stalk meets the hood

# The shell: an ellipse over rows 17-28, behind the head, with a seam (in
# its own darkest red, so it stays one patch) and spots (chitin1, marks).
SHELL_ROWS = {17: (5, 14), 18: (3, 16), 19: (2, 17), 20: (1, 18), 21: (0, 19), 22: (0, 19),
              23: (0, 19), 24: (0, 19), 25: (1, 18), 26: (2, 17), 27: (3, 16), 28: (5, 14)}
SEAM_X = 10
SPOTS = [(4, 20), (2, 23), (5, 25), (13, 21), (16, 23), (12, 25)]  # 2 x 2 each
# Two small feet under the shell, stubby, toes turned a little right (the
# way it faces): a short brown leg, a brown foot (the wood ramp's darker
# browns, so they read against the moss and the path) on a black
# sole on the ground row. Drawn first, behind. Each is (x, row) -> color, in
# the bug's columns, from each foot's left column ([FEET]).
GROUND = H - 1
FOOT = {(1, GROUND - 2): "W",
        (0, GROUND - 1): "W", (1, GROUND - 1): "W", (2, GROUND - 1): "w",
        (0, GROUND): "K", (1, GROUND): "K", (2, GROUND): "K", (3, GROUND): "K"}
FEET = {"left": 5, "right": 12}  # each foot's left column


# Each form it grows through, by its sheet's name: how many columns its
# shell is in at each side (`inset`), how many rows lower its head and
# antennae sit (`drop`: a shorter bug, its shell's top hidden under its
# head), whether it has its spots, and its wings' length (`wing`, pixels
# off the grown wings') and whether they're soft (pale, with a soft
# outline).
FORMS = {
    "ladybug": dict(inset=0, drop=0, spots=True, wing=0, soft=False),
    "ladybug_adolescent": dict(inset=1, drop=1, spots=False, wing=-2, soft=True),
}
FORM = FORMS["ladybug"]


def blank():
    return [[None] * W for _ in range(H)]


def put(g, x, y, ch, part, mark=False):
    """Sets a pixel's color and its part for the parts sheet (`parts.py`)."""
    if 0 <= x < W and 0 <= y < H:
        g[y][x] = (ch, part, mark)


def wing(g, joint, side, length, angle):
    """A wing from the shell's shoulder, outward (side -1 left, +1 right),
    `angle` degrees up from level: cream, a vein, an outline. Drawn first,
    so the bug covers its root."""
    jx, jy = joint
    a = math.radians(angle)
    dx, dy = side * math.cos(a), -math.sin(a)
    cx, cy = jx + dx * length / 2, jy + dy * length / 2
    ra, rb = length / 2 + 0.6, 3.1 if length > 5 else 2.0
    inside = set()
    for y in range(H):
        for x in range(W):
            px, py = x + 0.5 - cx, y + 0.5 - cy
            u = px * dx + py * dy
            v = -px * dy + py * dx
            if (u / ra) ** 2 + (v / rb) ** 2 <= 1:
                inside.add((x, y))
    for x, y in inside:
        px, py = x + 0.5 - cx, y + 0.5 - cy
        u = px * dx + py * dy
        v = -px * dy + py * dx
        edge = any((x + ox, y + oy) not in inside for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        soft = FORM["soft"]
        if edge:
            put(g, x, y, "H" if soft else "K", "outline")
        elif abs(v) < 0.5 and u > -ra * 0.5:
            put(g, x, y, "f" if soft else "C", "wing")  # the vein
        else:
            put(g, x, y, "F" if soft or v * side < 0 or py < 0 else "f", "wing")


def shell(g, open_=(0, 0)):
    """The shell: shaded from the upper left, with its seam and spots and
    an outline. [open_] parts its halves at the seam (taking off), the left
    one that many pixels left and the right one right, showing the dark
    body between them."""
    left, right = open_
    parted = left or right
    cy, ry = 22.9, 6.2
    inset = FORM["inset"]
    cx, rx = 9.5, 10.0 - inset
    cells = {}
    for y, (a, b) in SHELL_ROWS.items():
        for x in range(a + inset, b - inset + 1):
            nx, ny = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            cells[(x, y)] = shade(nx * 0.85, ny * 0.85, ["r", "s", "S", "R", "R", "L"])
    if not parted:
        for y in range(19, 28):
            cells[(SEAM_X, y)] = "r"
    for sx, sy in SPOTS if FORM["spots"] else []:
        for ox, oy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            cells[(sx + ox, sy + oy)] = "k"
    halves = [{p for p in cells if p[0] < SEAM_X}, {p for p in cells if p[0] >= SEAM_X}] if parted else [set(cells)]
    if parted:
        for y in range(19, 28):
            for x in range(SEAM_X - left, SEAM_X + right):
                put(g, OX + x, y, "h", "flat")
    for i, half in enumerate(halves):
        shift = (-left if i == 0 else right) if parted else 0
        for x, y in half:
            edge = any((x + ox, y + oy) not in half for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            ch = "K" if edge else cells[(x, y)]
            part = "outline" if edge else "dome"
            put(g, OX + x + shift, y, ch, part, ch == "k" and not edge)


def head(g, face="rest"):
    f = FACES[face]
    drop = FORM["drop"]
    for y, runs in HEAD.items():
        for a, b, ch in runs:
            for x in range(a, b + 1):
                put(g, OX + x, y + drop, ch, "outline" if ch == "K" else "round_dome")
    for x, y, ch in FACE_LIGHT:
        put(g, OX + x, y + drop, ch, "round_dome")

    def stamp(rows, at):
        # the eyes' and mouth's darks are marks: they stay dark in the light
        for dy, row in enumerate(rows):
            for dx, ch in enumerate(row):
                if ch != ".":
                    put(g, OX + at[0] + dx, at[1] + dy + drop, ch, "round_dome", ch in "Km")

    for x, y in f.get("at", EYES):
        stamp(f["eyes"], (x, y + f["look"]))
    stamp(*f["mouth"])
    for rows, at in f["blush"]:
        stamp(rows, at)


def line(a, b):
    """The pixels from a to b (Bresenham)."""
    (x0, y0), (x1, y1) = a, b
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx, sy = (1 if x1 > x0 else -1), (1 if y1 > y0 else -1)
    err, out = dx + dy, []
    while True:
        out.append((x0, y0))
        if (x0, y0) == (x1, y1):
            return out
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def antennae(g, twitch=0, sway=(0, 0)):
    """The antennae; [sway] moves each bead sideways (a wobble as it
    walks, or both spread out, perked), [twitch] the right one out that
    many pixels."""
    drop = FORM["drop"]
    for i, ((bx, by), root) in enumerate(zip(BEADS, ROOTS)):
        bx += sway[i] + (twitch if i == 1 else 0)
        by += drop
        root = (root[0], root[1] + drop)
        for dy, row in enumerate([".KK.", "KLRK", ".KK."]):
            for dx, ch in enumerate(row):
                if ch != ".":
                    put(g, OX + bx + dx, by + dy, ch, "outline" if ch == "K" else "small_dome")
        start = (bx + 3, 3 + drop) if i == 0 else (bx, 3 + drop)
        for x, y in line(start, root):
            put(g, OX + x, y, "k", "flat")


def legs(g, step=None, dangle=False):
    """The two feet. [step] maps each foot to (dx, lifted): moved dx forward
    (right), and lifted that many rows; [dangle] lets them hang under the
    bug in the air, off the ground row."""
    for side, left in FEET.items():
        dx, lifted = (step or {}).get(side, (0, 0))
        up = max(int(lifted), 1 if dangle else 0)
        for (x, y), ch in FOOT.items():
            # A mark (little light, no haze), so they stay as dark as
            # painted rather than washing out against the path.
            put(g, OX + left + x + dx, y - up, ch, "flat", mark=True)


# The walk's eight frames: each foot is planted for four of them, sliding
# back a pixel a frame as the bug moves a pixel on (so it stays put on the
# ground: from a pixel ahead of where it stands to two behind), then swings
# forward for four, lifted a row as it peels off, two passing the other
# and one coming down. One foot is always down. Each entry is (dx, rows
# lifted), for the left foot; the right one is four frames on.
STEP = [(1, 0), (0, 0), (-1, 0), (-2, 0), (-2, 1), (-1, 2), (0, 2), (1, 1)]
# The antennae wobble with it, easing through the middle, once a cycle.
WOBBLE = [1, 1, 0, -1, -1, -1, 0, 1]


def gait(i):
    """The walk's feet on its [i]th frame ([STEP])."""
    return {"left": STEP[i], "right": STEP[(i + 4) % 8]}


def frame(*, face="rest", twitch=0, step=None, sway=(0, 0), wings=None, open_=(0, 0), airborne=False, settle=0,
          sag=0):
    """One frame: the feet, then the body (wings, shell, head, antennae)
    over them, [settle] rows lower (its feet stay put); [sag] lowers just
    the wings and shell under the head, as the body starts to settle."""
    g = blank()
    legs(g, step, dangle=airborne)
    s = blank()
    if wings:
        length, angle = wings
        length = max(3, length + FORM["wing"])
        inset = FORM["inset"]
        wing(s, (OX + 1.5 + inset - open_[0], 20.5), -1, length, angle)
        wing(s, (OX + 18.5 - inset + open_[1], 20.5), 1, length, angle)
    shell(s, open_)
    b = blank()
    for y in range(H):
        for x in range(W):
            if s[y][x] and y + sag < H:
                b[y + sag][x] = s[y][x]
    head(b, face)
    antennae(b, twitch, sway)
    for y in range(H):
        for x in range(W):
            if b[y][x] and y + settle < H:
                g[y + settle][x] = b[y][x]
    return g


# The wing beat's six frames (length, angle): from up, the downstroke
# sweeps them out and down a step a frame, then the upstroke brings them
# back up a little folded (shorter, so it isn't the downstroke's frame
# again) to start over: no frame jumps further than the next.
BEAT = [(9, 55), (9, 38), (9, 20), (9, 0), (8, -20), (7, 22)]
# Taking off, on its feet: its wings slide out from under its shell, then
# the shell parts at the seam a pixel at a time (right, then left) as they
# rise, up to fly0's: (length, angle, (left, right) parted).
LIFTOFF = [(4, -25, (0, 0)), (6, -8, (0, 1)), (7, 12, (1, 1)), (8, 35, (1, 1))]
OPEN = (1, 1)  # the shell's halves in flight
# Its wings bumping down as a hop-flutter lands (with the body squashed a
# row onto its feet): out a little below level.
FLUTTER_LAND = (8, -5)
# Its feet in the air: kicking, the front one tucked up two rows and a
# pixel forward while the back one hangs a pixel back; reaching for the
# ground, both stretched down to the ground row, a pixel apart further.
KICK = {"right": (1, 2), "left": (-1, 1)}
REACH = {"left": (-1, 0), "right": (1, 0)}


def frames():
    return [
        frame(),
        # breathe: the shell sags first, then the whole body settles a pixel
        # onto its feet
        frame(sag=1),
        frame(settle=1),
        # blink: half shut, then shut
        frame(face="half"),
        frame(face="shut"),
        # twitch: the right antenna flicks out a pixel, then two
        frame(twitch=1),
        frame(twitch=2),
        # front: facing straight out, halfway round a turn
        frame(face="front"),
        # walk: the feet take turns ([STEP]), the antennae wobbling with it
        # (the game bobs the body up as a foot swings past)
        *[frame(step=gait(i), sway=(WOBBLE[i], WOBBLE[i])) for i in range(8)],
        # liftoff: wings slide out from under the shell, then its halves
        # part at the seam as the wings rise
        *[frame(wings=(n, a), open_=o) for n, a, o in LIFTOFF],
        # fly: shell open, the wings' beat, feet hanging
        *[frame(wings=w, open_=OPEN, airborne=True) for w in BEAT],
        # flyKick: the same beat, its feet paddling (one tucked up and
        # forward, the other back)
        *[frame(wings=w, open_=OPEN, step=KICK) for w in BEAT],
        # flyReach: the same beat, its feet stretched down and apart, reaching
        # for the ground (just off it, and coming in to land)
        *[frame(wings=w, open_=OPEN, step=REACH) for w in BEAT],
        # flutterLand: a hop-flutter's bump down, squashed onto its feet
        frame(wings=FLUTTER_LAND, open_=OPEN, settle=1),
        # expressions: happy (eyes shut in curves, a grin, rosier cheeks),
        # curious (looking up, antennae perked out, a little "o"), sleepy
        # (half-lidded)
        frame(face="happy"),
        # crouch: happy, settled a row onto its feet (before a hop and as it
        # lands)
        frame(face="happy", settle=1),
        frame(face="curious", sway=(-1, 1)),
        frame(face="sleepy"),
        # eating: mouth wide for the drop (antennae perked, like curious),
        # chewing (bobbing a row onto its feet and back), then a lick
        frame(face="gulp", sway=(-1, 1)),
        frame(face="munch"),
        frame(face="munch", settle=1),
        frame(face="yum"),
    ]


KEYS = {"dome": (255, 0, 0), "round_dome": (255, 128, 0), "small_dome": (255, 255, 0),
        "flat": (0, 255, 0), "wing": (0, 0, 255), "outline": (0, 0, 0)}


def render(fs):
    """The sprite sheet and its parts sheet (`art/pipeline/parts.py`)."""
    im = Image.new("RGBA", (W * len(fs), H), (0, 0, 0, 0))
    parts = Image.new("RGBA", im.size, (0, 0, 0, 0))
    for i, g in enumerate(fs):
        for y in range(H):
            for x in range(W):
                if g[y][x]:
                    ch, part, mark = g[y][x]
                    im.putpixel((i * W + x, y), rgba(ch))
                    key = KEYS[part]
                    if mark:
                        key = tuple((v + 1) // 2 for v in key)
                    parts.putpixel((i * W + x, y), key + (255,))
    return im, parts


if __name__ == "__main__":
    args = sys.argv[1:]
    big = None
    if "--big" in args:
        big = args[args.index("--big") + 1]
        del args[args.index("--big"):args.index("--big") + 2]
    outs = {"ladybug": Path(args[0])} if args else {name: ROOT / f"art/source/{name}.png" for name in FORMS}
    sheets = []
    for name, out in outs.items():
        FORM = FORMS[name]
        im, parts = render(frames())
        im.save(out)
        parts.save(out.with_name(out.stem + "_parts.png"))
        sheets.append(im)
        print(out, im.size)
    if big:
        # every form's sheet, one under another
        bg = Image.new("RGBA", (W * len(frames()), H * len(sheets)), rgba("F"))
        for i, im in enumerate(sheets):
            bg.alpha_composite(im, (0, i * H))
        bg.resize((bg.width * 10, bg.height * 10), Image.NEAREST).save(big)
