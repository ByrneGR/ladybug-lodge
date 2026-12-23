"""Draws the ladybug's sheet, on the palette, at fine pixels.

    .venv/bin/python art/source/draw_ladybug.py [--big preview.png]

Drawn from the mockup (`art/source/ladybug_cute_reference.webp`): its body ([BODY]) is the mockup
traced at its own resolution, 36 x 64, snapped to the palette and cleaned
by hand (`art/studies/ladybug_fresh/draw_fresh.py` made the first pass),
then polished (`art/studies/ladybug_polish/draw_polish.py`): an even hood, a
round shell with a clear shine and clean spots, matching antennae.
That's the jar's own fine pixels: each of its pixels is one of the jar's.
Its canvas ([CW] x [CH], 76 x 68 pixels, feet at (38, 68)) is wider than
its body, for its wings, and a little taller, for its legs to hang in
flight.

The body stays as traced; the poses move its parts: the features are
stamped over its face ([EYES], [MOUTH], [BLUSH], per face in [FACES]),
the antennae bend from their roots ([antennae]: a tip moves most), the
shell sags, stretches or the whole body settles onto its feet, and the
feet ([FOOT], drawn first, behind) step. Flying, its shell's halves swing
apart below their hinge under its head ([open_shell]), its wings beat from
behind its shoulders ([wing], [BEAT]) and its body rides up so its legs
hang, kick or reach ([HANG], [KICK], [REACH]). Frames in its manifest's
`poses` order ([frames]); the motion bible
(`art/studies/ladybug_fresh_motion/`) mocked them up first. Writes
`art/source/ladybug.png` and its parts sheet
(`ladybug_parts.png`, `art/pipeline/parts.py`). Rerun it, then
`art/pipeline/build_critters.py`, after changing it.
"""

import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
KEY = {"K": "chitin0", "k": "chitin1", "h": "chitin2", "H": "chitin3",
       "r": "shell0", "s": "shell1", "S": "shell2", "R": "shell3", "L": "shell4",
       "c": "cream0", "C": "cream1", "f": "cream2", "F": "cream3",
       "b": "blush0", "B": "blush1", "p": "blush2", "m": "coral0", "M": "coral1",
       "g": "glow0", "G": "glow1", "y": "glow2", "o": "rose2", "q": "rose7", "O": "rose9"}
W, H = 36, 64

# The body without its feet or face: hood, face, shell and antennae.
# The antennae's tips keep clear of the shell's colors, which the younger
# stages cut away or recolor. The seam is a mark (`k`), not outline, so the
# shell is one dome and stays lit from the upper left facing left.
BODY = [
    "....KKKK.....................KKKK...",
    "...KyGGOK...................KyGGOK..",
    "...KGGOOK...................KGGOOK..",
    "...KOOmmK...................KOOmmK..",
    "....KmmKHk.................khKmmK...",
    ".....KKKHoK...............KHhKKK....",
    "........Kok...............kHK.......",
    "........KHoK.............KHhK.......",
    ".........kHk.............khk........",
    ".........KHHK..KKKKKKK..KhhK........",
    "..........KHKKKoooooooKKKhK.........",
    "..........KKoooooooooHHHHKK.........",
    "........KKoooooooooooHHHHHHKK.......",
    ".......KoooOOOooooooHHHHHHHHhK......",
    "......KooOGGOoooooooHHHHHHHHhhK.....",
    ".....KooOGOooooooooHHHHHHHHhhhhK....",
    "....KooOGOoooooooooHHHHHHHHhhhhhK...",
    "....KooOOoooooooooHHHHHHHHhhhhhkK...",
    "...KooOoooooooooooHHHHHHHHhhhhhkkK..",
    "...KoooooooooooooHHHHHHHHhhhhhkkkK..",
    "..KoooooooooooCCCCCCCCCHHhhhhhkkkkK.",
    "..KooooooohCCCFFFFFFFFFCCChhhkkkkkK.",
    "..KooooohCCffFFFFFFFFFFFFFCChkkkkkK.",
    "..KooohCCffffffFFFFFFFFFFFFFCCkkkkK.",
    "..KooohCffffffffFFFFFFFFFFFFfCkkkkK.",
    "..KooohCfffffffffFFFFFFFFFFFfCkkkkK.",
    "..KoohCfffffffffffFFFFFFFFFFffCkkkK.",
    "..KoohCffffffffffffFFFFFFFFFffCkkkK.",
    "..KHHHCfffffffffffffffffffffffCkkkK.",
    "..KHHHCfffffffffffffffffffffffCkkkK.",
    "...KHHCfffffffffffffffffffffffCkkK..",
    "...KhhCfffffffffffffffffffffffCkkK..",
    "...KhhhCfffffffffffffffffffffCkkkK..",
    "....KhhCfffffffffffffffffffffCkkK...",
    ".....KhhCfffffffffffffffffffCkkK....",
    "......KhhCCfffffffffffffffCCkkK.....",
    "......KKhhhCCfffffffffffCCkkkK......",
    ".....KRRKhhhhCCCCCCCCCCCkkkkKSK.....",
    "....KRRRRKKhhhhhhhhhhhhkkkKKSSSK....",
    "...KRRRRRRRKKKhhhhhhhhhKKKSSSSSSK...",
    "..KRROOLLRRSSSKKKKKKKKKSSSSSSSSSSK..",
    "..KROOLLRSSSSSSSSSSkSSSSSSSSSSSSsK..",
    ".KRLOLRRkkkkSSSSSSkSSSSSkkkkSSSsssK.",
    ".KRLLRRkkkkkkSSSSSkSSSSkkkkkksssssK.",
    "KRRLRSSkkkkkkSSSSSkSSSSkkkkkkssssssK",
    "KRRRSSSkkkkkkSSSSSkSSSSkkkkkkssssssK",
    "KkkSSSSkkkkkkSSSSkSSSSSkkkkkksssskkK",
    "KkkkSSSSkkkkSSSSSkSSSSSSkkkksssskkkK",
    "KkkkSSSSSSSSSSSSSkSSSSSssssssssskkkK",
    "KkkkSSSSSSSSSSSSkSSSSssssssssssrkkkK",
    "KkkkSSSSSSSSSSSSkSSSssssssssssrrkkkK",
    ".KkSSSSkkkkSSSSSkSSssskkkksssrrrrkK.",
    ".KSSSSkkkkkkSSSkSsssskkkkkkrrrrrrrK.",
    "..KSSSkkkkkkSSSkssssskkkkkkrrrrrrK..",
    "..KSSSkkkkkkSSskssssskkkkkkrrrrrrK..",
    "...KSSkkkkkkSsskssssskkkkkkrrrrrK...",
    "....KSSkkkkSsssksssssskkkkrrrrrK....",
    ".....KSSSSssssskssssrrrrrrrrrrK.....",
    "......KKSssssssksssrrrrrrrrrKK......",
    "........KKssssssksrrrrrrrrKK........",
    "..........KKKKKKKKKKKKKKKK..........",
    "....................................",
    "....................................",
    "....................................",
]
SHELL_COLORS = "rsSRL"
# Where the antennae end and the hood begins: above this row, and outside
# the hood's top (left of column 13, right of 23).
ANTENNA_ROWS = 10
# The rows of an antenna that bend: the stalk's root, at this row, stays.
BEND_ROOT = 9
# An antenna's tip: its rows down to this one.
TIP_ROWS = 4
# The shell's top: below this row the body is shell (its top half, round
# the chin, from [SHOULDERS] down).
SHELL_TOP = 38
SHOULDERS = 30
# The shell's seam runs from the first point to the second ([seam_x]).
SEAM = ((19, 41), (15, 59))
# Where a leaning head can leave a gap over the shell ([neck]): body rows.
NECK = (32, 46)

# The face's features, each (rows, top-left). Big eyes: dark on top with a
# big sparkle, warming to a rosy glow below with a small sparkle.
EYE = ["..KKK..",
       ".KkkkK.",
       "KkFFkkK",
       "KkFFkkK",
       "KkkkkhK",
       "KhhhhhK",
       "KhooFhK",
       ".KoooK.",
       "..KKK.."]
# Half shut, on the way into a blink: the lid over its top half.
EYE_HALF = [".......",
            ".......",
            ".......",
            "..KKK..",
            ".KkkkK.",
            "KhhhhhK",
            "KhooFhK",
            ".KoooK.",
            "..KKK.."]
# Shut, a soft downward curve.
EYE_SHUT = [".......",
            ".......",
            ".......",
            ".......",
            "K.....K",
            ".KKKKK.",
            ".......",
            ".......",
            "......."]
# Happy: shut in upturned curves.
EYE_HAPPY = [".......",
             ".......",
             ".......",
             "..KKK..",
             ".K...K.",
             "K.....K",
             ".......",
             ".......",
             "......."]
# Surprised: a row taller (the lid lifts).
EYE_WIDE = ["..KKK..",
            ".KkkkK.",
            "KkFFkkK",
            "KkFFkkK",
            "KkkkkkK",
            "KkkkkhK",
            "KhhhhhK",
            "KhooFhK",
            ".KoooK."]
EYES = [(8, 24), (22, 24)]
EYE_BOX = (7, 9)
# An open smile; a wide grin (happy); a little "o" (curious).
MOUTH = (["KKKKK", "KmMmK", ".KKK."], (16, 33))
MOUTH_HAPPY = (["KKKKK", "KmmmK", "KmMmK", ".KKK."], (16, 33))
MOUTH_CURIOUS = ([".KK.", "KmmK", ".KK."], (16, 33))
# A round open mouth (surprised); open wide for a drop of nectar (gulp);
# chewing, shut in a little "w" (munch); licking its lips (yum).
MOUTH_O = ([".KKK.", "KmmmK", "KmMmK", ".KKK."], (16, 33))
MOUTH_GULP = ([".KKK.", "KmmmK", "KmMmK", "KmmmK", ".KKK."], (16, 32))
MOUTH_MUNCH = (["K.K.K", ".K.K."], (16, 34))
MOUTH_YUM = (["KKKKK", "KmmmK", ".KMMK", "..KK."], (16, 33))
# Hushed, hiding: a little pressed smile.
MOUTH_HUSH = (["K...K", ".KKK."], (16, 34))
# Squeezed shut, giggling: a chevron pointing in, each side.
EYE_TIGHT = [".......",
             ".......",
             ".......",
             ".KK....",
             "...KK..",
             ".....K.",
             "...KK..",
             ".KK....",
             "......."]
EYE_TIGHT_R = [row[::-1] for row in EYE_TIGHT]
# Rosy cheeks under the eyes' outer sides; rosier, happy.
BLUSH = [(["OOO", "bbb"], (9, 34)), (["OOO", "bbb"], (25, 34))]
BLUSH_HAPPY = [(["bOOOb", "bOOOb", ".bbb."], (8, 33)), (["bOOOb", "bOOOb", ".bbb."], (23, 33))]
FACES = {
    "rest": dict(eyes=EYE, mouth=MOUTH, blush=BLUSH),
    "half": dict(eyes=EYE_HALF, mouth=MOUTH, blush=BLUSH),
    "shut": dict(eyes=EYE_SHUT, mouth=MOUTH, blush=BLUSH),
    "happy": dict(eyes=EYE_HAPPY, mouth=MOUTH_HAPPY, blush=BLUSH_HAPPY),
    # looking up a pixel
    "curious": dict(eyes=EYE, mouth=MOUTH_CURIOUS, blush=BLUSH, look=-1),
    # its right eye shut in a happy curve, grinning
    "wink": dict(eyes=EYE, mouth=MOUTH_HAPPY, blush=BLUSH_HAPPY, right=EYE_HAPPY),
    "surprised": dict(eyes=EYE_WIDE, mouth=MOUTH_O, blush=BLUSH, look=-1),
    "gulp": dict(eyes=EYE, mouth=MOUTH_GULP, blush=BLUSH, look=-1),
    "munch": dict(eyes=EYE_HAPPY, mouth=MOUTH_MUNCH, blush=BLUSH_HAPPY),
    "yum": dict(eyes=EYE_HAPPY, mouth=MOUTH_YUM, blush=BLUSH_HAPPY),
    # hide and seek: hiding, looking up and hushed; peeking out, eyes
    # wide; a giggle, eyes squeezed shut in chevrons; counting, eyes shut
    # under its hands, smiling
    "hide": dict(eyes=EYE, mouth=MOUTH_HUSH, blush=BLUSH, look=-1),
    "peek": dict(eyes=EYE_WIDE, mouth=MOUTH_CURIOUS, blush=BLUSH, look=-1),
    "giggle": dict(eyes=EYE_TIGHT, right=EYE_TIGHT_R, mouth=MOUTH_HAPPY, blush=BLUSH_HAPPY),
    "cover": dict(eyes=EYE_SHUT, mouth=MOUTH_HAPPY, blush=BLUSH_HAPPY),
}

# A leg: a short dark plum shin coming down from under the belly ([BELLY])
# into a rounded foot, its toe turned out, lit at its upper left. Its top
# rows hide under the belly and shell. One for each side, as the light
# isn't mirrored; each foot's left column ([FEET]), the bottom on the
# ground row, so the two stand close together under the shell's middle.
FOOT = {"left": ["..KhhK.",
                 "..KhhK.",
                 "..KHhK.",
                 ".KHhhhK",
                 "KHhhhhK",
                 ".KKKKK."],
        "right": [".KhhK..",
                  ".KhhK..",
                  ".KHhK..",
                  "KHhhhK.",
                  "KHhhhkK",
                  ".KKKKK."]}
FEET = {"left": 9, "right": 19}
# The belly: the dark underside of the body showing under the shell's
# bottom edge, a row deep ((first column, last column, row) of the body),
# so the legs come out of something rather than from under a ball.
BELLY = (11, 24, 61)
# The walk's eight frames: each foot planted for four, sliding back two
# pixels (an art pixel) a frame as the bug moves an art pixel on, so it
# stays put on the ground; then swinging forward for four, lifted a row,
# two, two, one, so it still shows below the belly as it swings past
# (drawn over the planted one). (dx, rows lifted) for the left foot; the
# right one is four frames on.
STEP = [(2, 0), (0, 0), (-2, 0), (-4, 0), (-4, 1), (-2, 2), (0, 2), (2, 1)]
# The antennae wobble as it walks, once a cycle.
WOBBLE = [1, 1, 0, -1, -1, -1, 0, 1]


def part_of(x, y, ch):
    """A body pixel's part (`parts.py`) and whether it's a mark."""
    if ch == "K":
        return "outline", False
    if y <= ANTENNA_ROWS and (x <= 12 or x >= 24):
        return ("small_dome" if y <= TIP_ROWS else "flat"), False
    if ch in SHELL_COLORS or y > SHELL_TOP:
        # the spots and the seam stay dark in the light
        return "dome", ch in "khH"
    return "round_dome", False


def put(g, x, y, ch, part, mark=False):
    if 0 <= x < CW and 0 <= y < CH:
        g[y][x] = (ch, part, mark)


def body():
    """The body as traced: (x, y) -> (ch, part, mark)."""
    return {(x, y): (ch, *part_of(x, y, ch))
            for y, row in enumerate(BODY) for x, ch in enumerate(row) if ch != "."}


def belly(cells):
    """[cells] with the belly ([BELLY]) under the shell: a row of the dark
    underside, outlined at its ends, a little lit at its left; part of the
    shell's dome, so it moves, sags and opens with it."""
    x0, x1, y = BELLY
    out = dict(cells)
    for x in range(x0, x1 + 1):
        ch = "K" if x in (x0, x1) else "h" if x < x0 + 2 else "k"
        out[(x, y)] = (ch, "dome", ch != "K")
    return out


def antennae(cells, sway=(0, 0)):
    """[cells] with each antenna bent sideways: its tip [sway] pixels (left,
    right), less toward its root, which stays."""
    out = {}
    for (x, y), v in cells.items():
        if y < BEND_ROOT and (x <= 12 or x >= 24):
            dx = sway[0] if x <= 12 else sway[1]
            x += round(dx * (BEND_ROOT - y) / BEND_ROOT)
        out[(x, y)] = v
    return out


def face(cells, name):
    """[cells] with the face [name] drawn on: the eyes' boxes cleared to
    the face's cream first, then the features (marks: they stay as painted
    in the light; the cheeks take it)."""
    f = FACES[name]
    look = f.get("look", 0)
    out = dict(cells)
    for ex, ey in EYES:
        for dy in range(-1, EYE_BOX[1]):
            for dx in range(EYE_BOX[0]):
                p = (ex + dx, ey + dy)
                if p in out and out[p][1] == "round_dome" or out.get(p, ("",))[0] == "K" and 0 <= dy:
                    out[p] = ("f", "round_dome", False)

    def stamp(rows, at, mark=True):
        for dy, row in enumerate(rows):
            for dx, ch in enumerate(row):
                if ch != ".":
                    out[(at[0] + dx, at[1] + dy)] = (ch, "round_dome", mark)

    for i, (ex, ey) in enumerate(EYES):
        eyes = f.get("right", f["eyes"]) if i == 1 else f["eyes"]
        stamp(eyes, (ex, ey + (0 if eyes is not f["eyes"] else look)))
    stamp(*f["mouth"])
    for rows, at in f["blush"]:
        stamp(rows, at, mark=False)
    return out


# The canvas: wider and a little taller than the body (`W` x `H`), so the
# wings have room at its sides and its legs can hang below it in flight.
# The body's top-left sits at (OX, OY), standing on legs [LEGS] rows longer
# than its body's last row reaches; its feet stay on the bottom row, in
# the middle. 76 x 68 fine pixels: 38 x 34 art pixels, feet at (19, 34).
CW, CH = 76, 68
LEGS = 2
OX, OY = 20, 4 - LEGS
GROUND = CH - 1


def seam_x(y):
    """The shell's seam on body row [y]: the dark pixel nearest the line
    [SEAM]."""
    (x0, y0), (x1, y1) = SEAM
    want = x0 + (y - y0) * (x1 - x0) / (y1 - y0)
    best = None
    for x in range(13, 22):
        if BODY[y][x] in "Kk" and (best is None or abs(x - want) < abs(best - want)):
            best = x
    return best


# The shell's halves stay joined above this row, under the head, and swing
# apart below it, more toward the bottom, like a real ladybug's elytra.
HINGE = 40


def spread_at(spread, y):
    return math.ceil(spread * (y - HINGE) / (60 - HINGE))


def spots_of(cells, halves):
    """The shell's spots, each a set of its pixels: the marks in its
    [halves] that touch."""
    left = {p for p in halves if cells[p][2]}
    out = []
    while left:
        todo, spot = [left.pop()], set()
        while todo:
            x, y = todo.pop()
            spot.add((x, y))
            for p in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if p in left:
                    left.remove(p)
                    todo.append(p)
        out.append(spot)
    return out


def open_shell(cells, spread):
    """[cells] with the shell's halves swung apart about their hinge: each
    half moves out by up to [spread] pixels at its bottom; the dark body
    shows between them (`flat`). Each spot moves as one, by its middle's
    share, so it keeps its shape."""
    if not spread:
        return cells
    out, halves = {}, {}
    for (x, y), v in cells.items():
        # the outline goes with its half, but for the bottom row's
        if HINGE < y < 61 and v[1] == "dome" or HINGE < y < 60 and v[0] == "K":
            s = seam_x(y)
            if x == s:
                continue
            halves[(x, y)] = -1 if x < s else 1
        else:
            out[(x, y)] = v
    for y in range(HINGE + 1, 60):
        s, k = seam_x(y), spread_at(spread, y)
        if s is None or not k:
            continue
        for x in range(s - k, s + k + 1):
            out[(x, y)] = ("H" if abs(x - s) < k - 1 else "h", "flat", False)
    # under the belly's row too, where a shorter shell's bottom parts
    for x in range(BELLY[0], BELLY[1] + 1):
        out.setdefault((x, BELLY[2] - 1), ("h", "flat", False))
    spots = spots_of(cells, halves)
    marked = set().union(*spots)
    plain = [p for p in halves if p not in marked and cells[p][0] != "K"]
    for (x, y), side in halves.items():
        v = cells[(x, y)]
        if (x, y) in marked:
            # the shell's own color, under the spot
            v = cells[min((p for p in plain if halves[p] == side),
                          key=lambda p: (abs(p[0] - x) + abs(p[1] - y), p))]
        out[(x + side * spread_at(spread, y), y)] = v
    for spot in spots:
        ys = [y for _, y in spot]
        k = spread_at(spread, (min(ys) + max(ys)) / 2)
        for x, y in spot:
            at = (x + halves[(x, y)] * k, y)
            if at in out and out[at][1] == "dome" and out[at][0] != "K":
                out[at] = cells[(x, y)]
    # the halves' inner edges outlined again
    for (x, y), side in halves.items():
        nx = x + side * spread_at(spread, y)
        inner = out.get((nx - side, y))
        if inner and inner[1] == "flat" and out[(nx, y)][0] != "K":
            out[(nx, y)] = ("K", "outline", False)
    # and their outer edges, wherever swinging out left them bare
    bare = [p for p in ((x + side * spread_at(spread, y), y) for (x, y), side in halves.items())
            if any((p[0] + a, p[1] + b) not in out for a, b in ((1, 0), (-1, 0), (0, 1)))]
    for p in bare:
        out[p] = ("K", "outline", False)
    return out


# The wings' roots, tucked behind the shell's shoulders (body pixels):
# a wing comes out from under its half of the shell, never stuck on its
# side, and that half's edge covers where it bends out.
JOINTS = [(10.5, 42.5, -1), (25.5, 42.5, 1)]
# Every wing's length times this, and its own letters (not its outline)
# swapped by this, so a younger bug's wings can be smaller and softer.
WING_SCALE = 1.0
WING_TINT = {}


def wing_shape(joint, side, length, angle, bend):
    """The pixels inside a wing, with its frame: (x, y) -> (t, s, w), t
    from 0 at its root to 1 at its tip, s from 1 at its leading (upper)
    edge to -1 at its trailing one, w its half width there. A ladybug's
    hind wing: a narrow stalk out of the shell, broadening into a long,
    round-ended blade. [bend] curves it: positive, its tip lags up (the
    downstroke, air pushing it), negative down (the upstroke)."""
    jx, jy = joint
    a = math.radians(angle)
    d = (side * math.cos(a), -math.sin(a))  # along it, out
    n = (-side * math.sin(a), -math.cos(a))  # across it, toward the leading edge
    rb = max(2.4, min(5.6, length * 0.24))

    def half_width(t):
        w = rb * (0.35 + 0.65 * min(1.0, t / 0.5))
        if t > 0.62:
            w *= math.sqrt(max(0.0, 1 - ((t - 0.62) / 0.38) ** 2))
        return w

    shape = {}
    for y in range(CH):
        for x in range(CW):
            px, py = x + 0.5 - jx, y + 0.5 - jy
            u = px * d[0] + py * d[1]
            t = u / length
            if not 0 <= t <= 1:
                continue
            # the blade's middle line curves away from straight with its bend,
            # and its leading edge rides a little high (a ladybug's wing is
            # broadest behind its leading vein)
            mid = bend * t * t + rb * 0.12
            w = half_width(t)
            v = px * n[0] + py * n[1] - mid
            if w > 0 and abs(v) <= w:
                shape[(x, y)] = (t, v / w, w)
    return shape


def wing(g, joint, side, length, angle, bend=0.0, ghost=None):
    """A wing from behind the shoulder, outward (side -1 left, +1 right),
    [angle] degrees up from level, curved by [bend] (`wing_shape`). Thin
    and see-through like a ladybug's: a dark leading vein along its upper
    edge (`k`), pale cream membrane (`F`, `f`), smoky amber toward its tip
    (`C`), a few veins fanning out from its root (`C`), and a soft tan rim
    (`c`) on its trailing edge and tip; deep in the shell's shadow at its
    root (`h`). [ghost], the wing a frame before as (length, angle, bend),
    leaves a faint smear of membrane where it swept from, so a fast stroke
    reads as a blur. Drawn first, so the body covers its root."""
    length *= WING_SCALE
    if ghost:
        ghost = (ghost[0] * WING_SCALE, *ghost[1:])

    def wput(x, y, ch, part, mark=False):
        put(g, x, y, ch if part == "outline" else WING_TINT.get(ch, ch), part, mark)

    jx, jy = joint
    jx += OX
    jy += OY
    if ghost:
        was = wing_shape((jx, jy), side, *ghost)
        now = wing_shape((jx, jy), side, length, angle, bend)
        for (x, y), (t, s, w) in was.items():
            if (x, y) not in now and 0.35 < t < 0.95 and abs(s) < 0.75 and (x + y) % 2 == 0:
                wput(x, y, "F", "wing")
    shape = wing_shape((jx, jy), side, length, angle, bend)
    for (x, y), (t, s, w) in shape.items():
        edge = any((x + ox, y + oy) not in shape for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if t < 0.2:
            wput(x, y, "K" if edge else "h", "outline" if edge else "flat")
        elif s > 0.55 or (edge and s > 0 and t < 0.85):
            wput(x, y, "K" if edge else "k", "outline" if edge else "wing", not edge)  # the leading vein
        elif edge:
            wput(x, y, "c", "wing")  # the soft trailing rim
        elif t > 0.3 and any(abs(s - (vs + 0.25 * (t - 0.3))) * w < 0.5 for vs in (-0.05, -0.55)):
            wput(x, y, "C", "wing", True)  # veins from the root
        elif t > 0.78:
            wput(x, y, "C" if s < 0.1 else "f", "wing")  # smoky tip
        elif s > 0.2:
            wput(x, y, "F", "wing")
        else:
            wput(x, y, "f", "wing")


def foot(g, side, left, bottom, extra=0):
    """[side]'s leg ([FOOT]) on the canvas with its bottom on row [bottom],
    and [extra] rows of leg above it, so it hangs."""
    rows = [FOOT[side][0]] * extra + FOOT[side]
    top = bottom - len(rows) + 1
    for fy, row in enumerate(rows):
        for fx, ch in enumerate(row):
            if ch != ".":
                put(g, OX + left + fx, top + fy, ch, "flat", True)


# Each leg's hip, under the belly (body pixels, continuous: between the
# standing shin's two columns), where a leg in the air ([limb]) hangs from.
HIP = {"left": (13.0, 60.5), "right": (22.0, 60.5)}
# A shin's half width (2 pixels wide, as standing) and its foot's: pointed
# (a dangling foot, toes down along the leg), flat (a sole, soles down, toes
# turned out, for the ground) or a sole on the end of a leg kicked out.
SHIN = 1.0
FOOT_POINT = (1.7, 1.5)
FOOT_FLAT = (2.7, 1.4)


def limb(g, side, ankle, look="point", settle=0, hip=None, shin=None, point=None):
    """[side]'s leg in the air: a shin from its hip ([HIP]) to [ankle]
    (pixels from the hip: right, down) and a foot there, [look] `point`
    (on along the leg: dangling, toes pointed), `flat` (a sole under it,
    toes out, reaching for the ground) or `kick` (a sole across the leg's
    end, striking). Outlined all round, lit at its upper left, so it's a
    limb at any angle rather than a stack of rows. [hip], [shin] and
    [point] stand in for [HIP]'s, [SHIN] and [FOOT_POINT] (an arm: [arm])."""
    hx, hy = hip or HIP[side]
    hx, hy = OX + hx, OY + hy + settle
    ax, ay = hx + ankle[0], hy + ankle[1]
    lx, ly = ax - hx, ay - hy
    length = math.hypot(lx, ly) or 1.0
    ux, uy = lx / length, ly / length
    out = 1 if side == "right" else -1
    shin = SHIN if shin is None else shin
    if look == "point":
        fc, (ra, rb), axis = (ax + ux * 0.9, ay + uy * 0.9), point or FOOT_POINT, (ux, uy)
    elif look == "flat":
        fc, (ra, rb), axis = (ax + out * 0.9, ay + 0.6), FOOT_FLAT, (1.0, 0.0)
    else:  # kick: the sole across the leg's end
        fc, (ra, rb), axis = (ax + ux * 0.6, ay + uy * 0.6), (1.4, 2.4), (ux, uy)

    def inside(px, py):
        # the shin: within SHIN of the hip-to-ankle segment
        t = max(0.0, min(1.0, ((px - hx) * lx + (py - hy) * ly) / (length * length)))
        if math.hypot(px - hx - t * lx, py - hy - t * ly) <= shin:
            return True
        # the foot: an oval along [axis]
        dx, dy = px - fc[0], py - fc[1]
        a = dx * axis[0] + dy * axis[1]
        b = -dx * axis[1] + dy * axis[0]
        return (a / ra) ** 2 + (b / rb) ** 2 <= 1.0

    x0, x1 = int(min(hx, fc[0]) - 5), int(max(hx, fc[0]) + 6)
    y0, y1 = int(min(hy, fc[1]) - 5), int(max(hy, fc[1]) + 6)
    fill = {(x, y) for y in range(y0, y1) for x in range(x0, x1) if inside(x + 0.5, y + 0.5)}
    for x, y in fill:
        lit = (x - 1, y) not in fill or (x, y - 1) not in fill
        dark = (x + 1, y + 1) not in fill and (x + 1, y) not in fill
        put(g, x, y, "H" if lit and not dark else "k" if dark and not lit else "h", "flat", True)
    for x, y in fill:
        for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            p = (x + ox, y + oy)
            if p not in fill and 0 <= p[0] < CW and 0 <= p[1] < CH:
                put(g, *p, "K", "flat", True)


# Its arms: its front pair of legs, little nubs out from under its shell's
# shoulders, shown only when it's happy (tucked away the rest of the
# time, so it keeps its round shape). Each arm's shoulder (body pixels,
# under the shell's edge, so the shell covers its root), its shin's half
# width and its hand's size; then where its hand goes (right, down of the
# shoulder, for the left arm; the right mirrors it): out at its sides
# beaming, up in the air at the top of a hop.
ARM_HIP = {"left": (3.0, 45.0), "right": (33.0, 45.0)}
ARM_SHIN = 1.0
ARM_HAND = (1.7, 1.5)
ARMS_OUT = (-5, -1)
ARMS_UP = (-4, -7)


def arm(g, side, hand, settle=0):
    """[side]'s arm on the canvas, its hand at [hand] ([ARMS_OUT] or
    [ARMS_UP], as the left one), drawn only where nothing is yet, so drawn
    before the body it comes out from under the shell."""
    dx = hand[0] if side == "left" else -hand[0]
    a = [[None] * CW for _ in range(CH)]
    limb(a, side, (dx, hand[1]), "point", settle,
         hip=ARM_HIP[side], shin=ARM_SHIN, point=ARM_HAND)
    for y in range(CH):
        for x in range(CW):
            if a[y][x] and g[y][x] is None:
                g[y][x] = a[y][x]


def frame(*, face_name="rest", sway=(0, 0), step=None, sag=0, settle=0, stretch=0,
          wings=None, open_=0, feet=None, lean=(0, 0), legs=None, arms=None):
    """One frame on the canvas: the wings, the feet, then the body over
    them. [sag] stretches the shell that many rows down under the head,
    [stretch] up (the head rising with it), [settle] moves the whole body
    down (up if negative; the feet stay put). [wings] is (length, angle),
    [open_] how far the shell's halves part. [feet]: None stands (with
    [step]); else per foot (dx, rows up off the ground, rows of leg).
    [lean] moves the head (right, down) over the shell, reaching for a
    bite; where it leaves the shell's top, the shell's shade shows ([neck]).
    [legs], in the air, replaces [feet]: per leg (ankle right of its hip,
    ankle below it, foot look[, drawn over the body]), each a [limb].
    [arms]: where its hands are ([arm]), or None, tucked away."""
    g = [[None] * CW for _ in range(CH)]
    if wings:
        length, angle, *rest = wings
        bend = rest[0] if rest else 0.0
        ghost = rest[1] if len(rest) > 1 else None
        for jx, jy, side in JOINTS:
            wing(g, (jx + side * open_ * 0.5, jy + settle - stretch), side, length, angle, bend, ghost)
    # the lifted foot (swinging past) over the planted one
    for side, left in sorted(FEET.items(), key=lambda f: (step or {}).get(f[0], (0, 0))[1]):
        if legs is not None:
            dx, dy, look, *front = legs[side]
            if not front:
                limb(g, side, (dx, dy), look, settle)
        elif feet is None:
            dx, up = (step or {}).get(side, (0, 0))
            foot(g, side, left + dx, GROUND - up)
        else:
            dx, up, extra = feet[side]
            foot(g, side, left + dx, GROUND - up, extra)
    if arms:
        # its shoulders ride with the shell's top: up as it stretches
        for side in ARM_HIP:
            arm(g, side, arms, settle - stretch)
    cells = open_shell(face(antennae(belly(body()), sway), face_name), open_)
    layers = [cells]
    if sag or stretch or lean != (0, 0):
        shell = {p: v for p, v in cells.items() if p[1] > SHELL_TOP}
        if lean != (0, 0):
            # the shell's corners rise beside the chin: leaning, they stay
            # with the shell, outline and all
            reds = {p for p, v in cells.items() if v[0] in "rsSRL" and p[1] > SHOULDERS}
            shell.update({p: cells[p] for p in reds})
            shell.update({(x + dx, y): cells[(x + dx, y)] for x, y in reds for dx in (1, 2)
                          if cells.get((x + dx, y), ("",))[0] == "K"
                          and (x + dx + 1, y) not in cells})
        head = {p: v for p, v in cells.items() if p not in shell}
        if sag:
            # the shell as it was, then moved down over it: stretched
            layers = [shell, {(x, y + sag): v for (x, y), v in shell.items()}, head]
        else:
            # leaning on tiptoe: only the shell's top half rises (its middle
            # row drawn again under it), so its top keeps its shape beside
            # the moved head; standing tall, the whole shell's drawn again
            top = {(x, y - stretch): v for (x, y), v in shell.items()
                   if y <= MID or lean == (0, 0)}
            layers = [shell, top,
                      {(x + lean[0], y + lean[1] - stretch): v for (x, y), v in head.items()}]
    for layer in layers:
        for (x, y), v in layer.items():
            put(g, OX + x, OY + y + settle, *v)
    if lean != (0, 0):
        neck(g, settle)
    if wings:
        tuck(g)
    if legs is not None:
        # a leg kicked out in front swings out from under its shell, so
        # it's drawn over it
        for side in FEET:
            dx, dy, look, *front = legs[side]
            if front and front[0]:
                limb(g, side, (dx, dy), look, settle)
    elif feet is not None:
        # a foot kicked out in front (playing ball) swings out from under
        # its shell, so it's drawn over it
        for side, left in FEET.items():
            dx, up, extra = feet[side]
            if dx >= KICKED_OUT:
                foot(g, side, left + dx, GROUND - up, extra)
    return g


def tuck(g):
    """The shell's shadow on its wings where they come out from under it:
    membrane next to the body steps down into tan, so each wing reads as
    slipping out from beneath its half of the shell, not stuck on."""
    body = {(x, y) for y in range(CH) for x in range(CW)
            if g[y][x] and g[y][x][1] in ("dome", "round_dome")}
    for y in range(CH):
        for x in range(CW):
            v = g[y][x]
            if not v or v[1] != "wing" or v[0] in "kK":
                continue
            near = min((abs(x - bx) + abs(y - by) for bx in range(x - 3, x + 4)
                        for by in range(y - 3, y + 4) if (bx, by) in body), default=9)
            if near <= 1:
                g[y][x] = ("c", "wing", False)
            elif near <= 3 and v[0] in "Ff":
                g[y][x] = ("C", "wing", False)


def neck(g, settle=0):
    """Where a leaning head moved off the shell's top it leaves a gap, under
    the chin: filled with the shell's shade (its outline at the row's ends),
    as if the shell's top had been there under the hood."""
    for y in range(OY + NECK[0] + settle, min(CH, OY + NECK[1] + settle)):
        row = [x for x in range(CW) if g[y][x]]
        if not row:
            continue
        for x in range(row[0], row[-1] + 1):
            if g[y][x] is None and any(g[yy][x] for yy in range(y + 1, min(CH, y + 6))):
                rim = g[y][x - 1] is None or g[y][x + 1] is None
                g[y][x] = ("K", "outline", False) if rim else ("r", "dome", False)


MID = 50  # the shell's widest row (body coordinates), where it stretches


def gait(i):
    return {"left": STEP[i], "right": STEP[(i + 4) % 8]}


# The wing beat's six frames (length, angle, bend): from up, the downstroke
# sweeps them out and down a step a frame, their tips lagging up behind as
# they push the air, then the upstroke brings them back up a little folded,
# their tips trailing down. Each frame leaves a smear where the last one
# was ([beat]).
BEAT = [(29, 58, -1.5), (30, 38, 2.5), (30, 16, 3.5), (30, -4, 3.0), (28, -22, 1.0), (23, 22, -3.0)]
# The shell's halves ride the beat a little (up a pixel as the wings sweep
# down, back as they rise), so the shell and wings move as one.
ELYTRA = [3, 3, 4, 4, 3, 2]


def beat(i):
    """The beat's frame [i] as `frame`'s wings: with the frame before's
    wings, for its smear, on the fast downstroke only."""
    return BEAT[i]


# Taking off, on its feet: the wings slide out from behind the shoulders,
# then the shell's halves part as they rise, up to fly0's:
# (length, angle, parted).
LIFTOFF = [(15, -25, 1), (20, -6, 2), (25, 16, 2), (29, 40, 3)]
OPEN = 3  # the shell's halves in flight
# Its wings crouched to push off (up and back, ready to sweep down), and
# touching down (out a little below level, braking).
PUSH_OFF = (28, 48, -1.0)
TOUCHDOWN = (28, -8, 2.0)
# In flight the body rides two rows up, so its legs have room to hang
# below it (but never on the bottom row, which is the ground's), each a
# [limb] (ankle right of its hip, below it, foot), per frame of the beat:
UP = -2
# hanging: loose, toes pointed, trailing back a little against the way
# it flies; they lag the body's heave (drawn higher on the downstroke,
# `CritterSprite.wingLift`), so they hang longer as it rises and tuck up
# as it dips, the back (left) leg a frame behind the front one.
HANG = [{"left": (lx, ly, "point"), "right": (rx, ry, "point")}
        for (lx, ly), (rx, ry) in (((-1, 2), (-1, 2)), ((-1, 2), (-1, 2)),
                                   ((-1, 2), (-1, 3)), ((-2, 3), (-1, 3)),
                                   ((-2, 3), (-2, 3)), ((-1, 2), (-2, 3)))]
# kicking: pedalling for joy, each foot tucking up a little forward, then
# stretching down a little back, round a loop under its own hip, so the
# two never cross, half a loop apart.
PEDAL = [(1, 0), (1, 1), (0, 3), (-1, 3), (-1, 2), (0, 1)]
KICK = [{"left": (*PEDAL[i], "point"), "right": (*PEDAL[(i + 3) % 6], "point")}
        for i in range(6)]
# reaching for the ground: splayed out under it like landing gear, soles
# down and toes out on the bottom row, steady while the wings work.
REACH = [{"left": (-2, 5, "flat"), "right": (2, 5, "flat")}] * 6
# Kicking a ball, on the ground: (dx, rows up, rows of leg) per foot, as in
# flight. Its front (right) foot drawn back, then swung out past its shell,
# then on up.
KICK_BALL = {"windup": {"left": (1, 0, 0), "right": (-5, 2, 0)},
             "strike": {"left": (-1, 0, 0), "right": (12, 6, 4)},
             "follow": {"left": (-1, 0, 0), "right": (11, 10, 3)}}
# A foot this far forward is out in front of its shell.
KICKED_OUT = 8
# Kicking a ball in the air (flown up to it): wings up and its front foot
# drawn back, then the foot swung out as the wings sweep down, then on up
# with the wings out, beaming. Feet as in flight, (dx, rows up, rows of leg).
# Legs as in flight ([limb]): the front (right) one drawn back and up
# behind it, then kicked out straight in front, sole first (over the
# body), then carried on up; the other hangs back.
AIR_KICK = [
    dict(wings=BEAT[0], face_name="half", sway=(1, -1),
         legs={"left": (-1, 3, "point"), "right": (-4, 2, "point")}),
    dict(wings=BEAT[3], face_name="munch", sway=(-2, 2),
         legs={"left": (-2, 3, "point"), "right": (9, 1, "kick", True)}),
    dict(wings=BEAT[2], face_name="happy", sway=(-1, 1),
         legs={"left": (-2, 3, "point"), "right": (8, -2, "point", True)}),
]


def frames():
    """Every frame, in the manifest's `poses` order."""
    return [
        frame(),
        # breathe: the shell sags under the head, then the body settles
        frame(sag=1),
        frame(settle=1),
        frame(face_name="half"),
        frame(face_name="shut"),
        # twitch: the right antenna's tip flicks out
        frame(sway=(0, 1)),
        frame(sway=(0, 3)),
        # front, the middle of a turn: half-shut eyes and antennae swung,
        # so the flip to the other way reads as its head turning
        frame(face_name="half", sway=(2, -2)),
        *[frame(step=gait(i), sway=(WOBBLE[i], WOBBLE[i])) for i in range(8)],
        # liftoff: wings out from behind, then the halves part as they rise
        *[frame(wings=(n, a), open_=o, face_name="curious" if i == 3 else "rest",
                sway=(-1, 1) if i >= 2 else (0, 0))
          for i, (n, a, o) in enumerate(LIFTOFF)],
        # pushOff: wings out, crouched two rows onto its feet, antennae
        # swung down by it, the moment before it springs up
        frame(wings=PUSH_OFF, open_=OPEN, settle=2, sway=(2, -2), face_name="curious"),
        # touchdown: wings still out, squashed onto its feet as it lands
        frame(wings=TOUCHDOWN, open_=OPEN, settle=2, sway=(2, -2)),
        *[frame(wings=beat(i), open_=ELYTRA[i], settle=UP, legs=HANG[i]) for i in range(6)],
        *[frame(wings=beat(i), open_=ELYTRA[i], settle=UP, legs=KICK[i]) for i in range(6)],
        *[frame(wings=beat(i), open_=ELYTRA[i], settle=UP, legs=REACH[i]) for i in range(6)],
        # flyHappy: the beat with its happy face (a happy flight)
        *[frame(wings=beat(i), open_=ELYTRA[i], settle=UP, legs=HANG[i], face_name="happy")
          for i in range(6)],
        # happy: beaming, its arms out at its sides
        frame(face_name="happy", arms=ARMS_OUT),
        # crouch: happy, settled onto its feet
        frame(face_name="happy", settle=2, arms=ARMS_OUT),
        # stretch: happy, a row taller, legs hanging, arms up in the air
        # (the top of a hop)
        frame(face_name="happy", stretch=1, sway=(-2, 2), arms=ARMS_UP,
              legs={"left": (-1, 2, "point"), "right": (1, 2, "point")}),
        # squash: landing a hop, happy, three rows down onto its feet, its
        # antennae carried on down, its arms out
        frame(face_name="happy", settle=3, sway=(3, -3), arms=ARMS_OUT),
        # curious: looking up, antennae perked out
        frame(face_name="curious", sway=(-2, 2)),
        frame(face_name="wink", sway=(0, 2)),
        # surprised: eyes a row taller, mouth round, antennae shot out
        frame(face_name="surprised", sway=(-3, 3)),
        # eating: mouth wide for the drop (antennae perked), chewing (and
        # bobbing onto its feet), then a lick
        frame(face_name="gulp", sway=(-2, 2)),
        frame(face_name="munch"),
        frame(face_name="munch", settle=1),
        frame(face_name="yum"),
        # biting: on tiptoe, its head over its shell toward the plant, mouth
        # wide (reach); pushed in further, shut on the cap's edge (chomp);
        # then back off its toes, pulling the bite away (tug)
        frame(face_name="gulp", lean=(3, 0), stretch=1, sway=(-1, 3)),
        frame(face_name="munch", lean=(4, 1), stretch=1, sway=(0, 2)),
        frame(face_name="munch", lean=(1, 1), sway=(1, 0)),
        # a ball kick (its manifest's `ball` moves): leaning back with its
        # front foot drawn back under it, squinting (windup); its foot
        # swung out in front, eyes shut tight (strike, where the ball's
        # met); its foot carried on up, beaming (follow)
        frame(face_name="half", lean=(-2, 0), sway=(1, -1), feet=KICK_BALL["windup"]),
        frame(face_name="munch", lean=(2, 1), sway=(-2, 2), feet=KICK_BALL["strike"]),
        frame(face_name="happy", lean=(1, 0), sway=(-1, 1), feet=KICK_BALL["follow"]),
        # an air kick (flown up to the ball): wings up, the foot drawn
        # back; swung out as the wings sweep down; carried on up, beaming
        *[frame(open_=OPEN, settle=UP, **k) for k in AIR_KICK],
        *seek_frames(),
        lying(),
    ]


# Its hands over its eyes (counting, hide and seek): each arm reaches up
# from its shoulder ([ARM_HIP]) across the shell to the eye on its side,
# drawn over the body, a round paw on the end over the eye's lower half.
PAW_REACH = (3, 6)  # the paw's middle in its eye's box
PAW = (2.6, 2.1)


def paws(g, settle=0, dy=0):
    """[g] with its hands over its eyes, [dy] rows lower (bobbing as it
    counts)."""
    for side, (ex, ey) in zip(("left", "right"), EYES):
        hx, hy = ARM_HIP[side]
        ankle = (ex + PAW_REACH[0] - hx, ey + PAW_REACH[1] + dy - hy)
        a = [[None] * CW for _ in range(CH)]
        limb(a, side, ankle, "point", settle, hip=ARM_HIP[side],
             shin=ARM_SHIN, point=PAW)
        for y in range(CH):
            for x in range(CW):
                if a[y][x]:
                    g[y][x] = a[y][x]
    return g


def seek_frames():
    """Hide and seek's frames, after the rest in the manifest's `poses`:
    hide (crouched low, antennae tucked down, looking up hushed), peek (its
    head leaned out over its shell, eyes wide), giggle0 and giggle1 (eyes
    squeezed shut, bobbing), coverEyes0 and coverEyes1 (its hands over its
    eyes, counting, bobbing)."""
    return [
        frame(face_name="hide", settle=3, sway=(3, -3)),
        frame(face_name="peek", settle=2, lean=(4, 0), sway=(-1, 3)),
        frame(face_name="giggle", settle=3, sway=(2, -2), arms=ARMS_OUT),
        frame(face_name="giggle", settle=2, sway=(-1, 1), arms=ARMS_OUT),
        paws(frame(face_name="cover", sway=(1, -1))),
        paws(frame(face_name="cover", settle=1, sway=(-1, 1)), 1, 1),
    ]


# Lying in bed on its back (`CritterPose.lying`), its head on the pillow
# and its shell running down the mattress toward the foot of the bed, seen
# from above it: the shell foreshortened into a low mound [LYING_ROWS]
# tall from its chin (the game draws its head from whatever face it's
# making, down to the chin, and this under it). Its two halves are domes
# lit from the upper left either side of its seam, with spots squashed
# with it, outlined all round; the bottom of its hood and chin (the
# [CHIN_ROWS] rows from [top], from the standing frame) are drawn over
# the mound's top, so its head is closed off and its shoulders show
# either side. The feet the game takes from the standing frame.
LYING_ROWS = 12
CHIN_ROWS = 3
LYING_TOP = 40  # the manifest's mouth row plus the game's `chinBelow`
LYING_MIDDLE = 38  # the mouth's column
LYING_HALF = 17.5
# Its spots: (across from the middle, down from the top, size).
LYING_SPOTS = [(-10.0, 4.6, 1.0), (-4.5, 8.4, 0.9), (-13.5, 8.2, 0.75),
               (7.5, 4.4, 1.0), (12.5, 7.6, 0.85), (4.0, 9.0, 0.8)]
LYING_SPOT = (2.6, 1.7)
LYING_RAMP = "rsSR"


def lying(top=LYING_TOP, middle=LYING_MIDDLE, half=LYING_HALF, spot_share=1.0,
          spot_color=None):
    """Its body lying in bed on its back ([LYING_ROWS]): only rows from
    [top] down are drawn; [half] is the mound's half width, its spots at
    [spot_share] of their size, in [spot_color] (else lit like the grown
    one's, `h` on the lit half, `k` on the other)."""
    stand = frame()
    g = [[None] * CW for _ in range(CH)]
    bottom = top + LYING_ROWS
    cy, ry = top + 3.6, LYING_ROWS - 3.6 + 0.2
    inside = set()
    for y in range(top, bottom):
        for x in range(CW):
            dx, dy = (x + 0.5 - middle) / half, (y + 0.5 - cy) / ry
            if dx * dx + dy * dy <= 1:
                inside.add((x, y))

    def seam(y):
        return round(middle + 0.6 - (y - top) * 0.15)

    for side in (-1, 1):
        px = [(x, y) for x, y in inside if (x - seam(y)) * side > 0]
        xs = [x for x, _ in px]
        x0, x1, y0, y1 = min(xs), max(xs) + 1, top - 4, bottom
        hx, hy = (x0 + x1) / 2, (y0 + y1) / 2
        rx, rr = (x1 - x0) / 2 + 0.5, (y1 - y0) / 2 + 0.5
        for x, y in px:
            nx, ny = (x + 0.5 - hx) / rx, (y + 0.5 - hy) / rr
            nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
            d = nx * -0.55 + ny * -0.65 + nz * 0.52
            if d >= 0.9:
                ch = "L"
            else:
                i = int((d + 0.55) / 1.3 * len(LYING_RAMP))
                ch = LYING_RAMP[max(0, min(len(LYING_RAMP) - 1, i))]
            g[y][x] = (ch, "dome", False)
    for ox, oy, size in LYING_SPOTS:
        sx, sy = middle + ox, top + oy
        rx, rr = LYING_SPOT[0] * size * spot_share, LYING_SPOT[1] * size * spot_share
        for y in range(top, bottom):
            for x in range(CW):
                if (x, y) not in inside or x == seam(y):
                    continue
                dx, dy = (x + 0.5 - sx) / max(rx, 0.6), (y + 0.5 - sy) / max(rr, 0.6)
                if dx * dx + dy * dy <= 1 and (x - seam(y)) * ox > 0:
                    ch = spot_color or ("h" if ox < 0 else "k")
                    g[y][x] = (ch, "dome", True)
    for y in range(top, bottom):
        x = seam(y)
        if (x, y) in inside:
            g[y][x] = ("k", "dome", True)
    for x, y in inside:
        if any((x + ox, y + oy) not in inside for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            g[y][x] = ("K", "outline", False)
    # the bottom of its hood and chin, over the mound's top
    for y in range(top, top + CHIN_ROWS):
        for step in (-1, 1):
            x = middle if step > 0 else middle - 1
            while 0 <= x < CW and stand[y][x] and stand[y][x][0] not in SHELL_COLORS:
                g[y][x] = stand[y][x]
                x += step
    return g

KEYS = {"dome": (255, 0, 0), "round_dome": (255, 128, 0), "small_dome": (255, 255, 0),
        "flat": (0, 255, 0), "wing": (0, 0, 255), "outline": (0, 0, 0)}


def rgba(ch):
    h = PAL[KEY[ch]].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def render(fs):
    im = Image.new("RGBA", (CW * len(fs), CH), (0, 0, 0, 0))
    parts = Image.new("RGBA", im.size, (0, 0, 0, 0))
    for i, g in enumerate(fs):
        for y in range(CH):
            for x in range(CW):
                if g[y][x]:
                    ch, part, mark = g[y][x]
                    im.putpixel((i * CW + x, y), rgba(ch))
                    key = KEYS[part]
                    if mark:
                        key = tuple((v + 1) // 2 for v in key)
                    parts.putpixel((i * CW + x, y), key + (255,))
    return im, parts


if __name__ == "__main__":
    im, parts = render(frames())
    out = ROOT / "art/source/ladybug.png"
    im.save(out)
    parts.save(out.with_name("ladybug_parts.png"))
    print(out, im.size)
    if "--big" in sys.argv:
        bg = Image.new("RGBA", im.size, (110, 135, 80, 255))
        bg.alpha_composite(im)
        bg.resize((im.width * 6, im.height * 6), Image.NEAREST).save(sys.argv[sys.argv.index("--big") + 1])
