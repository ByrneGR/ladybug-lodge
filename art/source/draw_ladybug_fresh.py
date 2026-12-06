"""Draws the fresh ladybug's sheet, on the palette, at fine pixels.

    .venv/bin/python art/source/draw_ladybug_fresh.py [--big preview.png]

A fresh start from the mockup (`art/source/ladybug_cute_reference.webp`),
not from the first ladybug's drawing: its body ([BODY]) is the mockup
traced at its own resolution, 36 x 64, snapped to the palette and cleaned
by hand (`art/studies/ladybug_fresh/draw_fresh.py` made the first pass).
That's twice the jar's own pixels each way: the manifest's `density` is 2,
so the game draws it 18 x 32 art pixels, each of its pixels half an art
pixel (still crisp, just finer than the jar's art).

The body stays as traced; the poses move its parts: the features are
stamped over its face ([EYES], [MOUTH], [BLUSH], per face in [FACES]),
the antennae bend from their roots ([antennae]: a tip moves most), the
shell sags or the whole body settles onto its feet, and the feet ([FOOT],
drawn first, behind) step. It doesn't fly: frames in its manifest's
`poses` order: rest, breatheHalf, breathe, blinkHalf, blink, twitchHalf,
twitch, walk0-7, happy, crouch, curious, sleepy. Writes
`art/source/ladybug_fresh.png` and its parts sheet
(`ladybug_fresh_parts.png`, `art/pipeline/parts.py`). Rerun it, then
`art/pipeline/build_critters.py`, after changing it.
"""

import json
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
EYES = [(8, 24), (22, 24)]
EYE_BOX = (7, 9)
# An open smile; a wide grin (happy); a little "o" (curious).
MOUTH = (["KKKKK", "KmmmK", ".KMK."], (16, 33))
MOUTH_HAPPY = (["KKKKK", "KmmmK", "KmMmK", ".KKK."], (16, 33))
MOUTH_CURIOUS = ([".KK.", "KmmK", ".KK."], (16, 33))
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


def blank():
    return [[None] * W for _ in range(H)]


def put(g, x, y, ch, part, mark=False):
    if 0 <= x < W and 0 <= y < H:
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

    for ex, ey in EYES:
        stamp(f["eyes"], (ex, ey + look))
    stamp(*f["mouth"])
    for rows, at in f["blush"]:
        stamp(rows, at, mark=False)
    return out


def frame(*, face_name="rest", sway=(0, 0), step=None, sag=0, settle=0):
    """One frame: the feet, then the body over them; [sag] stretches the
    shell that many rows down under the head, [settle] lowers the whole
    body (the feet stay put)."""
    g = blank()
    for side, left in FEET.items():
        dx, up = (step or {}).get(side, (0, 0))
        for fy, row in enumerate(FOOT):
            for fx, ch in enumerate(row):
                if ch != ".":
                    put(g, left + fx + dx, H - len(FOOT) + fy - up, ch, "flat", True)
    cells = face(antennae(body(), sway), face_name)
    layers = [cells]
    if sag:
        shell = {p: v for p, v in cells.items() if v[1] == "dome" or (p[1] > 38)}
        head = {p: v for p, v in cells.items() if p not in shell}
        # the shell as it was, then moved down over it: stretched
        layers = [shell, {(x, y + sag): v for (x, y), v in shell.items()}, head]
    for layer in layers:
        for (x, y), v in layer.items():
            put(g, x, y + settle, *v)
    return g


def gait(i):
    return {"left": STEP[i], "right": STEP[(i + 4) % 8]}


def frames():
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
        *[frame(step=gait(i), sway=(WOBBLE[i], WOBBLE[i])) for i in range(8)],
        frame(face_name="happy"),
        # crouch: happy, settled onto its feet
        frame(face_name="happy", settle=2),
        # curious: looking up, antennae perked out
        frame(face_name="curious", sway=(-2, 2)),
        frame(face_name="sleepy"),
    ]


KEYS = {"dome": (255, 0, 0), "round_dome": (255, 128, 0), "small_dome": (255, 255, 0),
        "flat": (0, 255, 0), "wing": (0, 0, 255), "outline": (0, 0, 0)}


def rgba(ch):
    h = PAL[KEY[ch]].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def render(fs):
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
    im, parts = render(frames())
    out = ROOT / "art/source/ladybug_fresh.png"
    im.save(out)
    parts.save(out.with_name("ladybug_fresh_parts.png"))
    print(out, im.size)
    if "--big" in sys.argv:
        bg = Image.new("RGBA", im.size, (110, 135, 80, 255))
        bg.alpha_composite(im)
        bg.resize((im.width * 6, im.height * 6), Image.NEAREST).save(sys.argv[sys.argv.index("--big") + 1])
