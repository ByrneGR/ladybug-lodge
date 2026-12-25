"""Draws the grown Roly Poly's sheets: one frame per pose its manifest
(`assets/content/critters/roly_poly.json`) lists, side by side.

    .venv/bin/python art/source/draw_roly_poly.py [--big <file>]

After its mockup (`roly_poly_reference.webp`; the look was settled in
`art/studies/roly_poly/`), nearly the ladybug's height and made a shy little
kid: a round head the ladybug's size sunk into its shell with no neck, a
stack of plates, and on a broad face small round eyes, low and wide apart, under worried brows, with
a tiny smile.

It's ovals ([oval]), one over the next: side plates, body, head, face, with
curved seams ([SEAMS]) between its front plates; its antennae and feet are
drawn by hand ([ANTENNA], [FOOT]). Each part is lit as its own round form
from the upper left ([glow]) in the five flat steps of the palette's slate.
[figure] poses it: it has no arms, so it acts with its face, its head, its
antennae, its feet and its shell, which puffs out when it's glad and comes
up over its face when it's shy or counting. Rolled up ([rolled]) it's a
ball, turning as it rolls ([ball]).

It's drawn both ways, not mirrored, so the light stays on the sun's side:
`roly_poly.png` facing right and `roly_poly_left.png` facing left, each with
its parts sheet (`art/pipeline/parts.py`). `draw_ladybug_closeup.py` poses
it for its card ([closeup]). `--big` also writes the frames enlarged.
"""

import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
# Every color it's drawn in: 0 to 4 its shell, dark to light.
KEY = {"K": "chitin0", "k": "chitin1", "0": "slate0", "1": "slate1", "2": "slate2", "3": "slate3", "4": "slate4",
       "f": "peach0", "r": "dirt5", "w": "room105", "D": "iris0", "V": "iris1", "B": "blush0", "b": "coral1", "m": "coral0"}

# The drawing, standing still, is W by H; it's placed OX, OY into its
# canvas, so there's room for it to stretch, sway and step.
W, H = 40, 66
CW, CH = 76, 70
OX, OY = (CW - W) // 2, CH - H
MID = (W - 1) / 2

# Each oval's middle and half its size, and how round they are (2 is an
# ellipse; more is fuller in the cheeks).
ROUND = 2.2
# Its head is the ladybug's size (34 by 26 with its outline).
HEAD = (MID, 24.5), (15.5, 12.4)
FACE = (MID, 27.2), (11.8, 8.6)
BODY = (MID, 47.5), (13.8, 13.4)
# The plates round its side, the lowest first, each tucked under the next.
SIDES = {"u": ((9.8, 52.6), (7.8, 5.4)), "t": ((8.4, 46.8), (7.9, 5.2)), "s": ((9.2, 40), (7.9, 4.8))}
# Where its front plates meet: the row at its sides, and how far each curve
# sags by its middle.
SEAMS = [(42.5, 3), (48.5, 3), (54.5, 3)]
# Its collar up over its face: its top plate, drawn over its head.
COLLAR = (MID, 43), (15.4, 13.2)

# Its left antenna (the right is its mirror): K outline, 0 to 4 its shade,
# from the light side; [ANTENNA_FAR] is the mirrored one's, on the far side.
ANTENNA = [
    "..........KKKKK.....",
    "........KK44333KK...",
    "......KK444333333K..",
    ".....K444433333322K.",
    "....K4433333KK3222K.",
    "....K33332KK..K222K.",
    "....K2222K.....K22K.",
    ".....KKKK......K21K.",
    "...............K11K.",
    "..............KK11KK",
    "................11..",
]
ANTENNA_FAR = [
    "..........KKKKK.....",
    "........KK33344KK...",
    "......KK222333344K..",
    ".....K222223333334K.",
    "....K1222222KK3333K.",
    "....K11222KK..K333K.",
    "....K1111K.....K32K.",
    ".....KKKK......K22K.",
    "...............K11K.",
    "..............KK11KK",
    "................11..",
]
FOOT = [
    "...........KKKKKK...",
    "...........KggggK...",
    "..........KggggggK..",
    ".........KgggggggK..",
    "..........KKKKKKK...",
]
# How the feet step, as the ladybug's do: each planted for four frames, sliding
# back two pixels a frame as it moves on, then swung forward for four, lifted.
STEP = [(2, 0), (0, 0), (-2, 0), (-4, 0), (-4, 1), (-2, 2), (0, 2), (2, 1)]
WOBBLE = [1, 1, 0, -1, -1, -1, 0, 1]

# How far down its antennae sit, to meet its head.
ANTENNA_DROP = 2

# --- Its face. Eyes are 7 wide and hang from their top row, 24.
EYES = [(10, 24), (23, 24)]
EYE = ["..KKK..",
       ".KKKKK.",
       "KKwwKKK",
       "KKwwKKK",
       "KDKKKDK",
       "KVDDDwK",
       ".KV2VK.",
       "..KKK.."]
NONE = "......."
EYE_NARROW = [NONE, "..KKK..", ".KwwKK.", "KKwwKKK", "KDKKKDK", "KVDDDwK", ".KV2VK.", "..KKK.."]
EYE_HALF = [NONE, NONE, NONE, ".KKKKK.", "KKwwKDK", "KVDDDwK", ".KV2VK.", "..KKK.."]
EYE_LOW = [NONE, NONE, NONE, NONE, ".KKKKK.", "KDDDDDK", ".KVVVK.", "..KKK.."]
EYE_SHUT = [NONE, NONE, NONE, NONE, NONE, "K.....K", ".KKKKK."]
EYE_FLAT = [NONE, NONE, NONE, NONE, "KKKKKKK"]
EYE_HAPPY = [NONE, NONE, NONE, "..KKK..", ".K...K.", "K.....K"]
EYE_TIGHT = [NONE, NONE, "KK.....", "..KK...", "....KK.", "..KK...", "KK....."]
EYE_TIGHT_R = [row[::-1] for row in EYE_TIGHT]
# Looking up: its shine and its glow a row higher.
EYE_UP = ["..KKK..",
          ".KwwKK.",
          "KKwwKKK",
          "KDKKKDK",
          "KVDDDwK",
          "KVV2VVK",
          ".KV2VK.",
          "..KKK.."]
# Startled: a row taller, its pupils small in the wide of them.
EYE_WIDE = ["..KKK..",
            ".KKKKK.",
            "KKwwKKK",
            "KKwwKKK",
            "KKKKKKK",
            "KDKKKDK",
            "KVDDDwK",
            ".KV2VK.",
            "..KKK.."]
# Its left brow, worried: up toward its middle (the right is its mirror).
BROW = [(12, 22), (13, 22), (14, 21), (15, 21)]
# Rosy cheeks, under its eyes either side of its mouth.
BLUSH = (["BBbB", "BbBB"], [(12, 32), (24, 32)])
BLUSH_GLAD = (["BBBBB", "BbBbB", ".BBB."], [(11, 31), (24, 31)])
SMILE = (["K..K", ".KK."], (18, 32))
MOUTH_GLAD = (["KKKK", "KmmK", ".KK."], (18, 32))
MOUTH_O = ([".KK.", "KmmK", ".KK."], (18, 32))
MOUTH_WIDE = ([".KKKK.", "KkmmkK", "KmmmmK", ".KKKK."], (17, 32))
MOUTH_MUNCH = (["K.K.K", ".K.K."], (18, 33))
MOUTH_YUM = (["K...K", ".KKK.", "..mm."], (17, 32))
MOUTH_WOBBLY = ([".K..K", "K.KK."], (17, 33))
FACES = {
    "rest": {},
    "half": {"eyes": EYE_HALF},
    "shut": {"eyes": EYE_SHUT},
    "happy": {"eyes": EYE_HAPPY, "mouth": MOUTH_GLAD, "blush": BLUSH_GLAD, "brow": -1},
    "curious": {"eyes": EYE_UP, "mouth": MOUTH_O, "brow": -1},
    "wink": {"far": EYE_HAPPY, "mouth": MOUTH_GLAD, "blush": BLUSH_GLAD},
    "surprised": {"eyes": EYE_WIDE, "up": 1, "mouth": MOUTH_O, "brow": -1},
    "gulp": {"eyes": EYE_UP, "mouth": MOUTH_WIDE, "brow": -1},
    "munch": {"eyes": EYE_HAPPY, "mouth": MOUTH_MUNCH, "blush": BLUSH_GLAD},
    "yum": {"eyes": EYE_HAPPY, "mouth": MOUTH_YUM, "blush": BLUSH_GLAD},
    "brace": {"eyes": EYE_TIGHT, "far": EYE_TIGHT_R, "mouth": MOUTH_WOBBLY},
    "giggle": {"eyes": EYE_TIGHT, "far": EYE_TIGHT_R, "mouth": MOUTH_GLAD, "blush": BLUSH_GLAD, "brow": -1},
    "hide": {"eyes": EYE_UP, "mouth": MOUTH_WOBBLY},
    "peek": {"eyes": EYE_WIDE, "up": 1, "mouth": MOUTH_O, "brow": -1},
    # its card's lid, open to shut to beaming (`draw_ladybug_closeup.py`)
    **{f"lid{i}": {"eyes": e} for i, e in enumerate([EYE, EYE_NARROW, EYE_HALF, EYE_LOW, EYE_SHUT])},
    "lid5": {"eyes": EYE_FLAT, "mouth": MOUTH_GLAD, "blush": BLUSH_GLAD, "brow": -1},
    "lid6": {"eyes": EYE_HAPPY, "mouth": MOUTH_GLAD, "blush": BLUSH_GLAD, "brow": -1},
}
# How far its face moves over when it's turned, and what's on it: its near
# side and middle, and its far side, a little less, as it's turning away.
FACE_TURN, NEAR_TURN, FAR_TURN = 1, 2, 1


# --- Its shapes, on a grid of its canvas, in the drawing's coordinates: each
# cell its key, its part and whether it's a mark.
class Grid:
    def __init__(self):
        self.cells = {}

    def put(self, x, y, ch, part, mark=False):
        if 0 <= x + OX < CW and 0 <= y + OY < CH:
            self.cells[(x, y)] = (ch, part, mark)

    def oval(self, shape, part, shade, round=None):
        """Fills [shape], outlined, each pixel's step from [shade]; [round]
        as [ROUND], if it's not that."""
        def inside(shape, x, y, r=round or ROUND):
            return within(shape, x, y, r)
        (cx, cy), (rx, ry) = shape
        rows = range(math.floor(cy - ry) - 1, math.ceil(cy + ry) + 2)
        for y in rows:
            for x in range(math.floor(cx - rx) - 1, math.ceil(cx + rx) + 2):
                if inside(shape, x, y):
                    ch = shade(x, y)
                    self.put(x, y, ch, "outline" if ch == "K" else part)
                elif any(inside(shape, x + dx, y + dy) for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1))):
                    self.put(x, y, "K", "outline")


def within(shape, x, y, round):
    (cx, cy), (rx, ry) = shape
    return (abs(x - cx) / rx) ** round + (abs(y - cy) / ry) ** round <= 1


def inside(shape, x, y):
    return within(shape, x, y, ROUND)


def moved(shape, dx=0, dy=0, grow=0, tall=0):
    (cx, cy), (rx, ry) = shape
    return (cx + dx, cy + dy), (rx + grow, ry + tall)


def flip(shape):
    (cx, cy), half = shape
    return (W - 1 - cx, cy), half


def glow(shape, x, y):
    """How lit a round form is at (x, y): 1 facing the light, 0 or less away."""
    (cx, cy), (rx, ry) = shape
    nx, ny = (x - cx) / (rx + 1), (y - cy) / (ry + 1)
    nz = math.sqrt(max(0, 1 - nx * nx - ny * ny))
    return -0.46 * nx - 0.56 * ny + 0.69 * nz


def step(v, shine=True):
    return str(4 if shine and v > 0.985 else 3 if v > 0.8 else 2 if v > 0.42 else 1 if v > 0.02 else 0)


def plate(shape, i, top, low):
    """The shade of front plate [i], between rows [top] and [low] (by
    column): lit as the body is, and falling off under the one above."""
    def shade(x, y):
        t = (y - top(x)) / max(1, low(x) - top(x))
        return step(0.8 * glow(shape, x, y) + (0.27, 0.15, 0.03, -0.08)[i] - 0.22 * t, shine=i == 0)
    return shade


def draw_body(g, body):
    (cx, cy), (rx, ry) = body
    k = ry / BODY[1][1]

    def seam(i):
        side, sag = SEAMS[i]

        def row(x):
            d = min(1, abs(x - cx) / rx)
            return round(cy + (side + sag * (1 - d ** 2.2) - BODY[0][1]) * k)
        return row
    rows = [lambda x: cy - 7.5, *(seam(i) for i in range(len(SEAMS))), lambda x: cy + ry]
    plates = [plate(body, i, rows[i], rows[i + 1]) for i in range(len(SEAMS) + 1)]

    def shade(x, y):
        at = [row(x) for row in rows[1:-1]]
        if y in at:
            return "K"
        return plates[sum(y > r for r in at)](x, y)
    g.oval(body, "dome", shade)


def draw_sides(g, dx, dy, puff):
    for name, side in SIDES.items():
        for far in (False, True):
            shape = moved(flip(side) if far else side, dx + (puff if far else -puff), dy)
            dim = {"s": 0.02, "t": 0.08, "u": 0.16}[name] + (0.2 if far else 0)
            g.oval(shape, "dome", lambda x, y: step(glow(shape, x, y) - dim, shine=False))


def draw_head(g, way, face, sway, tip):
    """Its head, its face [way] over, its antennae's tops [sway] columns
    over and their tips [tip] rows lower (left, right)."""
    def hood(x, y):
        # its shine is a slanted streak, as the ladybug's is
        along = x - 11
        if (along / 4) ** 2 + ((y - 16.2 + 0.7 * along) / 1.4) ** 2 <= 1:
            return "4"
        return step(glow(HEAD, x, y), shine=False)
    g.oval(HEAD, "round_dome", hood)
    shape = moved(FACE, FACE_TURN * way)
    edge = ((-1, 0), (1, 0), (0, -1), (0, 1))
    g.oval(shape, "round_dome", lambda x, y: "f" if all(inside(shape, x + dx, y + dy) for dx, dy in edge) else "r")
    for i, art in enumerate((ANTENNA, [r[::-1] for r in ANTENNA_FAR])):
        if abs(tip[i]) >= 0.5:
            bent(g, i, sway[i], tip[i])
            continue
        for y, row in enumerate(art):
            dx = round(sway[i] * max(0, 9 - y) / 9)
            for x, ch in enumerate(row):
                if ch != ".":
                    g.put(x + 20 * i + dx, y + ANTENNA_DROP, ch, "outline" if ch == "K" else "small_dome")
    features(g, way, face)


# An antenna's curve, the left one's: root, two pulls and its tip; and half
# its thickness at its root and at its tip.
ANTENNA_CURVE = [(16.5, 11), (17.6, 0.5), (11.5, 0.8), (6.8, 4.6)]
ANTENNA_THICK = 1.15, 2.3


def bent(g, i, sway, tip):
    """Antenna [i] (0 left, 1 right) with its tip [tip] rows lower and its
    top [sway] columns over: a tapering curve, lit from the upper left."""
    (x0, y0), (x1, y1), (x2, y2), (x3, y3) = ANTENNA_CURVE
    side = 1 if i == 0 else -1
    sway *= side
    drop, root = ANTENNA_DROP, 11 + ANTENNA_DROP
    ends = [(x0, y0 + drop), (x1 + sway * 0.8, y1 + drop), (x2 + sway, y2 + drop + tip * 0.45),
            (x3 + sway + abs(tip) * 0.25, y3 + drop + tip)]
    path = []
    for n in range(41):
        t = n / 40
        w = (1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3
        x, y = (sum(a * p[k] for a, p in zip(w, ends)) for k in (0, 1))
        path.append((x if i == 0 else W - 1 - x, y, ANTENNA_THICK[0] + (ANTENNA_THICK[1] - ANTENNA_THICK[0]) * min(1, t * 1.6), t))
    fill = {}
    for y in range(-OY, root):
        for x in range(W):
            d, px, py, t = min((math.hypot(x - a, y - b) - r, a, b, t) for a, b, r, t in path)
            if d <= 0:
                fill[(x, y)] = -0.3 * (x - px) - 0.45 * (y - py) + (0.25 if i == 0 else -0.1) + min(0, t - 0.4) * 2.4
    for (x, y), v in fill.items():
        for p in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if p not in fill and p[1] < root:
                g.put(*p, "K", "outline")
    for (x, y), v in fill.items():
        g.put(x, y, "4" if v > 0.95 else "3" if v > 0.05 else "2" if v > -0.6 else "1", "small_dome")


def features(g, way, face):
    f = FACES[face]

    def over(x):
        far = way != 0 and (x > MID) == (way > 0)
        return way * (FAR_TURN if far else NEAR_TURN)

    def stamp(rows, x, y, by, mark=True):
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch != ".":
                    g.put(x + i + by, y + j, ch, "round_dome", mark)
    rows, places = f.get("blush", BLUSH)
    for x, y in places:
        stamp(rows, x, y, over(x), mark=False)
    for i, (x, y) in enumerate(EYES):
        eyes = f.get("eyes", EYE)
        if "far" in f and (i == 1 if face != "wink" else i == (0 if way < 0 else 1)):
            eyes = f["far"]
        stamp(eyes, x, y - f.get("up", 0), over(x))
    for x, y in BROW:
        for bx in (x, W - 1 - x):
            g.put(bx + over(bx), y + f.get("brow", 0), "k", "round_dome", True)
    rows, (x, y) = f.get("mouth", SMILE)
    stamp(rows, x, y, NEAR_TURN * way)


def draw_foot(g, side, dx=0, up=0, squash=0):
    for j, row in enumerate(FOOT):
        for x, ch in enumerate(row if side == "left" else row[::-1]):
            if ch != ".":
                shade = "K" if ch == "K" else "1" if j < 3 else "0"
                g.put(x + dx + (0 if side == "left" else 20), H - len(FOOT) + j - up, shade,
                      "outline" if ch == "K" else "flat")


def figure(way=1, face="rest", sway=(0, 0), tip=(0, 0), feet=None, kick=None, lean=(0, 0), sag=0,
           settle=0, puff=0, grow=0, tall=0, collar=None):
    """Its cells in one pose, facing [way] (1 right, -1 left, 0 straight
    on). What's sideways is given as it faces right, and turned over for it
    facing left.

    [face] of [FACES]; [sway] and [tip] its antennae (left, right): their
    tops columns over, their tips rows lower; [lean] its head (columns,
    rows) over its shell; [settle] all but its feet that many rows lower,
    [sag] its shell alone; [puff] its side plates out; [grow] and [tall] its
    body wider and taller, for its card. [feet], per foot, (columns, rows up)
    under it; [kick] the front one's, over it. [collar]: its top plate pulled
    up over its face, that many rows from where it hides its eyes."""
    turn = -1 if way < 0 else 1
    if turn < 0:
        sway, tip = (-sway[1], -sway[0]), (tip[1], tip[0])
    g = Grid()
    front = "right" if turn > 0 else "left"
    back = "left" if turn > 0 else "right"
    steps = feet or {}
    order = sorted(("back", "front"), key=lambda s: steps.get(s, (0, 0))[1])
    for s in order:
        if s == "front" and kick:
            continue
        dx, up = steps.get(s, (0, 0))
        draw_foot(g, front if s == "front" else back, dx * turn, up)
    low = settle + sag
    draw_sides(g, 0, low, puff)
    draw_body(g, moved(BODY, 0, low - tall / 2, grow, tall / 2))
    head = Grid()
    draw_head(head, way, face, sway, tip)
    for (x, y), v in head.cells.items():
        g.put(x + lean[0] * turn, y + lean[1] + settle, *v)
    if collar is not None:
        shape = moved(COLLAR, 0, collar)
        (cx, cy), (rx, ry) = shape
        # only its top half: its front plates carry on below it
        top = Grid()
        top.oval(shape, "dome", plate(shape, 0, lambda x: cy - ry, lambda x: cy + ry))
        rim = round(SEAMS[0][0] + low)
        for (x, y), v in top.cells.items():
            if y < rim:
                g.put(x, y, *v)
    if kick:
        draw_foot(g, front, kick[0] * turn, kick[1])
    return g.cells


def gait(i):
    return {"front": STEP[i], "back": STEP[(i + 4) % 8]}


def frames(way):
    """Every frame facing [way], in the manifest's `poses` order."""
    def fig(**k):
        return figure(**{"way": way, **k})
    return [
        fig(),
        # breathe: its shell sags under its head, then all of it settles
        fig(sag=1),
        fig(settle=1, tip=(1, 1)),
        fig(face="half"),
        fig(face="shut"),
        # twitch: its front antenna's tip flicks up
        fig(tip=(0, -1)),
        fig(tip=(0, -3), sway=(0, 1)),
        # front, the middle of a turn: half a blink, antennae swung
        fig(way=0, face="half", tip=(1, 1)),
        *[fig(feet=gait(i), sway=(WOBBLE[i], WOBBLE[i])) for i in range(8)],
        # happy: beaming, its side plates puffed out and its antennae up
        fig(face="happy", puff=1, tip=(-2, -2)),
        fig(face="happy", settle=2, puff=1, tip=(1, 1)),
        # stretch: the top of a hop, drawn up tall, antennae trailing
        fig(face="happy", lean=(0, -1), tip=(2, 2), feet={"front": (1, 0), "back": (-1, 0)}, settle=-1),
        # squash: landing, down onto its feet, its shell bulged out
        fig(face="happy", settle=3, puff=2, tip=(-2, -2)),
        fig(face="curious", tip=(-2, -2), sway=(-1, 1)),
        fig(face="wink", tip=(0, -2)),
        # surprised: its antennae shot up, its head ducked into its shell
        fig(face="surprised", lean=(0, 1), sway=(-2, 2), tip=(-4, -4), puff=1),
        # eating: mouth wide for it, chewing, then a lick
        fig(face="gulp", tip=(-2, -2)),
        fig(face="munch"),
        fig(face="munch", settle=1, tip=(1, 1)),
        fig(face="yum", tip=(-1, -1)),
        # biting: its head out over its shell, mouth wide (reach); pushed in
        # further, shut on it (chomp); pulling the bite away (tug)
        fig(face="gulp", lean=(3, -1), sway=(-1, -1), tip=(-1, -2)),
        fig(face="munch", lean=(4, 0), sway=(-1, -1)),
        fig(face="munch", lean=(-1, 1), sway=(1, 1), tip=(1, 1)),
        # a ball kick: leaning back, its front foot drawn back under it;
        # swung out in front, eyes shut tight; carried on up, beaming
        fig(face="half", lean=(-2, 0), sway=(1, 1), feet={"front": (-5, 2)}),
        fig(face="brace", lean=(1, 1), sway=(-2, -2), kick=(9, 2)),
        fig(face="happy", lean=(-1, 0), sway=(-1, -1), tip=(-1, -1), kick=(10, 6)),
        # hide and seek: sunk down in its shell to its eyes, peeking out over
        # it, giggling, and counting with it right up over its face
        fig(face="hide", settle=3, tip=(3, 3), collar=4),
        fig(face="peek", settle=2, lean=(3, 0), sway=(-1, -1), tip=(-2, -3), collar=4),
        fig(face="giggle", settle=3, puff=1, tip=(1, 1)),
        fig(face="giggle", settle=2, puff=2, tip=(-1, -1)),
        fig(face="shut", settle=2, tip=(2, 2), collar=-1),
        fig(face="shut", settle=3, tip=(3, 3), collar=0),
        lying(),
        # rolling up: its shell pulled right up over its face, drawn into an
        # oval, then a ball, turning as it rolls
        fig(face="shut", settle=4, tip=(4, 4), collar=-3),
        curling(way),
        *[ball(1 if way >= 0 else -1, i) for i in range(ROLLS)],
    ]


# Lying in bed on its back (`CritterPose.lying`), seen from above its head:
# its plates foreshortened into a low mound, [LYING_ROWS] from its chin (the
# game draws its head over it, and the covers over that).
CHIN = 36
LYING_ROWS = 12
LYING_HALF = 16.5


def lying():
    g = Grid()
    middle, cy, ry = MID + 1, CHIN + 3.0, LYING_ROWS - 3.0

    def within(x, y):
        dx, dy = (x - middle) / LYING_HALF, (y - cy) / ry
        return CHIN <= y < CHIN + LYING_ROWS and dx * dx + (dy * dy if dy > 0 else 0) <= 1
    for y in range(CHIN, CHIN + LYING_ROWS):
        for x in range(W):
            if not within(x, y):
                continue
            across = (x - middle) / LYING_HALF
            # its plates curve across it
            seam = (y - CHIN - round(1.6 * (1 - across * across))) % 4 == 2
            if any(not within(x + a, y + b) for a, b in ((1, 0), (-1, 0), (0, 1))) or seam:
                g.put(x, y, "K", "outline")
            else:
                g.put(x, y, step(glow(((middle, cy), (LYING_HALF, ry)), x, y) + 0.08, shine=False), "dome")
    return g.cells


# --- Rolled up. Its ball, sitting on the ground, and the oval it's drawn up
# into on the way ([curling]); [ROLLS] frames to a turn.
BALL = (MID, 48.5), (16.4, 16.4)
TUCK = (MID, 46.5), (15.4, 18.4)
ROLLS = 16
# Its plates run out from a hub a little off its middle, each curving as it
# goes: its hood is the wide one ([HOOD] degrees), the rest [PLATE] each.
HUB = 3.5
HOOD, PLATE = 110, 50
SPIRAL = 1.1


def rolled(shape, turn):
    """Its shell curled into [shape], turned [turn] degrees clockwise from
    its hood on top: lit where it is, whichever way it's turned."""
    (cx, cy), (rx, ry) = shape
    r = BALL[1][0]
    top = math.radians(turn - 90)
    hx, hy = -HUB * math.cos(top), -HUB * math.sin(top)

    def plate(x, y):
        # as on the round ball, however the shape's stretched
        dx, dy = (x - cx) * r / rx - hx, (y - cy) * r / ry - hy
        d = math.hypot(dx, dy)
        a = (math.degrees(math.atan2(dy, dx) - top) + SPIRAL * d + 180) % 360 - 180
        if abs(a) <= HOOD / 2:
            return 0, 0.5
        along = (a - HOOD / 2 if a > 0 else a + 360 - HOOD / 2) / PLATE
        return 1 + int(along), along % 1

    def shade(x, y):
        i, t = plate(x, y)
        if math.hypot((x - cx) * r / rx - hx, (y - cy) * r / ry - hy) < 1.6:
            return "K"
        if any(plate(x + a, y + b)[0] != i for a, b in ((1, 0), (0, 1))):
            return "K"
        v = glow(shape, x, y)
        return step(v + 0.06 if i == 0 else 0.86 * v + 0.12 - 0.26 * t, shine=i == 0)
    g = Grid()
    g.oval(shape, "dome", shade, round=2 if rx == ry else 2.1)
    return g


def ball(way, i):
    """Frame [i] of its roll, going [way]: it turns the way it goes."""
    return rolled(BALL, way * i * 360 / ROLLS).cells


def curling(way):
    """Halfway into its ball: drawn up tall over its feet, its plates closing
    round it."""
    g = Grid()
    for side in ("left", "right"):
        draw_foot(g, side)
    g.cells.update(rolled(TUCK, 0).cells)
    return g.cells


# --- Its card's close-up (`draw_ladybug_closeup.py`): a pose by curves.
def closeup(p):
    """Its cells posed by [p] (`draw_ladybug_closeup.py`'s `pose`), facing
    right, on its canvas."""
    up, low = round(p["top"]), round(p["low"])
    glad = min(1, p["arms"])
    tips = tuple(-2 * glad * (1 if p["arms"] <= 1 else 2 - p["arms"]) + round(p["splay"]) * 0.6 - f
                 for f in (0, abs(p["flick"])))
    hang = round(p["hang"])  # its feet tuck up under it in the air
    out = max(0, p["splay"])  # its antennae never swing in till they touch
    cells = figure(face=f"lid{round(p['lid'])}", lean=(0, -up), sag=-low, grow=p["wide"] * 0.6,
                   tall=max(0, up - low), puff=round(max(p["wide"] * 0.7, glad)),
                   sway=(p["lean"] - out, p["lean"] + out), tip=tips,
                   feet={"front": (hang, hang), "back": (-hang, hang)})
    return {(x + OX, y + OY): v[0] for (x, y), v in cells.items()}


KEYS = {"dome": (255, 0, 0), "round_dome": (255, 128, 0), "small_dome": (255, 255, 0),
        "flat": (0, 255, 0), "outline": (0, 0, 0)}


def rgba(ch):
    h = PAL[KEY[ch]].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def render(fs):
    """[fs] side by side, and their parts sheet."""
    im = Image.new("RGBA", (CW * len(fs), CH), (0, 0, 0, 0))
    parts = im.copy()
    for i, cells in enumerate(fs):
        for (x, y), (ch, part, mark) in cells.items():
            at = (i * CW + x + OX, y + OY)
            im.putpixel(at, rgba(ch))
            key = KEYS[part]
            if mark:
                key = tuple((v + 1) // 2 for v in key)
            parts.putpixel(at, key + (255,))
    return im, parts


if __name__ == "__main__":
    for way, name in ((1, "roly_poly"), (-1, "roly_poly_left")):
        im, parts = render(frames(way))
        im.save(ROOT / f"art/source/{name}.png")
        parts.save(ROOT / f"art/source/{name}_parts.png")
        print(name, im.width // CW, "frames", im.size)
        if "--big" in sys.argv and way > 0:
            per, count = 8, im.width // CW
            big = Image.new("RGBA", (CW * per, CH * math.ceil(count / per)), (150, 180, 70, 255))
            for i in range(count):
                big.alpha_composite(im.crop((i * CW, 0, (i + 1) * CW, CH)), (i % per * CW, i // per * CH))
            big.resize((big.width * 3, big.height * 3), Image.NEAREST).save(sys.argv[sys.argv.index("--big") + 1])
