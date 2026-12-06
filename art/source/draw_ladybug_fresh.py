"""Draws the fresh ladybug's sheet, on the palette, at fine pixels.

    .venv/bin/python art/source/draw_ladybug_fresh.py [--big preview.png]

A fresh start from the mockup (`art/source/ladybug_cute_reference.webp`),
not from the first ladybug's drawing: its body ([BODY]) is the mockup
traced at its own resolution, 36 x 64, snapped to the palette and cleaned
by hand (`art/studies/ladybug_fresh/draw_fresh.py` made the first pass).
That's twice the jar's own pixels each way: the manifest's `density` is 2,
so the game draws each of its pixels half an art pixel (still crisp, just
finer than the jar's art). Its canvas ([CW] x [CH], 38 x 34 art pixels,
feet at (19, 34)) is wider than its body, for its wings, and a little
taller, for its legs to hang in flight.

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
`art/source/ladybug_fresh.png` and its parts sheet
(`ladybug_fresh_parts.png`, `art/pipeline/parts.py`). Rerun it, then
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
BODY = [
    "....KKKK....................KKKK....",
    "...KyGGOK..................KyGGOK...",
    "...KGGOOK..................KGGOOK...",
    "...KOOssK..................KOOssK...",
    "....KssKHk..................KssK....",
    ".....KKKHoK................khkKKK...",
    "........Kok...............KHhK......",
    "........KHoK.............KohK.......",
    ".........kHk.............KHK........",
    ".........KHHK..KKKKKKK..KohK........",
    "..........KHKKkooooooHKKKhK.........",
    "..........KKHooooHHHHHHHHhK.........",
    ".........KoOOoooooHHHHHHHHhK........",
    "........kOGGOooooooHHHHHHhhhK.......",
    ".......KOGGOoooooooHHHHHhhhhhK......",
    "......KoOGOooooooooHHHHHHhhhhhK.....",
    ".....KoOGOooooooooHHHHHHHHhhhhhK....",
    ".....KoOOoooooooooHHHHHHhHhhhkhk....",
    "....KooooooooooooHHHHHHHhhhhhkkhK...",
    "...KoooooooooooHHHHHHHHHhhhhhkkkhK..",
    "...KoooooooooHHhCCCCCHHhhhhhkkkkhK..",
    "...KoooooooohCCCFFFFFCCChhhhkkkkhK..",
    "..KooooooohCCfFFFFFFFFFFCChhkkkkkhK.",
    "..KoooooooCffffFFFFFFFFFFFCkkkkkkhK.",
    "..KooooohCffffffFFFFFFFFFFFCkkkkkkK.",
    "..KoooohCffffffffFFFFFFFFFFFCkkkkkK.",
    "..KooohCffffffffffFFFFFFFFFFFCkkkkK.",
    "..KHHohCfffffffffffFFFFFFFFFFCkkkkK.",
    "..KHHhCffffffffffffffffffffffCkkkK..",
    "..KHHhCffffffffffffffffffffffCkkkK..",
    "...KHhCffffffffffffffffffffffCkkkK..",
    "...KhhCffffffffffffffffffffffCkkK...",
    "...KhhhCfffffffffffffffffffffCkkK...",
    "....KhhoCfffffffffffffffffffCkkK....",
    "....KhhhCCfffffffffffffffffCkkkK....",
    ".....KhhhhCffffffffffffffCChkkK.....",
    ".....KKhhhhCCffffffffffCChhhkkrK....",
    ".....kHKKhhhhCCCCCCCCCChhhhhKsssK...",
    "....KooHHHKKhhhcccochhhhhhKKssssK...",
    "...KRRRRHHHKKKhhhhhhhhKKKkrssssssK..",
    "..KRRRRRRHHHrrKKKKKKKKsssrrssssrsK..",
    "..KRRRRRRSSHrrrrrrrKssssssssssrrrsK.",
    ".KRRRRRRhhhhSSrrrrkrssSSSkkkkssrrsK.",
    ".KRRRRSrhhhhhSSSSSkRSSSSkkkkksssshsK",
    ".KRRRRSshhhhhSSSSKkRSSSSkkkkkrsssksK",
    "KRhRRSSShhhhhSSSSKRSSSSSkkkkkssskkhK",
    "KRhhSSSShhhhSSSSSKRSSSSShkkkkssskkhK",
    "KShhSSSSSSSSSSSSKRSSSSSSSSssssshkkhK",
    "KShhSSSSSSSSSSSSKRSSSSSSSSSSssshkkhK",
    "KShrSSSSSSSSSSSSkRSSSSSSSSSssssrkkhK",
    "KShSSSSSSSSSSSSkRSSSSssSSSSssssrrsK.",
    ".KSSSSHhhhhSSSSkRSSSskkkrSssssrrrsK.",
    ".KSSSShhhhhhSSSkSSShkkkkkssssrrrsrK.",
    "..KSSShhhhhhSSSkSSSkkkkkkrrsrrrrsK..",
    "..KSSSShhhhSSSskSSSkkkkkkrsrrrrsK...",
    "...KSSShhhSSSssksssskkkkhsrrrrsK....",
    "....KssSSSSSSsskssssssrssrrrrrrK....",
    ".....KssssSssssksssssssrrrrrrKk.....",
    "......KKssssssskssssrrrrrrrkk.......",
    "........KKssssskrrrrrrrrrKK.........",
    "..........KKKKKKKKKKKKKKK...........",
    "....................................",
    "....................................",
    "....................................",]
SHELL_COLORS = "rsSRL"
# Where the antennae end and the hood begins: above this row, and outside
# the hood's top (left of column 13, right of 23).
ANTENNA_ROWS = 10
# The rows of an antenna that bend: the stalk's root, at this row, stays.
BEND_ROOT = 9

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
# Sleepy: a heavy lid across the middle, the glow still showing under it.
EYE_SLEEPY = [".......",
              ".......",
              ".......",
              ".......",
              "KKKKKKK",
              "KhhhhhK",
              "KhooFhK",
              ".KoooK.",
              "..KKK.."]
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
MOUTH = (["KKKKK", "KmmmK", ".KMK."], (16, 33))
MOUTH_HAPPY = (["KKKKK", "KmmmK", "KmMmK", ".KKK."], (16, 33))
MOUTH_CURIOUS = ([".KK.", "KmmK", ".KK."], (16, 33))
# A round open mouth (surprised); open wide for a drop of nectar (gulp);
# chewing, shut in a little "w" (munch); licking its lips (yum); a tiny
# sleeping mouth.
MOUTH_O = ([".KKK.", "KmmmK", "KmMmK", ".KKK."], (16, 33))
MOUTH_GULP = ([".KKK.", "KmmmK", "KmMmK", "KmmmK", ".KKK."], (16, 32))
MOUTH_MUNCH = (["K.K.K", ".K.K."], (16, 34))
MOUTH_YUM = (["KKKKK", "KmmmK", ".KMMK", "..KK."], (16, 33))
MOUTH_SLEEP = ([".KK."], (17, 34))
# Rosy cheeks under the eyes' outer sides; rosier, happy.
BLUSH = [(["bOOb", ".bb."], (9, 34)), (["bOOb", ".bb."], (23, 34))]
BLUSH_HAPPY = [(["bOOOb", "bOOOb", ".bbb."], (8, 33)), (["bOOOb", "bOOOb", ".bbb."], (23, 33))]
FACES = {
    "rest": dict(eyes=EYE, mouth=MOUTH, blush=BLUSH),
    "half": dict(eyes=EYE_HALF, mouth=MOUTH, blush=BLUSH),
    "shut": dict(eyes=EYE_SHUT, mouth=MOUTH, blush=BLUSH),
    "happy": dict(eyes=EYE_HAPPY, mouth=MOUTH_HAPPY, blush=BLUSH_HAPPY),
    # looking up a pixel
    "curious": dict(eyes=EYE, mouth=MOUTH_CURIOUS, blush=BLUSH, look=-1),
    "sleepy": dict(eyes=EYE_SLEEPY, mouth=MOUTH, blush=BLUSH),
    "sleeping": dict(eyes=EYE_SHUT, mouth=MOUTH_SLEEP, blush=BLUSH),
    # its right eye shut in a happy curve, grinning
    "wink": dict(eyes=EYE, mouth=MOUTH_HAPPY, blush=BLUSH_HAPPY, right=EYE_HAPPY),
    "surprised": dict(eyes=EYE_WIDE, mouth=MOUTH_O, blush=BLUSH, look=-1),
    "gulp": dict(eyes=EYE, mouth=MOUTH_GULP, blush=BLUSH, look=-1),
    "munch": dict(eyes=EYE_HAPPY, mouth=MOUTH_MUNCH, blush=BLUSH_HAPPY),
    "yum": dict(eyes=EYE_HAPPY, mouth=MOUTH_YUM, blush=BLUSH_HAPPY),
}

# A foot: a dark plum nub, lit at its upper left, its top hidden under the
# shell. Each foot's left column ([FEET]), the bottom on the ground row.
FOOT = [".KhhK.",
        ".KhhK.",
        "KHhhhK",
        "KhhhkK",
        ".KKKK."]
FEET = {"left": 8, "right": 20}
# The walk's eight frames: each foot planted for four, sliding back two
# pixels (an art pixel) a frame as the bug moves an art pixel on, so it
# stays put on the ground; then swinging forward for four, lifted (under
# the shell, which hides it). (dx, rows lifted) for the left foot; the
# right one is four frames on.
STEP = [(2, 0), (0, 0), (-2, 0), (-4, 0), (-4, 2), (-2, 3), (0, 3), (2, 2)]
# The antennae wobble as it walks, once a cycle.
WOBBLE = [1, 1, 0, -1, -1, -1, 0, 1]


def part_of(x, y, ch):
    """A body pixel's part (`parts.py`) and whether it's a mark."""
    if ch == "K":
        return "outline", False
    if y <= ANTENNA_ROWS and (x <= 12 or x >= 24):
        return ("small_dome" if y <= 4 else "flat"), False
    if ch in SHELL_COLORS or y > 38:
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
# The body's top-left sits at (OX, OY); its feet stay on the bottom row, in
# the middle. 76 x 68 fine pixels: 38 x 34 art pixels, feet at (19, 34).
CW, CH = 76, 68
OX, OY = 20, 4
GROUND = OY + H - 1


def seam_x(y):
    """The shell's seam on body row [y]: the dark pixel nearest a line
    from (19, 41) to (15, 59)."""
    want = 19 - (y - 41) * 4 / 18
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


def open_shell(cells, spread):
    """[cells] with the shell's halves swung apart about their hinge: each
    half moves out by up to [spread] pixels at its bottom; the dark body
    shows between them (`flat`)."""
    if not spread:
        return cells
    out, halves = {}, {}
    for (x, y), v in cells.items():
        if HINGE < y < 61 and v[1] == "dome":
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
    for (x, y), side in halves.items():
        out[(x + side * spread_at(spread, y), y)] = cells[(x, y)]
    # the halves' inner edges outlined again
    for (x, y), side in halves.items():
        nx = x + side * spread_at(spread, y)
        inner = out.get((nx - side, y))
        if inner and inner[1] == "flat" and out[(nx, y)][0] != "K":
            out[(nx, y)] = ("K", "outline", False)
    return out


# The wings' joints, behind the shell's shoulders (body pixels).
JOINTS = [(6.5, 44.5, -1), (29.5, 44.5, 1)]


def wing(g, joint, side, length, angle, open_=0):
    """A wing from behind the shoulder, outward (side -1 left, +1 right),
    [angle] degrees up from level, like a real ladybug's hind wing: a long,
    round-tipped membrane in smoky amber-tan (`C`), paler toward its root
    (`f`) and smokier at its tip (`c`), with a thick dark vein along its
    leading edge (the costa, `h`), a dark spot partway along it (`H`, where
    the wing folds) and two thin veins fanning from the root toward the tip
    (`H`); its trailing edge outlined softer (`H`). Drawn first, so the body
    covers its root."""
    jx, jy = joint
    jx += OX + side * open_ * 0.5
    jy += OY
    a = math.radians(angle)
    dx, dy = side * math.cos(a), -math.sin(a)
    cx, cy = jx + dx * length / 2, jy + dy * length / 2
    ra = length / 2 + 0.6
    rb = max(2.0, min(4.6, length * 0.21))

    def half_width(u):
        # narrow at the root, widest two-thirds out, round at the tip
        return rb * (0.55 + 0.45 * min(1.0, (u / ra + 1) / 1.35))

    def uv(x, y):
        px, py = x + 0.5 - cx, y + 0.5 - cy
        return px * dx + py * dy, -px * dy + py * dx

    inside = set()
    for y in range(CH):
        for x in range(CW):
            u, v = uv(x, y)
            if (u / ra) ** 2 + (v / half_width(u)) ** 2 <= 1:
                inside.add((x, y))
    lead = -side  # the leading edge is toward -side in v
    for x, y in inside:
        u, v = uv(x, y)
        w = half_width(u)
        edge = any((x + ox, y + oy) not in inside for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        on_lead = v * lead > 0
        t = (u / ra + 1) / 2  # 0 at the root, 1 at the tip
        if edge and on_lead:
            put(g, x, y, "h", "outline")  # the costa, thick and dark
        elif edge:
            put(g, x, y, "H", "outline")  # the trailing edge, softer
        elif on_lead and abs(v * lead - w * 0.62) < 0.6 and 0.42 < t < 0.56:
            put(g, x, y, "H", "wing", True)  # the fold spot on the costa
        elif t < 0.72 and abs(v - lead * w * (0.15 - 0.25 * t)) < 0.45:
            put(g, x, y, "H", "wing", True)  # a vein toward the tip
        elif 0.3 < t < 0.8 and abs(v + lead * w * (1.3 * (t - 0.3))) < 0.45:
            put(g, x, y, "H", "wing", True)  # a vein fanning back
        elif t > 0.78:
            put(g, x, y, "c", "wing")  # smoky at the tip
        elif t < 0.32 or (on_lead and t < 0.6):
            put(g, x, y, "f", "wing")  # paler toward the root
        else:
            put(g, x, y, "C", "wing")


def foot(g, left, bottom, extra=0):
    """A foot ([FOOT]) on the canvas with its bottom on row [bottom], and
    [extra] rows of leg above it, so it hangs."""
    rows = [FOOT[0]] * extra + FOOT
    top = bottom - len(rows) + 1
    for fy, row in enumerate(rows):
        for fx, ch in enumerate(row):
            if ch != ".":
                put(g, OX + left + fx, top + fy, ch, "flat", True)


def frame(*, face_name="rest", sway=(0, 0), step=None, sag=0, settle=0, stretch=0,
          wings=None, open_=0, feet=None, lean=(0, 0)):
    """One frame on the canvas: the wings, the feet, then the body over
    them. [sag] stretches the shell that many rows down under the head,
    [stretch] up (the head rising with it), [settle] moves the whole body
    down (up if negative; the feet stay put). [wings] is (length, angle),
    [open_] how far the shell's halves part. [feet]: None stands (with
    [step]); else per foot (dx, rows up off the ground, rows of leg).
    [lean] moves the head (right, down) over the shell, reaching for a
    bite; where it leaves the shell's top, the shell's shade shows ([neck])."""
    g = [[None] * CW for _ in range(CH)]
    if wings:
        for jx, jy, side in JOINTS:
            wing(g, (jx, jy + settle - stretch), side, *wings, open_=open_)
    for side, left in FEET.items():
        if feet is None:
            dx, up = (step or {}).get(side, (0, 0))
            foot(g, left + dx, GROUND - up)
        else:
            dx, up, extra = feet[side]
            foot(g, left + dx, GROUND - up, extra)
    cells = open_shell(face(antennae(body(), sway), face_name), open_)
    layers = [cells]
    if sag or stretch or lean != (0, 0):
        shell = {p: v for p, v in cells.items() if p[1] > 38}
        if lean != (0, 0):
            # the shell's corners rise beside the chin: leaning, they stay
            # with the shell, outline and all
            reds = {p for p, v in cells.items() if v[0] in "rsSRL" and p[1] > 30}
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
    return g


def neck(g, settle=0):
    """Where a leaning head moved off the shell's top it leaves a gap, under
    the chin: filled with the shell's shade (its outline at the row's ends),
    as if the shell's top had been there under the hood."""
    for y in range(OY + 32 + settle, min(CH, OY + 46 + settle)):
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


# The wing beat's six frames (length, angle): from up, the downstroke
# sweeps them out and down a step a frame, then the upstroke brings them
# back up a little folded.
BEAT = [(24, 55), (24, 38), (24, 20), (24, 0), (22, -20), (18, 22)]
# Taking off, on its feet: the wings slide out from behind the shoulders,
# then the shell's halves part as they rise, up to fly0's:
# (length, angle, parted).
LIFTOFF = [(12, -25, 0), (16, -8, 1), (20, 12, 1), (24, 35, 2)]
OPEN = 2  # the shell's halves in flight
# Its wings crouched to push off (up and back, ready to sweep down), and
# touching down (out a little below level, braking).
PUSH_OFF = (23, 45)
TOUCHDOWN = (23, -8)
# In flight the body rides two rows up, so its legs hang below it (off the
# bottom row, which only a foot on the ground or reaching for it touches):
# hanging,
# kicking (the front foot tucked up and forward, the back one hanging
# back), reaching (both stretched down and apart, the body a row higher).
UP = -2
HANG = {"left": (1, 1, 2), "right": (-1, 1, 2)}
KICK = {"left": (-2, 1, 2), "right": (3, 4, 0)}
REACH = {"left": (-2, 0, 3), "right": (2, 0, 3)}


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
        *[frame(wings=w, open_=OPEN, settle=UP, feet=HANG) for w in BEAT],
        *[frame(wings=w, open_=OPEN, settle=UP, feet=KICK) for w in BEAT],
        *[frame(wings=w, open_=OPEN, settle=UP - 1, feet=REACH) for w in BEAT],
        # flyHappy: the beat with its happy face (a happy flight)
        *[frame(wings=w, open_=OPEN, settle=UP, feet=HANG, face_name="happy") for w in BEAT],
        frame(face_name="happy"),
        # crouch: happy, settled onto its feet
        frame(face_name="happy", settle=2),
        # stretch: happy, a row taller, legs hanging (the top of a hop)
        frame(face_name="happy", stretch=1, sway=(-2, 2),
              feet={"left": (1, 0, 3), "right": (-1, 0, 3)}),
        # squash: landing a hop, happy, three rows down onto its feet, its
        # antennae carried on down
        frame(face_name="happy", settle=3, sway=(3, -3)),
        # curious: looking up, antennae perked out
        frame(face_name="curious", sway=(-2, 2)),
        frame(face_name="sleepy"),
        # sleeping: eyes shut, a tiny mouth, settled, antennae drooping;
        # then breathing out a row lower
        frame(face_name="sleeping", settle=1, sway=(1, -1)),
        frame(face_name="sleeping", settle=2, sway=(1, -1)),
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
    ]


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
    out = ROOT / "art/source/ladybug_fresh.png"
    im.save(out)
    parts.save(out.with_name("ladybug_fresh_parts.png"))
    print(out, im.size)
    if "--big" in sys.argv:
        bg = Image.new("RGBA", im.size, (110, 135, 80, 255))
        bg.alpha_composite(im)
        bg.resize((im.width * 6, im.height * 6), Image.NEAREST).save(sys.argv[sys.argv.index("--big") + 1])
