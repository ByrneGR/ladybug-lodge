"""Draws the room's cat, on the palette, at fine pixels.

    .venv/bin/python art/source/draw_cat.py [--big preview.png]

A calico curled asleep on top of the window frame, from its painting
(`art/source/cat_reference.webp`): [BASE] is the painting traced at 19 of
its pixels to one of ours (57 x 52), each pixel a family (w white, o orange,
b brown, p pink inside the ears; s, the painting's pinkish shade on white,
read as white) and smoothed into solid patches. The rest is drawn over it:
the outline round its silhouette, the lines inside it ([HEAD_LINES],
[BODY_LINES]: the left ear's edge, the head against the body, the paws'
tops), the shade on each part's lower right (lit from the upper left,
[shade]) and the face (eyes, nose, mouth and blush).

Its tail hangs from the frame, a part of its own ([TAIL_FROM] down), so it
can sway: each frame shears it, more toward the tip. The body's frames:
rest, breathe (its back risen a pixel), ear (the right ear flicked back),
peek (its head lifted a pixel, eyes open) and blink (lifted, eyes half
shut). Writes `assets/images/room_cat.png`: the body's frames in a row,
each [BW] x [BH], then under them the tail's, each [TW] x [TH] (sway -2 to
2, then a flick), its pixels [TX] right of the body's. The game reads it as
`RoomCat` (`lib/scene/layers/room_cat.dart`): keep its layout in step.
Rerun it after changing the cat.
"""

import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

# Each family's tones: lit, shade, deep shade.
TONES = {
    "w": ("cream3", "cream2", "cream1"),
    "s": ("blush2", "blush2", "blush1"),
    "o": ("bark13", "bark12", "bark9"),
    "b": ("room3", "room1", "room1"),
    "p": ("blush1", "blush0", "blush0"),
}
OUTLINE = "bark2"
LINE = "bark3"

BASE = [
    ".........................................................",
    "...............boooooooooob..............................",
    ".............oooooooooooooooo..ob........................",
    "...........booooooooooooooooooppooo......................",
    "..........oooooooooooooooooooppppooo.....................",
    "........bwooooooooooooooooooopppppooo....................",
    ".......bwwoooooooooooooowwwwpppppppooo...............bb..",
    "......bwwwwoooooooooooowwwwwpppppppoooo...........bbbbbb.",
    ".....bwwwwwwwwwooooooowwwwwwpppppppooooooowb....bbbbbpppp",
    "....bwwwwwwwwwwwwoooowwwwwwwppppwwoooooooowbbbbbbbbbppppp",
    "....wwwwwwwwwwwwwwwwwwwwwwwppppwoooooooooowbbbbbbbbpppppp",
    "...bwwwwwwwwwwwwwwwwwwwwwwwpppoooooooooooowbbbbbbbppppppp",
    "...wwbbwwwwwwwwwwwwwwwwwwwwoooooooooooooowwbbbbbbbswpppp.",
    "..wwbbbbwwwwwwwwwwwwwwwwwwooooooooooooooowwwbbbbbbbwwppp.",
    "..bbbbbbbbwwwwwwwwwwwwwwwooooooooooooooowwwwbbbbbbbbwppp.",
    ".bbbbbbbbbbbwwwwwwwwwwwwwoooooooooooooowwwwwwbbbbbbbbppp.",
    ".bbbbbbbbbbbbwwwwwwwwwsswwoooooooooowwwwwwwwwbbbbbbbbpp..",
    ".bbbbbbbbbbbbbwwwwwwwwswwwwwwwwbbbwwwwwwwwwwwwbbbbbbbbp..",
    "bbbbbbbbbbbbbbwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwbbbbbbb...",
    "bbbbbbbbbbbbbbwwwwwwwwswwwwwwwsssswwwwwwwwwwwwwwwbbbbb...",
    "bbbbbbbbbbbbbbbwwwwwwswwwwwwwwsssswwwwwwwwwwwwwwwwbbbbb..",
    "bbbbbbbbbbbbbbbwwwwwwswwwwwwwwwwwwwwwwwwwwwwwwwwwwwwbbb..",
    "bbbbbbbbbbbbbbbwwwwwsswwwwwwwwwwwwwwwwwwwwwwwwwwsswwwbb..",
    "bbbbbbbbbbbbbbbwwwssswwswwwwwwwwwwwwwwwwwwwwwwwwssswwwb..",
    "bbbbbbbbbbbbbbsssssswwwwswwwwwwwwwwwwwwwwwwwwwwwssswwwb..",
    ".bbbbbbboooooossssswwwwwwsssssswwwwwwwwwwwwwwwwwwwwwwws..",
    ".bbbbbbooooooooppwswwwwwwwwsswwwwwwwwwwswwwwwwwwwwwwwsb..",
    "..bbbbboooooooooppswwwwwwwwwswwwwwwwwwwwwwwwwwwswwwwss...",
    "...bbboooooooooobpsssssssssswswwwwwwwwwswwwwwwwssssss....",
    ".....booooooooooo........................................",
    ".....booooooooooo........................................",
    ".....ooooooooooob........................................",
    ".....boooooooooob........................................",
    ".....boooowwwwwwb........................................",
    ".....boowwwwwwww.........................................",
    ".....bowwwwwwwww.........................................",
    ".....bwwwwwwwwwb.........................................",
    ".....bwwwwwwwwob.........................................",
    ".....bwwwwwwoooo.........................................",
    "......wwwwwooooo.........................................",
    "......wwwwooooooo........................................",
    "......swwoooooooo....bb..................................",
    "......psoooooooowb..bbbb.................................",
    ".......soooooowwwwbbbbbbb................................",
    ".......oooooowwwwwbbbbbbb................................",
    "........oooowwwwwwbbbbbbb................................",
    "........oooowwwwwbbbbbbbb................................",
    ".........ooosswwbbbbbbbbb................................",
    "..........opsssbbbbbbbbbb................................",
    "...........psssbbbbbbbbb.................................",
    "............bsbbbbbbbbb..................................",
    "..............pbbbbbbb...................................",
]

W, H = len(BASE[0]), len(BASE)
TAIL_FROM = 29
BODY_H = TAIL_FROM

# Lines inside the silhouette, as points joined straight. Head lines move
# with its head.
HEAD_LINES = [
    [(26, 12), (27, 9), (28, 6), (29, 4), (30, 2)],  # the left ear's front edge
    [(26, 12), (25, 14), (24, 16), (24, 21), (25, 23), (26, 24), (27, 25)],  # head over body
    [(27, 25), (28, 25)],  # the cheek down to the paws
]
BODY_LINES = [
    [(29, 27), (30, 26), (31, 25), (36, 25), (37, 26), (38, 27)],  # the left paw's top
    [(41, 27), (42, 26), (43, 25), (48, 25), (49, 26), (50, 27)],  # the right paw's top
]
HEAD = [(26, 12), (29, 3), (31, 1), (35, 5), (38, 7), (45, 8), (51, 7), (57, 5), (57, 12),
        (56, 17), (57, 22), (55, 26), (52, 27), (27, 26), (25, 24), (23, 21), (23, 17), (25, 14)]

# Faces: (pixel, tone) over the head, in the head's frame.
DARK = "bark2"
EYES_SHUT = [(31, 18), (32, 17), (33, 17), (34, 17), (35, 17), (36, 18), (37, 18),
             (44, 21), (45, 20), (46, 20), (47, 20), (48, 21)]
EYES_OPEN = [(32, 16), (33, 16), (32, 17), (33, 17), (32, 18), (33, 18),
             (45, 19), (46, 19), (45, 20), (46, 20), (45, 21), (46, 21)]
SHINE = [(32, 16), (45, 19)]
EYES_HALF = [(31, 18), (32, 18), (33, 18), (34, 18), (35, 18),
             (44, 21), (45, 21), (46, 21), (47, 21)]
NOSE = [(40, 21), (41, 21)]
MOUTH = [(38, 22), (39, 23), (40, 22), (41, 23), (42, 22)]
BLUSH = [(29, 19), (30, 19), (31, 20), (46, 23), (47, 23), (48, 22)]


def inside(poly, x, y):
    x += 0.5
    y += 0.5
    hit = False
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        if (y0 > y) != (y1 > y) and x < x0 + (y - y0) * (x1 - x0) / (y1 - y0):
            hit = not hit
    return hit


def line_pixels(points):
    out = []
    for (x0, y0), (x1, y1) in zip(points, points[1:] or points):
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x1 > x0 else -1), (1 if y1 > y0 else -1)
        err = dx + dy
        while True:
            out.append((x0, y0))
            if (x0, y0) == (x1, y1):
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy
    return out


def grid():
    # "s" was the painting's pinkish shade on white: white here (the cheeks are drawn)
    # and pink is only inside the ears
    def fam(x, y):
        c = BASE[y][x]
        return "w" if c == "s" or (c == "p" and y >= 18) else c
    return {(x, y): fam(x, y) for y in range(H) for x in range(W) if BASE[y][x] != "."}


def shifted(cells, pick, dx, dy, fill_from_below=False):
    """Moves the cells [pick] chooses by (dx, dy); what they leave keeps
    the cell under it (or is cleared)."""
    moving = {p: c for p, c in cells.items() if pick(*p)}
    out = {p: c for p, c in cells.items() if p not in moving}
    if fill_from_below:
        for (x, y) in moving:
            below = cells.get((x, y + 1))
            if below and (x, y + 1) not in moving and (x + dx, y + dy) != (x, y):
                out[(x, y)] = below
    for (x, y), c in moving.items():
        out[(x + dx, y + dy)] = c
    return out


def shade(cells, walls, x, y):
    """How far into shade a cell is: a wall (the silhouette's edge or a
    line) close to its lower right."""
    for d in (1, 2, 3):
        for p in ((x + d, y), (x, y + d), (x + d, y + d)):
            if p not in cells or p in walls:
                return 2 if d == 1 and p not in walls else 1 if d <= 2 else 0
    return 0


def paint(cells, lines, face, keep_edges=()):
    walls = set()
    for pts in lines:
        walls |= set(line_pixels(pts))
    img = {}
    for (x, y), fam in cells.items():
        edge = any((x + dx, y + dy) not in cells for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if edge and not any(keep(x, y) for keep in keep_edges):
            img[(x, y)] = OUTLINE
        elif (x, y) in walls:
            img[(x, y)] = LINE
        else:
            img[(x, y)] = TONES[fam][min(shade(cells, walls, x, y), 2) if fam != "s" else 0]
    for (x, y), tone in face:
        if (x, y) in cells:
            img[(x, y)] = tone
    return img


def body(pose):
    cells = {p: c for p, c in grid().items() if p[1] < BODY_H}
    head_dy = -1 if pose in ("peek", "blink") else 0
    if pose == "breathe":
        cells = shifted(cells, lambda x, y: x <= 23 and y <= 14, 0, -1, fill_from_below=True)
    if pose == "ear":
        cells = shifted(cells, lambda x, y: x >= 51 and y <= 9, 1, 0)
    if head_dy:
        cells = shifted(cells, lambda x, y: inside(HEAD, x, y) and y < 26, 0, head_dy, fill_from_below=True)
    lines = [[(x, y + head_dy) for x, y in pts] for pts in HEAD_LINES] + BODY_LINES
    eyes = {"peek": EYES_OPEN, "blink": EYES_HALF}.get(pose, EYES_SHUT)
    face = [((x, y + head_dy), DARK) for x, y in eyes]
    if pose == "peek":
        face += [((x, y + head_dy), "cream3") for x, y in SHINE]
    face += [((x, y + head_dy), "blush0") for x, y in NOSE]
    face += [((x, y + head_dy), LINE) for x, y in MOUTH]
    face += [((x, y + head_dy), "blush2") for x, y in BLUSH]
    # the tail's root carries on below the body's bottom: no outline there
    return paint(cells, lines, face, keep_edges=[lambda x, y: y == BODY_H - 1 and 6 <= x <= 16])


def tail(sway, flick=False):
    cells = {}
    for (x, y), c in grid().items():
        if y < TAIL_FROM:
            continue
        t = (y - TAIL_FROM) / (H - 1 - TAIL_FROM)
        dx = round(sway * t ** 1.5)
        if flick and y >= 44:
            dx += round(2 * ((y - 44) / 7) ** 1.2)
        cells[(x + dx, y - (1 if flick and y >= 48 else 0))] = c
    return paint(cells, [], [], keep_edges=[lambda x, y: y == TAIL_FROM])


BODY_POSES = ["rest", "breathe", "ear", "peek", "blink"]
TAIL_POSES = [(-2, False), (-1, False), (0, False), (1, False), (2, False), (0, True)]
BW, BH = W + 1, BODY_H + 1  # a column for the ear to flick into, a row over its back to breathe into
TW, TH, TX = 32, H - TAIL_FROM, 4


def sheet():
    img = Image.new("RGBA", (max(BW * len(BODY_POSES), TW * len(TAIL_POSES)), BH + TH), (0, 0, 0, 0))
    px = img.load()
    for i, pose in enumerate(BODY_POSES):
        for (x, y), tone in body(pose).items():
            px[i * BW + x, y + 1] = PAL[tone]
    for i, (sway, flick) in enumerate(TAIL_POSES):
        for (x, y), tone in tail(sway, flick).items():
            if 0 <= x + TX < TW:
                px[i * TW + x + TX, BH + y - TAIL_FROM] = PAL[tone]
    return img


def hexa(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


if __name__ == "__main__":
    PAL = {k: hexa(v) for k, v in PAL.items()}
    img = sheet()
    img.save(ROOT / "assets/images/room_cat.png")
    if "--big" in sys.argv:
        out = sys.argv[sys.argv.index("--big") + 1]
        big = Image.new("RGBA", img.size, (208, 168, 117, 255))
        big.alpha_composite(img)
        big.resize((img.width * 8, img.height * 8), Image.NEAREST).save(out)
