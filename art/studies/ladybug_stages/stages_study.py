"""Ladybug growing up: rough egg, baby (larva), adolescent and mature, to
settle each form's canvas before drawing it properly.

    .venv/bin/python art/studies/ladybug_stages/stages_study.py [out_dir]

The mature form is today's sprite (`art/source/ladybug.png`, rest frame).
The adolescent is today's drawing with no spots and a smaller shell (one
column in each side, a row shorter), drawn by `draw_ladybug.py` with its
shell patched. The egg and the baby are drawn here from shapes on the
palette: the egg a cream oval with shell-red dots (13 x 16), the baby a smaller head
(the size study's small one) on a larva's body trailing behind it, in the
chitin plum-browns (real ladybug larvae are near black) with shell-orange
spots and three pairs of little legs. Writes a lineup at 8x and the jar
with each form beside the grown mushroom.
"""

import importlib.util
import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).parent
OUT.mkdir(parents=True, exist_ok=True)
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}


def rgb(name):
    h = PAL[name].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


spec = importlib.util.spec_from_file_location("draw_ladybug", ROOT / "art/source/draw_ladybug.py")
dl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dl)
KEY = dl.KEY
LIGHT = (-0.55, -0.65, 0.52)


def shade(nx, ny, ramp):
    nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
    d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
    i = int(round((d + 0.15) / 1.15 * (len(ramp) - 1)))
    return ramp[max(0, min(len(ramp) - 1, i))]


def to_image(g):
    h, w = len(g), len(g[0])
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y in range(h):
        for x in range(w):
            if g[y][x]:
                im.putpixel((x, y), rgb(KEY[g[y][x]]))
    return im


def outline(g, inside, ch="K"):
    """Rings the cells of [inside] that touch the outside with [ch]."""
    for x, y in inside:
        if any((x + ox, y + oy) not in inside for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            g[y][x] = ch


# --- Mature: today's sprite, its rest frame ---
sheet = Image.open(ROOT / "art/source/ladybug.png").convert("RGBA")
mature = sheet.crop((0, 0, dl.W, dl.H))


# --- Adolescent: no spots, a smaller shell ---
def adolescent():
    dl.SPOTS = []
    dl.SHELL_ROWS = {y: (a + 1, b - 1) for y, (a, b) in dl.SHELL_ROWS.items() if y > 17}
    g = dl.frame(settle=1)
    im = Image.new("RGBA", (dl.W, dl.H), (0, 0, 0, 0))
    for y in range(dl.H):
        for x in range(dl.W):
            if g[y][x]:
                im.putpixel((x, y), dl.rgba(g[y][x][0]))
    return im


young = adolescent()


# --- Egg: a cream oval, upright, with shell-red dots ---
def egg():
    w, h = 13, 16
    g = [[None] * w for _ in range(h)]
    # an egg, not an oval: narrower at the top, fuller below its middle
    cx, cy, rx, ry = 6.5, 8.7, 6.1, 7.3
    inside = set()
    for y in range(h):
        for x in range(w):
            dy = (y + 0.5 - cy) / ry
            dx = (x + 0.5 - cx) / (rx * (1 + 0.16 * min(dy, 0.4) - 0.04))
            if dx * dx + dy * dy <= 1:
                inside.add((x, y))
                g[y][x] = shade(dx * 0.9, dy * 0.9, ["c", "C", "f", "F", "F"])
    # no one-pixel nub on top
    for x, y in [p for p in inside if (p[0] - 1, p[1]) not in inside and (p[0] + 1, p[1]) not in inside]:
        inside.discard((x, y))
        g[y][x] = None
    for x, y in [(3, 5), (8, 3), (6, 9), (1, 10), (10, 9), (4, 13), (8, 13)]:
        for ox, oy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            if (x + ox, y + oy) in inside:
                g[y + oy][x + ox] = "S" if (ox, oy) != (0, 0) else "L"
    g[2][4] = g[3][3] = "F"
    outline(g, inside, "h")
    return to_image(g)


# --- Baby: the small head on a larva trailing behind it, to the left ---
def baby():
    w, h = 30, 20
    g = [[None] * w for _ in range(h)]
    # three pairs of little legs under the front segments
    for x in (14, 17, 20):
        g[h - 2][x] = "k"
        g[h - 1][x] = "K"
        g[h - 1][x + 1] = "K"
    # the body: segments getting smaller toward the tail
    segs = [(20.0, 14.6, 4.6, 4.0), (15.5, 15.0, 4.0, 3.6), (11.2, 15.5, 3.6, 3.1),
            (7.3, 16.0, 3.0, 2.6), (4.0, 16.4, 2.4, 2.1), (1.7, 16.7, 1.6, 1.5)]
    inside = set()
    for i, (cx, cy, rx, ry) in enumerate(segs):
        for y in range(h - 1):
            for x in range(w):
                dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1 and (x, y) not in inside:
                    inside.add((x, y))
                    g[y][x] = shade(dx * 0.8, dy * 0.8, ["K", "k", "h", "H"])
        # a spot on top of each segment but the tail
        if i < len(segs) - 1:
            sx, sy = int(cx), int(cy - ry + 1)
            g[sy][sx] = "R"
            if i < 3:
                g[sy][sx - 1] = "S"
    # the creases between segments
    for cx, cy, rx, ry in segs[1:]:
        x = int(cx + rx - 0.5)
        for y in range(int(cy - ry + 2), int(cy + ry)):
            if (x, y) in inside:
                g[y][x] = "K"
    outline(g, inside)
    # the head: the size study's small one (12 wide), at the front
    from_study = {
        0: [(1, 1, "L"), (2, 2, "R"), (9, 9, "L"), (10, 10, "R")],
        1: [(1, 1, "R"), (2, 2, "S"), (9, 9, "R"), (10, 10, "S")],
        2: [(3, 3, "k"), (8, 8, "k")],
        3: [(4, 7, "K")],
        4: [(2, 3, "K"), (4, 5, "H"), (6, 7, "h"), (8, 9, "K")],
        5: [(1, 1, "K"), (2, 2, "h"), (3, 4, "H"), (5, 9, "h"), (10, 10, "K")],
        6: [(0, 0, "K"), (1, 3, "h"), (4, 9, "C"), (10, 10, "h"), (11, 11, "K")],
        7: [(0, 0, "K"), (1, 2, "h"), (3, 10, "C"), (11, 11, "K")],
        8: [(0, 0, "K"), (1, 1, "h"), (2, 10, "C"), (11, 11, "K")],
        9: [(0, 0, "K"), (1, 1, "h"), (2, 10, "C"), (11, 11, "K")],
        10: [(0, 0, "K"), (1, 1, "h"), (2, 10, "C"), (11, 11, "K")],
        11: [(0, 0, "K"), (1, 1, "h"), (2, 9, "C"), (10, 10, "c"), (11, 11, "K")],
        12: [(1, 1, "K"), (2, 8, "C"), (9, 9, "c"), (10, 10, "K")],
        13: [(2, 3, "K"), (4, 7, "c"), (8, 9, "K")],
        14: [(4, 7, "K")],
    }
    stamps = [(["f"], (5, 6)), (["KK", "FK", "Ks"], (3, 8)), (["KK", "FK", "Ks"], (7, 8)),
              (["K.K", ".m."], (5, 11)), (["b"], (2, 11)), (["b"], (9, 11))]
    ax, ay = 16, 1
    for r, rs in from_study.items():
        for c0, c1, ch in rs:
            for c in range(c0, c1 + 1):
                g[ay + r][ax + c] = ch
    for rows, (sx, sy) in stamps:
        for dy, row in enumerate(rows):
            for dx, ch in enumerate(row):
                if ch != ".":
                    g[ay + sy + dy][ax + sx + dx] = ch
    return to_image(g)


forms = [("egg", egg()), ("baby", baby()), ("adolescent", young), ("mature", mature)]
for name, im in forms:
    im.save(OUT / f"{name}.png")


def up(im, k):
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


# The lineup: each form on its canvas, feet on one line, 8x.
gap = 4
row = [im for _, im in forms]
lw = sum(i.width for i in row) + gap * (len(row) + 1)
lh = max(i.height for i in row) + gap * 2
lineup = Image.new("RGBA", (lw, lh), rgb("cream3"))
x = gap
for im in row:
    lineup.alpha_composite(im, (x, lh - gap - im.height))
    x += im.width + gap
up(lineup, 8).save(OUT / "lineup_8x.png")

# In the jar: the grown mushroom on its patch, each form on middleWest,
# cropped to the iPhone 17's view (150 art px wide), the ground at 8x.
art = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA")
mush = Image.open(ROOT / "assets/images/plants/mushroom_grown.png").convert("RGBA")
patch = Image.open(ROOT / "assets/images/plants/soil_patch.png").convert("RGBA")
MUSH_FOOT, BUG_FOOT = (100, 166), (79, 181)


def jar_with(bug):
    a = art.copy()
    a.alpha_composite(patch, (MUSH_FOOT[0] - patch.width // 2, MUSH_FOOT[1] + 3 - patch.height))
    a.alpha_composite(mush, (MUSH_FOOT[0] - 13, MUSH_FOOT[1] - 32))
    bb = bug.getbbox()
    a.alpha_composite(bug, (BUG_FOOT[0] - (bb[0] + bb[2]) // 2, BUG_FOOT[1] - bb[3]))
    left = (176 - 150) // 2
    return a.crop((left, 120, left + 150, 215))


panels = [jar_with(im) for _, im in forms]
pw, ph = panels[0].size
strip = Image.new("RGBA", (pw * 2 + 4, ph * 2 + 4), (20, 12, 16, 255))
for i, p in enumerate(panels):
    strip.alpha_composite(p, ((i % 2) * (pw + 4), (i // 2) * (ph + 4)))
up(strip, 6).save(OUT / "in_jar_6x.png")
print("ok", [(n, im.getbbox()) for n, im in forms])
