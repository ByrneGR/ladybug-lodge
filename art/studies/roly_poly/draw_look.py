"""The grown Roly Poly standing still: his look.

    .venv/bin/python art/studies/roly_poly/draw_look.py

After `reference.webp`, at the ladybug's height (66 pixels), but made a shy
little kid: a big round head sunk into its shell with no neck, a short body,
and on a broad face small round eyes, low and wide apart, with worried brows
well clear of them and a tiny smile. (Built like the ladybug, or with big
glossy eyes, he reads older and bold; drawn with straight lines, boxy; with
the reference's peak on his hood, a little sharp.)

He's ovals ([oval]), one over the next: side plates, body, head, face, with
curved [SEAMS] between his front plates; his antennae and feet are drawn by
hand ([ANTENNA], [FOOT]). Each part is lit as its own round form from the
upper left ([glow]), in the five flat steps of [SLATE]. [SLATE], [IRIS] and
[SKIN]'s `f` are the new colors he needs; the rest is the palette's. [draw]
turns his face a little the way he faces; straight on is for the middle of a
turn round, and for peeking.

Writes `right.png`, `front.png` and `left.png` (him alone), `final.png` (the
ladybug and him, big, on the jar's own background, unlit) and `compare.png`
(the reference, the ladybug and him, on moss green and night blue).
"""

import json
import math
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
SLATE = ["#61578c", "#776ca4", "#8d84bb", "#a79fd0", "#dcd7ec"]
IRIS = {"D": "#34206e", "V": "#6350c4"}
SKIN = {"f": "#fddcb3", "rim": PAL["dirt5"]}
W, H = 40, 66
MID = (W - 1) / 2

# Each oval's middle and half its size, and how round they are (2 is an
# ellipse; more is fuller in the cheeks).
ROUND = 2.2
HEAD = (MID, 26), (16.8, 16.2)
FACE = (MID, 29.5), (12.8, 10.1)
BODY = (MID, 49.5), (13.8, 11.4)
# The plates round his side, the lowest first, each tucked under the next.
SIDES = {"u": ((9.8, 52.6), (7.8, 5.4)), "t": ((8.4, 46.8), (7.9, 5.2)), "s": ((9.2, 40), (7.9, 4.8))}
# Where his front plates meet: the row at his sides, and how far each curve
# sags by his middle.
SEAMS = [(47.4, 3), (54, 3)]

# His left antenna (the right is its mirror): K outline, 0 to 4 its shade,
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
EYE = ["..KKK..",
       ".KKKKK.",
       "KKwwKKK",
       "KKwwKKK",
       "KDKKKDK",
       "KVDDDwK",
       ".KVLVK.",
       "..KKK.."]
EYES = [(9, 26), (24, 26)]
BROW = [(11, 24), (12, 24), (13, 23), (14, 23)]
MOUTH = [(18, 34), (19, 35), (20, 35), (21, 34)]
BLUSH = ["BBbB", "BbBB"]
BLUSHES = [(11, 35), (25, 35)]
# How far his face moves over when he's turned, and what's on it: its near
# side and middle, and its far side, a little less, as it's turning away.
FACE_TURN, NEAR_TURN, FAR_TURN = 1, 2, 1


def rgb(hex_):
    return tuple(int(hex_[i:i + 2], 16) for i in (1, 3, 5))


def inside(oval_, x, y):
    (cx, cy), (rx, ry) = oval_
    return (abs(x - cx) / rx) ** ROUND + (abs(y - cy) / ry) ** ROUND <= 1


def oval(grid, oval_, fill):
    """Fills [oval_] with [fill] over the [grid], outlined."""
    for y in range(H):
        for x in range(W):
            if inside(oval_, x, y):
                grid[y][x] = fill
            elif any(inside(oval_, x + dx, y + dy) for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1))):
                grid[y][x] = "K"


def flip(oval_):
    (cx, cy), half = oval_
    return (W - 1 - cx, cy), half


def seam(i, x):
    """The row of the seam under front plate [i], at column [x]."""
    side, sag = SEAMS[i]
    d = min(1, abs(x - MID) / BODY[1][0])
    return round(side + sag * (1 - d ** 2.2))


def glow(oval_, x, y):
    """How lit a round form is at (x, y): 1 facing the light, 0 or less away."""
    (cx, cy), (rx, ry) = oval_
    nx, ny = (x - cx) / (rx + 1), (y - cy) / (ry + 1)
    nz = math.sqrt(max(0, 1 - nx * nx - ny * ny))
    return -0.46 * nx - 0.56 * ny + 0.69 * nz


def step(v, shine=True):
    return 4 if shine and v > 0.985 else 3 if v > 0.8 else 2 if v > 0.42 else 1 if v > 0.02 else 0


def shade(c, x, y):
    """The slate step of the shell pixel [c] at (x, y)."""
    if c == "h":
        # Its shine is a slanted streak, as the ladybug's is.
        along = x - 10.5
        if (along / 4.4) ** 2 + ((y - 14.5 + 0.75 * along) / 1.5) ** 2 <= 1:
            return 4
        return step(glow(HEAD, x, y), shine=False)
    if c in "123":
        i = "123".index(c)
        top = seam(i - 1, x) if i else 42
        low = seam(i, x) if i < 2 else 61
        t = (y - top) / max(1, low - top)
        return step(0.8 * glow(BODY, x, y) + (0.27, 0.12, -0.06)[i] - 0.22 * t, shine=i == 0)
    if c in "stu":
        far = x > MID
        side = flip(SIDES[c]) if far else SIDES[c]
        return step(glow(side, x, y) - {"s": 0.02, "t": 0.08, "u": 0.16}[c] - (0.2 if far else 0), shine=False)
    return 1 if y < 64 else 0  # a foot


def draw(way=0):
    """Him, turned a little: [way] 1 right, -1 left, 0 straight on."""
    grid = [["."] * W for _ in range(H)]
    for j, r in enumerate(FOOT):
        for x, c in enumerate(r + r[::-1]):
            if c != ".":
                grid[H - len(FOOT) + j][x] = c
    for name, side in SIDES.items():
        oval(grid, side, name)
        oval(grid, flip(side), name)
    oval(grid, BODY, "1")
    for y in range(H):
        for x in range(W):
            if grid[y][x] == "1":
                a, b = seam(0, x), seam(1, x)
                grid[y][x] = "K" if y in (a, b) else "1" if y < a else "2" if y < b else "3"
    oval(grid, HEAD, "h")
    (cx, cy), half = FACE
    oval(grid, ((cx + FACE_TURN * way, cy), half), "f")
    for y, (near, far) in enumerate(zip(ANTENNA, ANTENNA_FAR)):
        for x, c in enumerate(near + far[::-1]):
            if c != ".":
                grid[y][x] = c if c == "K" else "abcde"[int(c)]

    im = Image.new("RGBA", (W, H))

    def put(x, y, hex_):
        im.putpixel((x, y), rgb(hex_) + (255,))
    for y in range(H):
        for x in range(W):
            c = grid[y][x]
            if c == "K":
                put(x, y, PAL["chitin0"])
            elif c == "f":
                rim = any(grid[y + dy][x + dx] == "K" for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)))
                put(x, y, SKIN["rim" if rim else "f"])
            elif c in "abcde":
                put(x, y, SLATE["abcde".index(c)])
            elif c != ".":
                put(x, y, SLATE[shade(c, x, y)])

    def over(x):
        far = way != 0 and (x > MID) == (way > 0)
        return way * (FAR_TURN if far else NEAR_TURN)
    ink = {"K": PAL["chitin0"], "w": PAL["room105"], "L": SLATE[2], "B": PAL["blush0"], "b": PAL["coral1"], **IRIS}
    for art, places in ((BLUSH, BLUSHES), (EYE, EYES)):
        for ax, ay in places:
            for j, r in enumerate(art):
                for i, c in enumerate(r):
                    if c != ".":
                        put(ax + i + over(ax), ay + j, ink[c])
    for x, y in BROW:
        for bx in (x, W - 1 - x):
            put(bx + over(bx), y, PAL["chitin1"])
    for x, y in MOUTH:
        put(x + NEAR_TURN * way, y, PAL["chitin0"])
    return im


if __name__ == "__main__":
    looks = {name: draw(way) for name, way in (("right", 1), ("front", 0), ("left", -1))}
    for name, im in looks.items():
        im.save(HERE / f"{name}.png")
    bug = Image.open(ROOT / "art/source/ladybug.png").convert("RGBA").crop((18, 0, 58, 68))
    jar = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA")
    for im, x in ((bug, 147), (looks["left"], 207)):
        jar.alpha_composite(im, (x - 20, 481 - im.height))
    jar.crop((97, 402, 257, 492)).resize((1600, 900), 0).convert("RGB").save(HERE / "final.png")

    ref = Image.open(HERE / "reference.webp").convert("RGB").crop((100, 40, 1021, 1372)).resize((480, 694))
    sheet = Image.new("RGB", (480 + 190 * 6, 82 * 12), PAL["cream3"])
    sheet.paste(ref, (0, (82 * 12 - 694) // 2))
    for i, bg in enumerate([PAL["turf4"], PAL["room4"]]):
        row = Image.new("RGBA", (190, 82), bg)
        row.alpha_composite(bug, (4, 8))
        for j, im in enumerate(looks.values()):
            row.alpha_composite(im, (50 + j * 46, 10))
        sheet.paste(row.resize((190 * 6, 82 * 6), 0).convert("RGB"), (480, i * 82 * 6))
    sheet.save(HERE / "compare.png")
