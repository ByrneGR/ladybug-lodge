"""The Ladybug Lodge: builds the game's background, a wooden planter of moss
in a Japanese room, its window above, from pieces made at the ladybug's
grain (`art/source/lodge/`, see its README), on the game's one pixel grid
(352 across).

- The moss field is one painting of the planter's moss, flat and even, a
  clean slate for planting (`moss_floor.webp`): its floor (`FLOOR_CORNERS`)
  is fitted into the planter's inside (`INSIDE`) and locked to its own
  greens (`FLOOR_COLORS`). Over it, `shade_moss` steps the greens into
  broad soft patches and darker moss along the walls and round the props,
  so the field isn't one flat color; nothing is drawn on it, so a raked
  speck is never confused with one.
- The critters' walk routes are data (`TRAILS`); they're not drawn.
- The props (`PROPS`: the log, rocks, waterfall and sign) are sprites,
  placed by their top-left; each becomes an occluder, so critters walk
  behind it.
- The tatami floor is drawn from data (`tatami`), over the art and out to
  the room's edges, so it has no seams.
- The room's wall, the window and the planter's front board are a stand-in for now: the
  blueprint (`planter_blueprint.webp`) scaled down, until their own pieces
  are made. So are the waterfall and the sign.

It writes `terrarium.png` (352 x 743), `room.png`, the clouds the game
drifts (`terrarium_clouds.png`, split from the window's sky) and the sky
they may cover (`terrarium_sky.png`), the palette (the
game's sprite colors first, unchanged, then the lodge's families), the
light ramps, the normal, occlusion and depth maps in `lighting.py`'s
formats, and `lib/world/lodge_map.dart`: the map (walk nodes and edges,
plots and the props' occluders), generated from `TRAILS`, `PLOTS` and
`PROPS` here, the one place they're written down.

    .venv/bin/python art/pipeline/build_lodge.py [--preview <dir>]
"""

from __future__ import annotations

import json
import math
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.cluster.vq import kmeans2

sys.path.insert(0, str(Path(__file__).resolve().parent))
import lighting  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art/source/lodge"
IMAGES = ROOT / "assets/images"
PALETTE_JSON = ROOT / "art/palette/palette.json"
PALETTE_PNG = ROOT / "art/palette/palette.png"
PALETTE_DART = ROOT / "lib/art/palette.dart"
MAP_DART = ROOT / "lib/world/lodge_map.dart"

W, H = 352, 743
# The room around the art (`TerrariumArt.roomSize`, `roomOrigin`).
ROOM_ORIGIN = (-40, -160)
ROOM_W, ROOM_H = 432, 1060

# The planter is `GROW` rows deeper than the blueprint's, so the moss fills
# more of a phone's height: the blueprint's rows from `GROW_AT` down (the
# planter's front half, its front board and the floor) are moved down that
# far, and so is everything placed below it here (paths, plots, props).
# The rows between are new moss, with their own plots and paths.
GROW, GROW_AT = 100, 470
BLUEPRINT_H = H - GROW

# The sprite families every critter and plant is drawn in, kept first and
# unchanged so their palette indexes stay put.
SPRITE_FAMILIES = ("cream", "ink", "blush", "coral", "shell", "chitin", "fern")

# The planter's inside, where the moss grows: its back corners, then its
# front ones (wider, nearer the eye). Symmetric about the art's middle, so
# the back rim lines up with the window above it (`WINDOW`).
INSIDE = [(27, 180), (325, 180), (338, 671), (14, 671)]
# The planter's inside as the blueprint has it (before `GROW`), where the
# palette's colors are sampled from it, so they stay as they were.
BLUEPRINT_INSIDE = [(35, 180), (325, 180), (338, 571), (14, 571)]

# The window: the blueprint's frame (its columns `WINDOW_FROM`, rows down
# to `WINDOW_ROWS`) is resampled from the blueprint's source to span the
# planter's back rim, outline to outline (`WINDOW`, from `INSIDE`), so the
# window and the planter below it line up, the same width and centered.
WINDOW_FROM, WINDOW_ROWS = (29, 323), 140
RIM_OUTSIDE = 1 + 7 + 4 + 1  # `RIM_WIDTH`, from the moss's edge out
WINDOW = (INSIDE[0][0] - RIM_OUTSIDE, INSIDE[1][0] - 1 + RIM_OUTSIDE)
# The window's panes (the view), behind the frame: keep in step with
# `TerrariumArt.windowPanes`.
PANES = [(33, 20, 77, 127), (86, 20, 172, 127), (180, 20, 266, 127), (275, 20, 319, 127)]
# The window's top strip of sky, above the transom (not a cloud band).
TOP_PANES = [(33, 0, 77, 12), (86, 0, 172, 12), (180, 0, 266, 12), (275, 0, 319, 12)]
# Rows of the panes the clouds drift in: keep in step with
# `TerrariumArt.cloudBands`.
CLOUD_ROWS = (20, 74)

# The moss floor's painting: its floor's corners in it (back left, back
# right, front right, front left, like `INSIDE`), fitted onto `INSIDE`
# with a perspective warp, and how many greens it's locked to.
FLOOR_SOURCE = "moss_floor.webp"
FLOOR_CORNERS = [(80, 458), (866, 458), (935, 1525), (5, 1525)]
FLOOR_COLORS = 8
# How much of the painting's brightness the greens span (the darkest and
# lightest specks past these shares are left out).
FLOOR_SPAN = (0.02, 0.98)
# How finely the warp samples the painting (per art pixel, each way), then
# averages down.
FLOOR_SUPERSAMPLE = 4
# The moss's shades over the painting, in steps along the turf's ramp
# (`shade_moss`): broad soft patches a step or two lighter or darker (two
# sizes of smooth noise, `MOSS_PATCH_SIZES` wide in art pixels with their
# weights, times `MOSS_PATCH_STRENGTH`, at most `MOSS_PATCH_MAX` steps),
# and moss a few steps darker where it meets the planter's walls and,
# less, round the props, fading over `falloff` pixels (`MOSS_EDGE`:
# steps, falloff, and how far from a prop it reaches). `MOSS_DITHER`
# breaks every boundary between steps into pixels. Seeded, so the art
# rebuilds the same.
MOSS_PATCH_SIZES = ((60, 0.8), (22, 0.35))
MOSS_PATCH_STRENGTH = 1.35
MOSS_PATCH_MAX = 2
MOSS_EDGE = {"wall": (3, 5.0, None), "prop": (2, 3.5, 14)}
MOSS_DITHER = 0.45
MOSS_SEED = 7

# The walk routes: polylines in art pixels, where critters walk (not
# drawn: the moss is a clean slate). A point given a name is a walk node
# (a rest stop); the points between are the edge's bends.
TRAILS = {
    "logTrail": [
        ((126, 228), "logMouth"), (134, 222), (128, 230), (110, 238), ((90, 246), "logBend"),
        (62, 256), (46, 268), (36, 282), ((38, 300), "leftUpper"), (50, 316), ((58, 332), "leftStone"),
        (40, 346), (26, 360), ((30, 376), "leftBend"), (50, 386), (40, 398), ((34, 410), "leftLow"),
        (38, 424), (34, 434), ((36, 446), "westMid"), (40, 460), (34, 474), (32, 486),
        ((36, 496), "westLow"), (40, 510), (34, 524), (34, 538), ((40, 552), "westBend"), (56, 562),
        (78, 572), ((92, 584), "frontLeft"), (84, 598), (92, 610), ((104, 618), "frontLeftEnd"),
    ],
    "pondTrail": [
        ((230, 248), "pond"), (238, 256), (228, 266), ((222, 276), "pondBend"), (236, 286), (258, 294),
        ((274, 306), "right"), (296, 318), ((318, 328), "rightEdge"), (338, 336),
    ],
    "frontTrail": [
        (340, 576), ((314, 586), "frontRight"), (288, 598), (262, 608), ((244, 620), "frontBend"),
        (230, 634), (222, 648), ((230, 666), "front"),
    ],
}

# Walk nodes out on the moss, between the plots: where critters wander and
# rest off the paths.
MEADOW = {
    "back": (180, 246),
    "westBack": (88, 360),
    "westMiddleBack": (88, 410),
    "middleWest": (88, 460),
    "westMiddleFront": (88, 510),
    "backLeft": (128, 250),
    "middle": (180, 410),
    "middleEast": (266, 418),
    "middleBack": (180, 360),
    "east": (312, 380),
    "southEast": (300, 456),
    "midLow": (180, 460),
    "midSouth": (180, 510),
    "midSouthEast": (266, 518),
    "eastLow": (312, 530),
    "midFront": (180, 560),
    "south": (180, 610),
    "southWest": (136, 620),
}

# Where plants grow: a plot's id (saved with its plant, so never renamed),
# and its plant's foot (the `m` rows are the moss `GROW` added). Each is a
# soil patch wide; the grid's columns are
# far enough apart that a critter eating from either side has room, and
# neighbors' eat spots are apart (two critters resting stay 14 apart).
PLOTS = [
    ("r1c1", (88, 284)), ("r1c2", (180, 284)),
    ("r2c1", (88, 334)), ("r2c2", (180, 334)), ("r2c3", (270, 334)),
    ("r3c1", (88, 384)), ("r3c2", (180, 384)), ("r3c3", (270, 384)),
    ("r4c1", (88, 434)), ("r4c2", (180, 434)), ("r4c3", (270, 434)),
    ("m1c1", (88, 484)), ("m1c2", (180, 484)), ("m1c3", (270, 484)),
    ("m2c1", (88, 534)), ("m2c2", (180, 534)), ("m2c3", (270, 534)),
    ("r5c2", (180, 584)),
    ("r6c2", (176, 634)),
]
PLOT_MAX_HEIGHT = 80
# How far to either side of its foot a critter eating a plant stands
# (`MossBed.eatReach`), and how far in front.
EAT_REACH, EAT_FRONT = 38, 2
PATCH_HALF = (26, 7)

# The props: id (an `Occluder`'s), source, which piece of it, and top-left.
# A piece is a crop of the source's opaque pixels ("all", or the nth sprite
# left to right on a sheet), or "blueprint" with the blueprint's rect at
# game scale (a stand-in until its own sprite is made).
PROPS = [
    ("log", "log_snapped.png", "all", (34, 158)),
    ("waterfall", "blueprint", (196, 146, 336, 242), (196, 146)),
    ("sign", "blueprint", (278, 240, 342, 302), (262, 240)),
    ("rockBackLeft", "rocks_snapped.png", 3, (38, 222)),
    ("pebbleBackLeft", "rocks_snapped.png", 0, (60, 232)),
    ("rockLeft", "rocks_snapped.png", 2, (30, 326)),
    ("pebbleRight", "rocks_snapped.png", 1, (296, 588)),
    ("rockFrontRight", "rocks_snapped.png", 4, (292, 628)),
    ("boulderFrontLeft", "rocks_snapped.png", 5, (20, 620)),
]

# How many columns of a stand-in prop's crop are the prop: the waterfall's
# takes in the right rim past its rocks.
PROP_TRIM = {"waterfall": 130}
# Stand-ins whose crop takes in the blueprint's wall and rim behind them:
# their wood is left out (`without_wood`), so the blueprint's rim, a step
# darker, never covers the one `draw_rims` draws. (The room's palette is
# still fit from the whole crop.)
STAND_IN_NO_WOOD = {"waterfall"}
# The sign's stand-in: its crop takes in the right rim behind it (from
# column `SIGN_RIM` of the crop on), which its board covers only from
# `SIGN_EAVE` down to `SIGN_BOARD` (rows of the crop) and only to column
# `SIGN_EDGE`; and its roof's right eave lay over the rim, so the right
# eave is the left one mirrored about the roof's peak (`SIGN_PEAK`).
SIGN_RIM, SIGN_EDGE, SIGN_PEAK, SIGN_EAVE, SIGN_BOARD = 51, 57, 31.5, 23, 42

# The planter's walls, drawn straight from data along `INSIDE` (the
# blueprint's sides bow outward, past the art's side at the middle). Each
# side, from the moss outward: a dark seam where the wall meets the moss,
# the wall's inner face (`FACE_WIDTH`: its height, as it shows; the left
# one faces away from the sun, the right one toward it, each darker by the
# moss), the rim's top in light wood with streaks along it, and its outline;
# beyond it the room's floor. The back wall's inner face faces the viewer:
# `BACK_FACE` rows above `INSIDE`'s top, between the side walls, with its
# grain along it, then its seam; above it its rim's top, across to the side
# walls' outlines, and its outline. Colors are the blueprint rim's.
BACK_FACE = 8
RIM_ROWS = (INSIDE[0][1] - BACK_FACE - 4 - 1, INSIDE[2][1])
RIM = {
    "seam": (79, 47, 25),
    "face_left": [(110, 62, 33), (129, 74, 39)],
    "face_right": [(147, 85, 43), (169, 107, 59)],
    "face_back": [(129, 74, 39), (147, 85, 43), (138, 80, 41)],
    "top": [(244, 172, 99), (244, 172, 99), (221, 146, 79), (218, 170, 98)],
    "outline": (192, 131, 72),
}
FACE_WIDTH = 7
RIM_TOP = 4
RIM_WIDTH = 1 + FACE_WIDTH + RIM_TOP + 1
assert RIM_WIDTH == RIM_OUTSIDE

# The lodge's own palette families, after the sprites'.
LODGE_FAMILIES = lighting.SCENE_ONLY

# Where nothing may be placed by the map (the planter's rim and beyond).
NODE_MARGIN = 10


def inside(poly, x: float, y: float) -> bool:
    return lighting.inside(poly, x, y)


def mask_of(poly, h: int = H) -> np.ndarray:
    m = np.zeros((h, W), bool)
    # Even-odd fill, a row at a time.
    for y in range(h):
        cy = y + 0.5
        cross = []
        n = len(poly)
        for i in range(n):
            (ax, ay), (bx, by) = poly[i], poly[(i + 1) % n]
            if (ay > cy) != (by > cy):
                cross.append(ax + (cy - ay) * (bx - ax) / (by - ay))
        cross.sort()
        for a, b in zip(cross[::2], cross[1::2]):
            l, r = int(math.ceil(a - 0.5)), int(math.floor(b - 0.5))
            m[y, max(0, l) : min(W, r + 1)] = True
    return m


def luminance(rgb) -> float:
    r, g, b = (np.asarray(rgb, float) / 255).tolist()
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def relative_luminance(rgb) -> float:
    """Brightness as Flutter's `Color.computeLuminance` measures it (linear
    light), which orders the palette's ramps darkest first."""
    c = np.asarray(rgb, float) / 255
    lin = np.where(c <= 0.03928, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return float(0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2])


def opaque_crop(img: np.ndarray) -> np.ndarray:
    ys, xs = np.nonzero(img[..., 3])
    return img[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]


def sheet_piece(img: np.ndarray, n: int) -> np.ndarray:
    """The nth sprite, left to right, of a sheet laid out in a row."""
    cols = img[..., 3].any(0)
    runs, x = [], 0
    while x < len(cols):
        if cols[x]:
            s = x
            while x < len(cols) and cols[x]:
                x += 1
            runs.append((s, x))
        x += 1
    s, e = runs[n]
    return opaque_crop(img[:, s:e])


# --- sources -----------------------------------------------------------------


def blueprint() -> np.ndarray:
    """The blueprint at game scale (a stand-in for the room, the window,
    the planter's wood, the waterfall and the sign), as drawn: `BLUEPRINT_H`
    rows."""
    im = Image.open(SRC / "planter_blueprint.webp").convert("RGB")
    return np.asarray(im.resize((W, BLUEPRINT_H), Image.BOX)).astype(int)


def window_column(x: int) -> int:
    """The blueprint's column that [x], a column of the resampled window
    (`WINDOW`), comes from."""
    (l, r), (nl, nr) = WINDOW_FROM, WINDOW
    if not nl <= x <= nr:
        return x
    return l + int((x - nl + 0.5) * (r - l) / (nr - nl + 1))


def fit_window(bp: np.ndarray) -> np.ndarray:
    """[bp] with its window resampled from the blueprint's source to span
    `WINDOW` (its rows down to `WINDOW_ROWS`), the planter's back rim."""
    im = Image.open(SRC / "planter_blueprint.webp").convert("RGB")
    sx, sy = im.width / W, im.height / BLUEPRINT_H
    (l, r), (nl, nr) = WINDOW_FROM, WINDOW
    box = (l * sx, 0, r * sx, WINDOW_ROWS * sy)
    window = np.asarray(im.resize((nr - nl + 1, WINDOW_ROWS), Image.BOX, box=box)).astype(int)
    out = bp.copy()
    out[:WINDOW_ROWS, nl : nr + 1] = window
    return out


def grown(bp: np.ndarray) -> np.ndarray:
    """[bp] made `GROW` rows deeper at `GROW_AT`: the rows from there down
    move down, and the rows above it repeat into the gap (all of it moss,
    walls and floor, which the art draws over)."""
    return np.concatenate([bp[:GROW_AT], bp[GROW_AT - GROW : GROW_AT], bp[GROW_AT:]])


def perspective(dst, src) -> tuple:
    """PIL's perspective coefficients that take each point of [dst] (the
    output's) to the matching one of [src] (the input's)."""
    a, b = [], []
    for (x, y), (u, v) in zip(dst, src):
        a += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        b += [u, v]
    return tuple(np.linalg.solve(np.array(a, float), np.array(b, float)))


def moss_floor() -> np.ndarray:
    """The moss painting's floor fitted onto the planter's inside, at art
    pixels (RGB, the whole art's size; only `INSIDE` is meant)."""
    im = Image.open(SRC / FLOOR_SOURCE).convert("RGB")
    s = FLOOR_SUPERSAMPLE
    c = perspective([(x * s, y * s) for x, y in INSIDE], FLOOR_CORNERS)
    big = im.transform((W * s, H * s), Image.PERSPECTIVE, c, Image.BICUBIC)
    return np.asarray(big.resize((W, H), Image.BOX)).astype(float)


def floor_ramp(floor: np.ndarray, inside_mask: np.ndarray, up: int = 2, down: int = 1) -> list[tuple[int, int, int]]:
    """The moss's greens, darkest first: `FLOOR_COLORS` of them at even
    steps of brightness across the painting's (`FLOOR_SPAN`), each the
    average color of its step's pixels, then [down] darker and [up]
    lighter at the same step, carried on along the ramp's own line. Even
    steps matter: light moves a pixel along its ramp a step at a time, so
    an uneven one (bunched greens, then a jump) lights into blotches."""
    px = floor[inside_mask]
    lum = px @ np.array([0.2126, 0.7152, 0.0722])
    lo, hi = np.quantile(lum, FLOOR_SPAN)
    edges = np.linspace(lo, hi, FLOOR_COLORS + 1)
    which = np.clip(np.searchsorted(edges, lum) - 1, 0, FLOOR_COLORS - 1)
    ramp = np.array([px[which == k].mean(0) for k in range(FLOOR_COLORS)])
    step = (ramp[-1] - ramp[0]) / (FLOOR_COLORS - 1)
    below = [ramp[0] - step * (k + 1) for k in range(down)][::-1]
    above = [ramp[-1] + step * (k + 1) for k in range(up)]
    out = [tuple(int(round(v)) for v in np.clip(c, 0, 255)) for c in [*below, *ramp, *above]]
    assert len(set(out)) == len(out), "two greens the same"
    return out


def recolor_moss(sprite: np.ndarray, moss: list[tuple[int, int, int]]) -> np.ndarray:
    """A prop's moss (its yellow-greens) in the moss's greens, matched
    by brightness, so the props' moss is the field's."""
    out = sprite.copy()
    rgb = sprite[..., :3].astype(float)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    greenish = (g > r * 1.02) & (g > b * 1.25) & (sprite[..., 3] > 0)
    lums = np.array([luminance(c) for c in moss])
    lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
    for y, x in zip(*np.nonzero(greenish)):
        k = int(np.argmin(np.abs(lums - lum[y, x] * 0.92)))
        out[y, x, :3] = moss[k]
    return out


def props(bp: np.ndarray, moss) -> list[tuple[str, np.ndarray, tuple[int, int], bool]]:
    """Each prop: id, RGBA pixels, top-left, and whether it's a stand-in."""
    out = []
    for pid, src, piece, at in PROPS:
        if src == "blueprint":
            l, t, r, b = piece
            crop = bp[t:b, l:r]
            alpha = stand_in_alpha(pid, crop)
            img = np.dstack([crop, alpha]).astype(np.uint8)
            out.append((pid, img, at, True))
            continue
        img = np.asarray(Image.open(SRC / src).convert("RGBA"))
        img = opaque_crop(img) if piece == "all" else sheet_piece(img, piece)
        out.append((pid, recolor_moss(img, moss), at, False))
    return out


def trim(img: np.ndarray, cols: int | None) -> np.ndarray:
    """[img]'s first [cols] columns (its top-left stays put)."""
    return img if cols is None else img[:, :cols].copy()


def without_wood(img: np.ndarray) -> np.ndarray:
    """[img] with its wood (the blueprint's wall and rim behind a stand-in)
    left out, and any specks it leaves."""
    out = img.copy()
    r, g, b = (img[..., i].astype(int) for i in range(3))
    keep = (img[..., 3] > 0) & ~((r > g + 25) & (g > b + 10))
    lab, n = ndimage.label(keep)
    if n:
        sizes = ndimage.sum(keep, lab, range(1, n + 1))
        keep = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s >= 30])
    out[..., 3] = np.where(keep, 255, 0)
    return out


def sign_piece(img: np.ndarray) -> np.ndarray:
    """The sign's stand-in without the rim behind it: its board to
    `SIGN_EDGE`, below it only its first `SIGN_RIM` columns, and its right
    eave the left one mirrored about the peak."""
    out = img.copy()
    out[SIGN_EAVE:SIGN_BOARD, SIGN_EDGE:, 3] = 0
    out[SIGN_BOARD:, SIGN_RIM:, 3] = 0
    w = out.shape[1]
    for c in range(SIGN_RIM, w):
        m = round(2 * SIGN_PEAK - c)
        out[:SIGN_EAVE, c] = img[:SIGN_EAVE, m] if 0 <= m < w else 0
    return out


def edge_x(poly_a, poly_b, y: float) -> float:
    (ax, ay), (bx, by) = poly_a, poly_b
    return ax + (bx - ax) * (y - ay) / (by - ay)


def floor_at(art: np.ndarray, ax: int, ay: int):
    """The room's floor at art pixel (ax, ay), as `room_around` tiles it."""
    return tatami(np.array(ax), np.array(ay))


def draw_rims(art: np.ndarray, pal: np.ndarray) -> None:
    """The planter's walls, straight along `INSIDE`, and the floor beyond
    the side walls (`RIM`)."""
    rim = {k: [tuple(int(v) for v in lock(np.array([[c]]), pal)[0, 0]) for c in (cs if isinstance(cs, list) else [cs])] for k, cs in RIM.items()}
    rng = np.random.default_rng(7)

    def runs(n_lanes, length, colors, p):
        """Streaks: per lane, a color changing every few pixels along it."""
        out = []
        for _ in range(n_lanes):
            lane, i = [], 0
            while i < length:
                n = int(rng.integers(4, 14))
                lane += [colors[int(rng.choice(len(colors), p=p))]] * n
                i += n
            out.append(lane)
        return out

    length = RIM_ROWS[1] - RIM_ROWS[0] + 1
    tops = {side: runs(RIM_TOP, length, rim["top"], [0.45, 0.25, 0.18, 0.12]) for side in (0, 1)}
    back = runs(BACK_FACE - 1, W, rim["face_back"], [0.5, 0.3, 0.2])
    back_top = runs(RIM_TOP, W, rim["top"], [0.45, 0.25, 0.18, 0.12])
    shade = (FACE_WIDTH + 1) // 2  # the face's columns by the moss, darker
    top_y = INSIDE[0][1]
    for y in range(RIM_ROWS[0], RIM_ROWS[1] + 1):
        cy = y + 0.5
        left = int(math.ceil(edge_x(INSIDE[0], INSIDE[3], cy) - 0.5))
        right = int(math.floor(edge_x(INSIDE[1], INSIDE[2], cy) - 0.5))
        # The back wall's rim, above its face: its outline, then its top,
        # across to the side walls' outlines.
        if y < top_y - BACK_FACE:
            r = y - RIM_ROWS[0]
            l, rr = left - RIM_WIDTH, right + RIM_WIDTH
            for x in range(max(0, l), min(W, rr + 1)):
                edge = r == 0 or x in (l, rr)
                art[y, x, :3] = rim["outline"][0] if edge else back_top[r - 1][x]
            for x in [*range(0, max(0, l)), *range(rr + 1, W)]:
                art[y, x, :3] = floor_at(art, x, y)[:3]
            continue
        for side, x0, step in ((0, left - 1, -1), (1, right + 1, 1)):
            face = rim["face_left" if side == 0 else "face_right"]
            for k in range(RIM_WIDTH):
                x = x0 + step * k
                if not 0 <= x < W:
                    continue
                if k == 0:
                    c = rim["seam"][0]
                elif k <= FACE_WIDTH:
                    c = face[0 if k <= shade else 1]
                elif k <= FACE_WIDTH + RIM_TOP:
                    c = tops[side][k - FACE_WIDTH - 1][y - RIM_ROWS[0]]
                else:
                    c = rim["outline"][0]
                art[y, x, :3] = c
            beyond = range(0, x0 - RIM_WIDTH + 1) if side == 0 else range(x0 + RIM_WIDTH, W)
            for x in beyond:
                art[y, x, :3] = floor_at(art, x, y)[:3]
        # The back wall's face, between the side walls' seams.
        if top_y - BACK_FACE <= y < top_y:
            r = y - (top_y - BACK_FACE)
            for x in range(left - 1, right + 2):
                art[y, x, :3] = rim["seam"][0] if r == BACK_FACE - 1 else back[r][x]


def stand_in_alpha(pid: str, crop: np.ndarray) -> np.ndarray:
    """Which of a blueprint stand-in's pixels are the prop, not the moss
    around it: everything but the field's greens."""
    r, g, b = crop[..., 0], crop[..., 1], crop[..., 2]
    grass = (g > r + 18) & (g > b + 40)
    keep = ~grass
    keep = ndimage.binary_opening(keep, iterations=1)
    keep = ndimage.binary_fill_holes(keep)
    lab, n = ndimage.label(keep)
    if n:
        sizes = ndimage.sum(keep, lab, range(1, n + 1))
        keep = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s >= 30])
    return np.where(keep, 255, 0)


# --- palette -----------------------------------------------------------------


def old_palette() -> list[tuple[str, tuple[int, int, int]]]:
    data = json.loads(PALETTE_JSON.read_text())
    return [(c["name"], tuple(int(c["hex"][i : i + 2], 16) for i in (1, 3, 5))) for c in data["colors"]]


def ramp_of(colors: np.ndarray, k: int, seed: int = 1) -> list[tuple[int, int, int]]:
    """[k] colors for [colors] (n x 3), darkest first."""
    colors = colors.reshape(-1, 3).astype(float)
    uniq = np.unique(colors, axis=0)
    if len(uniq) <= k:
        cent = uniq
    else:
        cent, _ = kmeans2(colors, k, minit="++", iter=40, seed=seed)
    cs = {tuple(int(v) for v in c) for c in cent.clip(0, 255).round()}
    return sorted(cs, key=relative_luminance)


def headroom(ramp: list, up: int = 2, down: int = 1) -> list:
    """[ramp] with [up] lighter and [down] darker colors of its own hue
    added at its ends, so lighting steps it up and down within its family
    rather than into another's (moss stepping into the paper's cream)."""
    import colorsys

    def shade(c, f):
        h, l, s = colorsys.rgb_to_hls(*(np.array(c) / 255))
        l = min(0.95, max(0.04, l * f if f < 1 else l + (1 - l) * (f - 1)))
        return tuple(int(round(v * 255)) for v in colorsys.hls_to_rgb(h, l, s))

    lo, hi = ramp[0], ramp[-1]
    darker = [shade(lo, 0.82 ** (k + 1)) for k in range(down)][::-1]
    lighter = [shade(hi, 1 + 0.16 * (k + 1)) for k in range(up)]
    return darker + list(ramp) + lighter


def lock(img: np.ndarray, palette: np.ndarray) -> np.ndarray:
    flat = img[..., :3].reshape(-1, 3).astype(float)
    d = ((flat[:, None, :] - palette[None, :, :].astype(float)) ** 2).sum(-1)
    return palette[d.argmin(1)].reshape(img.shape[:-1] + (3,)).astype(np.uint8)


def write_palette(named, families: list[str]) -> None:
    PALETTE_JSON.write_text(
        json.dumps(
            {
                "source": "art/source/lodge",
                "colors": [{"name": n, "hex": "#%02x%02x%02x" % c} for n, c in named],
            },
            indent=2,
        )
        + "\n"
    )
    rows = [[c for n, c in named if family(n) == f] for f in families]
    cols = max(len(r) for r in rows)
    sw = np.zeros((len(rows) * 12, cols * 12, 3), np.uint8)
    for j, r in enumerate(rows):
        for i, c in enumerate(r):
            sw[j * 12 : j * 12 + 12, i * 12 : i * 12 + 12] = c
    Image.fromarray(sw).resize((sw.shape[1] * 4, sw.shape[0] * 4), Image.NEAREST).save(PALETTE_PNG)
    lines = [
        "// GENERATED by art/pipeline/build_lodge.py. Do not edit by hand.",
        "//",
        "// The game's palette: the sprite families (cream, blush, coral,",
        "// shell, chitin, fern, and the older background families the sprites",
        "// still use), then the lodge's own (turf, dirt, rock, bark, room).",
        "// Plants, critters and effects use these colors (see",
        "// art/pipeline/lock_palette.py to snap a sprite to them).",
        "",
        "import 'dart:ui';",
        "",
        "abstract final class Palette {",
    ]
    for n, c in named:
        lines.append(f"  static const {n} = Color(0xFF{'%02X%02X%02X' % c});")
    lines += ["", "  /// Every color, in family order, darkest first within a family.", "  static const all = <Color>["]
    lines += [f"    {n}," for n, _ in named]
    lines += ["  ];", "", "  /// Each family's ramp, darkest first.", "  static const ramps = <String, List<Color>>{"]
    for f in families:
        members = [n for n, _ in named if family(n) == f]
        lines.append(f"    '{f}': [")
        lines += [f"      {m}," for m in members]
        lines.append("    ],")
    lines += ["  };", "}"]
    PALETTE_DART.write_text("\n".join(lines) + "\n")
    if shutil.which("dart"):
        subprocess.run(["dart", "format", str(PALETTE_DART)], check=True, capture_output=True)


def family(name: str) -> str:
    return name.rstrip("0123456789")


# --- the art -------------------------------------------------------------------


def moss_field(inside_mask: np.ndarray, floor: np.ndarray, turf: list) -> np.ndarray:
    """The moss painting's floor, each pixel the nearest of the turf's
    greens."""
    pal = np.array(turf, float)
    d = ((floor[..., None, :] - pal[None, None]) ** 2).sum(-1)
    return np.where(inside_mask[..., None], pal[d.argmin(-1)].astype(int), 0)


def smooth_noise(shape: tuple[int, int], size: int, seed: int) -> np.ndarray:
    """Smooth noise about [size] pixels across, scaled to a std of 1."""
    h, w = shape
    r = np.random.default_rng(seed).standard_normal((h // size + 3, w // size + 3))
    big = ndimage.zoom(r, size, order=3)[:h, :w]
    big = ndimage.gaussian_filter(big, size / 3)
    return big / big.std()


def shade_moss(art: np.ndarray, inside_mask: np.ndarray, prop_masks: list, turf: list) -> None:
    """Steps the moss's pixels along the turf's ramp: broad patches, and
    darker where it meets the walls and props (see `MOSS_PATCH_SIZES` and
    `MOSS_EDGE`). Only pixels that are already turf change, so the rims and
    props (and their moss) stay as drawn, and every pixel stays a turf color."""
    ramp = np.array(turf)
    idx = np.full(art.shape[:2], -1)
    for i, c in enumerate(ramp):
        idx[(art[..., :3] == c).all(-1) & inside_mask] = i
    props = np.zeros_like(inside_mask)
    for m in prop_masks:
        props |= m
    moss = (idx >= 0) & ~props
    rng = np.random.default_rng(MOSS_SEED)
    field = sum(wt * smooth_noise(idx.shape, size, MOSS_SEED + k + 1)
                for k, (size, wt) in enumerate(MOSS_PATCH_SIZES))
    dither = rng.uniform(-MOSS_DITHER, MOSS_DITHER, idx.shape)
    patch = np.clip(np.round(field * MOSS_PATCH_STRENGTH + dither), -MOSS_PATCH_MAX, MOSS_PATCH_MAX)
    steps, fall, _ = MOSS_EDGE["wall"]
    # From where the moss shows (the rims are drawn over the inside's edge).
    d = ndimage.distance_transform_edt((idx >= 0) | props)
    edge = -steps * np.exp(-np.maximum(d - 1, 0) / fall)
    steps, fall, reach = MOSS_EDGE["prop"]
    d = ndimage.distance_transform_edt(~props)
    edge -= steps * np.exp(-np.maximum(d - 1, 0) / fall) * (d < reach)
    edge = np.round(edge + rng.uniform(-MOSS_DITHER, MOSS_DITHER, idx.shape))
    new = np.clip(idx + patch + edge, 0, len(ramp) - 1).astype(int)
    art[moss, :3] = ramp[new[moss]]


def outline_of(alpha: np.ndarray, at: tuple[int, int], step: int = 3) -> list[tuple[float, float]]:
    """A prop's silhouette as a polygon: along its top left to right, then
    along its bottom back, sampled every [step] columns."""
    h, w = alpha.shape
    cols = list(range(0, w, step))
    if cols[-1] != w - 1:
        cols.append(w - 1)
    top, bottom = [], []
    for c in cols:
        ys = np.nonzero(alpha[:, c])[0]
        if len(ys) == 0:
            continue
        top.append((at[0] + c, at[1] + ys.min()))
        bottom.append((at[0] + c + 1, at[1] + ys.max() + 1))
    left = at[0] + cols[0]
    right = at[0] + cols[-1] + 1
    pts = [(left, top[0][1])] + top + [(right, top[-1][1]), (right, bottom[-1][1])] + bottom[::-1] + [(left, bottom[0][1])]
    # Drop repeats.
    out = []
    for p in pts:
        if not out or out[-1] != p:
            out.append(p)
    return [(float(x), float(y)) for x, y in out]


# --- the map -------------------------------------------------------------------


def seg_hits_rect(a, b, rect) -> bool:
    l, t, r, bt = rect
    for i in range(21):
        u = i / 20
        x, y = a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u
        if l <= x <= r and t <= y <= bt:
            return True
    return False


def seg_hits_poly(a, b, poly, pad: float = 3) -> bool:
    for i in range(41):
        u = i / 40
        x, y = a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u
        for dx, dy in ((0, 0), (pad, 0), (-pad, 0), (0, pad), (0, -pad)):
            if inside(poly, x + dx, y + dy):
                return True
    return False


def build_map(occ: list[tuple[str, list, float]], inside_mask: np.ndarray):
    """Walk nodes and edges: every trail's ends and bends worth resting at,
    each plot's eat spots, and joins across the moss between them."""
    nodes: dict[str, tuple[float, float]] = {}
    edges: list[tuple[str, str, list]] = []
    # Trails: their named points, joined along the bends between.
    for tid, stops in TRAILS.items():
        last, bends = None, []
        for stop in stops:
            if isinstance(stop[0], tuple):
                (pt, name) = stop
                nodes[name] = pt
                if last:
                    edges.append((last, name, bends))
                last, bends = name, []
            elif last:
                bends.append(stop)
    nodes.update(MEADOW)
    # Eat spots: either side of each plot's plant, a little in front.
    plants = {pid: foot for pid, foot in PLOTS}
    for pid, (fx, fy) in PLOTS:
        nodes[f"{pid}Left"] = (fx - EAT_REACH, fy + EAT_FRONT)
        nodes[f"{pid}Right"] = (fx + EAT_REACH, fy + EAT_FRONT)
    # A plant's footprint, which no join may cross.
    blocks = [
        (fx - PATCH_HALF[0], fy - PATCH_HALF[1], fx + PATCH_HALF[0], fy + PATCH_HALF[1]) for fx, fy in plants.values()
    ]
    names = list(nodes)
    linked = {(a, b) for a, b, _ in edges} | {(b, a) for a, b, _ in edges}
    # Joins across the moss: each node to its nearest few, if clear.
    cand = []
    for i, a in enumerate(names):
        for b in names[i + 1 :]:
            if (a, b) in linked:
                continue
            pa, pb = nodes[a], nodes[b]
            d = math.dist(pa, pb)
            if d > 78:
                continue
            if any(seg_hits_rect(pa, pb, r) for r in blocks):
                continue
            if any(seg_hits_poly(pa, pb, poly) for _, poly, _ in occ):
                continue
            # Inside the planter.
            ok = all(
                inside_mask[int(pa[1] + (pb[1] - pa[1]) * u / 10), int(pa[0] + (pb[0] - pa[0]) * u / 10)]
                for u in range(11)
            )
            if ok:
                cand.append((d, a, b))
    cand.sort()
    degree = {n: 0 for n in names}
    for a, b, _ in edges:
        degree[a] += 1
        degree[b] += 1
    for d, a, b in cand:
        # Keep the graph sparse: skip a join nearly parallel to one either
        # end already has (a triangle's long side).
        pa, pb = nodes[a], nodes[b]
        redundant = False
        for x, y, _ in edges:
            for p, q in ((x, y), (y, x)):
                if p in (a, b):
                    other = q
                    end = a if p == a else b
                    far = b if end == a else a
                    v1 = np.subtract(nodes[far], nodes[end])
                    v2 = np.subtract(nodes[other], nodes[end])
                    cos = np.dot(v1, v2) / (np.linalg.norm(v1) * np.linalg.norm(v2) + 1e-9)
                    if cos > 0.93:
                        redundant = True
        if redundant or (degree[a] >= 5 or degree[b] >= 5):
            continue
        edges.append((a, b, []))
        degree[a] += 1
        degree[b] += 1
    # Join what's still apart: the shortest clear join between each part
    # and the rest, until every node reaches every other.
    while True:
        part = reach(names, edges, names[0])
        if len(part) == len(names):
            break
        best = min(
            ((d, a, b) for d, a, b in cand if (a in part) != (b in part)),
            default=None,
        )
        if best is None:
            sys.exit(f"the walk graph can't join {sorted(set(names) - part)}")
        edges.append((best[1], best[2], []))
    return nodes, edges


def reach(names, edges, start) -> set:
    links = {n: set() for n in names}
    for a, b, _ in edges:
        links[a].add(b)
        links[b].add(a)
    seen, todo = {start}, [start]
    while todo:
        for m in links[todo.pop()]:
            if m not in seen:
                seen.add(m)
                todo.append(m)
    return seen


def write_map(nodes, edges, occ) -> None:
    def off(p):
        return f"Offset({p[0]:g}, {p[1]:g})"

    lines = [
        "// GENERATED by art/pipeline/build_lodge.py. Do not edit by hand:",
        "// change its TRAILS, PLOTS or PROPS and rerun it.",
        "",
        "import 'dart:ui';",
        "",
        "import 'moss_bed.dart';",
        "import 'terrarium_map.dart';",
        "",
        "/// The Ladybug Lodge's layout: walk routes across the moss (not drawn),",
        "/// each plot's eat spots, the plots, and the props (the log,",
        "/// rocks, waterfall and sign) as occluders, so critters walk behind",
        "/// them. A flat floor.",
        "const lodgeMap = TerrariumMap(",
        "  nodes: [",
    ]
    for n, p in nodes.items():
        lines.append(f"    PathNode('{n}', {off(p)}),")
    lines += ["  ],", "  edges: ["]
    for a, b, via in edges:
        if via:
            lines.append(f"    PathEdge('{a}', '{b}', via: [{', '.join(off(v) for v in via)}]),")
        else:
            lines.append(f"    PathEdge('{a}', '{b}'),")
    lines += ["  ],", "  plots: ["]
    for pid, foot in PLOTS:
        lines.append(f"    Plot('{pid}', foot: {off(foot)}, maxHeight: {PLOT_MAX_HEIGHT}),")
    lines += ["  ],", "  occluders: ["]
    for oid, poly, base in occ:
        lines.append(f"    Occluder('{oid}', [{', '.join(off(p) for p in poly)}], baseY: {base:g}),")
    lines += ["  ],", ");"]
    MAP_DART.write_text("\n".join(lines) + "\n")
    if shutil.which("dart"):
        subprocess.run(["dart", "format", str(MAP_DART)], check=True, capture_output=True)


# --- light maps ------------------------------------------------------------------

# How far the floor tips up toward the back (0 faces the viewer, 1 faces up).
FLOOR_TILT = 0.55
# How much the art's own light and dark bumps each surface.
# The moss is lit gently: its painting has its own soft light and shade,
# and bumps read off its colors would speckle it.
DETAIL = {"turf": 0.15, "prop": 0.6, "room": 0.3}
RESPONSE = {"turf": 0.5, "prop": 1.0, "room": 0.45}
PROP_REACH, PROP_HEIGHT = 9.0, 9.0
# Depth for the haze: the rows at which the floor is at the front (none)
# and at the back (full). Keep in step with `SceneLight.depthFront` and
# `depthBack`. The planter is close: far beyond its back, so its back row
# gets only a little haze.
from lighting import DEPTH_BACK, DEPTH_FRONT  # noqa: E402
# Contact shadows (light-ramp steps): the planter's walls on the moss
# along them, and each prop on the ground round its foot.
WALL_REACH, WALL_STEPS = (7.0, 0.0, 7.0), 1.6
PROP_AO_REACH, PROP_AO_STEPS = (5.0, 4.0, 7.0), 1.8


def light_maps(art: np.ndarray, kinds: np.ndarray, prop_masks, inside_mask, occ):
    rgb = art[..., :3].astype(float)
    lum = (0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]) / 255
    height = np.zeros((H, W))
    for m in prop_masks:
        height = np.where(m, np.maximum(height, lighting.mound(m, PROP_REACH, PROP_HEIGHT)), height)
    gain = np.vectorize(DETAIL.get)(kinds).astype(float)
    detail = lum - ndimage.uniform_filter(lum, 3)
    height = ndimage.gaussian_filter(height, 1.2) + detail * gain * 12
    gy, gx = np.gradient(height)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    tilt = np.where(kinds == "turf", FLOOR_TILT, 0.0)
    a = tilt * np.pi / 2 * 0.6
    ny = n[..., 1] * np.cos(a) - n[..., 2] * np.sin(a)
    nz = n[..., 1] * np.sin(a) + n[..., 2] * np.cos(a)
    n[..., 1], n[..., 2] = ny, nz
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    response = np.vectorize(RESPONSE.get)(kinds).astype(float)
    for l, t, r, b in PANES + TOP_PANES:
        response[t:b, l:r] = 0

    # Contact shadows.
    any_prop = np.zeros((H, W), bool)
    for m in prop_masks:
        any_prop |= m
    floor = inside_mask & ~any_prop

    def shade(receivers, mask, reach, steps, side="above"):
        k = lighting.kernel(*reach)
        r = k.shape[0] // 2
        full = np.zeros_like(k, bool)
        full[:r] = side == "above"
        full[r + 1 :] = side == "below"
        c = np.clip(lighting.cover(mask, k, full), 0, 1)
        return np.where(receivers, steps * c, 0)

    walls = ~inside_mask
    walls[INSIDE[2][1] :] = False  # the front board is below the moss, not over it
    out = shade(floor, walls, WALL_REACH, WALL_STEPS)
    out = np.maximum(out, shade(floor, any_prop, PROP_AO_REACH, PROP_AO_STEPS))
    shade_steps = np.clip(out, 0, lighting.SHADE_MAX)

    # Depth: the floor by its row, each prop by its foot's.
    rows = np.arange(H)[:, None] + 0.5 * np.ones((1, W))
    foot = np.where(inside_mask, rows, np.inf)
    for (oid, poly, base), m in zip(occ, prop_masks):
        foot[m] = base
    t = np.clip((DEPTH_FRONT - foot) / (DEPTH_FRONT - DEPTH_BACK), 0, 1)
    far = np.where(np.isinf(foot), 0, t)
    return n, response, shade_steps, far


# --- clouds ------------------------------------------------------------------------


def split_clouds(art: np.ndarray, sky_colors: set) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """The window's sky: which pixels are sky (the clouds may cover them),
    the clouds lifted off it, and the sky behind them filled with its own
    row's colors."""
    sky = np.zeros((H, W), bool)
    clouds = np.zeros((H, W, 4), np.uint8)
    out = art.copy()
    t, b = CLOUD_ROWS
    for l, _, r, _ in PANES:
        for y in range(t, b):
            row = art[y, l:r, :3].astype(int)
            blue = (row[:, 2] > row[:, 0] + 40) & (row[:, 2] > 150)
            white = (row.min(1) > 195) & (np.ptp(row, 1) < 70)
            for i in range(r - l):
                x = l + i
                if blue[i] or white[i]:
                    sky[y, x] = True
                if white[i]:
                    clouds[y, x, :3] = row[i]
                    clouds[y, x, 3] = 255
            # Fill behind the clouds with the nearest blue on the row.
            blues = np.nonzero(blue)[0]
            if len(blues):
                for i in np.nonzero(white)[0]:
                    j = blues[np.argmin(np.abs(blues - i))]
                    out[y, l + i, :3] = row[j]
    sky_img = np.zeros((H, W, 4), np.uint8)
    sky_img[sky] = (255, 255, 255, 255)
    return out, clouds, sky_img


# The room around the art: the wall's shoji panels repeat out to the sides
# (`SHOJI`: each side's columns of one panel and its post), the window's
# head rail becomes the wall above it (`HEAD_ROW`), and the plain skirting
# under the sill runs out to the sides (`SKIRT`, down to `FLOOR_TOP`).
SHOJI = ((0, 40), (W - 40, W))
WALL_BOTTOM = 160
HEAD_ROW = 128
SHOJI_ROWS = (24, 72)
# Rows of the wall under the sill where the right panel's columns hold the
# waterfall's painted top: there the right side repeats the left's, mirrored.
WALL_MIRROR_ROWS = (148, 160)
SKIRT = ((2, 12), (W - 12, W - 2))

# The tatami floor: everything from `FLOOR_TOP` (the back rim's top) down
# outside the planter (its walls, `draw_rims`, and the blueprint's front
# board, `FRONT_BOARD`), drawn from data, so it tiles the whole room
# with no seams. Mats are laid in squares (`MAT_SQUARE`, a little shorter
# than wide, seen from the front), checkered two lying across and two
# standing, each with a cloth border down its long sides (`MAT_BORDER`) and
# its rush weave along it (a line every `MAT_WEAVE`). The squares are
# centered on the planter. Along the planter's foot the floor steps a shade
# darker (`PLANTER_SHADOW`), so the box sits on it.
FLOOR_TOP = RIM_ROWS[0]
FRONT_BOARD = [(1, 671), (351, 671), (348, 680), (347, 690), (345, 704), (342, 713), (9, 713), (6, 704), (4, 690), (3, 680)]
MAT_SQUARE = (64, 52)
MAT_BORDER = 2
MAT_WEAVE = 3
PLANTER_SHADOW = 2
# The floor's colors (the blueprint's own tatami's), and each one's shade.
STRAW_LIGHT, STRAW, STRAW_DARK = (239, 189, 115), (218, 170, 98), (195, 150, 91)
SEAM, SEAM_DARK = (168, 128, 74), (137, 104, 61)
CLOTH, CLOTH_DARK, CLOTH_DEEP = (110, 132, 70), (90, 92, 72), (66, 71, 61)
SHADE_OF = {
    STRAW_LIGHT: STRAW, STRAW: STRAW_DARK, STRAW_DARK: SEAM, SEAM: SEAM_DARK,
    CLOTH: CLOTH_DARK, CLOTH_DARK: CLOTH_DEEP,
}


def tatami(rx: np.ndarray, ry: np.ndarray) -> np.ndarray:
    """The floor's colors at art pixels (room x and y, as arrays)."""
    sw, sh = MAT_SQUARE
    fx = rx - (W // 2 + sw // 2)
    fy = ry - FLOOR_TOP
    i, j = np.floor_divide(fx, sw), np.floor_divide(fy, sh)
    lx, ly = fx - i * sw, fy - j * sh
    lying = (i + j) % 2 == 0
    # Lying: two mats one above the other, long along x. Standing: two side
    # by side, long along y.
    along = np.where(lying, lx, ly)
    across = np.where(lying, ly % (sh // 2), lx % (sw // 2))
    width = np.where(lying, sh // 2, sw // 2)
    out = np.empty(rx.shape + (3,), int)
    out[:] = STRAW_LIGHT
    out[across % MAT_WEAVE == 0] = STRAW
    out[along == 0] = SEAM
    edge = np.minimum(across, width - 1 - across)
    out[edge == 1] = CLOTH
    out[edge == 0] = CLOTH_DARK
    return out


def planter_mask() -> np.ndarray:
    """The planter's outside edge: its walls as `draw_rims` draws them, and
    its front board."""
    m = mask_of(FRONT_BOARD)
    for y in range(RIM_ROWS[0], RIM_ROWS[1] + 1):
        cy = y + 0.5
        left = int(math.ceil(edge_x(INSIDE[0], INSIDE[3], cy) - 0.5))
        right = int(math.floor(edge_x(INSIDE[1], INSIDE[2], cy) - 0.5))
        m[y, max(0, left - RIM_WIDTH) : min(W, right + RIM_WIDTH + 1)] = True
    return m


def floor_mask() -> np.ndarray:
    ys = np.arange(H)[:, None]
    return (ys >= FLOOR_TOP) & ~planter_mask()


def draw_floor(art: np.ndarray) -> None:
    """Lays the tatami over the art's floor, shaded along the planter."""
    floor = floor_mask()
    ys, xs = np.mgrid[0:H, 0:W]
    mats = tatami(xs, ys)
    near = ndimage.binary_dilation(planter_mask(), iterations=PLANTER_SHADOW) & floor
    for c, d in SHADE_OF.items():
        hit = near & np.all(mats == c, axis=-1)
        mats[hit] = d
    art[floor, :3] = mats[floor]


def room_around(art: np.ndarray, bare: np.ndarray) -> np.ndarray:
    """The room: [art] in the middle, and round it the wall and floor
    repeated from [bare], the art before its props (so no prop is repeated
    along the wall) and with the blueprint's window as drawn (the room's
    columns follow it there, `window_column`, as the art's window is
    resampled)."""
    out = np.zeros((ROOM_H, ROOM_W, 4), np.uint8)
    ox, oy = -ROOM_ORIGIN[0], -ROOM_ORIGIN[1]
    ys, xs = np.mgrid[0:ROOM_H, 0:ROOM_W]
    ax, ay = xs - ox, ys - oy
    mats = tatami(ax, ay)
    for y in range(ROOM_H):
        ay = y - oy
        for x in range(ROOM_W):
            ax = x - ox
            if 0 <= ax < W and 0 <= ay < H:
                out[y, x] = art[ay, ax]
                continue
            if ay >= FLOOR_TOP:
                out[y, x, :3] = mats[y, x]
                out[y, x, 3] = 255
                continue
            sy = ay
            if ay < 0:
                sy = SHOJI_ROWS[0] + (ay % (SHOJI_ROWS[1] - SHOJI_ROWS[0]))
            if 0 <= ax < W:
                sx = window_column(ax)
                if ay < 0 and SHOJI[0][1] <= sx < SHOJI[1][0]:
                    sy = HEAD_ROW
            elif sy < WALL_BOTTOM:
                (l, r) = SHOJI[0] if ax < 0 else SHOJI[1]
                sx = l + (ax - l) % (r - l)
                if ax >= W and WALL_MIRROR_ROWS[0] <= sy < WALL_MIRROR_ROWS[1]:
                    (ll, lr) = SHOJI[0]
                    sx = lr - 1 - (sx - l)
            else:
                # The skirting under the sill, out to the floor.
                (l, r) = SKIRT[0] if ax < 0 else SKIRT[1]
                sx = l + (ax - l) % (r - l)
            out[y, x] = bare[sy, sx]
    return out


# --- main ----------------------------------------------------------------------------


def main() -> None:
    bp0 = blueprint()
    bp = grown(fit_window(bp0))
    inside_mask = mask_of(INSIDE)
    inside0 = mask_of(BLUEPRINT_INSIDE, BLUEPRINT_H)
    floor = moss_floor()

    # Palette: the sprite families as they were, then the lodge's.
    # (Leaving out the lodge's own, from the last run.)
    old = old_palette()
    keep = [(n, c) for n, c in old if family(n) not in LODGE_FAMILIES]
    old_families = list(dict.fromkeys(family(n) for n, _ in keep))
    turf = floor_ramp(floor, inside_mask, up=2, down=1)
    moss_colors = turf[1:-2]
    the_props = props(bp, moss_colors)
    rock_px = np.concatenate([p[1][p[1][..., 3] > 0][:, :3] for p in the_props if p[0].startswith(("rock", "pebble", "boulder"))])
    bark_px = np.concatenate([p[1][p[1][..., 3] > 0][:, :3] for p in the_props if p[0] == "log"])
    is_turf = lambda px: np.array([tuple(int(v) for v in c) in set(turf) for c in px])  # noqa: E731
    rock = ramp_of(rock_px[~is_turf(rock_px)], 10)
    bark = ramp_of(bark_px[~is_turf(bark_px)], 14)
    # Dirt: the blueprint's paths' colors (light browns), for the rake and
    # the soil sprites.
    # (Sampled from the blueprint as drawn, before `GROW`.)
    r, g, b = bp0[..., 0], bp0[..., 1], bp0[..., 2]
    path_px = bp0[(r > g + 15) & (g > b + 15) & (r > 150) & inside0]
    dirt_ramp = ramp_of(path_px, 4, seed=2)
    pebbles = ramp_of(bp0[(np.abs(r - g) < 12) & (np.abs(g - b) < 18) & (r > 160) & inside0], 2, seed=2)
    # The stand-in room, window, waterfall and sign: the blueprint's colors
    # (the stand-in props are all above `GROW_AT`).
    stand = ~inside0.copy()
    for pid, img, (x0, y0), is_stand in the_props:
        if is_stand:
            h, w = img.shape[:2]
            stand[y0 : y0 + h, x0 : x0 + w] |= img[..., 3] > 0
    room = ramp_of(bp0[stand], 56, seed=4)
    # A stand-in's crop can take in the planter's rim beside it: the rim
    # stays in the art (redrawn straight, `draw_rims`), but isn't the prop (`PROP_TRIM`: columns from the
    # crop's left kept).
    the_props = [(pid, trim(img, PROP_TRIM.get(pid)), at, st) for pid, img, at, st in the_props]
    the_props = [(pid, sign_piece(img) if pid == "sign" else img, at, st) for pid, img, at, st in the_props]
    the_props = [(pid, without_wood(img) if pid in STAND_IN_NO_WOOD else img, at, st) for pid, img, at, st in the_props]
    lodge = {
        "turf": turf,
        "dirt": headroom(dirt_ramp),
        "pebble": headroom(pebbles, up=1, down=0),
        "rock": headroom(rock),
        "bark": headroom(bark),
        "room": room,
    }
    named = list(keep)
    taken = {c for _, c in named}
    for f, cs in lodge.items():
        i = 0
        for c in cs:
            if c in taken:
                continue
            taken.add(c)
            named.append((f"{f}{i}", c))
            i += 1
    families = old_families + list(lodge)
    if len(named) > 256:
        sys.exit(f"{len(named)} colors: the shader reads up to 256")
    write_palette(named, families)
    fam = {c: family(n) for n, c in named}

    # The art: the stand-in room, the moss field, then the props back to
    # front.
    room_pal = np.array(room)
    art = np.zeros((H, W, 4), np.uint8)
    art[..., :3] = lock(bp, room_pal)
    art[..., 3] = 255
    art[..., :3] = np.where(inside_mask[..., None], moss_field(inside_mask, floor, turf), art[..., :3])
    draw_rims(art, room_pal)
    draw_floor(art)
    kinds = np.full((H, W), "room", object)
    kinds[inside_mask] = "turf"

    # The room repeats the art's wall and floor, before the props.
    bare = art.copy()
    bare[:WINDOW_ROWS, :, :3] = lock(bp0[:WINDOW_ROWS], room_pal)

    occ = []
    prop_masks = []
    all_colors = np.array([c for _, c in named if family(_) not in SPRITE_FAMILIES])
    for pid, img, (x0, y0), is_stand in sorted(the_props, key=lambda p: p[2][1] + p[1].shape[0]):
        h, w = img.shape[:2]
        a = img[..., 3] > 0
        px = lock(img, room_pal if is_stand else all_colors)
        region = art[y0 : y0 + h, x0 : x0 + w]
        region[a, :3] = px[a]
        m = np.zeros((H, W), bool)
        m[y0 : y0 + h, x0 : x0 + w] = a
        kinds[m] = "prop"
        poly = outline_of(a, (x0, y0))
        base = float(y0 + h - 1)
        occ.append((pid, poly, base))
        prop_masks.append(m)
    shade_moss(art, inside_mask, prop_masks, turf)

    # Clouds off the sky.
    art_rgb, clouds, sky = split_clouds(art, set())
    art[..., :3] = art_rgb[..., :3]
    clouds[..., :3] = np.where(clouds[..., 3:] > 0, lock(clouds, all_colors), 0)

    nodes, edges = build_map(occ, inside_mask)
    write_map(nodes, edges, occ)

    room_img = room_around(art, bare)

    n, response, shade, far = light_maps(art, kinds, prop_masks, inside_mask, occ)
    IMAGES.mkdir(parents=True, exist_ok=True)
    Image.fromarray(art).save(IMAGES / "terrarium.png", optimize=True)
    Image.fromarray(room_img).save(IMAGES / "room.png", optimize=True)
    Image.fromarray(clouds).save(IMAGES / "terrarium_clouds.png", optimize=True)
    Image.fromarray(sky).save(IMAGES / "terrarium_sky.png", optimize=True)
    lighting.encode(n, response).save(IMAGES / "terrarium_normal.png", optimize=True)
    lighting.encode_occlusion(shade).save(IMAGES / "terrarium_occlusion.png", optimize=True)
    lighting.encode_gray(far).save(IMAGES / "terrarium_depth.png", optimize=True)
    ramps = lighting.light_ramps().astype(np.uint8)
    Image.fromarray(np.dstack([ramps, np.full(ramps.shape[:2], 255, np.uint8)])).save(
        IMAGES / "light_ramps.png", optimize=True
    )
    print(f"wrote the lodge: {W}x{H}, {len(named)} colors, {len(nodes)} nodes, {len(edges)} edges, {len(occ)} props")

    if "--preview" in sys.argv:
        out_dir = Path(sys.argv[sys.argv.index("--preview") + 1])
        out_dir.mkdir(parents=True, exist_ok=True)
        from light_model import light

        a = art.astype(float) / 255
        lit = light(a, n, response, lighting.light_ramps() / 255, shade, far)
        for name, img in (("painted", a), ("lit", lit)):
            im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
            im.resize((W * 3, H * 3), Image.NEAREST).save(out_dir / f"{name}.png")
        print(f"previews in {out_dir}")


if __name__ == "__main__":
    main()
